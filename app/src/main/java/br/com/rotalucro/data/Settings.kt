package br.com.rotalucro.data

import android.content.Context
import android.content.SharedPreferences
import br.com.rotalucro.core.BikeCosts
import br.com.rotalucro.core.Modal
import br.com.rotalucro.core.MotoCosts
import br.com.rotalucro.core.ParserRules
import br.com.rotalucro.core.Profile

/** Preferências locais. A próxima leitura do serviço já usa os valores novos. */
class Settings(context: Context) {
    private val p = context.applicationContext.getSharedPreferences("settings", Context.MODE_PRIVATE)

    private fun d(key: String, def: Double) = p.getString(key, null)?.toDoubleOrNull() ?: def
    fun put(key: String, value: String) = p.edit().putString(key, value).apply()
    fun string(key: String, def: String) = p.getString(key, def) ?: def

    var paused: Boolean
        get() = p.getBoolean("paused", false)
        set(v) = p.edit().putBoolean("paused", v).apply()
    /** Muda para pedir ao serviço que mostre os ícones de exemplo. */
    fun requestTest() = p.edit().putLong("test", System.currentTimeMillis()).apply()
    /** Chave nova: quem concordou antes precisa ler o texto que inclui os votos. */
    var consented: Boolean
        get() = p.getBoolean("consented_v5", false)
        set(v) = p.edit().putBoolean("consented_v5", v).apply()

    val city get() = string("city", "")

    /** Rota em andamento (0 = nenhuma) e as chaves do percurso dela. */
    val activeRide get() = p.getLong("ride", 0)
    val activeKeys get() = p.getStringSet("rideKeys", emptySet()).orEmpty().toList()
    fun startRide(id: Long, keys: List<String>) =
        p.edit().putLong("ride", id).putStringSet("rideKeys", keys.toSet()).apply()
    fun endRide() = p.edit().remove("ride").remove("rideKeys").apply()

    /** Alertas marcados no caminho, para já vir selecionados na votação. */
    fun marks(id: Long) = p.getStringSet("marks_$id", emptySet()).orEmpty()
    fun setMarks(id: Long, alerts: Set<String>) = p.edit().putStringSet("marks_$id", alerts).apply()
    fun addMark(id: Long, alert: String) = p.edit().putStringSet("marks_$id", marks(id) + alert).apply()

    /** Identificador aleatório deste aparelho, usado só para não contar voto repetido. */
    val deviceId: String
        get() = p.getString("device", null) ?: java.util.UUID.randomUUID().toString().also { put("device", it) }

    /** Confirme no seu aparelho: adb shell pm list packages | grep -i ifood */
    /** Só aceita pacotes do iFood: a leitura nunca pode ser apontada para outro app. */
    val targetPackage get() = string("package", DEFAULT_PACKAGE).trim()
        .takeIf { it.startsWith("br.com.ifood.") } ?: DEFAULT_PACKAGE

    /** Guarde a referência do listener: o Android a mantém apenas de forma fraca. */
    fun observe(listener: SharedPreferences.OnSharedPreferenceChangeListener) =
        p.registerOnSharedPreferenceChangeListener(listener)

    fun profile(): Profile {
        val b = BikeCosts()
        val m = MotoCosts()
        val def = Profile()
        return Profile(
            modal = if (string("modal", "MOTO") == "BIKE") Modal.BIKE else Modal.MOTO,
            bike = b.copy(
                tirePrice = d("tirePrice", b.tirePrice), tubePrice = d("tubePrice", b.tubePrice),
                brakePrice = d("brakePrice", b.brakePrice), foodPerKm = d("foodPerKm", b.foodPerKm),
            ),
            moto = m.copy(
                fuelPricePerLiter = d("fuel", m.fuelPricePerLiter), kmPerLiter = d("kmPerLiter", m.kmPerLiter),
                oilPrice = d("oil", m.oilPrice), maintenancePerMonth = d("maintenance", m.maintenancePerMonth),
                insurancePerMonth = d("insurance", m.insurancePerMonth), kmPerMonth = d("kmPerMonth", m.kmPerMonth),
            ),
            dailyGoal = d("dailyGoal", def.dailyGoal), targetPerKm = d("targetPerKm", def.targetPerKm),
            floorPerKm = d("floorPerKm", def.floorPerKm), minValue = d("minValue", def.minValue),
            minNetProfit = d("minNet", def.minNetProfit),
            blockedAreas = string("blocked", "").split(',').map { it.trim() }.filter { it.isNotEmpty() },
        )
    }

    fun parserRules(): ParserRules {
        val def = ParserRules()
        fun valid(key: String, fallback: String) =
            string(key, fallback).takeIf { s -> runCatching { Regex(s).toPattern().matcher("").groupCount() >= 1 }.getOrDefault(false) }
                ?: fallback
        val keywords = string("keywords", def.offerKeywords.joinToString(","))
            .split(',').map { it.trim().lowercase() }.filter { it.isNotEmpty() }
        return def.copy(
            moneyRegex = valid("moneyRegex", def.moneyRegex),
            distanceRegex = string("distanceRegex", def.distanceRegex)
                .takeIf { runCatching { Regex(it).toPattern().matcher("").groupCount() >= 2 }.getOrDefault(false) }
                ?: def.distanceRegex,
            offerKeywords = keywords.ifEmpty { def.offerKeywords },
        )
    }

    companion object {
        const val DEFAULT_PACKAGE = "br.com.ifood.driver.app" // NÃO CONFIRMADO
    }
}
