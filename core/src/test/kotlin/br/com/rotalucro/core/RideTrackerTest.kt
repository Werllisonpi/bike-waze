package br.com.rotalucro.core

import br.com.rotalucro.core.RideTracker.Result
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RideTrackerTest {
    private fun shown() = RideTracker().apply { offerShown() }

    @Test fun semSinalVaiParaRecusada() {
        val t = shown()
        assertEquals(Result.NONE, t.noOffer("mapa", 0))
        assertEquals(Result.HIDE, t.noOffer("mapa", 2_000))
        assertEquals(Result.REFUSED, t.noOffer("mapa", 20_000))
        assertEquals(Result.NONE, t.noOffer("mapa", 30_000))
    }

    @Test fun toqueEmAceitar() {
        val t = shown()
        t.clicked("Aceitar rota")
        t.noOffer("", 0)
        assertEquals(Result.ACCEPTED, t.noOffer("", 1_500))
    }

    @Test fun telaDeColetaDepoisDoCard() {
        val t = shown()
        t.noOffer("", 0)
        assertEquals(Result.ACCEPTED, t.noOffer("Cheguei na coleta", 5_000))
    }

    @Test fun piscadaNaoDecide() {
        val t = shown()
        t.noOffer("", 0)
        t.offerStillThere()
        assertEquals(Result.NONE, t.noOffer("", 1_600))
        assertTrue(t.pending)
    }

    @Test fun telaVermelha() {
        val t = shown()
        t.noOffer("", 0)
        assertEquals(Result.REFUSED, t.noOffer("Rota recusada", 1_500))
    }

    @Test fun telaFinal() {
        assertTrue(RideTracker.isFinished("Entrega finalizada!"))
        assertFalse(RideTracker.isFinished("Finalizar entrega"))
    }
}
