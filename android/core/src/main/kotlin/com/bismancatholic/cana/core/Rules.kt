package com.bismancatholic.cana.core

import java.time.LocalDate
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Applies each method's charting rules to a cycle: a line-by-line port of CanaKit/Rules.swift, so the
 * Android app shows the same stamps, Peak and phases as the Apple app. Keep the two in step.
 *
 * Everything here is a *suggestion* shown alongside the couple's own chart. It is not a medical
 * device and does not replace a certified instructor: the couple or instructor can override the Peak
 * day at any time.
 */
object ChartInterpreter {

    fun interpret(
        cycle: CycleInput,
        method: ChartMethod,
        options: MethodOptions = MethodOptions(),
        history: List<CycleSummary> = emptyList(),
        today: LocalDate = LocalDate.now(),
    ): CycleInterpretation {
        val series = Series(cycle, today)
        return when (method) {
            ChartMethod.CREIGHTON -> mucusStampMethod(
                series, method, options,
                isSign = { it.mucus?.hasMucus == true },
                isTop = { it.isPeakType },
            )
            ChartMethod.BILLINGS -> mucusStampMethod(
                series, method, options,
                isSign = { (it.mucus?.quality ?: MucusQuality.DRY) >= MucusQuality.MOIST },
                isTop = billingsTop(series),
            )
            ChartMethod.COUPLE_TO_COUPLE, ChartMethod.SYMPTO_THERMAL -> symptoThermal(series, method, history)
            ChartMethod.MARQUETTE -> marquette(series, options, history)
            ChartMethod.BOSTON_CROSS_CHECK -> bostonCrossCheck(series, history)
        }
    }

    data class InterpretedCycle(val input: CycleInput, val interpretation: CycleInterpretation)

    /** Builds cycles from their start dates and interprets each one, oldest first, feeding earlier cycles in as history. */
    fun interpretAll(
        entries: Map<LocalDate, DayEntry>,
        cycleStarts: List<LocalDate>,
        method: ChartMethod,
        options: MethodOptions = MethodOptions(),
        today: LocalDate = LocalDate.now(),
    ): List<InterpretedCycle> {
        val inputs = CycleBuilder.cycles(entries, cycleStarts)
        val history = mutableListOf<CycleSummary>()
        val out = mutableListOf<InterpretedCycle>()
        for (input in inputs) {
            val interp = interpret(input, method, options, history.takeLast(12), today)
            out += InterpretedCycle(input, interp)
            // A cycle ended by a pregnancy or a long gap says nothing about cycle lengths.
            val length = input.length
            if (length != null && input.interruption == null) history += interp.summarized(length)
        }
        return out
    }

    // MARK: - Shared helpers

    internal class Series(cycle: CycleInput, today: LocalDate) {
        val start: LocalDate = cycle.start
        val dates: List<LocalDate>
        val entries: List<DayEntry?>

        init {
            val last = cycle.lastDay(today)
            val n = max(1, cycle.start.daysTo(last) + 1)
            dates = (0 until n).map { cycle.start.plusDays(it.toLong()) }
            entries = dates.map { cycle.entries[it] }
        }

        val count: Int get() = dates.size
        fun mucus(i: Int): MucusObservation? = entries[i]?.mucus

        /** Days of bleeding from day 1 onward. */
        val mensesEnd: Int
            get() {
                var i = 0
                while (i < count && entries[i]?.bleeding != null) i++
                return i
            }

        val markedPeak: Int? get() = entries.indexOfLast { it?.markedPeak == true }.takeIf { it >= 0 }

        fun hasObservation(i: Int): Boolean {
            if (i >= count) return false
            val e = entries[i] ?: return false
            return e.mucus != null || e.bleeding != null
        }
    }

    /**
     * Finds the Peak: the last day of top-quality mucus, confirmed once the following day is charted
     * without it. A new patch that starts during the count of three moves the Peak; a patch after the
     * count is ignored.
     */
    internal fun mucusPeak(s: Series, isTop: (MucusObservation) -> Boolean): Int? {
        s.markedPeak?.let { return it }
        var candidate: Int? = null
        var i = 0
        while (i < s.count) {
            val m = s.mucus(i)
            if (m == null || !isTop(m)) {
                i++
                continue
            }
            candidate?.let { if (i > it + 3) return it }
            var j = i
            while (j + 1 < s.count) {
                val next = s.mucus(j + 1) ?: break
                if (!isTop(next)) break
                j++
            }
            // Top mucus is still showing (or tomorrow isn't charted yet).
            if (!s.hasObservation(j + 1)) return null
            candidate = j
            i = j + 1
        }
        return candidate
    }

    internal fun billingsTop(s: Series): (MucusObservation) -> Boolean {
        val best = s.entries.mapNotNull { it?.mucus?.quality }.maxOrNull() ?: MucusQuality.DRY
        val threshold = if (best >= MucusQuality.MOST_FERTILE) MucusQuality.MOST_FERTILE else MucusQuality.LESS_FERTILE
        return { it.quality >= threshold }
    }

    internal fun hormonePeak(s: Series): Int? {
        fun positive(e: DayEntry?) = e?.monitor == MonitorReading.PEAK || e?.lhStrip == TestResult.POSITIVE
        val first = s.entries.indexOfFirst(::positive).takeIf { it >= 0 } ?: return null
        var last = first
        var j = first + 1
        // A Peak usually shows on two days; allow a one-day gap in testing.
        while (j < s.count && j <= last + 2) {
            if (positive(s.entries[j])) last = j
            j++
        }
        return last
    }

    internal enum class ThermalRule {
        /** Three higher than the 6 before; the third ≥ 0.2 °C above, else a fourth higher. */
        SENSIPLAN,
        /** CCL: three temperatures above the LTL; if the third isn't 0.4 °F (0.22 °C) above, a fourth is needed. */
        CCL,
        /** Three temperatures above the coverline. */
        THREE_OVER,
    }

    internal data class ThermalShift(val coverline: Double, val firstHigher: Int, val confirmed: Int)

    internal fun thermalShift(s: Series, rule: ThermalRule): ThermalShift? {
        val valid = s.entries.mapIndexedNotNull { i, e -> e?.usableTemperature?.let { i to it } }
        if (valid.size < 9) return null
        val epsilon = 0.0001
        for (k in 6 until valid.size) {
            val ltl = valid.subList(k - 6, k).maxOf { it.second }
            if (valid[k].second <= ltl + epsilon) continue
            if (k + 2 >= valid.size) return null
            val t2 = valid[k + 1]
            val t3 = valid[k + 2]
            if (t2.second <= ltl + epsilon || t3.second <= ltl + epsilon) continue
            val needed = when (rule) {
                ThermalRule.THREE_OVER -> return ThermalShift(ltl, valid[k].first, t3.first)
                ThermalRule.SENSIPLAN -> 0.2
                ThermalRule.CCL -> 0.22
            }
            if (t3.second >= ltl + needed - epsilon) return ThermalShift(ltl, valid[k].first, t3.first)
            if (k + 3 >= valid.size) return null
            val t4 = valid[k + 3]
            if (t4.second > ltl + epsilon) return ThermalShift(ltl, valid[k].first, t4.first)
        }
        return null
    }

    internal fun mark(i: Int, peak: Int?): PeakMark? {
        val p = peak ?: return null
        if (i == p) return PeakMark.Peak
        if (i > p && i <= p + 3) return PeakMark.Count(i - p)
        return null
    }

    private fun cd(s: Series, i: Int?): String {
        if (i == null) return "—"
        val date = s.dates[i]
        return "CD ${i + 1} (${date.monthValue}/${date.dayOfMonth})"
    }

    // MARK: - Creighton & Billings

    private fun mucusStampMethod(
        s: Series,
        method: ChartMethod,
        options: MethodOptions,
        isSign: (DayEntry) -> Boolean,
        isTop: (MucusObservation) -> Boolean,
    ): CycleInterpretation {
        val peak = mucusPeak(s, isTop)
        val mensesEnd = s.mensesEnd
        val days = mutableListOf<DayInterpretation>()
        var lastPrePeakSign: Int? = null
        val earlyNote = if (method == ChartMethod.CREIGHTON) {
            "Early Day Rules: decide at the end of the day, on alternate dry days."
        } else {
            "Early Days Rules: evenings only, on alternate dry days."
        }

        for (i in 0 until s.count) {
            val date = s.dates[i]
            val e = s.entries[i]
            if (e == null) {
                val phase = if (peak?.let { i > it + 3 } == true) FertilityPhase.LATE_INFERTILE else FertilityPhase.UNKNOWN
                days += DayInterpretation(date, i + 1, null, null, mark(i, peak), phase)
                continue
            }
            val prePeak = peak?.let { i < it } ?: true
            val afterCount = peak?.let { i > it + 3 } ?: false
            val sign = isSign(e)
            var peakMark = mark(i, peak)
            var stamp: Stamp? = null
            val notes = mutableListOf<String>()

            val pm = peakMark
            if (e.bleeding != null) {
                stamp = Stamp.RED
            } else if (pm != null) {
                val peakType = e.mucus?.let(isTop) ?: false
                if (sign) {
                    stamp = if (options.yellowStamps && !peakType && pm != PeakMark.Peak) Stamp.YELLOW_BABY else Stamp.WHITE_BABY
                } else if (e.mucus != null) {
                    stamp = Stamp.GREEN_BABY
                }
            } else if (sign) {
                val peakType = e.mucus?.let(isTop) ?: false
                stamp = when {
                    afterCount -> if (options.yellowStamps) Stamp.YELLOW else Stamp.WHITE_BABY
                    options.yellowStamps && !peakType -> Stamp.YELLOW
                    else -> Stamp.WHITE_BABY
                }
            } else if (e.mucus != null) {
                val last = lastPrePeakSign
                if (prePeak && last != null && i - last <= 3) {
                    stamp = Stamp.GREEN_BABY
                    peakMark = PeakMark.Count(i - last)
                    notes += "Count of three after mucus."
                } else {
                    stamp = Stamp.GREEN
                }
            }

            if (sign && prePeak && stamp != Stamp.YELLOW) lastPrePeakSign = i

            val phase = when {
                i < mensesEnd -> FertilityPhase.MENSES
                afterCount -> FertilityPhase.LATE_INFERTILE
                peakMark != null || stamp == Stamp.WHITE_BABY || stamp == Stamp.GREEN_BABY || stamp == Stamp.YELLOW_BABY -> FertilityPhase.FERTILE
                stamp == Stamp.YELLOW || stamp == Stamp.GREEN -> {
                    notes += earlyNote
                    FertilityPhase.EARLY_INFERTILE
                }
                stamp == Stamp.RED -> if (lastPrePeakSign == null) FertilityPhase.EARLY_INFERTILE else FertilityPhase.FERTILE
                else -> FertilityPhase.UNKNOWN
            }
            days += DayInterpretation(date, i + 1, e, stamp, peakMark, phase, notes)
        }

        val summary = mutableListOf<String>()
        if (peak != null) {
            summary += "Peak day: ${cd(s, peak)}${if (s.markedPeak != null) " (marked)" else ""}."
            summary += if (peak + 3 < s.count) {
                "Count of three complete. Post-Peak phase from CD ${peak + 5}."
            } else {
                "Counting three days after Peak."
            }
        } else if (lastPrePeakSign != null) {
            summary += "Mucus seen — Peak not yet identified."
        }
        return CycleInterpretation(
            method = method, start = s.start, days = days,
            peakDay = peak?.let { s.dates[it] }, monitorPeakDay = null,
            coverline = null, firstHigherTempDay = null, thermalShiftConfirmedDay = null,
            lateInfertileStart = peak?.let { s.start.plusDays((it + 4).toLong()) }, summary = summary,
        )
    }

    // MARK: - Sympto-thermal (CCL and Sensiplan-style)

    private fun symptoThermal(s: Series, method: ChartMethod, history: List<CycleSummary>): CycleInterpretation {
        val best = s.entries.mapNotNull { it?.mucus?.quality }.maxOrNull()
        val peak: Int? = s.markedPeak
            ?: if (best != null && best >= MucusQuality.LESS_FERTILE) mucusPeak(s) { it.quality >= best } else null
        val isCCL = method == ChartMethod.COUPLE_TO_COUPLE
        val shift = thermalShift(s, if (isCCL) ThermalRule.CCL else ThermalRule.SENSIPLAN)

        // Last infertile day of the pre-ovulatory phase (index).
        val fht = history.mapNotNull { it.firstHigherTempDay }
        var earlyLast: Int
        var earlyRule: String
        if (fht.size >= 12) {
            val earliest = fht.min()
            val offset = if (isCCL) 7 else 8
            earlyLast = earliest - offset - 1
            earlyRule = if (isCCL) "Doering rule (earliest temperature rise − 7)" else "Minus-8 rule (earliest first higher temperature − 8)"
        } else {
            earlyLast = 4
            earlyRule = "First 5 days rule"
        }
        val firstSign = s.entries.indexOfFirst { (it?.mucus?.quality ?: MucusQuality.DRY) >= MucusQuality.MOIST }
        if (firstSign >= 0) {
            if (firstSign - 1 < earlyLast) earlyRule = "Ended by the first sign of mucus"
            earlyLast = min(earlyLast, firstSign - 1)
        }

        var lateStart: Int? = null
        var confirmNote: Pair<Int, String>? = null
        if (shift != null) {
            if (peak != null) {
                val confirm = max(peak + 3, shift.confirmed)
                lateStart = confirm + 1
                confirmNote = confirm to "Double-check met: infertile from this evening."
            } else if (s.entries.all { it?.mucus == null }) {
                // No mucus charted at all: temperature-only, one extra day.
                lateStart = shift.confirmed + 2
                confirmNote = (shift.confirmed + 1) to "Temperature only: infertile from this evening."
            }
        }

        val days = mutableListOf<DayInterpretation>()
        val mensesEnd = s.mensesEnd
        for (i in 0 until s.count) {
            val e = s.entries[i]
            val notes = mutableListOf<String>()
            val l = lateStart
            val phase = when {
                l != null && i >= l -> FertilityPhase.LATE_INFERTILE
                i < mensesEnd -> if (i <= earlyLast) FertilityPhase.MENSES else FertilityPhase.FERTILE
                i <= earlyLast -> if (e == null) FertilityPhase.UNKNOWN else FertilityPhase.EARLY_INFERTILE
                else -> if (e == null && i >= s.count - 1) FertilityPhase.UNKNOWN else FertilityPhase.FERTILE
            }
            confirmNote?.let { if (it.first == i) notes += it.second }
            if (shift != null && i == shift.firstHigher) notes += "First higher temperature."
            days += DayInterpretation(s.dates[i], i + 1, e, null, mark(i, peak), phase, notes)
        }

        val earlyText = if (earlyLast >= 0) cd(s, min(earlyLast, s.count - 1)) else "none"
        val summary = mutableListOf("Pre-ovulatory infertile days: through $earlyText — $earlyRule.")
        summary += peak?.let { "Mucus Peak: ${cd(s, it)}." } ?: "Mucus Peak not yet identified."
        summary += if (shift != null) {
            "Temperature shift confirmed ${cd(s, shift.confirmed)}; coverline ${String.format(Locale.US, "%.2f", shift.coverline)} °C."
        } else {
            "Temperature shift not yet confirmed."
        }
        lateStart?.let { summary += "Post-ovulatory infertile phase from CD ${it + 1}." }
        return CycleInterpretation(
            method = method, start = s.start, days = days,
            peakDay = peak?.let { s.dates[it] }, monitorPeakDay = null,
            coverline = shift?.coverline,
            firstHigherTempDay = shift?.let { s.dates[it.firstHigher] },
            thermalShiftConfirmedDay = shift?.let { s.dates[it.confirmed] },
            lateInfertileStart = lateStart?.let { s.start.plusDays(it.toLong()) },
            summary = summary,
        )
    }

    // MARK: - Marquette

    private fun marquette(s: Series, options: MethodOptions, history: List<CycleSummary>): CycleInterpretation {
        val usesMucus = options.tracks(Biomarker.MUCUS, ChartMethod.MARQUETTE)
        val monitorPeak = hormonePeak(s)
        val mPeak = if (usesMucus) mucusPeak(s) { it.isPeakType } else null
        val peak = s.markedPeak ?: listOfNotNull(monitorPeak, mPeak).maxOrNull()

        val peaks = history.takeLast(6).mapNotNull { it.monitorPeakDay ?: it.peakDay }
        var firstFertile: Int
        var rule: String
        if (peaks.size >= 6) {
            firstFertile = max(0, peaks.min() - 6 - 1)
            rule = "earliest Peak in the last 6 cycles − 6"
        } else {
            firstFertile = 5
            rule = "cycle day 6"
        }
        val h = s.entries.indexOfFirst {
            it?.monitor == MonitorReading.HIGH || it?.monitor == MonitorReading.PEAK || it?.lhStrip == TestResult.POSITIVE
        }
        if (h >= 0 && h < firstFertile) {
            firstFertile = h
            rule = "first High reading"
        }
        if (usesMucus) {
            val m = s.entries.indexOfFirst { it?.mucus?.hasMucus == true }
            if (m >= 0 && m < firstFertile) {
                firstFertile = m
                rule = "first mucus"
            }
        }
        val lateStart = peak?.let { it + 4 }
        val mensesEnd = s.mensesEnd

        val days = mutableListOf<DayInterpretation>()
        for (i in 0 until s.count) {
            val e = s.entries[i]
            val phase = when {
                lateStart != null && i >= lateStart -> FertilityPhase.LATE_INFERTILE
                i < mensesEnd -> if (i < firstFertile) FertilityPhase.MENSES else FertilityPhase.FERTILE
                i < firstFertile -> if (e == null) FertilityPhase.UNKNOWN else FertilityPhase.EARLY_INFERTILE
                else -> FertilityPhase.FERTILE
            }
            val notes = if (i == firstFertile) listOf("Fertile time begins ($rule).") else emptyList()
            days += DayInterpretation(s.dates[i], i + 1, e, null, mark(i, peak), phase, notes)
        }

        val summary = mutableListOf("Fertile time begins ${cd(s, min(firstFertile, s.count - 1))} — $rule.")
        summary += if (peak != null) "Last Peak: ${cd(s, peak)}. Fertile through the third full day after." else "Monitor Peak not yet seen."
        return CycleInterpretation(
            method = ChartMethod.MARQUETTE, start = s.start, days = days,
            peakDay = peak?.let { s.dates[it] }, monitorPeakDay = monitorPeak?.let { s.dates[it] },
            coverline = null, firstHigherTempDay = null, thermalShiftConfirmedDay = null,
            lateInfertileStart = lateStart?.let { s.start.plusDays(it.toLong()) }, summary = summary,
        )
    }

    // MARK: - Boston Cross Check

    private fun bostonCrossCheck(s: Series, history: List<CycleSummary>): CycleInterpretation {
        val best = s.entries.mapNotNull { it?.mucus?.quality }.maxOrNull()
        val mPeak: Int? = if (best != null && best >= MucusQuality.LESS_FERTILE) mucusPeak(s) { it.quality >= best } else null
        val hPeak = hormonePeak(s)
        val shift = thermalShift(s, ThermalRule.THREE_OVER)
        val hasTemps = s.entries.any { it?.usableTemperature != null }
        val peak = s.markedPeak ?: listOfNotNull(mPeak, hPeak).maxOrNull()

        val fht = history.mapNotNull { it.firstHigherTempDay }
        var firstFertile = if (fht.size >= 6) max(0, fht.min() - 7 - 1) else 5
        val m = s.entries.indexOfFirst { (it?.mucus?.quality ?: MucusQuality.DRY) >= MucusQuality.MOIST }
        if (m >= 0) firstFertile = min(firstFertile, m)
        val h = s.entries.indexOfFirst {
            it?.monitor == MonitorReading.HIGH || it?.monitor == MonitorReading.PEAK || it?.lhStrip == TestResult.POSITIVE
        }
        if (h >= 0) firstFertile = min(firstFertile, h)

        var lateStart: Int? = null
        var note: String? = null
        if (hasTemps) {
            if (shift != null && peak != null) {
                lateStart = max(peak + 3, shift.confirmed) + 1
            } else if (shift != null) {
                note = "Temperature rise seen; waiting for a mucus or hormone Peak to cross-check."
            }
        } else if (mPeak != null && hPeak != null) {
            lateStart = max(mPeak, hPeak) + 4
        } else if (peak != null) {
            note = "Only one sign has peaked — cross-check not complete."
        }

        val mensesEnd = s.mensesEnd
        val days = mutableListOf<DayInterpretation>()
        for (i in 0 until s.count) {
            val e = s.entries[i]
            val l = lateStart
            val phase = when {
                l != null && i >= l -> FertilityPhase.LATE_INFERTILE
                i < mensesEnd -> if (i < firstFertile) FertilityPhase.MENSES else FertilityPhase.FERTILE
                i < firstFertile -> if (e == null) FertilityPhase.UNKNOWN else FertilityPhase.EARLY_INFERTILE
                else -> FertilityPhase.FERTILE
            }
            val notes = if (shift != null && i == shift.firstHigher) listOf("First higher temperature.") else emptyList()
            days += DayInterpretation(s.dates[i], i + 1, e, null, mark(i, peak), phase, notes)
        }
        val summary = mutableListOf<String>()
        summary += mPeak?.let { "Mucus Peak: ${cd(s, it)}." } ?: "Mucus Peak not yet identified."
        summary += hPeak?.let { "Hormone Peak: ${cd(s, it)}." } ?: "Hormone Peak not yet seen."
        if (hasTemps) {
            summary += shift?.let { "Temperature shift confirmed ${cd(s, it.confirmed)}." } ?: "Temperature shift not yet confirmed."
        }
        note?.let { summary += it }
        lateStart?.let { summary += "Cross-check complete: post-ovulatory phase from CD ${it + 1}." }
        return CycleInterpretation(
            method = ChartMethod.BOSTON_CROSS_CHECK, start = s.start, days = days,
            peakDay = peak?.let { s.dates[it] }, monitorPeakDay = hPeak?.let { s.dates[it] },
            coverline = shift?.coverline,
            firstHigherTempDay = shift?.let { s.dates[it.firstHigher] },
            thermalShiftConfirmedDay = shift?.let { s.dates[it.confirmed] },
            lateInfertileStart = lateStart?.let { s.start.plusDays(it.toLong()) }, summary = summary,
        )
    }
}

/** Splits a chart into cycles (CanaKit's CycleBuilder). */
object CycleBuilder {
    /** Splits entries into cycles. When no start dates are given, the earliest entry starts the first cycle. */
    fun cycles(entries: Map<LocalDate, DayEntry>, starts: List<LocalDate>): List<CycleInput> {
        val sorted = starts.toSortedSet().toMutableList()
        val earliest = entries.keys.minOrNull()
        if (earliest != null && (sorted.firstOrNull()?.let { earliest < it } ?: true)) sorted.add(0, earliest)
        if (sorted.isEmpty()) return emptyList()
        return sorted.mapIndexed { i, start ->
            val next = sorted.getOrNull(i + 1)
            val slice = entries.filterKeys { it >= start && (next == null || it < next) }
            CycleInput(start, next, slice)
        }
    }

    /** Guesses cycle starts: the first heavy or moderate bleeding day after at least [minGap] days without bleeding. */
    fun inferStarts(entries: List<DayEntry>, minGap: Int = 10): List<LocalDate> {
        val starts = mutableListOf<LocalDate>()
        var lastBleed: LocalDate? = null
        for (e in entries.sortedBy { it.date }) {
            val b = e.bleeding ?: continue
            if (b.isTrueMenses && (lastBleed?.let { it.daysTo(e.date) > minGap } ?: true)) {
                if (starts.lastOrNull()?.let { it.daysTo(e.date) > minGap } ?: true) starts += e.date
            }
            lastBleed = e.date
        }
        return starts
    }

    /**
     * True when this day's bleeding looks like the start of a new cycle: heavy or moderate, at least
     * 10 days after the current cycle started, and the day before wasn't heavy or moderate too.
     */
    fun looksLikeNewCycle(bleeding: Bleeding?, date: LocalDate, currentStart: LocalDate?, entries: Map<LocalDate, DayEntry>): Boolean {
        if (bleeding == null || !bleeding.isTrueMenses || currentStart == null || date <= currentStart) return false
        if (currentStart.daysTo(date) < 10) return false
        return entries[date.minusDays(1)]?.bleeding?.isTrueMenses != true
    }

    /** Two charts' cycle starts within [window] days of each other are the same cycle; the earlier is kept. */
    fun mergedStarts(target: List<LocalDate>, source: List<LocalDate>, window: Int = 7): List<LocalDate> {
        val result = target.toMutableSet()
        for (start in source.toSortedSet()) {
            val near = result.firstOrNull { abs(it.daysTo(start)) < window }
            if (near != null) {
                if (start < near) {
                    result -= near
                    result += start
                }
            } else {
                result += start
            }
        }
        return result.sorted()
    }
}
