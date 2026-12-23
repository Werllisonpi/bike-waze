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

    @Test fun chaveIgnoraAcentoEMaiuscula() {
        assertEquals("sao paulo|se", Areas.key(" São  Paulo", "Sé "))
        assertNull(Areas.key("", "Centro"))
        assertNull(Areas.key("Rio", " "))
    }

    @Test fun icones() {
        assertEquals("⛰️ 2  🏘️ 0  ⚠️ 0", Areas.badges(mapOf(Alert.HILL to 2)))
    }
}
