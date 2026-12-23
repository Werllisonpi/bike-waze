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
import androidx.compose.material3.Card
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
        val accepted = row.status == Status.ACCEPTED.name
        Card(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                val state = when {
                    !accepted -> "❌ Rota recusada"
                    row.endedAt == null -> "🛵 Aceita, em andamento"
                    else -> "✅ Corrida finalizada"
                }
                Text("$state · ${row.toRecord().at.format(hour)}")
                Text("R$ %.2f · %.1f km".format(row.value, row.km), style = MaterialTheme.typography.titleMedium)
                Text("Coleta: ${row.pickup ?: "não lida"}")
                Text("Entrega: ${row.dropoff ?: "não lida"}")
                val start = row.startedAt
                val end = row.endedAt
                if (start != null && end != null) {
                    Text("Tempo: ${maxOf((end - start) / 60_000, 1)} min")
                    Vote(settings, row)
                } else if (accepted) {
                    Text("A votação abre quando a corrida terminar.")
                }
                // Correção provisória enquanto a leitura das telas não é confirmada com o iFood real.
                if (!accepted || end == null) TextButton(onClick = {
                    scope.launch {
                        val now = System.currentTimeMillis()
                        if (!accepted) dao.start(row.id, now) else dao.finish(row.id, now)
                        if (settings.activeRide == row.id) settings.endRide()
                    }
                }) { Text(if (accepted) "Não detectou o fim? Finalizar" else "Detectou errado? Fui eu que fiz") }
            }
        }
    }
}

@Composable
private fun Vote(settings: Settings, row: OfferEntity) {
    val scope = rememberCoroutineScope()
    val place = Areas.place(row.dropoff)
    var typed by remember(row.id) { mutableStateOf(place.neighborhood) }
    var mine by remember(row.id) { mutableStateOf(Alert.values().filter { it.id in settings.marks(row.id) }.toSet()) }
    var counts by remember(row.id) { mutableStateOf<Map<Alert, Int>?>(null) }
    var message by remember(row.id) { mutableStateOf("") }

    if (settings.city.isBlank()) {
        Text("Preencha sua cidade em Configurações para votar.")
        return
    }
    if (place.neighborhood.isEmpty()) {
        OutlinedTextField(typed, { typed = it }, label = { Text("Bairro da entrega") })
    }
    val hood = typed.takeIf { t -> t.none { it == ',' || it.isDigit() } }.orEmpty()
    val keys = listOfNotNull(
        Areas.streetKey(settings.city, place.copy(neighborhood = hood)) ?: Areas.key(settings.city, hood),
        Areas.routeKey(settings.city, Areas.neighborhood(row.pickup), hood),
    )
    LaunchedEffect(row.id, place.neighborhood) {
        val key = keys.firstOrNull() ?: return@LaunchedEffect
        runCatching { withContext(Dispatchers.IO) { Votes.counts(listOf(key))[key].orEmpty() } }
            .onSuccess { counts = it }
    }

    Text("Como é o local da entrega? Toque no desenho para curtir (contorno branco = seu voto).")
    Surface(color = Color(0xFF2C2C2C), shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
        Row(Modifier.padding(vertical = 8.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
            Alert.values().forEach { alert ->
                val likes = counts?.let { it[alert] ?: 0 }
                Row(
                    Modifier
                        .border(2.dp, if (alert in mine) Color.White else Color.Transparent, RoundedCornerShape(12.dp))
                        .selectable(selected = alert in mine, enabled = keys.isNotEmpty(),
                            onClick = {
                        val before = mine
                        val next = if (alert in mine) mine - alert else mine + alert
                        mine = next
                        scope.launch {
                            runCatching {
                                withContext(Dispatchers.IO) {
                                    keys.forEach { Votes.vote(settings.deviceId, it, next) }
                                    Votes.counts(listOf(keys.first()))[keys.first()].orEmpty()
                                }
                            }.onSuccess {
                                counts = it
                                message = "Voto salvo."
                                settings.setMarks(row.id, next.map { a -> a.id }.toSet())
                            }.onFailure { mine = before; message = "Sem conexão: tente de novo." }
                        }
                    })
                        .padding(6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Image(
                        painterResource(alert.drawable), contentDescription = alert.title,
                        modifier = Modifier.size(width = 56.dp, height = 42.dp),
                        colorFilter = ColorFilter.tint(Color(Areas.color(likes))),
                    )
                    Text(" ${likes ?: "–"}", color = Color.White, style = MaterialTheme.typography.labelLarge)
                }
            }
        }
    }
    if (message.isNotEmpty()) Text(message)
}
