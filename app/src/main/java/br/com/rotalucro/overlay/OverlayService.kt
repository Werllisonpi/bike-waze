package br.com.rotalucro.overlay

import android.app.Service
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Binder
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.view.Gravity
import android.view.WindowManager
import android.widget.TextView
import br.com.rotalucro.core.Evaluation
import br.com.rotalucro.core.Light
import br.com.rotalucro.core.Offer
import br.com.rotalucro.core.Speech
import br.com.rotalucro.ui.MarkActivity
import java.util.Locale

/**
 * Semáforo flutuante + voz. É um serviço "bound": o AccessibilityService se liga a ele,
 * o que evita as restrições para iniciar serviços em segundo plano.
 * View clássica (não Compose) para desenhar rápido.
 */
class OverlayService : Service() {
    inner class LocalBinder : Binder() { val service get() = this@OverlayService }

    private val binder = LocalBinder()
    private val handler = Handler(Looper.getMainLooper())
    private val windowManager by lazy { getSystemService(WindowManager::class.java) }
    private var view: TextView? = null
    private var shown: Offer? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private val hideTask = Runnable { hide() }

    override fun onCreate() {
        super.onCreate()
        tts = TextToSpeech(this) { status ->
            if (status == TextToSpeech.SUCCESS) {
                ttsReady = (tts?.setLanguage(Locale("pt", "BR")) ?: -2) >= TextToSpeech.LANG_AVAILABLE
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder = binder

    fun show(offer: Offer, e: Evaluation, speak: Boolean) {
        if (speak && ttsReady) tts?.speak(Speech.phrase(offer, e), TextToSpeech.QUEUE_FLUSH, null, "offer")
        if (!Settings.canDrawOverlays(this)) return
        hide()

        val color = when (e.light) {
            Light.GREEN -> Color.rgb(27, 130, 60)
            Light.YELLOW -> Color.rgb(255, 200, 0)
            Light.RED -> Color.rgb(190, 30, 30)
        }
        // Palavra além da cor, para daltônicos e sol forte.
        val word = when (e.light) { Light.GREEN -> "BOA"; Light.YELLOW -> "ATENÇÃO"; Light.RED -> "RUIM" }
        val warn = buildString {
            if (offer.distanceSummed) append("\nkm somado: confira")
            e.blockedArea?.let { append("\nárea bloqueada: $it") }
        }
        val tv = TextView(this).apply {
            text = "%s  líquido R$ %.2f\nR$ %.2f/km · %.1f km · ~R$ %.0f/h%s".format(
                Locale("pt", "BR"), word, e.netProfit, e.grossPerKm, offer.distanceKm, e.netPerHour, warn,
            )
            textSize = 17f
            setTextColor(if (e.light == Light.YELLOW) Color.BLACK else Color.WHITE)
            setPadding(36, 20, 36, 20)
            background = GradientDrawable().apply { setColor(color); cornerRadius = 32f }
            setOnClickListener { hide() }
        }
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            // Não rouba foco e deixa passar os toques fora do quadro.
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT,
        ).apply { gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL; y = 96 }

        runCatching { windowManager.addView(tv, params); view = tv; shown = offer }
        handler.postDelayed(hideTask, 8_000)
    }

    /** Só acrescenta se o mesmo card ainda estiver na tela. */
    fun addAlerts(offer: Offer, text: String) {
        if (shown === offer) view?.append("\n$text")
    }

    private var marker: TextView? = null

    /** Botão 📍 sobre os outros apps enquanto houver rota em andamento. */
    fun setMarker(visible: Boolean) {
        if (!visible) {
            marker?.let { runCatching { windowManager.removeView(it) } }
            marker = null
            return
        }
        if (marker != null || !Settings.canDrawOverlays(this)) return
        val button = TextView(this).apply {
            text = "📍"
            textSize = 28f
            contentDescription = "Marcar ponto"
            setPadding(24, 16, 24, 16)
            background = GradientDrawable().apply { setColor(Color.WHITE); cornerRadius = 64f }
            setOnClickListener {
                startActivity(Intent(this@OverlayService, MarkActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
        }
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT,
        ).apply { gravity = Gravity.END or Gravity.CENTER_VERTICAL; x = 16 }
        runCatching { windowManager.addView(button, params); marker = button }
    }

    fun hide() {
        handler.removeCallbacks(hideTask)
        view?.let { runCatching { windowManager.removeView(it) } }
        view = null
        shown = null
    }

    override fun onDestroy() {
        hide()
        setMarker(false)
        tts?.shutdown()
        super.onDestroy()
    }
}
