package com.bismancatholic.cana.core

/** What a chart is called (CanaKit/ChartTitle.swift): its own name, else "Mary's chart" or "Our chart". */
object ChartTitle {
    const val MAX_LENGTH = 60

    fun resolve(name: String?, wifeName: String?): String = clean(name) ?: defaultTitle(wifeName)

    fun defaultTitle(wifeName: String?): String = clean(wifeName)?.let { "$it's chart" } ?: "Our chart"

    fun clean(name: String?): String? {
        val trimmed = name?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        return trimmed.take(MAX_LENGTH).trim()
    }
}

/** The text under each stamp, the same as the Apple app's Notation. */
object Notation {
    fun mucus(entry: DayEntry?, method: ChartMethod): String {
        entry ?: return ""
        val parts = mutableListOf<String>()
        entry.bleeding?.let { parts += it.code }
        entry.mucus?.let { m ->
            parts += when (method) {
                ChartMethod.CREIGHTON, ChartMethod.MARQUETTE, ChartMethod.BOSTON_CROSS_CHECK -> m.creightonCode
                ChartMethod.BILLINGS -> m.billingsDescription
                ChartMethod.COUPLE_TO_COUPLE, ChartMethod.SYMPTO_THERMAL -> m.quality.symptoThermalSymbol
            }
        }
        return parts.joinToString(" ")
    }

    fun temperature(entry: DayEntry?, unit: TemperatureUnit): String {
        val c = entry?.temperatureCelsius ?: return ""
        val text = unit.format(c)
        return if (entry.temperatureExcluded) "($text)" else text
    }

    fun hormones(entry: DayEntry?, includeMonitor: Boolean = true): String {
        entry ?: return ""
        val parts = mutableListOf<String>()
        if (includeMonitor) entry.monitor?.let { parts += it.letter }
        entry.lhStrip?.let { parts += if (it == TestResult.POSITIVE) "LH+" else "LH−" }
        entry.pdgStrip?.let { parts += if (it == TestResult.POSITIVE) "PdG+" else "PdG−" }
        entry.pregnancyTest?.let { parts += if (it == TestResult.POSITIVE) "Preg+" else "Preg−" }
        return parts.joinToString(" ")
    }
}
