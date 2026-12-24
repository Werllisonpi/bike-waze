package br.com.rotalucro.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Surface
import androidx.compose.ui.Alignment
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.res.painterResource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import br.com.rotalucro.core.Alert
import br.com.rotalucro.core.Areas
import br.com.rotalucro.core.Score
import br.com.rotalucro.core.Status
import br.com.rotalucro.data.Db
import br.com.rotalucro.data.OfferEntity
import br.com.rotalucro.data.Settings
import br.com.rotalucro.data.Votes
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.format.DateTimeFormatter

private val hour = DateTimeFormatter.ofPattern("dd/MM HH:mm")

/** Só mostra: o status vem da leitura da tela. */
@Composable
fun HistoryScreen(settings: Settings) = Page {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val dao = remember { Db.get(context).offers() }
    val rows by dao.all().collectAsState(initial = emptyList())

    Text("Histórico", style = MaterialTheme.typography.headlineSmall)
    if (rows.isEmpty()) Text("Nenhuma rota oferecida ainda.")
    rows.take(100).forEach { row ->
        Card(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                val state = when {
                    row.status == Status.REFUSED.name -> "❌ Rota recusada"
                    row.status == Status.IGNORED.name -> "⏳ Sem decisão lida"
                    row.endedAt == null -> "✅ Rota aceita"
                    else -> "🏁 Rota finalizada"
                }
                Text("$state · ${row.toRecord().at.format(hour)}")
                Text("R$ %.2f · %.2f km".format(row.value, row.km), style = MaterialTheme.typography.titleMedium)
                Text("Coleta: ${row.pickup ?: "não lida"}")
                Text("Destino: ${row.dropoff ?: "ainda não lido"}")
                Vote(settings, row)
            }
        }
    }
}

/** Só cliques: o destino vem da leitura da tela, ninguém digita endereço. */
@Composable
private fun Vote(settings: Settings, row: OfferEntity) {
    val scope = rememberCoroutineScope()
    val place = Areas.place(row.dropoff)
    val key = Areas.streetKey(settings.city, place) ?: Areas.key(settings.city, place.neighborhood)
    var saved by remember(row.id) { mutableStateOf(settings.votes(row.id)) }
    var chosen by remember(row.id) { mutableStateOf(saved) }
    var scores by remember(row.id) { mutableStateOf<Map<Alert, Score>?>(null) }
    var message by remember(row.id) { mutableStateOf("") }

    if (key == null) {
        Text(
            if (settings.city.isBlank()) "Preencha sua cidade em Configurações para votar."
            else "Sem o destino não dá para votar.",
        )
        return
    }
    LaunchedEffect(row.id, key) {
        runCatching { withContext(Dispatchers.IO) { Votes.scores(key) } }.onSuccess { scores = it }
    }

    Surface(color = Color(0xFF2C2C2C), shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
        Row(Modifier.padding(vertical = 8.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
            Alert.values().forEach { alert ->
                val score = scores?.let { it[alert] ?: Score() }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Image(
                        painterResource(alert.drawable), contentDescription = alert.title,
                        modifier = Modifier.size(width = 50.dp, height = 40.dp),
                        colorFilter = ColorFilter.tint(Color(Areas.color(score))),
                    )
                    Column {
                        listOf(1 to "👍 ${score?.likes ?: "–"}", -1 to "👎 ${score?.dislikes ?: "–"}").forEach { (value, text) ->
                            val selected = chosen[alert.id] == value
                            Text(
                                text, color = Color.White, style = MaterialTheme.typography.labelLarge,
                                modifier = Modifier
                                    .border(2.dp, if (selected) Color.White else Color.Transparent, RoundedCornerShape(8.dp))
                                    .selectable(selected = selected) {
                                        chosen = if (selected) chosen - alert.id else chosen + (alert.id to value)
                                        message = ""
                                    }
                                    .padding(horizontal = 6.dp, vertical = 5.dp),
                            )
                        }
                    }
                }
            }
        }
    }
    if (chosen != saved) Button(onClick = {
        val next = chosen
        scope.launch {
            runCatching {
                withContext(Dispatchers.IO) {
                    Alert.values().filter { next[it.id] != saved[it.id] }
                        .forEach { Votes.vote(settings.deviceId, key, it, next[it.id] ?: 0) }
                    Votes.scores(key)
                }
            }.onSuccess {
                scores = it
                saved = next
                settings.setMarks(row.id, next.map { (id, v) -> "$id:$v" }.toSet())
                message = "Voto salvo."
            }.onFailure { message = "Sem conexão: tente de novo." }
        }
    }) { Text("Salvar voto") }
    if (message.isNotEmpty()) Text(message)
}
