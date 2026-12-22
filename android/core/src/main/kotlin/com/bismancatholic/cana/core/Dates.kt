package com.bismancatholic.cana.core

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/*
 * A chart day is a calendar day with no time or time zone (CanaKit's LocalDate), so an entry never
 * moves to another day when the phone changes time zone. java.time.LocalDate is exactly that.
 */

/** Parses `yyyy-MM-dd` the way CanaKit does: three numbers, a real month and day, a year after 1900. */
fun parseChartDate(text: String): LocalDate? {
    val parts = text.trim().split("-")
    if (parts.size != 3) return null
    val y = parts[0].toIntOrNull() ?: return null
    val m = parts[1].toIntOrNull() ?: return null
    val d = parts[2].toIntOrNull() ?: return null
    if (m !in 1..12 || d !in 1..31 || y <= 1900) return null
    return runCatching { LocalDate.of(y, m, d) }.getOrNull()
}

/** Days from this day to [other], positive when [other] is later. */
fun LocalDate.daysTo(other: LocalDate): Int = ChronoUnit.DAYS.between(this, other).toInt()

/** "3/14", as the Apple app labels a chart column. */
val LocalDate.shortLabel: String get() = "$monthValue/$dayOfMonth"

/** Encodes a chart day as `yyyy-MM-dd`, the format the Apple app writes into each day's payload. */
object ChartDateSerializer : KSerializer<LocalDate> {
    override val descriptor = PrimitiveSerialDescriptor("ChartDate", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: LocalDate) = encoder.encodeString(value.toString())

    override fun deserialize(decoder: Decoder): LocalDate {
        val text = decoder.decodeString()
        return parseChartDate(text) ?: throw SerializationException("Bad date $text")
    }
}
