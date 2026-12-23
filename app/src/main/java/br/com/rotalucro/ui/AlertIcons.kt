package br.com.rotalucro.ui

import br.com.rotalucro.R
import br.com.rotalucro.core.Alert

/** Desenhos enviados pelo autor do app. */
val Alert.drawable: Int
    get() = when (this) {
        Alert.HILL -> R.drawable.ic_ladeira
        Alert.RISK -> R.drawable.ic_risco
        Alert.DANGER -> R.drawable.ic_assalto
    }
