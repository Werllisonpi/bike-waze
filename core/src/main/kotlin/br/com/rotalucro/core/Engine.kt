package br.com.rotalucro.core

import java.util.Locale
import kotlin.math.roundToInt
import kotlin.math.roundToLong

object ProfitEngine {
    private const val EPS = 1e-9

    fun evaluate(offer: Offer, p: Profile): Evaluation {
        val cost = offer.distanceKm * p.costPerKm
        val net = offer.value - cost
        val perKm = offer.value / maxOf(offer.distanceKm, 0.1)
        val minutes = offer.minutes
            ?: ((offer.distanceKm / maxOf(p.speedKmh, 1.0)) * 60).roundToInt() + p.pickupWaitMin
        val perHour = net / (maxOf(minutes, 1) / 60.0)

        val haystack = listOfNotNull(offer.pickup, offer.dropoff, offer.rawText).joinToString(" ").lowercase()
        val blocked = p.blockedAreas.map { it.trim() }.filter { it.isNotEmpty() }
            .firstOrNull { it.lowercase() in haystack }

        val light = when {
            blocked != null -> Light.RED
            offer.value < p.minValue - EPS || net <= 0 || perKm < p.floorPerKm - EPS -> Light.RED
            perKm >= p.targetPerKm - EPS && net >= p.minNetProfit - EPS -> Light.GREEN
            else -> Light.YELLOW
        }
        return Evaluation(cost, net, perKm, perHour, minutes, light, blocked)
    }
}

/**
 * Evita anunciar o mesmo card várias vezes SEM atrasar o primeiro anúncio.
 * Um card igual só volta a contar se sumiu por [debounceMs] ou após [maxAgeMs].
 */
class OfferDeduper(private val debounceMs: Long = 600, private val maxAgeMs: Long = 180_000) {
    private var key: String? = null
    private var shownAt = 0L
    private var absentSince: Long? = null

    fun isNew(offer: Offer, now: Long): Boolean {
        val k = "${(offer.value * 100).roundToLong()}|${(offer.distanceKm * 1000).roundToLong()}|${offer.pickup}|${offer.dropoff}"
        val gone = absentSince?.let { now - it >= debounceMs } ?: false
        absentSince = null
        if (k == key && !gone && now - shownAt < maxAgeMs) return false
        key = k
        shownAt = now
        return true
    }

    fun onAbsent(now: Long) {
        if (absentSince == null) absentSince = now
    }
}

object Speech {
    private val br = Locale("pt", "BR")

    private fun money(v: Double): String {
        val cents = (v * 100).roundToLong()
        val sign = if (cents < 0) "menos " else ""
        val a = kotlin.math.abs(cents)
        return if (a % 100 == 0L) "$sign${a / 100}" else "$sign${a / 100} e ${a % 100}"
    }

    fun phrase(o: Offer, e: Evaluation): String {
        val color = when (e.light) { Light.GREEN -> "verde"; Light.YELLOW -> "amarelo"; Light.RED -> "vermelho" }
        val km = String.format(br, "%.1f", o.distanceKm)
        val area = if (e.blockedArea != null) ", área bloqueada" else ""
        return "${money(o.value)} reais, $km quilômetros, líquido ${money(e.netProfit)}, $color$area"
    }
}
