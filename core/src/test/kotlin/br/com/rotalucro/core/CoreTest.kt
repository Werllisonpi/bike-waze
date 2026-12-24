package br.com.rotalucro.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime

/** Os textos são SIMULADOS: troque por capturas reais do seu aparelho. */
class CoreTest {
    private val parser = OfferParser()
    private fun parse(t: String) = parser.parse(t)!!

    /** Textos visíveis em um card real (dez/2026); o destino fica abaixo, fora do print. */
    @Test fun cardReal() {
        val o = parse("R$ 7,00\nValor da rota\nDistância\n1,46 km\nTempo\n13 min\nOggi Sorvetes - Rocha Miranda\nAceitar\n81")
        assertEquals(7.0, o.value, 1e-9)
        assertEquals(1.46, o.distanceKm, 1e-9)
        assertEquals(13, o.minutes)
        assertEquals("Oggi Sorvetes - Rocha Miranda", o.pickup)
        assertNull(o.dropoff)
    }

    @Test fun cardSimples() {
        val o = parse("Nova rota\nR$ 12,00\n3,2 km\n18 min\nColeta: Pinheiros\nEntrega: Vila Madalena\nAceitar")
        assertEquals(12.0, o.value, 1e-9)
        assertEquals(3.2, o.distanceKm, 1e-9)
        assertEquals(18, o.minutes)
        assertEquals("Pinheiros", o.pickup)
        assertEquals("Vila Madalena", o.dropoff)
    }

    @Test fun nosSeparadosEEspacoNaoQuebravel() {
        val o = parse("R$\u00A0\n15,50\n4,0\nkm")
        assertEquals(15.5, o.value, 1e-9)
        assertEquals(4.0, o.distanceKm, 1e-9)
    }

    @Test fun totalVenceTrechos() {
        val o = parse("R$ 14,00\n1,0 km até a coleta\n2,5 km até a entrega\nTotal 3,5 km")
        assertEquals(3.5, o.distanceKm, 1e-9)
        assertFalse(o.distanceSummed)
    }

    @Test fun somaTrechosSemTotal() {
        val o = parse("R$ 14,00\n800 m até a coleta\n2,5 km até a entrega")
        assertEquals(3.3, o.distanceKm, 1e-9)
        assertTrue(o.distanceSummed)
    }

    @Test fun ignoraGanhosDoDiaERpsPorKm() {
        val o = parse("Ganhos de hoje\nR$ 140,00\nNova rota\nR$ 9,00\nR$ 3,00/km\n3 km")
        assertEquals(9.0, o.value, 1e-9)
    }

    @Test fun gorjetaNaoSubstituiTotal() {
        assertEquals(12.0, parse("R$ 12,00\n+ R$ 2,00 de gorjeta\n3 km").value, 1e-9)
    }

    @Test fun incompletoRetornaNull() {
        assertNull(parser.parse("R$ 12,00"))
        assertNull(parser.parse("3 km 10 min"))
        assertNull(parser.parse("Velocidade 20 km/h R$ 5"))
    }

    @Test fun numerosBr() {
        assertEquals(1234.56, OfferParser.number("1.234,56")!!, 1e-9)
        assertEquals(12.5, OfferParser.number("12.50")!!, 1e-9)
        assertEquals(1234.0, OfferParser.number("1.234")!!, 1e-9)
    }

    private val profile = Profile(
        modal = Modal.MOTO,
        moto = MotoCosts(fuelPricePerLiter = 6.0, kmPerLiter = 30.0, oilPrice = 0.0,
            maintenancePerMonth = 0.0, insurancePerMonth = 0.0), // R$ 0,20/km
    )

    @Test fun calculo() {
        val e = ProfitEngine.evaluate(Offer(12.0, 3.2, minutes = 20), profile)
        assertEquals(0.64, e.cost, 1e-9)
        assertEquals(11.36, e.netProfit, 1e-9)
        assertEquals(3.75, e.grossPerKm, 1e-9)
        assertEquals(34.08, e.netPerHour, 1e-9)
        assertEquals(Light.GREEN, e.light)
    }

    @Test fun amareloEVermelho() {
        assertEquals(Light.YELLOW, ProfitEngine.evaluate(Offer(9.0, 5.0), profile).light) // 1,80/km
        assertEquals(Light.RED, ProfitEngine.evaluate(Offer(9.0, 7.0), profile).light)    // 1,29/km
        assertEquals(Light.RED, ProfitEngine.evaluate(Offer(6.0, 1.0), profile).light)    // abaixo do mínimo
    }

    @Test fun limiteExatoEVerde() {
        assertEquals(Light.GREEN, ProfitEngine.evaluate(Offer(10.0, 5.0), profile).light)
    }

    @Test fun distanciaZeroNaoDivide() {
        assertEquals(100.0, ProfitEngine.evaluate(Offer(10.0, 0.0), profile).grossPerKm, 1e-9)
    }

    @Test fun bairroBloqueado() {
        val e = ProfitEngine.evaluate(Offer(30.0, 2.0, dropoff = "Vila X"), profile.copy(blockedAreas = listOf("vila x", " ")))
        assertEquals(Light.RED, e.light)
        assertNotNull(e.blockedArea)
    }

    @Test fun dedupe() {
        val d = OfferDeduper(debounceMs = 600)
        val o = Offer(12.0, 3.2)
        assertTrue(d.isNew(o, 0))
        assertFalse(d.isNew(o, 1_000))   // card parado na tela
        d.onAbsent(2_000)
        assertFalse(d.isNew(o, 2_200))   // piscada curta
        d.onAbsent(3_000)
        assertTrue(d.isNew(o, 3_700))    // sumiu e voltou
        assertTrue(d.isNew(Offer(13.0, 3.2), 3_800))
    }

    @Test fun fala() {
        val o = Offer(12.0, 3.2)
        val e = ProfitEngine.evaluate(o, profile).copy(netProfit = 9.5)
        assertEquals("12 reais, 3,2 quilômetros, líquido 9 e 50, verde", Speech.phrase(o, e))
    }

    private val t = LocalDateTime.of(2026, 12, 22, 19, 0)
    private fun rec(v: Double, s: Status) = Record(t, v, 4.0, v - 1, Light.GREEN, s, "=HACK()", "Rua \"A\"")

    @Test fun resumoEExportacao() {
        val list = listOf(rec(12.0, Status.ACCEPTED), rec(8.0, Status.REFUSED))
        val s = Reports.summary(list, 100.0)
        assertEquals(20.0, s.offered, 1e-9)
        assertEquals(2.5, s.avgPerKm, 1e-9)
        assertEquals(0.12, s.goalProgress, 1e-9)
        assertTrue("\"'=HACK()\"" in Reports.csv(list))
        assertTrue("Rua \\\"A\\\"" in Reports.json(list))
    }

    @Test fun conferencia() {
        val payouts = Reconciler.parse("22/12/2026 19:30;R$ 11,00\n22/12/2026 23:59;5,00\nlinha inválida")
        val r = Reconciler.reconcile(listOf(rec(12.0, Status.ACCEPTED)), payouts)
        assertEquals(-1.0, r.matches.single().difference!!, 1e-9)
        assertEquals(1, r.unmatchedPayouts.size)
    }
}
