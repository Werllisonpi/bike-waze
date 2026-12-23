package br.com.rotalucro.overlay

import android.app.Service
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Binder
import android.os.IBinder
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import br.com.rotalucro.core.Alert
import br.com.rotalucro.ui.MarkActivity

/** Três ícones com o número de curtidas. Ficam até a oferta ser decidida. */
class OverlayService : Service() {
    inner class LocalBinder : Binder() { val service get() = this@OverlayService }

    private val binder = LocalBinder()
    private val windowManager by lazy { getSystemService(WindowManager::class.java) }
    private var view: View? = null
    private var numbers = emptyMap<Alert, TextView>()
    private var marker: View? = null

    override fun onBind(intent: Intent?): IBinder = binder

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun label(value: String, size: Float) = TextView(this).apply {
        text = value
        textSize = size
        gravity = Gravity.CENTER
        setTextColor(Color.WHITE)
    }

    private fun params(gravityFlags: Int, offsetX: Int, offsetY: Int) = WindowManager.LayoutParams(
        WindowManager.LayoutParams.WRAP_CONTENT,
        WindowManager.LayoutParams.WRAP_CONTENT,
        WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
        // Não rouba foco e deixa passar os toques fora do quadro.
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
        PixelFormat.TRANSLUCENT,
    ).apply { gravity = gravityFlags; x = offsetX; y = offsetY }

    fun showIcons() {
        hide()
        if (!Settings.canDrawOverlays(this)) return
        val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        numbers = Alert.values().associateWith { alert ->
            val number = label("…", 18f)
            val column = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                contentDescription = alert.title
                val circle = label(alert.icon, 28f).apply {
                    background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(Color.rgb(38, 40, 48)) }
                }
                addView(circle, LinearLayout.LayoutParams(dp(60), dp(60)))
                number.setShadowLayer(6f, 0f, 0f, Color.BLACK)
                addView(number, LinearLayout.LayoutParams(dp(60), LinearLayout.LayoutParams.WRAP_CONTENT))
            }
            row.addView(column, LinearLayout.LayoutParams(dp(72), LinearLayout.LayoutParams.WRAP_CONTENT))
            number
        }
        runCatching { windowManager.addView(row, params(Gravity.TOP or Gravity.CENTER_HORIZONTAL, 0, dp(36))); view = row }
    }

    /** null = destino não identificado ou sem conexão. */
    fun setCounts(counts: Map<Alert, Int>?) {
        numbers.forEach { (alert, view) -> view.text = if (counts == null) "–" else "${counts[alert] ?: 0}" }
    }

    fun hide() {
        view?.let { runCatching { windowManager.removeView(it) } }
        view = null
        numbers = emptyMap()
    }

    /** Botão 📍 enquanto houver corrida aceita em andamento. */
    fun setMarker(visible: Boolean) {
        if (!visible) {
            marker?.let { runCatching { windowManager.removeView(it) } }
            marker = null
            return
        }
        if (marker != null || !Settings.canDrawOverlays(this)) return
        val button = label("📍", 26f).apply {
            contentDescription = "Marcar ponto"
            background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(Color.WHITE) }
            minWidth = dp(56)
            minHeight = dp(56)
            setOnClickListener {
                startActivity(Intent(this@OverlayService, MarkActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
        }
        runCatching { windowManager.addView(button, params(Gravity.END or Gravity.CENTER_VERTICAL, dp(8), 0)); marker = button }
    }

    override fun onDestroy() {
        hide()
        setMarker(false)
        super.onDestroy()
    }
}
