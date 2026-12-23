package br.com.rotalucro.ui

import android.content.ComponentName
import android.content.Context
import android.os.Bundle
import android.provider.Settings as SystemSettings
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import br.com.rotalucro.data.Settings
import br.com.rotalucro.service.OfferAccessibilityService

private const val HOME = 0
private const val HISTORY = 1
private const val CONFIG = 2

class MainActivity : ComponentActivity() {
    /** Muda a cada volta à tela, para reler as permissões. */
    private val resumes = mutableIntStateOf(0)

    override fun onResume() {
        super.onResume()
        resumes.intValue++
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val settings = Settings(this)
        setContent {
            MaterialTheme(colorScheme = darkColorScheme()) {
                Surface(Modifier.fillMaxSize()) {
                    var screen by rememberSaveable { mutableIntStateOf(HOME) }
                    BackHandler(screen != HOME) { screen = HOME }
                    Column(Modifier.safeDrawingPadding()) {
                        Box(Modifier.weight(1f).fillMaxWidth()) {
                            when (screen) {
                                HISTORY -> HistoryScreen(settings)
                                CONFIG -> ConfigScreen(settings, resumes.intValue)
                                else -> Home(settings, resumes.intValue) { screen = CONFIG }
                            }
                        }
                        BottomBar(settings, resumes.intValue, screen) { screen = it }
                    }
                }
            }
        }
    }
}

fun accessibilityOn(context: Context): Boolean {
    val enabled = SystemSettings.Secure.getString(context.contentResolver, SystemSettings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
    val me = ComponentName(context, OfferAccessibilityService::class.java)
    return enabled.orEmpty().split(':').any { ComponentName.unflattenFromString(it) == me }
}

fun ready(context: Context, settings: Settings) =
    settings.consented && accessibilityOn(context) && SystemSettings.canDrawOverlays(context)

@Composable
private fun Home(settings: Settings, resume: Int, openConfig: () -> Unit) = Column(
    Modifier.fillMaxSize().padding(24.dp),
    verticalArrangement = Arrangement.Center,
    horizontalAlignment = Alignment.CenterHorizontally,
) {
    val context = androidx.compose.ui.platform.LocalContext.current
    Text("RotaLucro", style = MaterialTheme.typography.headlineLarge)
    val ok = remember(resume) { ready(context, settings) }
    Text(
        if (ok) "Toque no botão do meio para ligar ou desligar." else "Falta configurar as permissões.",
        textAlign = TextAlign.Center,
        modifier = Modifier.padding(vertical = 16.dp),
    )
    if (!ok) Button(onClick = openConfig) { Text("Abrir configurações") }
}

@Composable
private fun BottomBar(settings: Settings, resume: Int, screen: Int, go: (Int) -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var paused by remember { mutableStateOf(settings.paused) }
    val on = remember(resume, screen, paused) { !paused && ready(context, settings) }
    Row(
        Modifier.fillMaxWidth().padding(16.dp),
        horizontalArrangement = Arrangement.SpaceEvenly,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Round("📋", "Histórico", 64.dp, if (screen == HISTORY) Color(0xFF4A4D5A) else Color(0xFF2B2D36)) { go(HISTORY) }
        Round("⏻", if (on) "Desligar" else "Ligar", 88.dp, if (on) Color(0xFF1B8A45) else Color(0xFF8A2B2B)) {
            if (!ready(context, settings)) {
                settings.paused = false
                paused = false
                go(CONFIG)
            } else {
                settings.paused = on
                paused = on
                go(HOME)
            }
        }
        Round("⚙️", "Configurações", 64.dp, if (screen == CONFIG) Color(0xFF4A4D5A) else Color(0xFF2B2D36)) { go(CONFIG) }
    }
}

@Composable
private fun Round(icon: String, name: String, size: Dp, color: Color, onClick: () -> Unit) =
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Button(
            onClick = onClick,
            shape = CircleShape,
            colors = ButtonDefaults.buttonColors(containerColor = color, contentColor = Color.White),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(0.dp),
            modifier = Modifier.size(size).semantics { contentDescription = name },
        ) { Text(icon, fontSize = if (size > 70.dp) 40.sp else 26.sp) }
        Text(name, fontSize = 12.sp)
    }
