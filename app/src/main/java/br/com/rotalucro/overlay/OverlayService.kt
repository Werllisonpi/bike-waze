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
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import br.com.rotalucro.core.Alert
import br.com.rotalucro.core.Areas
import br.com.rotalucro.core.Score
import br.com.rotalucro.ui.drawable
import br.com.rotalucro.ui.MarkActivity

/** Três desenhos com o número de curtidas. Ficam até a oferta ser decidida. */
class OverlayService : Service() {
    inner class LocalBinder : Binder() { val service get() = this@OverlayService }

    private val binder = LocalBinder()
    private val windowManager by lazy { getSystemService(WindowManager::class.java) }
    private var view: View? = null
    private var cells = emptyMap<Alert, Triple<ImageView, TextView, TextView>>()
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

    /** Barra escura com os três desenhos e o contador pequeno ao lado de cada um. */
    fun showIcons() {
        hide()
        if (!Settings.canDrawOverlays(this)) return
        val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        cells = Alert.values().associateWith { alert ->
            val icon = ImageView(this).apply {
                setImageResource(alert.drawable)
                scaleType = ImageView.ScaleType.FIT_CENTER
                contentDescription = alert.title
            }
            val likes = label("👍 …", 13f)
            val dislikes = label("👎 …", 13f)
            val numbers = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                addView(likes)
                addView(dislikes)
            }
            val cell = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
                addView(icon, LinearLayout.LayoutParams(dp(54), dp(46)))
                addView(numbers, LinearLayout.LayoutParams(dp(48), LinearLayout.LayoutParams.WRAP_CONTENT))
            }
            row.addView(cell, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
            Triple(icon, likes, dislikes)
        }
        val bar = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(8), dp(8), dp(8), dp(4))
            background = GradientDrawable().apply { setColor(Color.rgb(44, 44, 44)); cornerRadius = dp(16).toFloat() }
            addView(row, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
            addView(label("destino: 👍 tem · 👎 não tem", 10f))
        }
        paint(null, loading = true)
        val window = params(Gravity.TOP or Gravity.CENTER_HORIZONTAL, 0, dp(36)).apply {
            width = minOf(resources.displayMetrics.widthPixels - dp(24), dp(380))
        }
        runCatching { windowManager.addView(bar, window); view = bar }
    }

    /** null = destino não identificado ou sem conexão. */
    fun setScores(scores: Map<Alert, Score>?) = paint(scores, loading = false)

    private fun paint(scores: Map<Alert, Score>?, loading: Boolean) {
        val empty = if (loading) "…" else "–"
        cells.forEach { (alert, cell) ->
            val score = scores?.let { it[alert] ?: Score() }
            cell.first.setColorFilter(Areas.color(score))
            cell.second.text = "👍 ${score?.likes ?: empty}"
            cell.third.text = "👎 ${score?.dislikes ?: empty}"
        }
    }

    fun hide() {
        view?.let { runCatching { windowManager.removeView(it) } }
        view = null
        cells = emptyMap()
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
