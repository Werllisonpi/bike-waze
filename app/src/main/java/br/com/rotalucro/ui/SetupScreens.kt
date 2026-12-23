package br.com.rotalucro.ui

import android.content.Intent
import android.net.Uri
import android.provider.Settings as SystemSettings
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import br.com.rotalucro.core.OfferParser
import br.com.rotalucro.core.ProfitEngine
import br.com.rotalucro.core.Speech
import br.com.rotalucro.data.Db
import br.com.rotalucro.data.OfferEntity
import br.com.rotalucro.data.Settings
import kotlinx.coroutines.launch

@Composable
internal fun Page(content: @Composable ColumnScope.() -> Unit) = Column(
    Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
    verticalArrangement = Arrangement.spacedBy(8.dp), content = content,
)

@Composable
private fun Toggle(label: String, initial: Boolean, onChange: (Boolean) -> Unit) {
    var on by remember { mutableStateOf(initial) }
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        Text(label)
        Switch(on, { on = it; onChange(it) })
    }
}

@Composable
private fun Field(settings: Settings, key: String, label: String, default: String, numeric: Boolean = true) {
    var text by remember { mutableStateOf(settings.string(key, default)) }
    OutlinedTextField(
        value = text,
        onValueChange = {
            text = it
            val stored = if (numeric) it.replace(',', '.') else it
            if (!numeric || stored.toDoubleOrNull() != null) settings.put(key, stored)
        },
        label = { Text(label) },
        modifier = Modifier.fillMaxWidth(),
    )
}

@Composable
fun OnboardingScreen(settings: Settings) = Page {
    val context = LocalContext.current
    var consented by remember { mutableStateOf(settings.consented) }

    // Divulgação em destaque exigida pelo Google Play, separada das demais.
    Text("Uso da API de Acessibilidade", style = MaterialTheme.typography.titleMedium)
    Text(
        "O RotaLucro usa a Acessibilidade para LER o texto exibido pelo app iFood Entregador: valor, " +
            "distância, tempo e endereços da oferta. Esses dados calculam o lucro estimado e ficam salvos, sem número nem complemento do endereço, " +
            "no histórico deste aparelho. Para mostrar e registrar alertas, o app envia ao servidor apenas cidade, bairros, a rua de destino sem número, os alertas que você votar, a localização aproximada (cerca de 100 m) somente dos pontos que você marcar, e um código aleatório do aparelho; nunca endereços completos, nomes ou valores. O RotaLucro só lê o app do iFood. O app não toca na tela e não aceita " +
            "nem recusa pedidos.",
    )
    Text("Atenção: o iFood pode entender o uso de apps auxiliares como uso indevido e desativar contas. Use por sua conta e risco.")
    Button(onClick = { settings.consented = !consented; consented = !consented }) {
        Text(if (consented) "Revogar consentimento" else "Li e concordo")
    }
    Button(enabled = consented, onClick = { context.startActivity(Intent(SystemSettings.ACTION_ACCESSIBILITY_SETTINGS)) }) {
        Text("1. Ativar Acessibilidade")
    }
    Button(onClick = {
        context.startActivity(
            Intent(SystemSettings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:${context.packageName}")),
        )
    }) { Text("2. Permitir sobreposição") }

    Toggle("3. Ler ofertas em voz alta", settings.voice) { settings.voice = it }
    Toggle("Pausar leitura e overlay", settings.paused) { settings.paused = it }
    Text("Estimativas de km e tempo dependem da leitura da tela e das regras do iFood. Confira antes de aceitar.")
}

@Composable
fun ProfileScreen(settings: Settings) = Page {
    var modal by remember { mutableStateOf(settings.string("modal", "MOTO")) }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        FilterChip(modal == "MOTO", { modal = "MOTO"; settings.put("modal", "MOTO") }, { Text("Moto") })
        FilterChip(modal == "BIKE", { modal = "BIKE"; settings.put("modal", "BIKE") }, { Text("Bicicleta") })
    }
    if (modal == "MOTO") {
        Field(settings, "fuel", "Combustível (R$/L)", "6.30")
        Field(settings, "kmPerLiter", "Consumo (km/L)", "40")
        Field(settings, "oil", "Troca de óleo (R$, a cada 1500 km)", "45")
        Field(settings, "maintenance", "Manutenção (R$/mês)", "120")
        Field(settings, "insurance", "Seguro (R$/mês)", "80")
        Field(settings, "kmPerMonth", "Km rodados por mês", "2000")
    } else {
        Field(settings, "tirePrice", "Pneus (R$, duram 3000 km)", "90")
        Field(settings, "tubePrice", "Câmara (R$, dura 1500 km)", "25")
        Field(settings, "brakePrice", "Freio (R$, dura 1500 km)", "30")
        Field(settings, "foodPerKm", "Alimentação (R$/km, opcional)", "0")
    }
    Field(settings, "city", "Sua cidade (para os alertas)", "", numeric = false)
    Field(settings, "dailyGoal", "Meta diária (R$)", "100")
    Field(settings, "targetPerKm", "Meta R$/km (verde)", "2.00")
    Field(settings, "floorPerKm", "R$/km mínimo (abaixo é vermelho)", "1.50")
    Field(settings, "minValue", "Valor mínimo aceitável (R$)", "7.00")
    Field(settings, "minNet", "Lucro líquido mínimo (R$)", "6.00")
    Field(settings, "blocked", "Bairros bloqueados (separe por vírgula)", "", numeric = false)
}

private const val SAMPLE = "Nova rota\nR$ 12,00\n3,2 km\n18 min\nColeta: Pinheiros\nEntrega: Vila Madalena\nAceitar"

/** Card simulado: não precisa de nenhuma permissão nem de oferta real. */
@Composable
fun CalibrationScreen(settings: Settings) = Page {
    var text by remember { mutableStateOf(SAMPLE) }
    var revision by remember { mutableStateOf(0) }
    OutlinedTextField(text, { text = it }, label = { Text("Texto do card (edite ou cole)") }, modifier = Modifier.fillMaxWidth())

    val result = remember(text, revision) {
        val parser = OfferParser(settings.parserRules())
        if (!parser.looksLikeOffer(text)) return@remember "Não reconhecido como oferta (palavras-chave)."
        val o = parser.parse(text) ?: return@remember "Faltou valor ou distância."
        val e = ProfitEngine.evaluate(o, settings.profile())
        "Lido: R$ %.2f · %.2f km · %s min\nColeta: %s\nEntrega: %s\nCusto R$ %.2f · líquido R$ %.2f\nVoz: %s".format(
            o.value, o.distanceKm, o.minutes ?: "?", o.pickup ?: "-", o.dropoff ?: "-",
            e.cost, e.netProfit, Speech.phrase(o, e),
        )
    }
    Text(result)
    Button(onClick = { revision++ }) { Text("Recalcular") }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var saved by remember(text) { mutableStateOf(false) }
    Button(enabled = !saved, onClick = {
        val o = OfferParser(settings.parserRules()).parse(text) ?: return@Button
        val e = ProfitEngine.evaluate(o, settings.profile())
        saved = true
        scope.launch { Db.get(context).offers().insert(OfferEntity.of(o, e)) }
    }) { Text(if (saved) "Salvo no Histórico" else "Salvar como teste no Histórico") }

    Text("Regras avançadas", style = MaterialTheme.typography.titleMedium)
    Field(settings, "moneyRegex", "Regex do valor", settings.parserRules().moneyRegex, numeric = false)
    Field(settings, "distanceRegex", "Regex da distância", settings.parserRules().distanceRegex, numeric = false)
    Field(settings, "keywords", "Palavras-chave da oferta", settings.parserRules().offerKeywords.joinToString(","), numeric = false)
    Field(settings, "package", "Pacote do app do iFood (br.com.ifood.…)", Settings.DEFAULT_PACKAGE, numeric = false)
}
