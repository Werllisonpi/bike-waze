package br.com.rotalucro.core

/**
 * Decide, só pelo que aparece na tela, se a oferta foi aceita ou recusada.
 * Sem sinal de aceite, a oferta fica como recusada.
 * As frases são suposições: confirmar com telas reais do iFood.
 */
class RideTracker(private val goneMs: Long = 1_500, private val decideMs: Long = 20_000) {
    enum class Result { NONE, HIDE, ACCEPTED, REFUSED }

    var pending = false
        private set
    private var absentSince: Long? = null
    private var accepted = false

    fun offerShown() {
        pending = true
        accepted = false
        absentSince = null
    }

    fun offerStillThere() { absentSince = null }

    fun clicked(label: String) {
        if (!pending) return
        val t = label.lowercase()
        if (listOf("aceitar", "aceito").any { it in t }) accepted = true
        else if (listOf("recusar", "rejeitar").any { it in t }) accepted = false
    }

    /** Chamar quando a tela do iFood é lida e não há card de oferta. */
    fun noOffer(screen: String, now: Long): Result {
        if (!pending) return Result.NONE
        val since = absentSince ?: now.also { absentSince = it }
        if (now - since < goneMs) return Result.NONE
        return when {
            !accepted && isRefused(screen) -> { pending = false; Result.REFUSED }
            accepted || isAccepted(screen) -> { pending = false; Result.ACCEPTED }
            now - since >= decideMs -> { pending = false; Result.REFUSED }
            else -> Result.HIDE
        }
    }

    companion object {
        private val acceptedPhrases = listOf(
            "cheguei na coleta", "cheguei no local", "cheguei no restaurante", "cheguei ao restaurante",
            "ir para a coleta", "indo para a coleta", "rota aceita", "coletar pedido",
            "corrida aceita", "pedido aceito",
        )
        private val finishedPhrases = listOf(
            "entrega finalizada", "rota finalizada", "entrega concluída", "rota concluída",
            "pedido entregue", "corrida finalizada",
        )

        private val refusedPhrases = listOf(
            "rota recusada", "corrida recusada", "pedido recusado", "você recusou", "rota rejeitada",
        )

        fun isRefused(screen: String) = screen.lowercase().let { t -> refusedPhrases.any { it in t } }
        fun isAccepted(screen: String) = screen.lowercase().let { t -> acceptedPhrases.any { it in t } }
        fun isFinished(screen: String) = screen.lowercase().let { t -> finishedPhrases.any { it in t } }
    }
}
