package com.bismancatholic.cana.core

import java.time.LocalDate

/**
 * Predictable Peak Day: whether Peak may be coming soon in the current cycle. A port of CanaKit's
 * PeakOutlook.swift; keep the two in step, words included.
 *
 * It reads the signs each method itself watches as Peak gets closer, from the last few charted days,
 * and the cycle days of the couple's recent Peaks. It's an estimate shown beside the chart, never one
 * of the method's rules. Off unless the couple turns it on ([MethodOptions.predictPeak]).
 */
data class PeakOutlook(
    val level: Level,
    /** Signs charted in the last few days. */
    val signs: List<String>,
    /** What the method says about the strongest sign, when Peak may be soon. */
    val methodNote: String?,
    /** The recent Peaks in a sentence, when there are any. */
    val history: String?,
    /** Cycle days of the recent Peaks used, oldest first. */
    val pastPeakDays: List<Int>,
) {
    enum class Level { SOON, POSSIBLE, NOT_YET, LATER }

    val headline: String
        get() = when (level) {
            Level.SOON -> "Peak may be coming soon"
            Level.POSSIBLE -> "Peak may be getting closer"
            Level.NOT_YET -> "Peak isn't expected yet"
            Level.LATER -> "Peak may come later this cycle"
        }

    /** Every line after the headline, in the order to show them. */
    val lines: List<String> get() = signs + listOfNotNull(methodNote, history)

    companion object {
        const val FOOTNOTE =
            "An estimate from this cycle's signs and your past Peaks, not one of the method's rules. Peak is only known once it has passed."
    }
}

object PeakEstimator {
    /** How many recent Peaks are weighed. */
    const val HISTORY_LIMIT = 6
    /** Past Peaks needed before they decide the outlook on their own. */
    const val MINIMUM_HISTORY = 3
    /** Today and the two days before: signs older than this don't count. */
    private const val RECENT_DAYS = 3
    /** Days before the earliest past Peak that count as getting close. */
    private const val LEAD_DAYS = 2

    /**
     * Cycle days of Peak in earlier cycles, oldest first, at most [HISTORY_LIMIT]. A cycle ended by a
     * pregnancy still counts. Marquette uses the monitor Peak; the sympto-thermal methods fall back to
     * the day before the first higher temperature.
     */
    fun pastPeakDays(earlier: List<CycleInterpretation>, method: ChartMethod): List<Int> =
        earlier.mapNotNull { interp ->
            val peak = if (method == ChartMethod.MARQUETTE) interp.monitorPeakDay ?: interp.peakDay else interp.peakDay
            peak?.let(interp::cycleDay) ?: when (method) {
                ChartMethod.COUPLE_TO_COUPLE, ChartMethod.SYMPTO_THERMAL, ChartMethod.BOSTON_CROSS_CHECK ->
                    interp.firstHigherTempDay?.let(interp::cycleDay)?.takeIf { it > 1 }?.minus(1)
                else -> null
            }
        }.takeLast(HISTORY_LIMIT)

    /**
     * The outlook for the last of [cycles] (oldest first, as [ChartInterpreter.interpretAll] returns
     * them), or `null` when the couple hasn't turned Predictable Peak Day on or there's nothing to say.
     */
    fun outlook(cycles: List<ChartInterpreter.InterpretedCycle>, method: ChartMethod, options: MethodOptions, today: LocalDate): PeakOutlook? {
        if (!options.predictPeak) return null
        val current = cycles.lastOrNull() ?: return null
        val past = pastPeakDays(cycles.dropLast(1).map { it.interpretation }, method)
        return outlook(current.input, current.interpretation, method, options, past, today)
    }

    /**
     * The outlook for the current cycle, or `null` when there's nothing to say: the cycle has ended,
     * Peak is already identified, or there are neither recent signs nor enough past Peaks.
     */
    fun outlook(
        cycle: CycleInput,
        interpretation: CycleInterpretation,
        method: ChartMethod,
        options: MethodOptions = MethodOptions(),
        pastPeakDays: List<Int>,
        today: LocalDate = LocalDate.now(),
    ): PeakOutlook? {
        if (cycle.nextStart != null || cycle.interruption != null || interpretation.peakDay != null) return null
        val cycleDay = interpretation.cycleDay(today) ?: return null

        val recent = (0 until RECENT_DAYS)
            .map { today.minusDays(it.toLong()) }
            .filter { it >= cycle.start }
            .mapNotNull { cycle.entries[it] }

        val soon = mutableListOf<String>()
        val building = mutableListOf<String>()
        var methodNote: String? = null

        if (options.tracks(Biomarker.MUCUS, method)) {
            val e = recent.firstOrNull { it.mucus != null && it.bleeding == null }
            val m = e?.mucus
            if (e != null && m != null) {
                val code = notation(m, method)
                val on = "on ${e.date.shortLabel}"
                when (method) {
                    ChartMethod.CREIGHTON, ChartMethod.MARQUETTE, ChartMethod.BOSTON_CROSS_CHECK ->
                        if (m.isPeakType) {
                            soon += "Peak-type mucus ($code) $on."
                            methodNote = if (method == ChartMethod.CREIGHTON)
                                "In the Creighton Model, Peak is the last day of peak-type mucus, so it could come in the next few days."
                            else "The mucus Peak is the last day of peak-type mucus."
                        } else if (m.hasMucus) {
                            building += "Mucus ($code) $on. Peak-type mucus often follows."
                        }
                    ChartMethod.BILLINGS ->
                        if (m.quality >= MucusQuality.MOST_FERTILE) {
                            soon += "Slippery or stretchy mucus ($code) $on."
                            methodNote = "In Billings, Peak is the last day of slippery sensation or stretchy mucus."
                        } else if (m.quality >= MucusQuality.MOIST) {
                            building += "A change from dry days ($code) $on."
                        }
                    ChartMethod.COUPLE_TO_COUPLE, ChartMethod.SYMPTO_THERMAL ->
                        if (m.quality >= MucusQuality.MOST_FERTILE) {
                            soon += "Most fertile mucus (S+) $on."
                            methodNote = "The mucus Peak is the last day of the most fertile mucus."
                        } else if (m.quality >= MucusQuality.MOIST) {
                            building += "Mucus (${m.quality.symptoThermalSymbol}) $on. More fertile mucus often follows."
                        }
                }
            }
        }

        if (options.tracks(Biomarker.MONITOR, method)) {
            recent.firstOrNull { it.monitor == MonitorReading.HIGH }?.let { e ->
                soon.add(0, "Monitor read High on ${e.date.shortLabel}.")
                if (method == ChartMethod.MARQUETTE || methodNote == null) methodNote = "A Peak reading usually follows High readings."
            }
        }

        if (options.tracks(Biomarker.LH_STRIP, method) && method != ChartMethod.MARQUETTE && method != ChartMethod.BOSTON_CROSS_CHECK) {
            recent.firstOrNull { it.lhStrip == TestResult.POSITIVE }?.let { soon += "Positive LH test on ${it.date.shortLabel}." }
        }

        if (options.tracks(Biomarker.CERVIX, method)) {
            recent.firstOrNull { isFertileCervix(it.cervix) }?.let { e ->
                val c = e.cervix!!
                val words = listOfNotNull(
                    if (c.position == CervixPosition.HIGH) "high" else null,
                    if (c.firmness == CervixFirmness.SOFT) "soft" else null,
                    if (c.opening == CervixOpening.OPEN || c.opening == CervixOpening.PARTIAL) "open" else null,
                )
                building += "Cervix ${words.joinToString(", ")} on ${e.date.shortLabel}."
            }
        }

        if (options.tracks(Biomarker.TEMPERATURE, method)) {
            interpretation.firstHigherTempDay?.let {
                soon += "Temperatures started rising on ${it.shortLabel}. The mucus Peak usually comes a day or so before the rise."
            }
        }

        val lo = pastPeakDays.minOrNull()
        val hi = pastPeakDays.maxOrNull()
        val history = when {
            lo == null || hi == null -> null
            pastPeakDays.size == 1 -> "Your last Peak was on cycle day $lo."
            lo == hi -> "Your last ${pastPeakDays.size} Peaks were all on cycle day $lo."
            else -> "Your last ${pastPeakDays.size} Peaks were on cycle days $lo to $hi (middle: day ${median(pastPeakDays)})."
        }

        val level = when {
            soon.isNotEmpty() -> PeakOutlook.Level.SOON
            building.isNotEmpty() -> PeakOutlook.Level.POSSIBLE
            pastPeakDays.size >= MINIMUM_HISTORY && lo != null && hi != null -> when {
                cycleDay > hi -> PeakOutlook.Level.LATER
                cycleDay >= lo - LEAD_DAYS -> PeakOutlook.Level.POSSIBLE
                else -> PeakOutlook.Level.NOT_YET
            }
            else -> return null
        }

        val signs = (soon + building).toMutableList()
        if (signs.isEmpty() && level == PeakOutlook.Level.POSSIBLE) {
            signs += "Today, cycle day $cycleDay, is among the days your past Peaks came."
        } else if (signs.isEmpty() && level == PeakOutlook.Level.LATER) {
            signs += "No Peak signs charted in the last few days."
        }
        return PeakOutlook(
            level = level,
            signs = signs,
            methodNote = if (level == PeakOutlook.Level.SOON) methodNote else null,
            history = history,
            pastPeakDays = pastPeakDays,
        )
    }

    private fun isFertileCervix(c: CervixObservation?): Boolean =
        c != null && (c.position == CervixPosition.HIGH || c.firmness == CervixFirmness.SOFT ||
            c.opening == CervixOpening.OPEN || c.opening == CervixOpening.PARTIAL)

    private fun median(values: List<Int>): Int = values.sorted()[values.size / 2]

    private fun notation(m: MucusObservation, method: ChartMethod): String = when (method) {
        ChartMethod.CREIGHTON, ChartMethod.MARQUETTE, ChartMethod.BOSTON_CROSS_CHECK -> m.creightonCode
        ChartMethod.BILLINGS -> m.billingsDescription
        ChartMethod.COUPLE_TO_COUPLE, ChartMethod.SYMPTO_THERMAL -> m.quality.symptoThermalSymbol
    }
}
