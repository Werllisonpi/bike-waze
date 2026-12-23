package br.com.rotalucro.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.TextButton
import androidx.compose.ui.platform.LocalContext
import androidx.compose.material3.Button
import androidx.compose.material3.FilterChip
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import br.com.rotalucro.core.Alert
import br.com.rotalucro.core.Areas
import br.com.rotalucro.core.Place
import br.com.rotalucro.data.OfferEntity
import br.com.rotalucro.data.Settings
import br.com.rotalucro.data.Votes
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Antes e durante a rota: bairros, pontos já marcados por outros e botão de marcar. */
@Composable
fun RidePrepare(settings: Settings, row: OfferEntity, onStart: () -> Unit, onFinish: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val dropoff = Areas.place(row.dropoff)
    var from by rememberSaveable(row.id) { mutableStateOf(Areas.neighborhood(row.pickup)) }
    var to by rememberSaveable(row.id) { mutableStateOf(dropoff.neighborhood) }
    var info by remember(row.id) { mutableStateOf("") }
    var points by remember(row.id) { mutableStateOf(emptyList<Votes.Point>()) }
    val keys = listOfNotNull(
        Areas.routeKey(settings.city, from, to),
        Areas.streetKey(settings.city, Place(dropoff.street, to)),
    )
    val onlyNames = (from + to).none { it == ',' || it.isDigit() }

    if (row.startedAt == null) {
        OutlinedTextField(from, { from = it; info = ""; points = emptyList() }, label = { Text("Bairro da coleta") })
        OutlinedTextField(to, { to = it; info = ""; points = emptyList() }, label = { Text("Bairro da entrega") })
    }
    TextButton(enabled = keys.isNotEmpty() && onlyNames, onClick = {
        scope.launch {
            runCatching { withContext(Dispatchers.IO) { Votes.counts(keys)[keys.first()].orEmpty() to Votes.points(keys) } }
                .onSuccess { (counts, found) -> info = Areas.summary(counts); points = found }
                .onFailure { info = "Sem conexão: tente de novo." }
        }
    }) { Text("Ver alertas do percurso") }
    if (info.isNotEmpty()) Text(info)
    points.forEach { p ->
        TextButton(onClick = {
            val uri = Uri.parse("https://www.google.com/maps/search/?api=1&query=${p.lat},${p.lon}")
            runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, uri)) }
        }) { Text("${p.alert.icon} ${p.alert.title} (${p.total}) · ver no mapa") }
    }

    if (row.startedAt == null) {
        Button(onClick = {
            settings.startRide(row.id, if (onlyNames) keys else emptyList())
            onStart()
        }) { Text("Iniciar rota") }
    } else {
        Button(onClick = { context.startActivity(Intent(context, MarkActivity::class.java)) }) {
            Text("📍 Marcar ponto aqui")
        }
        Button(onClick = { if (settings.activeRide == row.id) settings.endRide(); onFinish() }) { Text("Finalizar rota") }
    }
}

/** Votação pós-corrida: três ícones com o total de votos do percurso. */
@Composable
fun RideVote(settings: Settings, row: OfferEntity) {
    val scope = rememberCoroutineScope()
    val dropoff = Areas.place(row.dropoff)
    var from by rememberSaveable(row.id) { mutableStateOf(Areas.neighborhood(row.pickup)) }
    var to by rememberSaveable(row.id) { mutableStateOf(dropoff.neighborhood) }
    var chosen by remember(row.id) {
        mutableStateOf(Alert.values().filter { it.id in settings.marks(row.id) }.toSet())
    }
    var counts by remember(row.id) { mutableStateOf(emptyMap<Alert, Int>()) }
    var message by remember(row.id) { mutableStateOf("") }

    if (settings.city.isBlank()) {
        Text("Preencha sua cidade na aba Custos para votar.")
        return
    }
    OutlinedTextField(from, { from = it; counts = emptyMap(); message = "" },
        label = { Text("Bairro da coleta") })
    OutlinedTextField(to, { to = it; counts = emptyMap(); message = "" },
        label = { Text("Bairro da entrega") })
    if (dropoff.street.isNotEmpty()) Text("Rua de destino (sem número): ${dropoff.street}")
    Column {
        Alert.values().forEach { alert ->
            FilterChip(
                selected = alert in chosen,
                onClick = { chosen = if (alert in chosen) chosen - alert else chosen + alert },
                label = { Text("${alert.icon} ${alert.title} · ${counts[alert] ?: 0}") },
            )
        }
    }
    val route = Areas.routeKey(settings.city, from, to)
    val street = Areas.streetKey(settings.city, Place(dropoff.street, to))
    val keys = listOfNotNull(route, street)
    // Campo de bairro não aceita endereço.
    val onlyNames = (from + to).none { it == ',' || it.isDigit() }
    Button(enabled = keys.isNotEmpty() && onlyNames, onClick = {
        scope.launch {
            message = runCatching {
                withContext(Dispatchers.IO) {
                    keys.forEach { Votes.vote(settings.deviceId, it, chosen) }
                    Votes.counts(keys)[keys.first()].orEmpty()
                }
            }.fold({ counts = it; "Voto enviado. Obrigado!" }, { "Sem conexão: tente de novo." })
        }
    }) { Text(if (chosen.isEmpty()) "Enviar: sem alertas" else "Enviar voto") }
    if (message.isNotEmpty()) Text(message)
}
