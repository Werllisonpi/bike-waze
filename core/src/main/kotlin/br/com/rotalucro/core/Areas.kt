package br.com.rotalucro.core

import java.text.Normalizer

enum class Alert(val id: String, val icon: String, val title: String) {
    HILL("ladeira", "⛰️", "Ladeira íngreme"),
    RISK("risco", "🏘️", "Área de risco (comunidade)"),
    DANGER("perigo", "⚠️", "Assalto ou perigo"),
}

/** Só o BAIRRO é compartilhado, nunca o endereço completo. */
object Areas {
    private val street = Regex("""^(rua|r\.|av\.?|avenida|travessa|tv\.?|estrada|alameda|rodovia|praça)(\s.*)?$""", RegexOption.IGNORE_CASE)

    /** Sugestão a partir do endereço; o entregador confere antes de enviar. */
    fun neighborhood(address: String?): String {
        val text = address?.trim().orEmpty()
        val part = if (" - " in text) text.split(" - ")[1] else text
        val name = part.substringBefore(',').trim()
        return if (name.any { it.isDigit() } || street.matches(name)) "" else name
    }

    private fun clean(s: String) = Normalizer.normalize(s, Normalizer.Form.NFD)
        .replace(Regex("\\p{Mn}+"), "").lowercase().replace('|', ' ')
        .replace(Regex("\\s+"), " ").trim()

    fun key(city: String, neighborhood: String): String? {
        val c = clean(city)
        val n = clean(neighborhood)
        return if (c.isEmpty() || n.isEmpty()) null else "$c|$n".take(100)
    }

    /** "⛰️ 3  🏘️ 0  ⚠️ 1" */
    fun badges(counts: Map<Alert, Int>) = Alert.values().joinToString("  ") { "${it.icon} ${counts[it] ?: 0}" }
}
