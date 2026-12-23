package br.com.rotalucro.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Looper
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.lifecycleScope
import br.com.rotalucro.core.Alert
import br.com.rotalucro.data.Settings
import br.com.rotalucro.data.Votes
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume

/** Janela de marcação: pega a localização UMA vez, só quando o entregador toca. */
class MarkActivity : ComponentActivity() {
    private val permission = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {}

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val settings = Settings(this)
        if (!hasLocation()) {
            permission.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
        }
        setContent {
            MaterialTheme {
                Surface {
                    var busy by remember { mutableStateOf(false) }
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("Marcar este ponto", style = MaterialTheme.typography.titleLarge)
                        Text("Pare em local seguro antes de marcar.")
                        Alert.values().forEach { alert ->
                            Button(enabled = !busy, modifier = Modifier.fillMaxWidth(), onClick = {
                                busy = true
                                mark(settings, alert) { busy = false }
                            }) { Text("${alert.icon} ${alert.title}") }
                        }
                        TextButton(onClick = { finish() }) { Text(if (busy) "Localizando…" else "Cancelar") }
                    }
                }
            }
        }
    }

    private fun hasLocation() =
        checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    private fun say(text: String) = Toast.makeText(this, text, Toast.LENGTH_LONG).show()

    private fun mark(settings: Settings, alert: Alert, retry: () -> Unit) {
        val keys = settings.activeKeys
        when {
            !settings.consented -> { say("Aceite o aviso na aba Início."); finish() }
            settings.activeRide == 0L || keys.isEmpty() -> { say("Inicie uma rota com os bairros preenchidos."); finish() }
            !hasLocation() -> { say("Permita a localização precisa."); retry() }
            else -> lifecycleScope.launch {
                val here = withTimeoutOrNull(8_000) { currentLocation() }
                val sent = here != null && runCatching {
                    withContext(Dispatchers.IO) {
                        Votes.mark(settings.deviceId, keys, alert, here.latitude, here.longitude)
                    }
                }.isSuccess
                if (sent) {
                    settings.addMark(settings.activeRide, alert.id)
                    say("Ponto marcado.")
                    finish()
                } else {
                    say(if (here == null) "GPS sem sinal, tente de novo." else "Sem conexão, tente de novo.")
                    retry()
                }
            }
        }
    }

    @SuppressLint("MissingPermission")
    @Suppress("DEPRECATION")
    private suspend fun currentLocation(): Location? = suspendCancellableCoroutine { cont ->
        val manager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        if (!manager.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
            cont.resume(null)
        } else if (Build.VERSION.SDK_INT >= 30) {
            val cancel = CancellationSignal()
            cont.invokeOnCancellation { cancel.cancel() }
            manager.getCurrentLocation(LocationManager.GPS_PROVIDER, cancel, mainExecutor) { cont.resume(it) }
        } else {
            val listener = object : android.location.LocationListener {
                override fun onLocationChanged(location: Location) { if (cont.isActive) cont.resume(location) }
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                override fun onProviderEnabled(provider: String) {}
                override fun onProviderDisabled(provider: String) {}
            }
            cont.invokeOnCancellation { manager.removeUpdates(listener) }
            manager.requestSingleUpdate(LocationManager.GPS_PROVIDER, listener, Looper.getMainLooper())
        }
    }
}
