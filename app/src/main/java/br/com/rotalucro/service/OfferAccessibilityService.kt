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
import br.com.rotalucro.core.Alert
import br.com.rotalucro.core.Areas
import br.com.rotalucro.core.RideTracker
import br.com.rotalucro.core.Score
import br.com.rotalucro.core.Status
import br.com.rotalucro.core.Offer
import br.com.rotalucro.core.OfferDeduper
import br.com.rotalucro.core.OfferParser
import br.com.rotalucro.core.ProfitEngine
import br.com.rotalucro.data.Db
import br.com.rotalucro.data.OfferEntity
import br.com.rotalucro.data.Settings
import br.com.rotalucro.data.Votes
import br.com.rotalucro.overlay.OverlayService
import kotlinx.coroutines.CompletableDeferred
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

    private val tracker = RideTracker()
    private var offerId: CompletableDeferred<Long>? = null
    private var offerSeq = 0
    private val recheck = Runnable { readScreen() }

    private val onSettingsChanged = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
        when (key) {
            "package" -> restrictToTarget()
            "ride" -> updateMarker()
            "shutdown" -> { overlay?.hide(); overlay?.setMarker(false); disableSelf() }
            "paused", "consented_v5" -> { if (!active()) overlay?.hide(); updateMarker() }
            "test" -> if (active()) {
                overlay?.showIcons()
                overlay?.setScores(mapOf(Alert.HILL to Score(100, 0), Alert.RISK to Score(0, 100), Alert.DANGER to Score(3, 1)))
                handler.postDelayed({ if (!tracker.pending) overlay?.hide() }, 6_000)
            }
        }
    }

    private fun active() = settings.consented && !settings.paused

    /** O próprio Android passa a entregar eventos somente do app do iFood. */
    private fun restrictToTarget() {
        serviceInfo = serviceInfo?.apply { packageNames = arrayOf(settings.targetPackage) } ?: return
    }

    private fun updateMarker() {
        overlay?.setMarker(settings.activeRide != 0L && active())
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
        // Sem consentimento ou desligado: não lê nada.
        if (!::settings.isInitialized || !active()) {
            overlay?.hide()
            return
        }
        if (event?.eventType == AccessibilityEvent.TYPE_VIEW_CLICKED) {
            tracker.clicked((event.text.joinToString(" ") + " " + (event.contentDescription ?: "")))
        }
        // Agrupa rajadas de eventos em uma leitura a cada 100 ms.
        if (!scheduled) {
            scheduled = true
            handler.postDelayed(::readScreen, 100)
        }
    }

    private fun readScreen() {
        scheduled = false
        handler.removeCallbacks(recheck)
        if (!active()) return
        val target = settings.targetPackage
        // O card pode estar em uma janela do iFood que não é a ativa.
        val roots = (windows.mapNotNull { it.root } + listOfNotNull(rootInActiveWindow))
            .filter { it.packageName?.toString() == target }
            .distinctBy { it.windowId }
        fun read(hidden: Boolean) =
            StringBuilder().also { sb -> roots.forEach { collect(it, sb, 0, hidden) } }.toString()
        var text = read(hidden = false)

        if (text.isBlank()) {
            // iFood fora da tela: esconde os ícones sem decidir nada.
            overlay?.hide()
            return
        }

        val now = SystemClock.elapsedRealtime()
        val parser = OfferParser(settings.parserRules())
        // No card, lê também o que está abaixo da rolagem (endereço do destino).
        val isCard = parser.looksLikeOffer(text)
        if (isCard) text = read(hidden = true)
        val offer = if (isCard) parser.parse(text) else null
        if (offer != null) {
            tracker.offerStillThere()
            if (deduper.isNew(offer, now)) {
                settings.lastOfferText = text
                newOffer(offer)
            }
        } else {
            deduper.onAbsent(now)
            if (RideTracker.isFinished(text)) finishRide()
            when (tracker.noOffer(text, now)) {
                RideTracker.Result.ACCEPTED -> { overlay?.hide(); acceptRide() }
                RideTracker.Result.REFUSED -> { overlay?.hide(); refuseRide() }
                RideTracker.Result.HIDE -> overlay?.hide()
                RideTracker.Result.NONE -> Unit
            }
        }
        // Só há releitura periódica enquanto uma oferta espera decisão.
        if (tracker.pending) handler.postDelayed(recheck, 1_000)
    }

    private fun newOffer(offer: Offer) {
        if (tracker.pending) refuseRide()
        tracker.offerShown()
        val seq = ++offerSeq
        val id = CompletableDeferred<Long>()
        offerId = id
        overlay?.showIcons()
        val entity = OfferEntity.of(offer, ProfitEngine.evaluate(offer, settings.profile()))
        scope.launch { id.complete(Db.get(applicationContext).offers().insert(entity)) }

        val to = Areas.place(offer.dropoff)
        val key = Areas.streetKey(settings.city, to) ?: Areas.key(settings.city, to.neighborhood)
        if (key == null) {
            overlay?.setScores(null)
            return
        }
        scope.launch {
            val scores = runCatching { Votes.scores(key) }.getOrNull()
            handler.post { if (seq == offerSeq) overlay?.setScores(scores) }
        }
    }

    private fun acceptRide() {
        val pending = offerId ?: return
        offerId = null
        scope.launch {
            val dao = Db.get(applicationContext).offers()
            val row = dao.byId(pending.await()) ?: return@launch
            dao.start(row.id, System.currentTimeMillis())
            val to = Areas.place(row.dropoff)
            settings.startRide(row.id, listOfNotNull(
                Areas.routeKey(settings.city, Areas.neighborhood(row.pickup), to.neighborhood),
                Areas.streetKey(settings.city, to) ?: Areas.key(settings.city, to.neighborhood),
            ))
        }
    }

    private fun refuseRide() {
        val pending = offerId ?: return
        offerId = null
        scope.launch { Db.get(applicationContext).offers().setStatus(pending.await(), Status.REFUSED.name) }
    }

    private fun finishRide() {
        val id = settings.activeRide
        if (id == 0L) return
        settings.endRide()
        scope.launch { Db.get(applicationContext).offers().finish(id, System.currentTimeMillis()) }
    }

    private fun collect(node: AccessibilityNodeInfo, out: StringBuilder, depth: Int, hidden: Boolean) {
        if (depth > 40 || out.length > 8_000 || (!hidden && !node.isVisibleToUser)) return
        val label = node.text?.takeIf { it.isNotBlank() } ?: node.contentDescription
        if (!label.isNullOrBlank()) out.appendLine(label)
        for (i in 0 until node.childCount) node.getChild(i)?.let { collect(it, out, depth + 1, hidden) }
    }

    override fun onInterrupt() { overlay?.hide() }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        if (bound) unbindService(connection)
        scope.cancel()
        super.onDestroy()
    }
}
