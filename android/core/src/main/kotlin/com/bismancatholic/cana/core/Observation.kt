package com.bismancatholic.cana.core

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import java.time.LocalDate
import java.util.Locale

/*
 * The day's observations, ported from CanaKit/Observation.swift. The JSON names and values match the
 * Swift Codable types exactly, because each day is stored in iCloud as that JSON (CDDay.payload).
 */

/** Bleeding, using the letters Creighton charts use (H, M, L, VL, B). */
@Serializable
enum class Bleeding(val code: String, val label: String) {
    @SerialName("H") HEAVY("H", "Heavy"),
    @SerialName("M") MODERATE("M", "Moderate"),
    @SerialName("L") LIGHT("L", "Light"),
    @SerialName("VL") VERY_LIGHT("VL", "Very light"),
    @SerialName("B") BROWN("B", "Brown / spotting");

    /** Heavy or moderate flow, the kind that usually marks a new cycle. */
    val isTrueMenses: Boolean get() = this == HEAVY || this == MODERATE

    companion object {
        fun fromCode(code: String): Bleeding? = entries.firstOrNull { it.code == code }
    }
}

/** What she feels at the vulva when wiping. */
@Serializable
enum class Sensation(val label: String, val creightonCode: String) {
    @SerialName("dry") DRY("Dry", "0"),
    @SerialName("damp") DAMP("Damp", "2"),
    @SerialName("wet") WET("Wet", "2W"),
    @SerialName("shiny") SHINY("Shiny", "4"),
}

/** How far the mucus stretches. The values are the Creighton numbers, stored as numbers. */
@Serializable(with = StretchSerializer::class)
enum class Stretch(val value: Int, val label: String) {
    NONE(0, "None"),
    STICKY(6, "Sticky (¼″)"),
    TACKY(8, "Tacky (½–¾″)"),
    STRETCHY(10, "Stretchy (1″+)"),
}

object StretchSerializer : KSerializer<Stretch> {
    override val descriptor = PrimitiveSerialDescriptor("Stretch", PrimitiveKind.INT)
    override fun serialize(encoder: Encoder, value: Stretch) = encoder.encodeInt(value.value)
    override fun deserialize(decoder: Decoder): Stretch {
        val value = decoder.decodeInt()
        return Stretch.entries.firstOrNull { it.value == value } ?: throw SerializationException("Bad stretch $value")
    }
}

@Serializable
enum class MucusColor(val code: String, val label: String) {
    @SerialName("B") BROWN("B", "Brown"),
    @SerialName("C") CLOUDY("C", "Cloudy"),
    @SerialName("C/K") CLOUDY_CLEAR("C/K", "Cloudy/clear"),
    @SerialName("K") CLEAR("K", "Clear"),
    @SerialName("R") RED("R", "Red"),
    @SerialName("Y") YELLOW("Y", "Yellow"),
}

@Serializable
enum class MucusConsistency(val label: String) {
    @SerialName("G") GUMMY("Gummy"),
    @SerialName("P") PASTY("Pasty"),
}

@Serializable
enum class ObservationFrequency(val code: String, val label: String) {
    @SerialName("x1") ONCE("x1", "Once"),
    @SerialName("x2") TWICE("x2", "Twice"),
    @SerialName("x3") THREE_TIMES("x3", "Three times"),
    @SerialName("AD") ALL_DAY("AD", "All day"),
}

/** Mucus quality on one scale shared by every mucus method, from driest to most fertile. */
enum class MucusQuality(val symptoThermalSymbol: String) {
    /** Dry, nothing seen. */
    DRY("d"),
    /** Nothing felt or seen, or damp. */
    NOTHING("∅"),
    /** Moist, wet or shiny feeling with no mucus seen. */
    MOIST("m"),
    /** Thick, sticky, creamy or cloudy mucus (Sensiplan "S"). */
    LESS_FERTILE("S"),
    /** Clear, stretchy or slippery/lubricative (Sensiplan "S+", Creighton peak-type). */
    MOST_FERTILE("S+"),
}

/**
 * One day's mucus observation (the most fertile sign seen that day). Creighton codes, Billings
 * descriptions and sympto-thermal symbols are all derived from it.
 */
@Serializable
data class MucusObservation(
    val sensation: Sensation = Sensation.DRY,
    val lubricative: Boolean = false,
    val stretch: Stretch = Stretch.NONE,
    val colors: Set<MucusColor> = emptySet(),
    val consistencies: Set<MucusConsistency> = emptySet(),
    val frequency: ObservationFrequency? = null,
) {
    /** Mucus is present (anything Creighton charts as 6 or higher, or lubricative). */
    val hasMucus: Boolean get() = stretch != Stretch.NONE || lubricative

    /** Creighton's peak-type mucus: clear, stretchy (10) or lubricative. */
    val isPeakType: Boolean
        get() {
            if (lubricative) return true
            if (stretch == Stretch.NONE) return false
            return stretch == Stretch.STRETCHY || MucusColor.CLEAR in colors || MucusColor.CLOUDY_CLEAR in colors
        }

    val quality: MucusQuality
        get() {
            if (isPeakType) return MucusQuality.MOST_FERTILE
            if (stretch == Stretch.NONE && sensation == Sensation.WET) return MucusQuality.MOIST
            if (hasMucus) return MucusQuality.LESS_FERTILE
            return when (sensation) {
                Sensation.DRY -> MucusQuality.DRY
                Sensation.DAMP -> MucusQuality.NOTHING
                Sensation.WET, Sensation.SHINY -> MucusQuality.MOIST
            }
        }

    /** Creighton notation, such as `10KL x3`, `8C` or `0 AD`. */
    val creightonCode: String
        get() {
            var code = when {
                stretch != Stretch.NONE -> stretch.value.toString()
                lubricative -> when (sensation) {
                    Sensation.WET -> "10WL"
                    Sensation.SHINY -> "10SL"
                    Sensation.DRY, Sensation.DAMP -> "10DL"
                }
                else -> sensation.creightonCode
            }
            if (stretch != Stretch.NONE) {
                // Modifiers in Creighton's alphabetical order.
                if (MucusColor.BROWN in colors) code += "B"
                if (MucusColor.CLOUDY_CLEAR in colors) code += "C/K" else if (MucusColor.CLOUDY in colors) code += "C"
                if (MucusConsistency.GUMMY in consistencies) code += "G"
                if (MucusColor.CLEAR in colors && MucusColor.CLOUDY_CLEAR !in colors) code += "K"
                if (lubricative) code += "L"
                if (MucusConsistency.PASTY in consistencies) code += "P"
                if (MucusColor.RED in colors) code += "R"
                if (MucusColor.YELLOW in colors) code += "Y"
            }
            frequency?.let { code += " " + it.code }
            return code
        }

    /** Short description for Billings charts. */
    val billingsDescription: String
        get() {
            val parts = mutableListOf(if (lubricative) "slippery" else sensation.label.lowercase(Locale.ROOT))
            when (stretch) {
                Stretch.NONE -> {}
                Stretch.STICKY -> parts += "sticky"
                Stretch.TACKY -> parts += "creamy"
                Stretch.STRETCHY -> parts += "stretchy"
            }
            if (MucusColor.CLEAR in colors) parts += "clear"
            if (MucusColor.CLOUDY in colors) parts += "cloudy"
            return parts.joinToString(", ")
        }

    companion object {
        /** Parses Creighton notation such as `10KL`, `8C x2`, `2W` or `10DL AD`; null when it isn't one. */
        fun fromCreighton(raw: String): MucusObservation? {
            var s = raw.uppercase(Locale.ROOT).replace(" ", "")
            if (s.isEmpty()) return null
            var frequency: ObservationFrequency? = null
            for ((suffix, f) in listOf("X1" to ObservationFrequency.ONCE, "X2" to ObservationFrequency.TWICE,
                "X3" to ObservationFrequency.THREE_TIMES, "AD" to ObservationFrequency.ALL_DAY)) {
                if (s.endsWith(suffix)) {
                    frequency = f
                    s = s.dropLast(2)
                    break
                }
            }
            val bases: List<Pair<String, (MucusObservation) -> MucusObservation>> = listOf(
                "10WL" to { it.copy(sensation = Sensation.WET, lubricative = true) },
                "10SL" to { it.copy(sensation = Sensation.SHINY, lubricative = true) },
                "10DL" to { it.copy(sensation = Sensation.DAMP, lubricative = true) },
                "10" to { it.copy(stretch = Stretch.STRETCHY) },
                "2W" to { it.copy(sensation = Sensation.WET) },
                "8" to { it.copy(stretch = Stretch.TACKY) },
                "6" to { it.copy(stretch = Stretch.STICKY) },
                "4" to { it.copy(sensation = Sensation.SHINY) },
                "2" to { it.copy(sensation = Sensation.DAMP) },
                "0" to { it.copy(sensation = Sensation.DRY) },
            )
            val base = bases.firstOrNull { s.startsWith(it.first) } ?: return null
            var obs = base.second(MucusObservation(frequency = frequency))
            var rest = s.drop(base.first.length)
            val colors = obs.colors.toMutableSet()
            val consistencies = obs.consistencies.toMutableSet()
            var lubricative = obs.lubricative
            while (rest.isNotEmpty()) {
                if (rest.startsWith("C/K")) {
                    colors += MucusColor.CLOUDY_CLEAR
                    rest = rest.drop(3)
                    continue
                }
                when (rest[0]) {
                    'B' -> colors += MucusColor.BROWN
                    'C' -> colors += MucusColor.CLOUDY
                    'K' -> colors += MucusColor.CLEAR
                    'R' -> colors += MucusColor.RED
                    'Y' -> colors += MucusColor.YELLOW
                    'G' -> consistencies += MucusConsistency.GUMMY
                    'P' -> consistencies += MucusConsistency.PASTY
                    'L' -> lubricative = true
                    else -> return null
                }
                rest = rest.drop(1)
            }
            obs = obs.copy(colors = colors, consistencies = consistencies, lubricative = lubricative)
            // Color letters only make sense on mucus codes (6/8/10).
            if (obs.stretch == Stretch.NONE && obs.colors.isNotEmpty() && !obs.lubricative) return null
            return obs
        }
    }
}

/** Fertility monitor reading (Clearblue-style Low / High / Peak). */
@Serializable
enum class MonitorReading(val label: String) {
    @SerialName("low") LOW("Low"),
    @SerialName("high") HIGH("High"),
    @SerialName("peak") PEAK("Peak");

    val letter: String get() = label.take(1)
}

@Serializable
enum class TestResult(val label: String) {
    @SerialName("negative") NEGATIVE("Negative"),
    @SerialName("positive") POSITIVE("Positive"),
}

@Serializable
enum class CervixPosition(val label: String) {
    @SerialName("low") LOW("Low"),
    @SerialName("medium") MEDIUM("Medium"),
    @SerialName("high") HIGH("High"),
}

@Serializable
enum class CervixFirmness(val label: String) {
    @SerialName("firm") FIRM("Firm"),
    @SerialName("medium") MEDIUM("Medium"),
    @SerialName("soft") SOFT("Soft"),
}

@Serializable
enum class CervixOpening(val label: String) {
    @SerialName("closed") CLOSED("Closed"),
    @SerialName("partial") PARTIAL("Partly open"),
    @SerialName("open") OPEN("Open"),
}

@Serializable
data class CervixObservation(
    val position: CervixPosition? = null,
    val firmness: CervixFirmness? = null,
    val opening: CervixOpening? = null,
) {
    val isEmpty: Boolean get() = position == null && firmness == null && opening == null
}

@Serializable
enum class TemperatureUnit(val symbol: String) {
    @SerialName("fahrenheit") FAHRENHEIT("°F"),
    @SerialName("celsius") CELSIUS("°C");

    fun fromCelsius(c: Double): Double = if (this == FAHRENHEIT) c * 9 / 5 + 32 else c

    fun toCelsius(value: Double): Double = if (this == FAHRENHEIT) (value - 32) * 5 / 9 else value

    /**
     * A typed temperature in Celsius, as the Apple app reads its temperature field: in this unit, or
     * in the other one when that's the only way it's a body temperature. Null when it isn't one.
     */
    fun parseCelsius(text: String): Double? {
        val value = text.replace(",", ".").trim().toDoubleOrNull() ?: return null
        val celsius = toCelsius(value)
        return if (celsius in 34.0..43.0) celsius else celsiusFromAmbiguous(value)
    }

    fun format(celsius: Double): String =
        String.format(Locale.US, if (this == FAHRENHEIT) "%.1f" else "%.2f", fromCelsius(celsius))

    companion object {
        /** The chart's unit as the Apple app stores it (CDChart.temperatureUnitRaw); Fahrenheit when unknown. */
        fun fromRaw(raw: String?): TemperatureUnit = if (raw == "celsius") CELSIUS else FAHRENHEIT

        fun celsiusFromAmbiguous(value: Double): Double? = when (value) {
            in 34.0..43.0 -> value
            in 93.0..109.0 -> (value - 32) * 5 / 9
            else -> null
        }
    }
}

/** Everything charted for one day. */
@Serializable
data class DayEntry(
    @Serializable(with = ChartDateSerializer::class) val date: LocalDate,
    val bleeding: Bleeding? = null,
    /** `null` means no mucus observation was recorded (not the same as dry). */
    val mucus: MucusObservation? = null,
    val temperatureCelsius: Double? = null,
    /** Minutes after midnight the temperature was taken. */
    val temperatureMinutes: Int? = null,
    /** Disturbed reading (illness, late, poor sleep) left out of the rules. */
    val temperatureExcluded: Boolean = false,
    val monitor: MonitorReading? = null,
    val lhStrip: TestResult? = null,
    val pdgStrip: TestResult? = null,
    val lhLevel: Double? = null,
    val e3gLevel: Double? = null,
    val pdgLevel: Double? = null,
    val cervix: CervixObservation? = null,
    val intercourse: Boolean = false,
    /** The couple or their instructor marked this as the Peak day. */
    val markedPeak: Boolean = false,
    /** A positive home pregnancy test ends the cycle on this day. */
    val pregnancyTest: TestResult? = null,
    val note: String? = null,
) {
    /** Temperature usable by the rules (recorded and not excluded). */
    val usableTemperature: Double? get() = if (temperatureExcluded) null else temperatureCelsius

    val isEmpty: Boolean
        get() = bleeding == null && mucus == null && temperatureCelsius == null && monitor == null &&
            lhStrip == null && pdgStrip == null && lhLevel == null && e3gLevel == null && pdgLevel == null &&
            (cervix?.isEmpty ?: true) && !intercourse && !markedPeak && pregnancyTest == null && note.isNullOrBlank()

    /**
     * The day as the Apple app writes it into CDDay.payload: every key the Swift encoder writes, with
     * unset optional values left out, keys sorted. The Apple app needs every part of a mucus
     * observation (sensation, lubricative, stretch, colors, consistencies), so values equal to their
     * defaults are written too, unlike kotlinx's default.
     */
    fun toJson(): String = sortKeys(appleJson.encodeToJsonElement(serializer(), this)).toString()

    companion object {
        private val json = Json { ignoreUnknownKeys = true }
        private val appleJson = Json { encodeDefaults = true; explicitNulls = false }

        private fun sortKeys(element: JsonElement): JsonElement = when (element) {
            is JsonObject -> JsonObject(element.toSortedMap().mapValues { sortKeys(it.value) })
            // Sets have no order; sort them so the same day always writes the same payload.
            is JsonArray -> JsonArray(element.map(::sortKeys).sortedBy { it.toString() })
            else -> element
        }

        /** Reads a day's payload; null when it can't be read, as the Apple app treats it. */
        fun fromJson(text: String): DayEntry? = runCatching { json.decodeFromString(serializer(), text) }.getOrNull()
    }
}
