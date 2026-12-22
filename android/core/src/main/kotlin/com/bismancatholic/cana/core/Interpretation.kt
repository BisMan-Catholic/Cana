package com.bismancatholic.cana.core

import java.time.LocalDate

/*
 * The results of the method rules, ported from CanaKit/Interpretation.swift.
 */

/** Stamps used by Creighton and Billings charts. */
enum class Stamp(val label: String) {
    RED("Red (bleeding)"),
    GREEN("Green (dry)"),
    WHITE_BABY("White baby (mucus)"),
    GREEN_BABY("Green baby (dry, fertile time)"),
    YELLOW("Yellow (infertile pattern)"),
    YELLOW_BABY("Yellow baby");

    val hasBaby: Boolean get() = this == WHITE_BABY || this == GREEN_BABY || this == YELLOW_BABY
}

/** Peak day and the count of three after it. */
sealed interface PeakMark {
    val label: String

    data object Peak : PeakMark {
        override val label = "P"
    }

    data class Count(val n: Int) : PeakMark {
        override val label: String get() = n.toString()
    }
}

/** Where a day falls in the cycle according to the method's rules. */
enum class FertilityPhase(val label: String) {
    MENSES("Menstruation"),
    EARLY_INFERTILE("Before fertile time"),
    FERTILE("Fertile time"),
    LATE_INFERTILE("After fertile time"),
    UNKNOWN("Not charted"),
}

data class DayInterpretation(
    val date: LocalDate,
    val cycleDay: Int,
    val entry: DayEntry?,
    val stamp: Stamp?,
    val peakMark: PeakMark?,
    val phase: FertilityPhase,
    val notes: List<String> = emptyList(),
)

/** One cycle's raw data, from its first day up to (not including) the next cycle's first day. */
data class CycleInput(
    val start: LocalDate,
    /** First day of the following cycle, if there is one. */
    val nextStart: LocalDate? = null,
    val entries: Map<LocalDate, DayEntry>,
) {
    val length: Int? get() = nextStart?.let { start.daysTo(it) }

    /** The first positive pregnancy test in the cycle. The cycle ends on that day. */
    val positivePregnancyTest: LocalDate?
        get() = entries.values.filter { it.date >= start && it.pregnancyTest == TestResult.POSITIVE }.minOfOrNull { it.date }

    /**
     * Where the cycle stops being a normal cycle: a positive pregnancy test, or the last charted day
     * before a gap of [LONG_GAP] or more days. `null` for a normal cycle.
     */
    val interruption: CycleInterruption?
        get() {
            val test = positivePregnancyTest
            if (test != null && (nextStart?.let { test < it } ?: true)) {
                return CycleInterruption(CycleInterruption.Kind.PREGNANCY, test, nextStart)
            }
            val next = nextStart ?: return null
            val lastEntry = entries.keys.filter { it >= start && it < next }.maxOrNull() ?: start
            if (lastEntry.daysTo(next) <= LONG_GAP) return null
            return CycleInterruption(CycleInterruption.Kind.NOT_CHARTED, lastEntry, next)
        }

    /**
     * Last day to show: a positive pregnancy test or the last day before a long gap, else the day
     * before the next cycle, else the later of today and the last entry.
     */
    fun lastDay(today: LocalDate): LocalDate {
        interruption?.let { return it.lastDay }
        nextStart?.let { return it.minusDays(1) }
        val lastEntry = entries.keys.filter { it >= start }.maxOrNull() ?: start
        return maxOf(start, maxOf(lastEntry, today))
    }

    companion object {
        /** Days this long without anything charted end the cycle at its last charted day. */
        const val LONG_GAP = 40
    }
}

/** Why a cycle stops early: a pregnancy, or a long stretch without charting. */
data class CycleInterruption(val kind: Kind, val lastDay: LocalDate, val resumes: LocalDate?) {
    enum class Kind { PREGNANCY, NOT_CHARTED }

    /** Days between the last day shown and the next cycle. */
    val gapDays: Int? get() = resumes?.let { lastDay.daysTo(it) - 1 }

    val label: String
        get() {
            val title = if (kind == Kind.PREGNANCY) "Positive pregnancy test" else "Not charted"
            val gap = gapDays ?: return title
            return "$title · next cycle ${gap + 1} days later"
        }
}

/** What earlier cycles tell the rules (cycle days are 1-based). */
data class CycleSummary(
    val length: Int? = null,
    val peakDay: Int? = null,
    val firstHigherTempDay: Int? = null,
    val monitorPeakDay: Int? = null,
)

data class CycleInterpretation(
    val method: ChartMethod,
    val start: LocalDate,
    val days: List<DayInterpretation>,
    val peakDay: LocalDate?,
    val monitorPeakDay: LocalDate?,
    /** Low temperature level / coverline in °C. */
    val coverline: Double?,
    val firstHigherTempDay: LocalDate?,
    val thermalShiftConfirmedDay: LocalDate?,
    /** First day of the post-ovulation infertile phase, when the rules are met. */
    val lateInfertileStart: LocalDate?,
    val summary: List<String>,
) {
    fun day(date: LocalDate): DayInterpretation? = days.firstOrNull { it.date == date }

    fun cycleDay(date: LocalDate): Int? = if (date < start) null else start.daysTo(date) + 1

    fun summarized(length: Int?) = CycleSummary(
        length = length,
        peakDay = peakDay?.let(::cycleDay),
        firstHigherTempDay = firstHigherTempDay?.let(::cycleDay),
        monitorPeakDay = monitorPeakDay?.let(::cycleDay),
    )
}
