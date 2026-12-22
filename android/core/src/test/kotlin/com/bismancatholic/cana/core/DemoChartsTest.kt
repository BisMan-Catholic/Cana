package com.bismancatholic.cana.core

import java.time.LocalDate
import java.time.ZoneOffset
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class DemoChartsTest {
    private val today = LocalDate.of(2026, 12, 22)
    private val snapshot = DemoCharts.snapshot(today, ZoneOffset.UTC)

    @Test
    fun twoChartsForMaryAndJohn() {
        assertEquals(DemoCharts.methods, snapshot.charts.map { it.info.method })
        snapshot.charts.forEach {
            assertEquals("Mary's chart", it.info.title)
            assertEquals(ChartRole.WIFE, it.info.role(snapshot.userRecordName))
        }
        assertEquals(ChartMethod.CREIGHTON, snapshot.pick(null)?.info?.method)
    }

    @Test
    fun todayIsCycleDayEighteenOfTheThirdCycle() {
        val cycles = snapshot.charts.first().interpret(today)
        assertEquals(3, cycles.size)
        assertEquals(listOf(28, 30, null), cycles.map { it.input.length })
        val day = assertNotNull(cycles.last().interpretation.day(today))
        assertEquals(18, day.cycleDay)
        assertNotNull(day.entry)
        assertNull(snapshot.charts.first().entries[today.plusDays(1)])
    }

    @Test
    fun creightonFindsPeakOnDayFourteen() {
        val current = snapshot.charts.first().interpret(today).last().interpretation
        val peak = current.days.single { it.peakMark == PeakMark.Peak }
        assertEquals(14, peak.cycleDay)
        assertEquals("Slippery most of the afternoon", current.days[12].entry?.note)
    }

    @Test
    fun symptoThermalDrawsACoverline() {
        val current = snapshot.charts.last().interpret(today).last().interpretation
        assertNotNull(current.coverline)
        assertTrue(current.days.all { it.entry?.temperatureCelsius != null })
    }
}
