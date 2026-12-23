package br.com.rotalucro.ui

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import br.com.rotalucro.core.Reconciler
import br.com.rotalucro.core.Reports
import br.com.rotalucro.core.Status
import br.com.rotalucro.data.Db
import br.com.rotalucro.data.Settings
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.format.DateTimeFormatter

private val hour = DateTimeFormatter.ofPattern("dd/MM HH:mm")

private fun openMaps(context: Context, address: String) {
    val uri = Uri.parse("https://www.google.com/maps/search/?api=1&query=" + Uri.encode(address))
    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, uri)) }
}

private fun share(context: Context, content: String) {
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, content)
    context.startActivity(Intent.createChooser(send, "Exportar"))
}

@Composable
fun HistoryScreen(settings: Settings) = Page {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val dao = remember { Db.get(context).offers() }
    val rows by dao.all().collectAsState(initial = emptyList())
    var confirmClear by remember { mutableStateOf(false) }

    val records = rows.map { it.toRecord() }
    val today = records.filter { it.at.toLocalDate() == LocalDate.now() }
    val s = Reports.summary(today, settings.profile().dailyGoal)
    Text("Hoje: ofertado R$ %.2f · aceito R$ %.2f · média R$ %.2f/km".format(s.offered, s.accepted, s.avgPerKm))
    LinearProgressIndicator(progress = { s.goalProgress.toFloat().coerceIn(0f, 1f) }, modifier = Modifier.fillMaxWidth())

    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(onClick = { share(context, Reports.csv(records)) }) { Text("CSV") }
        Button(onClick = { share(context, Reports.json(records)) }) { Text("JSON") }
        TextButton(onClick = {
            if (confirmClear) scope.launch { dao.clear() }
            confirmClear = !confirmClear
        }) { Text(if (confirmClear) "Confirmar exclusão" else "Apagar tudo") }
    }

    // Protótipo: mostra as 100 mais recentes.
    rows.take(100).forEach { row ->
        val r = row.toRecord()
        Card(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(12.dp)) {
                val dot = mapOf("GREEN" to "🟢", "YELLOW" to "🟡", "RED" to "🔴")[row.light].orEmpty()
                Text("%s %s · R$ %.2f · %.1f km · líq. R$ %.2f".format(dot, r.at.format(hour), r.value, r.km, r.net))
                Text("R$ %.2f/km".format(row.value / maxOf(row.km, 0.1)))
                val start = row.startedAt
                val end = row.endedAt
                when {
                    start == null -> Button(onClick = { scope.launch { dao.start(row.id, System.currentTimeMillis()) } }) {
                        Text("Iniciar rota")
                    }
                    end == null -> Button(onClick = { scope.launch { dao.finish(row.id, System.currentTimeMillis()) } }) {
                        Text("Finalizar rota")
                    }
                    else -> {
                        Text("Tempo percorrido: ${maxOf((end - start) / 60_000, 1)} min")
                        RideVote(settings, row)
                    }
                }
                Row {
                    listOf(Status.ACCEPTED to "Aceita", Status.REFUSED to "Recusada", Status.IGNORED to "Ignorada")
                        .forEach { (status, label) ->
                            TextButton(onClick = { scope.launch { dao.setStatus(row.id, status.name) } }) {
                                Text(if (r.status == status) "✓ $label" else label)
                            }
                        }
                }
                Row {
                    r.pickup?.let { a -> TextButton(onClick = { openMaps(context, a) }) { Text("Mapa: coleta") } }
                    r.dropoff?.let { a -> TextButton(onClick = { openMaps(context, a) }) { Text("Mapa: entrega") } }
                }
            }
        }
    }
}

@Composable
fun ReconciliationScreen() = Page {
    val context = LocalContext.current
    val dao = remember { Db.get(context).offers() }
    val rows by dao.all().collectAsState(initial = emptyList())
    var text by remember { mutableStateOf("") }

    Text("Cole o extrato, uma rota por linha: 22/12/2026 19:40;12,50")
    OutlinedTextField(text, { text = it }, modifier = Modifier.fillMaxWidth(), minLines = 4)
    val payouts = Reconciler.parse(text)
    if (payouts.isNotEmpty()) {
        // Só compara ofertas aceitas a partir do primeiro dia presente no extrato.
        val first = payouts.minOf { it.at }.toLocalDate()
        val result = Reconciler.reconcile(rows.map { it.toRecord() }.filter { it.at.toLocalDate() >= first }, payouts)
        result.matches.forEach { m ->
            val status = m.difference?.let { "diferença R$ %.2f".format(it) } ?: "sem repasse encontrado"
            Text("%s · ofertado R$ %.2f · %s".format(m.record.at.format(hour), m.record.value, status))
        }
        result.unmatchedPayouts.forEach { Text("Repasse sem oferta: %s R$ %.2f".format(it.at.format(hour), it.value)) }
    }
}
