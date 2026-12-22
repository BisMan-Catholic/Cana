package com.bismancatholic.cana.core

import kotlinx.serialization.json.JsonPrimitive
import java.time.LocalDate

/*
 * Reads (and, in builds allowed to, writes) Cana's charts in iCloud. The Apple app syncs with Core Data's CloudKit mirroring, so each
 * Core Data object is a CloudKit record: entity CDDay is record type CD_CDDay, attribute payload is
 * field CD_payload, and a to-one relationship (a day's chart) is a field holding the related
 * record's name. See "Reading CloudKit Records for Core Data" in Apple's documentation.
 */

/** The record types and fields the Apple app's Core Data model (Cana.xcdatamodeld) syncs. */
object CanaSchema {
    const val CHART = "CD_CDChart"
    const val DAY = "CD_CDDay"
    const val CYCLE = "CD_CDCycle"
    val readTypes = listOf(CHART, DAY, CYCLE)

    const val CHART_LINK = "CD_chart"
    /** Core Data's own field naming the entity a record belongs to. Every mirrored record has it. */
    const val ENTITY_NAME = "CD_entityName"
}

/** The Apple app's ChartRole raw values, which it writes into CDDay.updatedByRole. */
enum class ChartRole(val label: String, val raw: String) { WIFE("Wife", "wife"), HUSBAND("Husband", "husband") }

data class ChartInfo(
    val recordName: String,
    val database: CloudDatabase,
    val zone: ZoneId,
    /** CDChart.id, the identifier the Apple app uses to remember the chart it shows. */
    val id: String?,
    val name: String?,
    val wifeName: String?,
    val husbandName: String?,
    val wifeRecordName: String?,
    val husbandRecordName: String?,
    val isSolo: Boolean,
    val method: ChartMethod,
    val options: MethodOptions,
    val unit: TemperatureUnit,
    val createdAtMillis: Long?,
) {
    val title: String get() = ChartTitle.resolve(name, wifeName)

    /** True when another account shared this chart with the signed-in one. */
    val isSharedWithMe: Boolean get() = database == CloudDatabase.SHARED

    fun role(userRecordName: String?): ChartRole? = when {
        userRecordName == null -> null
        wifeRecordName == userRecordName -> ChartRole.WIFE
        husbandRecordName == userRecordName -> ChartRole.HUSBAND
        else -> null
    }
}

/** One chart and everything charted on it. */
data class ChartData(
    val info: ChartInfo,
    val entries: Map<LocalDate, DayEntry>,
    val cycleStarts: List<LocalDate>,
    /** When a day on this chart was last changed (milliseconds since 1970). */
    val lastUpdatedMillis: Long?,
    /** The CDDay records behind each date, newest first (both spouses can create the same day offline). */
    val dayRecords: Map<LocalDate, List<CloudRecord>> = emptyMap(),
    /** The CDCycle records starting a cycle on each date. */
    val cycleRecords: Map<LocalDate, List<CloudRecord>> = emptyMap(),
    /** One record of each type in the chart's zone, as the Apple app wrote it, to copy field types from. */
    val examples: Map<String, CloudRecord> = emptyMap(),
) {
    fun interpret(today: LocalDate = LocalDate.now()): List<ChartInterpreter.InterpretedCycle> =
        ChartInterpreter.interpretAll(entries, cycleStarts, info.method, info.options, today)
}

data class CloudSnapshot(val userRecordName: String, val charts: List<ChartData>) {
    /** The chart to show: the one picked before, else this account's own, else one shared with it, else the first. */
    fun pick(savedChartId: String?): ChartData? =
        charts.firstOrNull { savedChartId != null && it.info.recordKey == savedChartId }
            ?: charts.firstOrNull { it.info.role(userRecordName) != null }
            ?: charts.firstOrNull { it.info.isSharedWithMe }
            ?: charts.firstOrNull()
}

/** A key that tells charts apart even when two share an id: the chart's own id, else its record name. */
val ChartInfo.recordKey: String get() = id ?: recordName

object CanaRecords {
    /**
     * Builds the charts in one zone from its records. Days and cycles belong to the chart their
     * CD_chart field names. When both spouses created the same day offline, the newer one wins,
     * as in the Apple app.
     */
    fun charts(database: CloudDatabase, zone: ZoneId, records: List<CloudRecord>): List<ChartData> {
        val byType = records.groupBy { it.recordType }
        val days = byType[CanaSchema.DAY].orEmpty().groupBy { it.linkedRecordName(CanaSchema.CHART_LINK) }
        val cycles = byType[CanaSchema.CYCLE].orEmpty().groupBy { it.linkedRecordName(CanaSchema.CHART_LINK) }
        val examples = byType.mapValues { (_, list) -> list.first() }
        return byType[CanaSchema.CHART].orEmpty().map { r ->
            val info = ChartInfo(
                recordName = r.recordName,
                database = database,
                zone = zone,
                id = r.string("CD_id"),
                name = r.string("CD_name"),
                wifeName = r.string("CD_wifeName"),
                husbandName = r.string("CD_husbandName"),
                wifeRecordName = r.string("CD_wifeRecordName"),
                husbandRecordName = r.string("CD_husbandRecordName"),
                isSolo = r.bool("CD_isSolo") ?: false,
                method = ChartMethod.fromRaw(r.string("CD_methodRaw")),
                options = MethodOptions.fromJson(r.string("CD_optionsJSON")),
                unit = TemperatureUnit.fromRaw(r.string("CD_temperatureUnitRaw")),
                createdAtMillis = r.timestamp("CD_createdAt"),
            )
            val dayRecords = days[r.recordName].orEmpty()
            val byDate = dayRecords
                .mapNotNull { d -> parseChartDate(d.string("CD_dateRaw") ?: "")?.let { it to d } }
                .groupBy({ it.first }, { it.second })
                .mapValues { (_, list) -> list.sortedByDescending { it.timestamp("CD_updatedAt") ?: Long.MIN_VALUE } }
            val entries = byDate
                .mapNotNull { (date, list) ->
                    val entry = list.first().string("CD_payload")?.let(DayEntry::fromJson) ?: return@mapNotNull null
                    date to entry.copy(date = date)
                }
                .toMap()
            val cycleByDate = cycles[r.recordName].orEmpty()
                .mapNotNull { c -> parseChartDate(c.string("CD_startDateRaw") ?: "")?.let { it to c } }
                .groupBy({ it.first }, { it.second })
            ChartData(
                info, entries, cycleByDate.keys.sorted(), dayRecords.mapNotNull { it.timestamp("CD_updatedAt") }.maxOrNull(),
                dayRecords = byDate, cycleRecords = cycleByDate, examples = examples,
            )
        }
    }
}

/** Loads every chart the signed-in account can see: its own and those its spouse shared with it. */
class CanaCloud(private val client: CloudKitClient) {
    suspend fun load(): CloudSnapshot {
        val me = client.currentUserRecordName()
        val charts = mutableListOf<ChartData>()
        for (database in CloudDatabase.entries) {
            for (zone in client.zones(database)) {
                val records = client.records(database, zone, CanaSchema.readTypes).map { resolveLargePayload(it) }
                charts += CanaRecords.charts(database, zone, records)
            }
        }
        charts.sortBy { it.info.createdAtMillis ?: Long.MAX_VALUE }
        return CloudSnapshot(me, charts)
    }

    /**
     * Saves one day the way the Apple app's ChartSession.save does: an empty day deletes the day's
     * record, otherwise the record is updated (or created), and the cycle start on that date is added
     * or removed to match [startsCycle]. Fails with [CloudError.Server] CONFLICT when someone changed
     * the day or its cycle start since the chart was loaded.
     */
    suspend fun saveDay(chart: ChartData, entry: DayEntry, startsCycle: Boolean, role: ChartRole?) {
        val operations = CanaWrites.planSave(chart, entry, startsCycle, role, System.currentTimeMillis())
        client.modify(chart.info.database, chart.info.zone, operations)
    }

    /** Core Data moves a value over the record size limit into an asset field; fetch it back. */
    private suspend fun resolveLargePayload(record: CloudRecord): CloudRecord {
        if (record.recordType != CanaSchema.DAY || !record.string("CD_payload").isNullOrEmpty()) return record
        val url = record.assetUrl("CD_payload_ckAsset") ?: return record
        val text = client.download(url)
        val fields = record.fields + ("CD_payload" to kotlinx.serialization.json.buildJsonObject {
            put("value", kotlinx.serialization.json.JsonPrimitive(text))
        })
        return record.copy(fields = fields)
    }
}

/** A day the Android app can't change safely; the message says why. */
class CannotEditDay(message: String) : Exception(message)

/** Would a new cycle likely start on this day? The Apple app turns on "First day of a new cycle" when so. */
fun ChartData.suggestsNewCycle(entry: DayEntry): Boolean {
    val cycles = CycleBuilder.cycles(entries, cycleStarts)
    if (cycles.isEmpty()) return entry.bleeding?.isTrueMenses == true
    val current = cycles.lastOrNull { it.start <= entry.date }
    return CycleBuilder.looksLikeNewCycle(entry.bleeding, entry.date, current?.start, entries)
}

/*
 * Turning a saved day into CloudKit changes that Core Data's mirroring imports as if the Apple app
 * had made them. A record Core Data can't read could stop sync on every device, so these follow the
 * Core Data model (Cana.xcdatamodeld) field by field:
 *
 *  CD_CDDay:   CD_entityName "CDDay", CD_id (UUID as a string), CD_dateRaw, CD_payload (DayEntry
 *              JSON), CD_revision (Integer 64), CD_updatedAt (Date), CD_updatedByRole, CD_chart
 *              (the chart's record name).
 *  CD_CDCycle: CD_entityName "CDCycle", CD_id, CD_createdAt, CD_startDateRaw, CD_chart.
 *
 * Where the zone already holds a record of the same type written by the Apple app, its field types
 * are copied, so a new record always looks like the ones Core Data wrote. Changes to existing
 * records send only the fields that change, with the record's change tag, so a change made on
 * another device since the chart loaded is never overwritten.
 */
object CanaWrites {
    const val DAY_ENTITY = "CDDay"
    const val CYCLE_ENTITY = "CDCycle"

    fun planSave(
        chart: ChartData,
        entry: DayEntry,
        startsCycle: Boolean,
        role: ChartRole?,
        nowMillis: Long,
        newRecordName: () -> String = { java.util.UUID.randomUUID().toString().uppercase() },
        newId: () -> String = { java.util.UUID.randomUUID().toString().uppercase() },
    ): List<RecordOperation> {
        val date = entry.date
        val key = date.toString()
        val ops = mutableListOf<RecordOperation>()
        val existing = chart.dayRecords[date].orEmpty()
        val dayExample = chart.examples[CanaSchema.DAY]

        if (entry.isEmpty) {
            existing.forEach { ops += RecordOperation.Delete(it.recordName, tag(it)) }
        } else {
            val payload = entry.copy(date = date).toJson()
            val newest = existing.firstOrNull()
            if (newest != null) {
                // Core Data moved this day's payload into an asset (it was too large for the record).
                // Writing the text back beside it could leave Core Data two values to choose from.
                if (newest.assetUrl("CD_payload_ckAsset") != null) {
                    throw CannotEditDay("This day was saved in a form the Android app can't change yet. Change it in Cana on your iPhone, iPad or Mac.")
                }
                val fields = linkedMapOf(
                    "CD_payload" to typed(newest, "CD_payload", CloudValue.string(payload)),
                    "CD_revision" to typed(newest, "CD_revision", CloudValue.int64((newest.long("CD_revision") ?: 0) + 1)),
                    "CD_updatedAt" to typed(newest, "CD_updatedAt", CloudValue.timestamp(nowMillis)),
                )
                role?.let { fields["CD_updatedByRole"] = typed(newest, "CD_updatedByRole", CloudValue.string(it.raw)) }
                ops += RecordOperation.Update(newest.recordName, newest.recordType, tag(newest), fields)
            } else {
                val fields = linkedMapOf(
                    CanaSchema.ENTITY_NAME to CloudValue.string(DAY_ENTITY),
                    "CD_id" to typed(dayExample, "CD_id", CloudValue.string(newId())),
                    "CD_dateRaw" to typed(dayExample, "CD_dateRaw", CloudValue.string(key)),
                    "CD_payload" to typed(dayExample, "CD_payload", CloudValue.string(payload)),
                    "CD_revision" to typed(dayExample, "CD_revision", CloudValue.int64(1)),
                    "CD_updatedAt" to typed(dayExample, "CD_updatedAt", CloudValue.timestamp(nowMillis)),
                    CanaSchema.CHART_LINK to typed(dayExample, CanaSchema.CHART_LINK, CloudValue.string(chart.info.recordName)),
                )
                role?.let { fields["CD_updatedByRole"] = typed(dayExample, "CD_updatedByRole", CloudValue.string(it.raw)) }
                ops += RecordOperation.Create(newRecordName(), CanaSchema.DAY, fields)
            }
        }

        val starts = chart.cycleRecords[date].orEmpty()
        if (startsCycle && starts.isEmpty()) {
            val example = chart.examples[CanaSchema.CYCLE]
            ops += RecordOperation.Create(
                newRecordName(),
                CanaSchema.CYCLE,
                linkedMapOf(
                    CanaSchema.ENTITY_NAME to CloudValue.string(CYCLE_ENTITY),
                    "CD_id" to typed(example, "CD_id", CloudValue.string(newId())),
                    "CD_createdAt" to typed(example, "CD_createdAt", CloudValue.timestamp(nowMillis)),
                    "CD_startDateRaw" to typed(example, "CD_startDateRaw", CloudValue.string(key)),
                    CanaSchema.CHART_LINK to typed(example, CanaSchema.CHART_LINK, CloudValue.string(chart.info.recordName)),
                ),
            )
        } else if (!startsCycle) {
            starts.forEach { ops += RecordOperation.Delete(it.recordName, tag(it)) }
        }
        return ops
    }

    private fun tag(record: CloudRecord): String =
        record.recordChangeTag ?: throw CannotEditDay("iCloud didn't say which version of this day it has. Refresh and try again.")

    /**
     * [value] with the type the Apple app's record uses for the same field, when the zone has one.
     * Only the types Core Data uses for these attributes are converted; anything else keeps the
     * model's type.
     */
    internal fun typed(example: CloudRecord?, key: String, value: CloudValue): CloudValue {
        val type = example?.fieldType(key) ?: return value
        if (type == value.type) return value
        val raw = value.value
        return when {
            type == "REFERENCE" && value.type == "STRING" -> CloudValue.reference((raw as JsonPrimitive).content)
            type == "STRING" && value.type == "REFERENCE" ->
                CloudValue.string(((raw as kotlinx.serialization.json.JsonObject)["recordName"] as JsonPrimitive).content)
            type == "INT64" && value.type == "TIMESTAMP" -> CloudValue.int64((raw as JsonPrimitive).content.toLong())
            type == "TIMESTAMP" && value.type == "INT64" -> CloudValue.timestamp((raw as JsonPrimitive).content.toLong())
            else -> value
        }
    }
}
