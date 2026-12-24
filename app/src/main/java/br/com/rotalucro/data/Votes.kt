package br.com.rotalucro.data

import br.com.rotalucro.core.Alert
import br.com.rotalucro.core.Score
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/** Chave pública: a tabela só é acessível pelas funções rl_opinar e rl_placar. Chamar fora da thread principal. */
object Votes {
    private const val BASE = "https://vexpdaupxagseykkckgd.supabase.co/rest/v1/rpc/"
    private const val KEY = "sb_publishable_N6vBOqyVQzSepNhpt1Rheg_vvf-u_J9"

    private fun call(function: String, body: JSONObject): String {
        val c = URL(BASE + function).openConnection() as HttpURLConnection
        try {
            c.requestMethod = "POST"
            c.connectTimeout = 4_000
            c.readTimeout = 4_000
            c.doOutput = true
            c.setRequestProperty("apikey", KEY)
            c.setRequestProperty("Content-Type", "application/json")
            c.outputStream.use { it.write(body.toString().toByteArray()) }
            check(c.responseCode in 200..299) { "HTTP ${c.responseCode}" }
            return if (c.responseCode == 204) "" else c.inputStream.bufferedReader().use { it.readText() }
        } finally {
            c.disconnect()
        }
    }

    /** value: 1 curtida, -1 descurtida, 0 retira. */
    fun vote(device: String, area: String, alert: Alert, value: Int) {
        call("rl_opinar", JSONObject().put("p_aparelho", device).put("p_area", area)
            .put("p_tipo", alert.id).put("p_voto", value))
    }

    data class Point(val alert: Alert, val lat: Double, val lon: Double, val total: Int)

    fun mark(device: String, areas: List<String>, alert: Alert, lat: Double, lon: Double) {
        // Arredonda antes de enviar (~110 m).
        fun round(v: Double) = Math.round(v * 1000) / 1000.0
        call("rl_marcar", JSONObject().put("p_aparelho", device).put("p_areas", JSONArray(areas))
            .put("p_tipo", alert.id).put("p_lat", round(lat)).put("p_lon", round(lon)))
    }

    fun points(areas: List<String>): List<Point> {
        if (areas.isEmpty()) return emptyList()
        val rows = JSONArray(call("rl_pontos_de", JSONObject().put("p_areas", JSONArray(areas))))
        return (0 until rows.length()).mapNotNull { i ->
            val row = rows.getJSONObject(i)
            val alert = Alert.values().firstOrNull { it.id == row.getString("tipo") } ?: return@mapNotNull null
            Point(alert, row.getDouble("lat"), row.getDouble("lon"), row.getInt("total"))
        }
    }

    fun scores(area: String): Map<Alert, Score> {
        val rows = JSONArray(call("rl_placar", JSONObject().put("p_areas", JSONArray(listOf(area)))))
        return (0 until rows.length()).mapNotNull { i ->
            val row = rows.getJSONObject(i)
            val alert = Alert.values().firstOrNull { it.id == row.getString("tipo") } ?: return@mapNotNull null
            alert to Score(row.getInt("curtidas"), row.getInt("descurtidas"))
        }.toMap()
    }
}
