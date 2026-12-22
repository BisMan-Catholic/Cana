package com.bismancatholic.cana.core

import java.time.LocalDate
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The CanaKit rule tests (CanaKitTests.swift), ported so both apps are held to the same answers. */
class RulesTest {
    private val day1: LocalDate = LocalDate.of(2026, 3, 1)
    private fun d(n: Int): LocalDate = day1.plusDays((n - 1).toLong())
    private fun code(s: String) = assertNotNull(MucusObservation.fromCreighton(s), "parse $s")

    /** Builds a cycle from Creighton-style tokens, one per day: "H", "M", "0", "10KL", … */
    private fun creightonCycle(tokens: List<String>): CycleInput {
        val entries = tokens.mapIndexed { i, t ->
            val b = Bleeding.fromCode(t)
            d(i + 1) to if (b != null) DayEntry(d(i + 1), bleeding = b) else DayEntry(d(i + 1), mucus = code(t))
        }.toMap()
        return CycleInput(day1, entries = entries)
    }

    @Test fun localDateArithmetic() {
        assertEquals(LocalDate.of(2026, 3, 1), LocalDate.of(2026, 2, 28).plusDays(1))
        assertEquals(29, d(1).daysTo(d(30)))
        assertEquals("2026-03-04", parseChartDate("2026-03-04").toString())
        assertEquals(LocalDate.of(2026, 3, 4), parseChartDate("2026-3-4"))
        assertNull(parseChartDate("1900-01-01"))
        assertNull(parseChartDate("2026-13-01"))
    }

    @Test fun creightonCodesRoundTrip() {
        for (s in listOf("0", "2", "2W", "4", "6C", "8CK", "10KL", "10C/KL", "10DL", "10SL", "10WL", "6PY", "8BG", "10KL x3", "0 AD")) {
            assertEquals(s, code(s).creightonCode, "round trip $s")
        }
        assertNull(MucusObservation.fromCreighton("hello"))
        assertNull(MucusObservation.fromCreighton("0K"))
    }

    @Test fun peakTypeAndQuality() {
        assertTrue(code("10KL").isPeakType)
        assertTrue(code("10C").isPeakType)
        assertTrue(code("6K").isPeakType)
        assertTrue(code("10DL").isPeakType)
        assertTrue(!code("8C").isPeakType)
        assertTrue(!code("2W").hasMucus)
        assertEquals(MucusQuality.DRY, code("0").quality)
        assertEquals(MucusQuality.NOTHING, code("2").quality)
        assertEquals(MucusQuality.LESS_FERTILE, code("6C").quality)
        assertEquals(MucusQuality.MOST_FERTILE, code("10KL").quality)
    }

    @Test fun creightonPeakAndStamps() {
        val tokens = listOf("H", "H", "M", "L", "VL", "0", "0", "0", "6C", "8C", "10C", "10KL", "10KL", "6C", "0", "0", "0", "0")
        val r = ChartInterpreter.interpret(creightonCycle(tokens), ChartMethod.CREIGHTON, today = d(18))
        assertEquals(d(13), r.peakDay)
        assertEquals(Stamp.RED, r.day(d(1))?.stamp)
        assertEquals(FertilityPhase.MENSES, r.day(d(1))?.phase)
        assertEquals(Stamp.GREEN, r.day(d(6))?.stamp)
        assertEquals(FertilityPhase.EARLY_INFERTILE, r.day(d(6))?.phase)
        assertEquals(Stamp.WHITE_BABY, r.day(d(9))?.stamp)
        assertEquals(FertilityPhase.FERTILE, r.day(d(9))?.phase)
        assertEquals(PeakMark.Peak, r.day(d(13))?.peakMark)
        assertEquals(PeakMark.Count(1), r.day(d(14))?.peakMark)
        assertEquals(Stamp.WHITE_BABY, r.day(d(14))?.stamp)
        assertEquals(Stamp.GREEN_BABY, r.day(d(15))?.stamp)
        assertEquals(PeakMark.Count(3), r.day(d(16))?.peakMark)
        assertEquals(FertilityPhase.FERTILE, r.day(d(16))?.phase)
        assertEquals(Stamp.GREEN, r.day(d(17))?.stamp)
        assertEquals(FertilityPhase.LATE_INFERTILE, r.day(d(17))?.phase)
        assertEquals(d(17), r.lateInfertileStart)
    }

    @Test fun creightonPeakPendingWhileMucusContinues() {
        val r = ChartInterpreter.interpret(creightonCycle(listOf("H", "M", "L", "0", "0", "6C", "10KL", "10KL")), ChartMethod.CREIGHTON, today = d(8))
        assertNull(r.peakDay)
        assertEquals(FertilityPhase.FERTILE, r.day(d(8))?.phase)
    }

    @Test fun creightonPeakMovesWhenMucusReturnsDuringCount() {
        val tokens = listOf("H", "M", "0", "0", "10KL", "6C", "10KL", "10KL", "0", "0", "0", "0")
        val r = ChartInterpreter.interpret(creightonCycle(tokens), ChartMethod.CREIGHTON, today = d(12))
        assertEquals(d(8), r.peakDay)
    }

    @Test fun creightonMarkedPeakOverrides() {
        val c = creightonCycle(listOf("H", "M", "0", "6C", "10KL", "10KL", "8C", "0", "0", "0"))
        val marked = c.copy(entries = c.entries + (d(5) to c.entries.getValue(d(5)).copy(markedPeak = true)))
        val r = ChartInterpreter.interpret(marked, ChartMethod.CREIGHTON, today = d(10))
        assertEquals(d(5), r.peakDay)
    }

    @Test fun yellowStampsForUnchangingDischarge() {
        val tokens = listOf("H", "M", "6PY", "6PY", "6PY", "10KL", "8C", "0", "0", "0", "0")
        val r = ChartInterpreter.interpret(creightonCycle(tokens), ChartMethod.CREIGHTON, MethodOptions(yellowStamps = true), today = d(11))
        assertEquals(Stamp.YELLOW, r.day(d(3))?.stamp)
        assertEquals(FertilityPhase.EARLY_INFERTILE, r.day(d(3))?.phase)
        assertEquals(PeakMark.Peak, r.day(d(6))?.peakMark)
        assertEquals(Stamp.YELLOW_BABY, r.day(d(7))?.stamp)
    }

    @Test fun billingsPeakIsLastSlipperyDay() {
        val tokens = listOf("H", "M", "L", "0", "0", "2W", "6C", "10WL", "10DL", "6C", "0", "0", "0", "0")
        val r = ChartInterpreter.interpret(creightonCycle(tokens), ChartMethod.BILLINGS, today = d(14))
        assertEquals(d(9), r.peakDay)
        assertEquals(FertilityPhase.FERTILE, r.day(d(6))?.phase)
        assertEquals(d(13), r.lateInfertileStart)
    }

    // Sympto-thermal

    private fun stmCycle(temps: List<Double?>, mucus: List<String?>, bleedDays: Int = 4): CycleInput {
        val entries = (0 until maxOf(temps.size, mucus.size)).associate { i ->
            d(i + 1) to DayEntry(
                d(i + 1),
                bleeding = if (i < bleedDays) (if (i < 2) Bleeding.HEAVY else Bleeding.LIGHT) else null,
                temperatureCelsius = temps.getOrNull(i),
                mucus = mucus.getOrNull(i)?.let(::code),
            )
        }
        return CycleInput(day1, entries = entries)
    }

    private val lowTemps: List<Double?> = listOf(36.4, 36.3, 36.4, 36.3, 36.4, 36.3, 36.4, 36.3, 36.4, 36.3, 36.4, 36.3, 36.4, 36.4)
    private val highTemps: List<Double?> = listOf(36.6, 36.7, 36.7, 36.8, 36.7, 36.8, 36.7, 36.8)

    @Test fun sensiplanDoubleCheck() {
        val mucus = listOf(null, null, null, null, "0", "0", "2", "6C", "8C", "10KL", "10KL", "10KL", "6C", "0", "0", "0", "0", "0", "0", "0", "0", "0")
        val r = ChartInterpreter.interpret(stmCycle(lowTemps + highTemps, mucus), ChartMethod.SYMPTO_THERMAL, today = d(22))
        assertEquals(d(12), r.peakDay)
        assertEquals(d(15), r.firstHigherTempDay)
        assertEquals(d(17), r.thermalShiftConfirmedDay)
        assertEquals(36.4, r.coverline)
        assertEquals(d(18), r.lateInfertileStart)
        assertEquals(FertilityPhase.FERTILE, r.day(d(17))?.phase)
        assertEquals(FertilityPhase.LATE_INFERTILE, r.day(d(18))?.phase)
        assertTrue(r.day(d(5))?.phase in setOf(FertilityPhase.MENSES, FertilityPhase.EARLY_INFERTILE))
        assertEquals(FertilityPhase.FERTILE, r.day(d(6))?.phase)
    }

    @Test fun sensiplanNeedsFourthWhenThirdIsLow() {
        val r = ChartInterpreter.interpret(stmCycle(lowTemps + listOf(36.5, 36.5, 36.5, 36.5, 36.6), emptyList()), ChartMethod.SYMPTO_THERMAL, today = d(19))
        assertEquals(d(15), r.firstHigherTempDay)
        assertEquals(d(18), r.thermalShiftConfirmedDay)
    }

    @Test fun excludedTemperaturesAreSkipped() {
        val c = stmCycle(lowTemps + highTemps, emptyList())
        val disturbed = c.copy(entries = c.entries + (d(10) to c.entries.getValue(d(10)).copy(temperatureCelsius = 37.5, temperatureExcluded = true)))
        val r = ChartInterpreter.interpret(disturbed, ChartMethod.SYMPTO_THERMAL, today = d(22))
        assertEquals(d(15), r.firstHigherTempDay)
    }

    @Test fun minusEightRuleUsesHistory() {
        val history = List(12) { CycleSummary(length = 28, firstHigherTempDay = 15) }
        val r = ChartInterpreter.interpret(
            stmCycle(lowTemps, listOf(null, null, null, null, "0", "0", "0", "0", "0")),
            ChartMethod.SYMPTO_THERMAL, history = history, today = d(14),
        )
        assertEquals(FertilityPhase.EARLY_INFERTILE, r.day(d(7))?.phase)
        assertEquals(FertilityPhase.FERTILE, r.day(d(8))?.phase)
    }

    @Test fun cclRequiresPeakCrossCheck() {
        val mucus = listOf(null, null, null, null, "0", "0", "6C", "10KL", "10KL", "10KL", "10KL", "10KL", "10KL", "10KL", "10KL", "6C", "0", "0", "0", "0", "0", "0")
        val r = ChartInterpreter.interpret(stmCycle(lowTemps + highTemps, mucus), ChartMethod.COUPLE_TO_COUPLE, today = d(22))
        assertEquals(d(15), r.peakDay)
        assertEquals(d(19), r.lateInfertileStart)
    }

    // Marquette

    @Test fun marquetteMonitorRules() {
        val readings = listOf(null, null, null, null, null, MonitorReading.LOW, MonitorReading.LOW, MonitorReading.LOW, MonitorReading.LOW,
            MonitorReading.HIGH, MonitorReading.HIGH, MonitorReading.HIGH, MonitorReading.PEAK, MonitorReading.PEAK, MonitorReading.HIGH,
            MonitorReading.LOW, MonitorReading.LOW, MonitorReading.LOW, MonitorReading.LOW)
        val entries = readings.mapIndexed { i, m ->
            d(i + 1) to DayEntry(d(i + 1), monitor = m, bleeding = if (i < 4) Bleeding.MODERATE else null)
        }.toMap()
        val r = ChartInterpreter.interpret(CycleInput(day1, entries = entries), ChartMethod.MARQUETTE, today = d(19))
        assertTrue(r.day(d(5))?.phase in setOf(FertilityPhase.UNKNOWN, FertilityPhase.EARLY_INFERTILE))
        assertEquals(FertilityPhase.FERTILE, r.day(d(6))?.phase)
        assertEquals(d(14), r.peakDay)
        assertEquals(FertilityPhase.FERTILE, r.day(d(17))?.phase)
        assertEquals(FertilityPhase.LATE_INFERTILE, r.day(d(18))?.phase)
    }

    @Test fun marquetteHistoryMovesFertileStart() {
        val history = List(6) { CycleSummary(length = 30, monitorPeakDay = 16) }
        val entries = (0 until 12).associate { i ->
            d(i + 1) to DayEntry(d(i + 1), bleeding = if (i < 4) Bleeding.MODERATE else null, monitor = if (i >= 5) MonitorReading.LOW else null)
        }
        val r = ChartInterpreter.interpret(CycleInput(day1, entries = entries), ChartMethod.MARQUETTE, history = history, today = d(12))
        assertEquals(FertilityPhase.EARLY_INFERTILE, r.day(d(9))?.phase)
        assertEquals(FertilityPhase.FERTILE, r.day(d(10))?.phase)
    }

    @Test fun bostonCrossCheckNeedsAllSigns() {
        val mucus = listOf(null, null, null, null, "0", "0", "6C", "8C", "10KL", "10KL", "10KL", "10KL", "6C", "0", "0", "0", "0", "0", "0", "0", "0", "0")
        val c = stmCycle(lowTemps + highTemps, mucus)
        val withPeaks = c.copy(entries = c.entries +
            (d(11) to c.entries.getValue(d(11)).copy(monitor = MonitorReading.PEAK)) +
            (d(12) to c.entries.getValue(d(12)).copy(monitor = MonitorReading.PEAK)))
        val r = ChartInterpreter.interpret(withPeaks, ChartMethod.BOSTON_CROSS_CHECK, today = d(22))
        assertEquals(d(12), r.peakDay)
        assertEquals(d(17), r.thermalShiftConfirmedDay)
        assertEquals(d(18), r.lateInfertileStart)
    }

    // Cycles

    @Test fun buildsAndInfersCycles() {
        val entries = mutableMapOf<LocalDate, DayEntry>()
        for (n in listOf(1, 2, 3, 29, 30, 31)) entries[d(n)] = DayEntry(d(n), bleeding = Bleeding.HEAVY)
        entries[d(10)] = DayEntry(d(10), mucus = code("0"))
        val starts = CycleBuilder.inferStarts(entries.values.toList())
        assertEquals(listOf(d(1), d(29)), starts)
        val cycles = CycleBuilder.cycles(entries, starts)
        assertEquals(2, cycles.size)
        assertEquals(28, cycles[0].length)
        assertEquals(4, cycles[0].entries.size)
    }

    @Test fun interpretAllPassesHistory() {
        val entries = listOf(1, 2, 29, 30).associate { d(it) to DayEntry(d(it), bleeding = Bleeding.HEAVY) }
        val all = ChartInterpreter.interpretAll(entries, listOf(d(1), d(29)), ChartMethod.CREIGHTON, today = d(35))
        assertEquals(2, all.size)
        assertEquals(7, all[1].interpretation.days.size)
    }

    @Test fun mergedStartsTreatNearbyStartsAsOneCycle() {
        assertEquals(listOf(d(1), d(30), d(58)), CycleBuilder.mergedStarts(listOf(d(2), d(30)), listOf(d(1), d(31), d(58))))
    }

    // Interruptions (CycleInterruptionTests.swift)

    @Test fun positivePregnancyTestEndsTheCycle() {
        val entries = (1..30).associate { d(it) to DayEntry(d(it), mucus = code("0AD")) } +
            (d(31) to DayEntry(d(31), pregnancyTest = TestResult.POSITIVE))
        val cycle = CycleInput(d(1), d(400), entries)
        assertEquals(d(31), cycle.positivePregnancyTest)
        assertEquals(CycleInterruption.Kind.PREGNANCY, cycle.interruption?.kind)
        assertEquals(d(31), cycle.lastDay(d(500)))
        assertEquals(368, cycle.interruption?.gapDays)
        assertEquals("Positive pregnancy test · next cycle 369 days later", cycle.interruption?.label)
    }

    @Test fun longGapWithoutChartingEndsAtTheLastCharted() {
        val entries = mapOf(d(1) to DayEntry(d(1), bleeding = Bleeding.HEAVY), d(25) to DayEntry(d(25), mucus = code("0AD")))
        assertEquals(CycleInterruption.Kind.NOT_CHARTED, CycleInput(d(1), d(200), entries).interruption?.kind)
        assertEquals(d(25), CycleInput(d(1), d(200), entries).lastDay(d(300)))
        assertNull(CycleInput(d(1), d(60), entries).interruption)
    }

    @Test fun interruptedCyclesStayOutOfHistory() {
        val entries = mapOf(
            d(1) to DayEntry(d(1), bleeding = Bleeding.HEAVY),
            d(30) to DayEntry(d(30), pregnancyTest = TestResult.POSITIVE),
            d(400) to DayEntry(d(400), bleeding = Bleeding.HEAVY),
        )
        val all = ChartInterpreter.interpretAll(entries, listOf(d(1), d(400)), ChartMethod.CREIGHTON, today = d(410))
        assertEquals(2, all.size)
        assertEquals(30, all[0].interpretation.days.size)
    }

    // Day payloads and settings, as the Apple app writes them

    @Test fun readsTheApplePayload() {
        // JSONEncoder with sortedKeys, as DayEntry.jsonString() writes it.
        val payload = """{"bleeding":"L","date":"2026-03-12","intercourse":true,"markedPeak":false,""" +
            """"mucus":{"colors":["K"],"consistencies":[],"frequency":"x3","lubricative":true,"sensation":"wet","stretch":10},""" +
            """"temperatureCelsius":36.45,"temperatureExcluded":false,"temperatureMinutes":375,"lhStrip":"positive",""" +
            """"cervix":{"position":"high","opening":"partial"},"note":"Felt \"very\" clear"}"""
        val e = assertNotNull(DayEntry.fromJson(payload))
        assertEquals(LocalDate.of(2026, 3, 12), e.date)
        assertEquals(Bleeding.LIGHT, e.bleeding)
        assertEquals("10KL x3", e.mucus?.creightonCode)
        assertEquals(36.45, e.temperatureCelsius)
        assertEquals(375, e.temperatureMinutes)
        assertEquals(TestResult.POSITIVE, e.lhStrip)
        assertEquals(CervixOpening.PARTIAL, e.cervix?.opening)
        assertTrue(e.intercourse)
        assertEquals("Felt \"very\" clear", e.note)
        assertEquals(e, DayEntry.fromJson(e.toJson()))
        assertTrue(DayEntry.fromJson("""{"date":"2026-03-03"}""")!!.isEmpty)
        assertNull(DayEntry.fromJson("""{"date":"nope"}"""))
    }

    @Test fun methodOptionsLimitExtras() {
        val o = MethodOptions.fromJson("""{"yellowStamps":true,"extraBiomarkers":["cervix","monitor"]}""")
        assertTrue(o.yellowStamps)
        assertEquals(setOf(Biomarker.MUCUS, Biomarker.TEMPERATURE, Biomarker.CERVIX), o.biomarkers(ChartMethod.SYMPTO_THERMAL))
        assertEquals(setOf(Biomarker.MUCUS), o.biomarkers(ChartMethod.CREIGHTON))
        assertEquals(MethodOptions(), MethodOptions.fromJson(null))
        assertEquals(ChartMethod.COUPLE_TO_COUPLE, ChartMethod.fromRaw("coupleToCouple"))
        assertEquals(ChartMethod.CREIGHTON, ChartMethod.fromRaw(null))
    }

    @Test fun chartTitles() {
        assertEquals("Our NFP chart", ChartTitle.resolve("Our NFP chart", "Mary"))
        assertEquals("Mary's chart", ChartTitle.resolve("  ", "Mary"))
        assertEquals("Our chart", ChartTitle.resolve(null, null))
    }

    @Test fun notationMatchesTheAppleApp() {
        val e = DayEntry(d(1), bleeding = Bleeding.VERY_LIGHT, mucus = code("8C"), temperatureCelsius = 36.5, temperatureExcluded = true,
            monitor = MonitorReading.HIGH, lhStrip = TestResult.NEGATIVE)
        assertEquals("VL 8C", Notation.mucus(e, ChartMethod.CREIGHTON))
        assertEquals("VL S", Notation.mucus(e, ChartMethod.SYMPTO_THERMAL))
        assertEquals("VL dry, creamy, cloudy", Notation.mucus(e, ChartMethod.BILLINGS))
        assertEquals("(97.7)", Notation.temperature(e, TemperatureUnit.FAHRENHEIT))
        assertEquals("H LH−", Notation.hormones(e))
        assertEquals("LH−", Notation.hormones(e, includeMonitor = false))
    }
}
