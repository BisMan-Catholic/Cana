package com.bismancatholic.cana.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import com.bismancatholic.cana.core.FertilityPhase
import com.bismancatholic.cana.core.Stamp

/** The Apple app's colors (App/Shared/Theme/Theme.swift). */
object CanaColors {
    val navy = Color(0.07f, 0.15f, 0.31f)
    val teal = Color(0.20f, 0.70f, 0.69f)
    val coral = Color(0.95f, 0.42f, 0.40f)

    val stampRed = Color(0.84f, 0.25f, 0.24f)
    val stampGreen = Color(0.24f, 0.63f, 0.36f)
    val stampYellow = Color(0.97f, 0.80f, 0.27f)
    val stampWhite = Color.White

    fun fill(stamp: Stamp): Color = when (stamp) {
        Stamp.RED -> stampRed
        Stamp.GREEN, Stamp.GREEN_BABY -> stampGreen
        Stamp.YELLOW, Stamp.YELLOW_BABY -> stampYellow
        Stamp.WHITE_BABY -> stampWhite
    }

    fun fill(phase: FertilityPhase): Color = when (phase) {
        FertilityPhase.MENSES -> stampRed
        FertilityPhase.EARLY_INFERTILE -> stampGreen.copy(alpha = 0.75f)
        FertilityPhase.FERTILE -> stampWhite
        FertilityPhase.LATE_INFERTILE -> stampGreen
        FertilityPhase.UNKNOWN -> Color.Gray.copy(alpha = 0.2f)
    }

    fun onStamp(stamp: Stamp?): Color = when (stamp) {
        null -> Color.Unspecified
        Stamp.WHITE_BABY, Stamp.YELLOW, Stamp.YELLOW_BABY -> Color.Black
        else -> Color.White
    }

    fun onPhase(phase: FertilityPhase): Color = when (phase) {
        FertilityPhase.MENSES, FertilityPhase.EARLY_INFERTILE, FertilityPhase.LATE_INFERTILE -> Color.White
        FertilityPhase.FERTILE, FertilityPhase.UNKNOWN -> Color.Black
    }
}

@Composable
fun CanaTheme(content: @Composable () -> Unit) {
    val colors = if (isSystemInDarkTheme()) {
        darkColorScheme(primary = CanaColors.teal, secondary = CanaColors.coral)
    } else {
        lightColorScheme(primary = CanaColors.navy, secondary = CanaColors.teal)
    }
    MaterialTheme(colorScheme = colors, content = content)
}
