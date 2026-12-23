package br.com.rotalucro.service

import android.accessibilityservice.AccessibilityService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.SharedPreferences
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import br.com.rotalucro.core.Areas
import br.com.rotalucro.core.Offer
import br.com.rotalucro.core.OfferDeduper
import br.com.rotalucro.core.OfferParser
import br.com.rotalucro.core.ProfitEngine
import br.com.rotalucro.data.Db
import br.com.rotalucro.data.OfferEntity
import br.com.rotalucro.data.Settings
import br.com.rotalucro.data.Votes
import br.com.rotalucro.overlay.OverlayService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/** Somente leitura: nunca chama performAction nem dispatchGesture. */
class OfferAccessibilityService : AccessibilityService() {
    private val handler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val deduper = OfferDeduper()
    private lateinit var settings: Settings
    private var overlay: OverlayService? = null
    private var bound = false
    private var scheduled = false

    private val onSettingsChanged = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
        if (key == "package") restrictToTarget()
        if (key == "ride" || key == "paused" || key == "consented_v4") updateMarker()
    }

    /** O próprio Android passa a entregar eventos somente do app do iFood. */
    private fun restrictToTarget() {
        serviceInfo = serviceInfo?.apply { packageNames = arrayOf(settings.targetPackage) } ?: return
    }

    private fun updateMarker() {
        overlay?.setMarker(settings.activeRide != 0L && settings.consented && !settings.paused)
    }

    private val connection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
            overlay = (binder as OverlayService.LocalBinder).service
            updateMarker()
        }
        override fun onServiceDisconnected(name: ComponentName?) { overlay = null }
    }

    override fun onServiceConnected() {
        settings = Settings(this)
        settings.observe(onSettingsChanged)
        restrictToTarget()
        bound = bindService(Intent(this, OverlayService::class.java), connection, Context.BIND_AUTO_CREATE)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Sem consentimento ou pausado: não lê nada.
        if (!::settings.isInitialized || !settings.consented || settings.paused) {
            overlay?.hide()
            return
        }
        // Agrupa rajadas de eventos em uma leitura a cada 100 ms (sem polling).
        if (!scheduled) {
            scheduled = true
            handler.postDelayed(::readScreen, 100)
        }
    }

    private fun readScreen() {
        scheduled = false
        if (settings.paused) return
        val target = settings.targetPackage
        // O card pode estar em uma janela do iFood que não é a ativa.
        val roots = (windows.mapNotNull { it.root } + listOfNotNull(rootInActiveWindow))
            .filter { it.packageName?.toString() == target }
            .distinctBy { it.windowId }
        val text = StringBuilder().also { sb -> roots.forEach { collect(it, sb, 0) } }.toString()

        val parser = OfferParser(settings.parserRules())
        val offer = if (parser.looksLikeOffer(text)) parser.parse(text) else null
        if (offer == null) {
            deduper.onAbsent(SystemClock.elapsedRealtime())
            return
        }
        if (!deduper.isNew(offer, SystemClock.elapsedRealtime())) return

        val evaluation = ProfitEngine.evaluate(offer, settings.profile())
        overlay?.show(offer, evaluation, settings.voice)
        showAlerts(offer)
        scope.launch { Db.get(applicationContext).offers().insert(OfferEntity.of(offer, evaluation)) }
    }

    /** Consulta em segundo plano para não atrasar o semáforo. */
    private fun showAlerts(offer: Offer) {
        val from = Areas.place(offer.pickup)
        val to = Areas.place(offer.dropoff)
        val keys = listOfNotNull(
            Areas.routeKey(settings.city, from.neighborhood, to.neighborhood)?.let { "Percurso" to it },
            Areas.streetKey(settings.city, to)?.let { "Rua de destino" to it },
        )
        if (keys.isEmpty()) return
        scope.launch {
            val counts = runCatching { Votes.counts(keys.map { it.second }) }.getOrNull() ?: return@launch
            val text = keys.joinToString("\n") { (label, key) -> "$label: ${Areas.summary(counts[key].orEmpty())}" }
            handler.post { overlay?.addAlerts(offer, text) }
        }
    }

    private fun collect(node: AccessibilityNodeInfo, out: StringBuilder, depth: Int) {
        if (depth > 40 || out.length > 8_000 || !node.isVisibleToUser) return
        val label = node.text?.takeIf { it.isNotBlank() } ?: node.contentDescription
        if (!label.isNullOrBlank()) out.appendLine(label)
        for (i in 0 until node.childCount) node.getChild(i)?.let { collect(it, out, depth + 1) }
    }

    override fun onInterrupt() { overlay?.hide() }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        if (bound) unbindService(connection)
        scope.cancel()
        super.onDestroy()
    }
}
