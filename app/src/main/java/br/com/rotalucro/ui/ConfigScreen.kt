package br.com.rotalucro.ui

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.provider.Settings as SystemSettings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import br.com.rotalucro.data.Db
import br.com.rotalucro.data.Settings
import kotlinx.coroutines.launch

@Composable
internal fun Page(content: @Composable ColumnScope.() -> Unit) = Column(
    Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
    verticalArrangement = Arrangement.spacedBy(8.dp), content = content,
)

private fun mark(done: Boolean) = if (done) "✅" else "⬜"

@Composable
fun ConfigScreen(settings: Settings, resume: Int) = Page {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var consented by remember { mutableStateOf(settings.consented) }
    var city by remember { mutableStateOf(settings.city) }
    var confirm by remember { mutableStateOf(false) }
    val location = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {}
    var accessibility by remember(resume) { mutableStateOf(accessibilityOn(context)) }
    val overlay = remember(resume) { SystemSettings.canDrawOverlays(context) }

    Text("Configurações", style = MaterialTheme.typography.headlineSmall)
    Text(
        "O RotaLucro usa a Acessibilidade para LER o texto das telas do app iFood Entregador (oferta, coleta " +
            "e final da corrida) e perceber o toque em Aceitar ou Recusar. Ele guarda no aparelho valor, " +
            "distância, tempo, ruas sem número, bairros e o texto da última oferta. Para os alertas, envia ao servidor cidade, bairros, " +
            "rua de destino sem número, seus votos, pontos que você marcar (cerca de 100 m) e um código " +
            "aleatório do aparelho. Não toca na tela nem aceita ou recusa pedidos. O iFood pode considerar " +
            "apps auxiliares como uso indevido e desativar contas: use por sua conta e risco.",
    )
    Button(onClick = { settings.consented = !consented; consented = !consented }) {
        Text("${mark(consented)} ${if (consented) "Concordei (tocar para revogar)" else "Li e concordo"}")
    }
    Button(enabled = consented, onClick = { context.startActivity(Intent(SystemSettings.ACTION_ACCESSIBILITY_SETTINGS)) }) {
        Text("${mark(accessibility)} Acessibilidade")
    }
    Button(onClick = {
        context.startActivity(
            Intent(SystemSettings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:${context.packageName}")),
        )
    }) { Text("${mark(overlay)} Sobreposição") }
    Button(onClick = {
        location.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
    }) { Text("Localização (para marcar pontos)") }
    TextButton(onClick = {
        context.startActivity(
            Intent(SystemSettings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}")),
        )
    }) { Text("Acesso negado? Abrir o app e tocar em ⋮ > Permitir configurações restritas") }

    OutlinedTextField(city, { city = it; settings.put("city", it) }, label = { Text("Sua cidade") },
        modifier = Modifier.fillMaxWidth())
    Button(onClick = { settings.requestTest() }) { Text("Testar os ícones na tela") }
    Text("👍 = tem no destino, 👎 = não tem. Só curtidas leva o desenho ao vermelho, só descurtidas ao verde, " +
        "empate fica amarelo. Cinza = ninguém votou. A cor é opinião de outros entregadores, não garantia.")

    Text("Usar app de banco", style = MaterialTheme.typography.titleMedium)
    Text("Desliga o serviço de Acessibilidade por completo. Para voltar a usar, ative de novo nesta tela.")
    Button(enabled = accessibility, onClick = { settings.requestShutdown(); accessibility = false }) {
        Text("Desligar Acessibilidade")
    }
    TextButton(onClick = {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, settings.lastOfferText)
        context.startActivity(Intent.createChooser(send, "Enviar texto"))
    }) { Text("Enviar o texto da última oferta (confira e apague nomes antes)") }
    TextButton(onClick = {
        if (confirm) { settings.endRide(); scope.launch { Db.get(context).offers().clear() } }
        confirm = !confirm
    }) { Text(if (confirm) "Confirmar: apagar o histórico" else "Apagar histórico") }
}
