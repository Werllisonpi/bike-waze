package br.com.rotalucro.ui

import androidx.compose.foundation.layout.Column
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
import br.com.rotalucro.data.OfferEntity
import br.com.rotalucro.data.Settings
import br.com.rotalucro.data.Votes
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Votação pós-corrida: três ícones com o total de votos do bairro da entrega. */
@Composable
fun RideVote(settings: Settings, row: OfferEntity) {
    val scope = rememberCoroutineScope()
    var area by rememberSaveable(row.id) { mutableStateOf(Areas.neighborhood(row.dropoff)) }
    var chosen by remember(row.id) { mutableStateOf(emptySet<Alert>()) }
    var counts by remember(row.id) { mutableStateOf(emptyMap<Alert, Int>()) }
    var message by remember(row.id) { mutableStateOf("") }

    if (settings.city.isBlank()) {
        Text("Preencha sua cidade na aba Custos para votar.")
        return
    }
    OutlinedTextField(area, { area = it; counts = emptyMap(); message = "" },
        label = { Text("Bairro da entrega (sem rua e número)") })
    Column {
        Alert.values().forEach { alert ->
            FilterChip(
                selected = alert in chosen,
                onClick = { chosen = if (alert in chosen) chosen - alert else chosen + alert },
                label = { Text("${alert.icon} ${alert.title} · ${counts[alert] ?: 0}") },
            )
        }
    }
    val key = Areas.key(settings.city, area)
    Button(enabled = key != null && area.none { it == ',' }, onClick = {
        scope.launch {
            message = runCatching {
                withContext(Dispatchers.IO) {
                    Votes.vote(settings.deviceId, key!!, chosen)
                    Votes.counts(listOf(key))[key].orEmpty()
                }
            }.fold({ counts = it; "Voto enviado. Obrigado!" }, { "Sem conexão: tente de novo." })
        }
    }) { Text(if (chosen.isEmpty()) "Enviar: sem alertas" else "Enviar voto") }
    if (message.isNotEmpty()) Text(message)
}
