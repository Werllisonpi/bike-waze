package br.com.rotalucro.ui

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ScrollableTabRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Tab
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import br.com.rotalucro.data.Settings

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val settings = Settings(this)
        setContent {
            MaterialTheme {
                Surface(Modifier.fillMaxSize()) {
                    var tab by rememberSaveable { mutableIntStateOf(0) }
                    val titles = listOf("Início", "Custos", "Calibrar", "Histórico", "Repasse")
                    Column(Modifier.safeDrawingPadding()) {
                        ScrollableTabRow(selectedTabIndex = tab) {
                            titles.forEachIndexed { i, t -> Tab(tab == i, { tab = i }, text = { Text(t) }) }
                        }
                        when (tab) {
                            0 -> OnboardingScreen(settings)
                            1 -> ProfileScreen(settings)
                            2 -> CalibrationScreen(settings)
                            3 -> HistoryScreen(settings)
                            else -> ReconciliationScreen()
                        }
                    }
                }
            }
        }
    }
}
