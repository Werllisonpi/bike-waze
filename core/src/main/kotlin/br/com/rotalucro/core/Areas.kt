package br.com.rotalucro.core

import java.text.Normalizer

enum class Alert(val id: String, val icon: String, val title: String) {
    HILL("ladeira", "⛰️", "Ladeira íngreme"),
    RISK("risco", "🏘️", "Área de risco"),
    DANGER("perigo", "⚠️", "Área de assalto"),
}

data class Score(val likes: Int = 0, val dislikes: Int = 0)

/** Endereço reduzido: rua SEM número e bairro. O resto é descartado. */
data class Place(val street: String, val neighborhood: String) {
    fun compact(): String? = listOf(street, neighborhood).filter { it.isNotEmpty() }
        .joinToString(" - ").ifEmpty { null }
}

object Areas {
    private val street = Regex("""^(rua|r\.|av\.?|avenida|travessa|tv\.?|estrada|alameda|rodovia|praça|ladeira|beco)(\s.*)?$""", RegexOption.IGNORE_CASE)
    private val complement = Regex("""^(apto?\.?|apartamento|bloco|bl\.?|casa|sala|loja|fundos|andar|portão|sobrado)\b.*""", RegexOption.IGNORE_CASE)
    private val houseNumber = Regex("""(?<=\S\s\S{1,40})\s+(n[º°o.]?\s*)?\d+\s*[a-zA-Z]?$""")

    fun place(address: String?): Place {
        val parts = address.orEmpty().split(" - ", ",").map { it.trim() }.filter { it.isNotEmpty() }
        val first = parts.firstOrNull() ?: return Place("", "")
        val isStreet = street.matches(first)
        val rest = if (isStreet || parts.size > 1) parts.drop(1) else parts
        val hood = rest.firstOrNull { p -> p.none { it.isDigit() } && !street.matches(p) && !complement.matches(p) }
        return Place(if (isStreet) first.replace(houseNumber, "") else "", hood.orEmpty())
    }

    fun neighborhood(address: String?) = place(address).neighborhood

    private fun clean(s: String) = Normalizer.normalize(s, Normalizer.Form.NFD)
        .replace(Regex("\\p{Mn}+"), "").lowercase().replace('|', ' ')
        .replace(Regex("\\s+"), " ").trim()

    fun key(city: String, neighborhood: String): String? {
        val c = clean(city)
        val n = clean(neighborhood)
        return if (c.isEmpty() || n.isEmpty()) null else "$c|$n".take(100)
    }

    /** Percurso: bairro da coleta até o bairro da entrega. */
    fun routeKey(city: String, from: String, to: String): String? {
        val a = key(city, from) ?: return null
        val b = clean(to).ifEmpty { return null }
        return "$a>$b".take(100)
    }

    /** Rua de destino, sem número. */
    fun streetKey(city: String, place: Place): String? {
        val hood = key(city, place.neighborhood) ?: return null
        val s = clean(place.street).ifEmpty { return null }
        return "$hood|$s".take(100)
    }

    /** Sem votos NÃO significa seguro: só que ninguém informou. */
    fun summary(counts: Map<Alert, Int>) =
        if (counts.values.sum() == 0) "sem alertas informados" else badges(counts)

    /**
     * Cor do ícone (ARGB) pelo saldo dos votos: só curtidas vai ao vermelho, só descurtidas ao verde.
     * Com menos de 10 votos a cor fica perto do amarelo, para um voto isolado (ou falso) pesar pouco.
     * Sem votos ou sem destino: cinza.
     */
    fun color(score: Score?): Int {
        val total = score?.let { it.likes + it.dislikes } ?: 0
        if (score == null || total == 0) return 0xFF8A8A8A.toInt()
        val t = (score.likes - score.dislikes).toDouble() / maxOf(total, 10)
        val yellow = intArrayOf(249, 183, 0)
        val end = if (t >= 0) intArrayOf(229, 57, 53) else intArrayOf(46, 184, 92)
        val c = IntArray(3) { (yellow[it] + (end[it] - yellow[it]) * kotlin.math.abs(t)).toInt() }
        return (0xFF shl 24) or (c[0] shl 16) or (c[1] shl 8) or c[2]
    }

    /** "⛰️ 3  🏘️ 0  ⚠️ 1" */
    fun badges(counts: Map<Alert, Int>) = Alert.values().joinToString("  ") { "${it.icon} ${counts[it] ?: 0}" }
}
