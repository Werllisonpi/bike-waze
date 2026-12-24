package br.com.rotalucro.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AreasTest {
    @Test fun extraiSoOBairro() {
        assertEquals("Tijuca", Areas.neighborhood("Rua X, 12 - Tijuca, Rio de Janeiro"))
        assertEquals("Vila Madalena", Areas.neighborhood("Vila Madalena"))
        assertEquals("", Areas.neighborhood("Rua das Flores, 10"))
        assertEquals("", Areas.neighborhood("Avenida Brasil"))
        assertEquals("", Areas.neighborhood(null))
    }

    @Test fun descartaNumeroEComplemento() {
        assertEquals("Rua X - Tijuca", Areas.place("Rua X, 12 - apto 301 - Tijuca, Rio").compact())
        assertEquals("Rua das Flores", Areas.place("Rua das Flores 120").compact())
        assertEquals("Rua 7 de Setembro - Centro", Areas.place("Rua 7 de Setembro, nº 40, Centro").compact())
        assertEquals("Tijuca", Areas.place("Lanchonete - Tijuca").compact())
        assertNull(Areas.place("123, casa 2").compact())
        val p = Areas.place("Rua X, 12 - Tijuca")
        assertEquals(p, Areas.place(p.compact()))
    }

    @Test fun chavesDoPercurso() {
        assertEquals("rio|lapa>tijuca", Areas.routeKey("Rio", "Lapa", "Tijuca"))
        assertEquals("rio|tijuca|rua x", Areas.streetKey("Rio", Place("Rua X", "Tijuca")))
        assertNull(Areas.routeKey("Rio", "", "Tijuca"))
    }

    @Test fun chaveIgnoraAcentoEMaiuscula() {
        assertEquals("sao paulo|se", Areas.key(" São  Paulo", "Sé "))
        assertNull(Areas.key("", "Centro"))
        assertNull(Areas.key("Rio", " "))
    }

    @Test fun semDadosNaoDizSeguro() {
        assertEquals("sem alertas informados", Areas.summary(emptyMap()))
    }

    @Test fun corPeloSaldo() {
        assertEquals(0xFF8A8A8A.toInt(), Areas.color(null))
        assertEquals(0xFF8A8A8A.toInt(), Areas.color(Score(0, 0)))
        assertEquals(0xFFE53935.toInt(), Areas.color(Score(100, 0)))
        assertEquals(0xFF2EB85C.toInt(), Areas.color(Score(0, 100)))
        assertEquals(0xFFF9B700.toInt(), Areas.color(Score(50, 50)))
    }

    @Test fun icones() {
        assertEquals("⛰️ 2  🏘️ 0  ⚠️ 0", Areas.badges(mapOf(Alert.HILL to 2)))
    }
}
