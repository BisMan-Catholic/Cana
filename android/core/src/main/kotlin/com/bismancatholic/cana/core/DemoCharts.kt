package com.bismancatholic.cana.core

import java.time.LocalDate
import java.time.ZoneId as TimeZone

/**
 * Made-up charts for the Google Play screenshots: the same couple and cycles as the Apple app's App
 * Store screenshots (App/Shared/ScreenshotMode.swift), so both stores show the same chart. Nothing
 * here comes from or goes to iCloud.
 */
object DemoCharts {
    const val WIFE_RECORD = "_demoWife"
    private const val HUSBAND_RECORD = "_demoHusband"
    private val zone = ZoneId("com.apple.coredata.cloudkit.zone", null)

    /** The methods the screenshots show, in the order the charts are listed. */
    val methods = listOf(ChartMethod.CREIGHTON, ChartMethod.SYMPTO_THERMAL)

    /** Two charts (Creighton and Sympto-Thermal), each with two finished cycles and a current one on cycle day 18. */
    fun snapshot(today: LocalDate = LocalDate.now(), timeZone: TimeZone = TimeZone.systemDefault()): CloudSnapshot =
        CloudSnapshot(WIFE_RECORD, methods.mapIndexed { index, method -> chart(method, index, today, timeZone) })

    /** The current cycle's first day: today is its day 18. */
    fun currentStart(today: LocalDate): LocalDate = today.minusDays(17)

    private fun chart(method: ChartMethod, index: Int, today: LocalDate, timeZone: TimeZone): ChartData {
        val extras = when {
            method == ChartMethod.MARQUETTE -> setOf(Biomarker.MUCUS, Biomarker.TEMPERATURE)
            method.usesStamps -> setOf(Biomarker.TEMPERATURE)
            else -> emptySet()
        }
        val info = ChartInfo(
            recordName = "demo-${method.raw}",
            database = CloudDatabase.PRIVATE,
            zone = zone,
            id = "demo-${method.raw}",
            name = null,
            wifeName = "Mary",
            husbandName = "John",
            wifeRecordName = WIFE_RECORD,
            husbandRecordName = HUSBAND_RECORD,
            isSolo = false,
            method = method,
            options = MethodOptions(extraBiomarkers = extras),
            unit = TemperatureUnit.FAHRENHEIT,
            createdAtMillis = index.toLong(),
        )
        val current = currentStart(today)
        val starts = listOf(current.minusDays(58), current.minusDays(30), current)
        val lengths = listOf(28, 30, 18)
        val entries = mutableMapOf<LocalDate, DayEntry>()
        for ((start, length) in starts.zip(lengths)) {
            for (i in 0 until length) {
                val date = start.plusDays(i.toLong())
                val code = CODES.getOrElse(i) { "0" }
                val fahrenheit = if (i < 14) LOW[i] else HIGH.getOrElse(i - 14) { 98.1 }
                val bleeding = Bleeding.fromCode(code)
                entries[date] = DayEntry(
                    date = date,
                    bleeding = bleeding,
                    mucus = if (bleeding == null) MucusObservation.fromCreighton(code) else null,
                    temperatureCelsius = TemperatureUnit.FAHRENHEIT.toCelsius(fahrenheit),
                    temperatureMinutes = 6 * 60 + 10,
                    monitor = monitor(i + 1),
                    intercourse = i + 1 in INTERCOURSE_DAYS,
                    note = if (i == 12 && start == current) "Slippery most of the afternoon" else null,
                )
            }
        }
        val lastCharted = today.atTime(6, 12).atZone(timeZone).toInstant().toEpochMilli()
        return ChartData(info, entries, starts, lastCharted)
    }

    private fun monitor(cycleDay: Int): MonitorReading? = when (cycleDay) {
        in 6..9 -> MonitorReading.LOW
        in 10..12 -> MonitorReading.HIGH
        13, 14 -> MonitorReading.PEAK
        15 -> MonitorReading.HIGH
        in 16..20 -> MonitorReading.LOW
        else -> null
    }

    /** A 28-day cycle with Peak on day 14; longer cycles add dry days at the end. */
    private val CODES = listOf(
        "H", "H", "M", "L", "VL", "0", "0", "0", "6C", "8C", "10C", "10KL", "10KL x3", "10KL",
        "6C", "0", "0", "0", "0", "0", "2", "0", "0", "0", "0", "0", "0", "0",
    )
    private val LOW = listOf(97.4, 97.3, 97.5, 97.3, 97.4, 97.2, 97.4, 97.3, 97.5, 97.3, 97.4, 97.3, 97.4, 97.3)
    private val HIGH = listOf(97.8, 98.0, 98.1, 98.2, 98.1, 98.3, 98.2, 98.2, 98.3, 98.1, 98.2, 98.2, 98.0, 97.9)
    private val INTERCOURSE_DAYS = setOf(7, 17, 20, 23)
}
