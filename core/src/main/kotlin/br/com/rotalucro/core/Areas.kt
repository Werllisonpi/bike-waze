package br.com.rotalucro.core

import java.text.Normalizer

enum class Alert(val id: String, val icon: String, val title: String) {
    HILL("ladeira", "⛰️", "Ladeira íngreme"),
    RISK("risco", "🏘️", "Área de risco"),
    DANGER("perigo", "⚠️", "Área de assalto"),
}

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
     * Cor do ícone (ARGB) conforme as curtidas: verde (ninguém avisou), amarelo, laranja, vermelho.
     * null = sem informação (destino não lido ou sem conexão): cinza, nunca verde.
     */
    fun color(likes: Int?): Int = when {
        likes == null -> 0xFF8A8A8A
        likes <= 0 -> 0xFF2EB85C
        likes <= 2 -> 0xFFF9B700
        likes <= 4 -> 0xFFF57C00
        else -> 0xFFE53935
    }.toInt()

    /** "⛰️ 3  🏘️ 0  ⚠️ 1" */
    fun badges(counts: Map<Alert, Int>) = Alert.values().joinToString("  ") { "${it.icon} ${counts[it] ?: 0}" }
}
