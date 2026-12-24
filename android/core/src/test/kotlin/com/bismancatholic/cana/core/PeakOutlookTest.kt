package com.bismancatholic.cana.core

import java.time.LocalDate
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The Predictable Peak Day tests (PeakOutlookTests.swift), ported so both apps give the same answers. */
class PeakOutlookTest {
    private val day1: LocalDate = LocalDate.of(2026, 3, 1)
    private fun d(n: Int): LocalDate = day1.plusDays((n - 1).toLong())
    private fun code(s: String) = assertNotNull(MucusObservation.fromCreighton(s), "parse $s")

    private class Chart(val entries: Map<LocalDate, DayEntry>, val starts: List<LocalDate>)

    /** A Creighton chart from cycles of tokens, the first cycle starting on day 1. */
    private fun creightonChart(cycles: List<List<String>>): Chart {
        val entries = mutableMapOf<LocalDate, DayEntry>()
        val starts = mutableListOf<LocalDate>()
        var n = 1
        for (tokens in cycles) {
            starts += d(n)
            for (t in tokens) {
                val b = Bleeding.fromCode(t)
                entries[d(n)] = if (b != null) DayEntry(d(n), bleeding = b) else DayEntry(d(n), mucus = code(t))
                n++
            }
        }
        return Chart(entries, starts)
    }

    /** A Creighton cycle of [length] days with Peak on [peak]. */
    private fun cycle(length: Int, peak: Int): List<String> = (1..length).map { day ->
        when {
            day <= 4 -> "H"
            day == peak - 1 || day == peak -> "10KL"
            else -> "0"
        }
    }

    private fun outlook(chart: Chart, today: LocalDate, method: ChartMethod = ChartMethod.CREIGHTON): PeakOutlook? {
        val options = MethodOptions(predictPeak = true)
        val all = ChartInterpreter.interpretAll(chart.entries, chart.starts, method, options, today)
        return PeakEstimator.outlook(all, method, options, today)
    }

    @Test fun peakTypeMucusMeansPeakMayBeSoon() {
        val current = (1..21).map { if (it <= 5) "H" else if (it < 16) "0" else "8KL" }.toMutableList()
        current[20] = "10KL"
        val chart = creightonChart(listOf(cycle(33, 23), cycle(33, 20), cycle(22, 11), current))
        val o = assertNotNull(outlook(chart, chart.starts.last().plusDays(21)))
        assertEquals(PeakOutlook.Level.SOON, o.level)
        assertEquals("Peak may be coming soon", o.headline)
        assertTrue(o.signs.first().startsWith("Peak-type mucus (10KL)"))
        assertTrue(o.methodNote!!.contains("last day of peak-type mucus"))
        assertEquals(listOf(23, 20, 11), o.pastPeakDays)
        assertEquals("Your last 3 Peaks were on cycle days 11 to 23 (middle: day 20).", o.history)
    }

    @Test fun nothingWhenTurnedOff() {
        val chart = creightonChart(listOf(cycle(28, 14), cycle(28, 14), cycle(28, 14), (1..12).map { if (it <= 4) "H" else "0" }))
        val today = chart.starts.last().plusDays(11)
        val all = ChartInterpreter.interpretAll(chart.entries, chart.starts, ChartMethod.CREIGHTON, MethodOptions(), today)
        assertNull(PeakEstimator.outlook(all, ChartMethod.CREIGHTON, MethodOptions(), today))
        assertNotNull(outlook(chart, today))
    }

    @Test fun noOutlookOnceThePeakIsIdentified() {
        val chart = creightonChart(listOf(cycle(28, 14), cycle(28, 14), cycle(28, 14), cycle(28, 14).take(16)))
        assertNull(outlook(chart, chart.starts.last().plusDays(15)))
    }

    @Test fun pastPeaksAloneSetTheOutlook() {
        val past = listOf(cycle(28, 14), cycle(29, 15), cycle(30, 16))
        fun at(cycleDay: Int): PeakOutlook {
            val chart = creightonChart(past + listOf((1..cycleDay).map { if (it <= 4) "H" else "0" }))
            return assertNotNull(outlook(chart, chart.starts.last().plusDays((cycleDay - 1).toLong())))
        }
        assertEquals(PeakOutlook.Level.NOT_YET, at(8).level)
        assertEquals(PeakOutlook.Level.POSSIBLE, at(12).level)
        assertEquals(listOf("Today, cycle day 12, is among the days your past Peaks came."), at(12).signs)
        assertEquals(PeakOutlook.Level.LATER, at(20).level)
    }

    @Test fun mucusStartingIsABuildingSign() {
        val chart = creightonChart(listOf((1..10).map { if (it <= 4) "H" else if (it < 9) "0" else "6C" }))
        val o = assertNotNull(outlook(chart, chart.starts.last().plusDays(9)))
        assertEquals(PeakOutlook.Level.POSSIBLE, o.level)
        assertNull(o.methodNote)
        assertNull(o.history)
    }

    @Test fun nothingToSayWithoutSignsOrHistory() {
        val chart = creightonChart(listOf((1..8).map { if (it <= 4) "H" else "0" }))
        assertNull(outlook(chart, chart.starts.last().plusDays(7)))
    }

    @Test fun oldSignsDontCount() {
        val chart = creightonChart(listOf((1..10).map { if (it <= 4) "H" else if (it == 10) "10KL" else "0" }))
        assertNull(outlook(chart, chart.starts.last().plusDays(16)))
    }

    @Test fun marquetteHighReadingAndMonitorPeakHistory() {
        val entries = mutableMapOf<LocalDate, DayEntry>()
        for (n in 1..28) entries[d(n)] = DayEntry(d(n), monitor = if (n == 14) MonitorReading.PEAK else MonitorReading.LOW)
        for (n in 29..40) entries[d(n)] = DayEntry(d(n), monitor = if (n == 40) MonitorReading.HIGH else MonitorReading.LOW)
        val all = ChartInterpreter.interpretAll(entries, listOf(d(1), d(29)), ChartMethod.MARQUETTE, MethodOptions(), d(40))
        val past = PeakEstimator.pastPeakDays(listOf(all[0].interpretation), ChartMethod.MARQUETTE)
        assertEquals(listOf(14), past)
        val o = assertNotNull(PeakEstimator.outlook(all[1].input, all[1].interpretation, ChartMethod.MARQUETTE, pastPeakDays = past, today = d(40)))
        assertEquals(PeakOutlook.Level.SOON, o.level)
        assertEquals("Monitor read High on 4/9.", o.signs.first())
        assertEquals("Your last Peak was on cycle day 14.", o.history)
    }

    @Test fun pregnancyCyclesStillCountForPeakTiming() {
        val entries = mutableMapOf<LocalDate, DayEntry>()
        for (n in 1..30) {
            entries[d(n)] = DayEntry(d(n), mucus = code(if (n == 12 || n == 13) "10KL" else "0"),
                pregnancyTest = if (n == 30) TestResult.POSITIVE else null)
        }
        entries[d(400)] = DayEntry(d(400), bleeding = Bleeding.HEAVY)
        val all = ChartInterpreter.interpretAll(entries, listOf(d(1), d(400)), ChartMethod.CREIGHTON, MethodOptions(), d(405))
        assertEquals(listOf(13), PeakEstimator.pastPeakDays(all.dropLast(1).map { it.interpretation }, ChartMethod.CREIGHTON))
    }

    @Test fun onlyTheLastSixPeaksCount() {
        val chart = creightonChart((10..17).map { cycle(28, it) } + listOf(listOf("H")))
        val all = ChartInterpreter.interpretAll(chart.entries, chart.starts, ChartMethod.CREIGHTON, MethodOptions(), chart.starts.last())
        assertEquals(listOf(12, 13, 14, 15, 16, 17), PeakEstimator.pastPeakDays(all.dropLast(1).map { it.interpretation }, ChartMethod.CREIGHTON))
    }

    @Test fun predictPeakIsOffUnlessSaved() {
        assertEquals(false, MethodOptions().predictPeak)
        assertEquals(false, MethodOptions.fromJson("""{"yellowStamps":true,"extraBiomarkers":[]}""").predictPeak)
        assertEquals(true, MethodOptions.fromJson("""{"yellowStamps":false,"extraBiomarkers":[],"predictPeak":true}""").predictPeak)
    }
}
