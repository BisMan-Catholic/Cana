package com.bismancatholic.cana.core

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** The body signs a method can use (CanaKit/Method.swift). */
@Serializable
enum class Biomarker(val label: String) {
    @SerialName("mucus") MUCUS("Cervical mucus"),
    @SerialName("temperature") TEMPERATURE("Basal body temperature"),
    @SerialName("monitor") MONITOR("Fertility monitor"),
    @SerialName("lhStrip") LH_STRIP("LH test strips"),
    @SerialName("pdgStrip") PDG_STRIP("PdG (progesterone) strips"),
    @SerialName("hormoneLevels") HORMONE_LEVELS("Hormone levels (Mira, Inito, Proov)"),
    @SerialName("cervix") CERVIX("Cervix position"),
}

enum class ChartMethod(val raw: String, val displayName: String, val shortName: String) {
    CREIGHTON("creighton", "Creighton Model", "Creighton"),
    BILLINGS("billings", "Billings Ovulation Method", "Billings"),
    COUPLE_TO_COUPLE("coupleToCouple", "Couple to Couple League", "CCL"),
    SYMPTO_THERMAL("symptoThermal", "Sympto-Thermal", "Sympto-Thermal"),
    MARQUETTE("marquette", "Marquette Method", "Marquette"),
    BOSTON_CROSS_CHECK("bostonCrossCheck", "Boston Cross Check", "Boston CC");

    /** Signs the method always uses. */
    val primaryBiomarkers: List<Biomarker>
        get() = when (this) {
            CREIGHTON, BILLINGS -> listOf(Biomarker.MUCUS)
            COUPLE_TO_COUPLE, SYMPTO_THERMAL -> listOf(Biomarker.MUCUS, Biomarker.TEMPERATURE)
            MARQUETTE -> listOf(Biomarker.MONITOR)
            BOSTON_CROSS_CHECK -> listOf(Biomarker.MUCUS, Biomarker.TEMPERATURE, Biomarker.MONITOR)
        }

    /** Signs the couple can switch on. */
    val optionalBiomarkers: List<Biomarker>
        get() = when (this) {
            CREIGHTON, BILLINGS -> listOf(Biomarker.TEMPERATURE, Biomarker.LH_STRIP, Biomarker.PDG_STRIP)
            COUPLE_TO_COUPLE, SYMPTO_THERMAL -> listOf(Biomarker.CERVIX, Biomarker.LH_STRIP, Biomarker.PDG_STRIP)
            MARQUETTE -> listOf(Biomarker.MUCUS, Biomarker.TEMPERATURE, Biomarker.HORMONE_LEVELS, Biomarker.LH_STRIP, Biomarker.PDG_STRIP)
            BOSTON_CROSS_CHECK -> listOf(Biomarker.LH_STRIP, Biomarker.PDG_STRIP, Biomarker.HORMONE_LEVELS, Biomarker.CERVIX)
        }

    val usesStamps: Boolean get() = this == CREIGHTON || this == BILLINGS
    val usesTemperatureChart: Boolean get() = Biomarker.TEMPERATURE in primaryBiomarkers

    companion object {
        /** The chart's method as the Apple app stores it (CDChart.methodRaw); Creighton when unknown. */
        fun fromRaw(raw: String?): ChartMethod = entries.firstOrNull { it.raw == raw } ?: CREIGHTON
    }
}

/** Per-chart method settings, stored as JSON in CDChart.optionsJSON. */
@Serializable
data class MethodOptions(
    /** Creighton/Billings: chart an unchanging non-peak discharge as yellow stamps. */
    val yellowStamps: Boolean = false,
    /** Extra signs switched on beyond the method's primary ones. */
    val extraBiomarkers: Set<Biomarker> = emptySet(),
    /** Predictable Peak Day: show whether Peak may be coming soon ([PeakEstimator]). Off unless turned on. */
    val predictPeak: Boolean = false,
) {
    fun biomarkers(method: ChartMethod): Set<Biomarker> =
        method.primaryBiomarkers.toSet() + extraBiomarkers.intersect(method.optionalBiomarkers.toSet())

    fun tracks(marker: Biomarker, method: ChartMethod): Boolean = marker in biomarkers(method)

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        fun fromJson(text: String?): MethodOptions =
            text?.let { runCatching { json.decodeFromString(serializer(), it) }.getOrNull() } ?: MethodOptions()
    }
}
