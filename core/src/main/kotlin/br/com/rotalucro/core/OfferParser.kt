package br.com.rotalucro.core

/** Regras ajustáveis (tela de calibração) para quando o layout do iFood mudar. */
data class ParserRules(
    val moneyRegex: String = """R\$\s*(\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)""",
    val distanceRegex: String = """(\d+(?:[.,]\d+)?)\s*(km|m)\b(?!\s*/)""",
    /** Palavras que indicam um card de oferta (evita ler saldo/ganhos do dia). */
    val offerKeywords: List<String> = listOf("aceitar", "recusar", "rejeitar", "nova rota", "novo pedido"),
    /** Linhas cujos valores nunca são o total da oferta. */
    val ignoreMoneyContext: List<String> = listOf("saldo", "ganhos", "hoje", "semana", "meta", "/km", "por km"),
)

class OfferParser(private val rules: ParserRules = ParserRules()) {
    private val money = Regex(rules.moneyRegex, RegexOption.IGNORE_CASE)
    private val distance = Regex(rules.distanceRegex, RegexOption.IGNORE_CASE)
    private val hours = Regex("""(\d+)\s*h(?:\s*(\d{1,2})(?:\s*min)?)?\b""", RegexOption.IGNORE_CASE)
    private val mins = Regex("""(\d+)\s*min(?:utos?)?\b""", RegexOption.IGNORE_CASE)

    fun looksLikeOffer(text: String): Boolean {
        val t = text.lowercase()
        return rules.offerKeywords.any { it in t }
    }

    /** Retorna null se faltar valor ou distância: melhor não exibir do que chutar. */
    fun parse(raw: String): Offer? {
        val text = raw.replace('\u00A0', ' ').replace('\u202F', ' ')
        // Nós de acessibilidade costumam repetir o mesmo texto em sequência.
        val lines = text.lines().map { it.trim() }.filter { it.isNotEmpty() }
            .fold(mutableListOf<String>()) { acc, l -> if (acc.lastOrNull() != l) acc.add(l); acc }
        val joined = lines.joinToString("\n")

        val value = parseValue(joined) ?: return null
        val (km, summed) = parseDistance(joined) ?: return null
        return Offer(
            value = value,
            distanceKm = km,
            minutes = parseMinutes(joined),
            pickup = parseAddress(lines, "coleta|retirada|retirar") ?: stopAfterTime(lines),
            dropoff = parseAddress(lines, "entrega|entregar|destino"),
            distanceSummed = summed,
            rawText = joined,
        )
    }

    private fun lineOf(text: String, index: Int): String {
        val start = text.lastIndexOf('\n', index) + 1
        val end = text.indexOf('\n', index).let { if (it < 0) text.length else it }
        return text.substring(start, end).lowercase()
    }

    /** Linha do número + linha anterior, para rótulos em nó separado. */
    private fun context(text: String, index: Int): String {
        val start = text.lastIndexOf('\n', index) + 1
        val previous = if (start > 0) text.substring(0, start - 1).substringAfterLast('\n').lowercase() else ""
        return if (money.containsMatchIn(previous) || distance.containsMatchIn(previous)) lineOf(text, index)
        else previous + " " + lineOf(text, index)
    }

    private fun parseValue(text: String): Double? {
        val candidates = money.findAll(text).mapNotNull { m ->
            val after = text.substring(m.range.last + 1).take(8).lowercase()
            val ctx = context(text, m.range.first)
            val ignored = after.trimStart().startsWith("/km") || rules.ignoreMoneyContext.any { it in ctx }
            if (ignored) null else number(m.groupValues[1])?.let { it to lineOf(text, m.range.first) }
        }.toList()
        // Rótulo "total" vence; senão o maior (gorjeta/incentivo costumam ser parcelas menores).
        return candidates.firstOrNull { "total" in it.second }?.first ?: candidates.maxOfOrNull { it.first }
    }

    private fun parseDistance(text: String): Pair<Double, Boolean>? {
        val found = distance.findAll(text).mapNotNull { m ->
            val n = number(m.groupValues[1]) ?: return@mapNotNull null
            val km = if (m.groupValues[2].equals("m", true)) n / 1000.0 else n
            km to context(text, m.range.first)
        }.toList()
        if (found.isEmpty()) return null
        found.firstOrNull { "total" in it.second }?.let { return it.first to false }
        if (found.size == 1) return found[0].first to false
        return found.sumOf { it.first } to true
    }

    private fun parseMinutes(text: String): Int? {
        hours.find(text)?.let { return it.groupValues[1].toInt() * 60 + (it.groupValues[2].toIntOrNull() ?: 0) }
        return mins.find(text)?.groupValues?.get(1)?.toIntOrNull()
    }

    /** Card real: "Tempo", "13 min" e logo abaixo o local de coleta ("Loja - Bairro"). */
    private fun stopAfterTime(lines: List<String>): String? {
        val i = lines.indexOfFirst { mins.matches(it) }
        val next = if (i < 0) null else lines.getOrNull(i + 1)
        return next?.takeIf { " - " in it && !money.containsMatchIn(it) && !distance.containsMatchIn(it) }
    }

    /** Aceita "Coleta: Rua X" ou o rótulo sozinho seguido da linha com o endereço. */
    private fun parseAddress(lines: List<String>, labels: String): String? {
        val inline = Regex("""^(?:$labels)\s*[:\-–]\s*(.+)$""", RegexOption.IGNORE_CASE)
        val alone = Regex("""^(?:$labels)\s*:?$""", RegexOption.IGNORE_CASE)
        lines.forEachIndexed { i, line ->
            inline.find(line)?.let { return it.groupValues[1].trim() }
            if (alone.matches(line)) {
                val next = lines.getOrNull(i + 1)
                if (next != null && !money.containsMatchIn(next) && !distance.containsMatchIn(next)) return next
            }
        }
        return null
    }

    companion object {
        /** Formato brasileiro: "1.234,56" → 1234.56; "12.50" → 12.5 */
        fun number(s: String): Double? {
            val normalized = when {
                ',' in s -> s.replace(".", "").replace(',', '.')
                Regex("""\d{1,3}(\.\d{3})+""").matches(s) -> s.replace(".", "")
                else -> s
            }
            return normalized.toDoubleOrNull()
        }
    }
}
