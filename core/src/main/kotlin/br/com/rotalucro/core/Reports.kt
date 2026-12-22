package br.com.rotalucro.core

import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeParseException
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.abs

enum class Status { IGNORED, ACCEPTED, REFUSED }

data class Record(
    val at: LocalDateTime, val value: Double, val km: Double, val net: Double,
    val light: Light, val status: Status, val pickup: String? = null, val dropoff: String? = null,
)

data class DaySummary(val offered: Double, val accepted: Double, val acceptedNet: Double,
                      val avgPerKm: Double, val goalProgress: Double)

object Reports {
    private val br = Locale("pt", "BR")

    fun summary(day: List<Record>, dailyGoal: Double): DaySummary {
        val acc = day.filter { it.status == Status.ACCEPTED }
        val km = day.sumOf { it.km }
        val accepted = acc.sumOf { it.value }
        return DaySummary(
            offered = day.sumOf { it.value }, accepted = accepted, acceptedNet = acc.sumOf { it.net },
            avgPerKm = if (km > 0) day.sumOf { it.value } / km else 0.0,
            // Progresso pelo valor bruto aceito.
            goalProgress = if (dailyGoal > 0) accepted / dailyGoal else 0.0,
        )
    }

    /** ';' e vírgula decimal: abre direto no Excel em pt-BR. */
    fun csv(records: List<Record>): String = buildString {
        appendLine("horario;valor;km;liquido;semaforo;status;coleta;entrega")
        records.forEach { r ->
            appendLine(listOf(r.at.toString(), dec(r.value), dec(r.km), dec(r.net), r.light.name,
                r.status.name, cell(r.pickup), cell(r.dropoff)).joinToString(";"))
        }
    }

    fun json(records: List<Record>): String = records.joinToString(",", "[", "]") { r ->
        """{"horario":"${r.at}","valor":${r.value},"km":${r.km},"liquido":${r.net},""" +
            """"semaforo":"${r.light}","status":"${r.status}","coleta":${str(r.pickup)},"entrega":${str(r.dropoff)}}"""
    }

    private fun dec(v: Double) = String.format(br, "%.2f", v)

    private fun cell(s: String?): String {
        var v = s ?: ""
        if (v.firstOrNull() in listOf('=', '+', '-', '@')) v = "'$v" // evita fórmula na planilha
        return "\"" + v.replace("\"", "\"\"") + "\""
    }

    private fun str(s: String?) = if (s == null) "null" else buildString {
        append('"')
        s.forEach { c ->
            when {
                c == '"' || c == '\\' -> append('\\').append(c)
                c < ' ' -> append(String.format("\\u%04x", c.code))
                else -> append(c)
            }
        }
        append('"')
    }
}

data class Payout(val at: LocalDateTime, val value: Double)

data class Match(val record: Record, val payout: Payout?) {
    val difference: Double? get() = payout?.let { it.value - record.value }
}

data class Reconciliation(val matches: List<Match>, val unmatchedPayouts: List<Payout>)

/**
 * Compara ofertas ACEITAS com o extrato colado pelo usuário, uma linha por rota:
 * "22/12/2026 19:40;12,50". Não assume nenhum formato oficial do iFood.
 */
object Reconciler {
    private val fmt = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm")

    fun parse(text: String): List<Payout> = text.lines().mapNotNull { line ->
        val parts = line.split(';').map { it.trim().removePrefix("R$").trim() }
        if (parts.size < 2) return@mapNotNull null
        val value = OfferParser.number(parts[1]) ?: return@mapNotNull null
        try { Payout(LocalDateTime.parse(parts[0], fmt), value) } catch (e: DateTimeParseException) { null }
    }

    fun reconcile(records: List<Record>, payouts: List<Payout>, windowMinutes: Long = 180): Reconciliation {
        val free = payouts.toMutableList()
        val matches = records.filter { it.status == Status.ACCEPTED }.sortedBy { it.at }.map { r ->
            val best = free
                .filter { ChronoUnit.MINUTES.between(r.at, it.at) in 0..windowMinutes }
                .minWithOrNull(compareBy<Payout>({ abs(it.value - r.value) }, { ChronoUnit.MINUTES.between(r.at, it.at) }))
            if (best != null) free.remove(best)
            Match(r, best)
        }
        return Reconciliation(matches, free)
    }
}
