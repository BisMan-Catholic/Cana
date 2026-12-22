package com.bismancatholic.cana.core

import java.time.LocalDate

/*
 * Reads Cana's charts from iCloud. The Apple app syncs with Core Data's CloudKit mirroring, so each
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
}

enum class ChartRole(val label: String) { WIFE("Wife"), HUSBAND("Husband") }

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
        val days = byType[CanaSchema.DAY].orEmpty().groupBy { it.string(CanaSchema.CHART_LINK) }
        val cycles = byType[CanaSchema.CYCLE].orEmpty().groupBy { it.string(CanaSchema.CHART_LINK) }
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
            val entries = dayRecords
                .mapNotNull { d -> parseChartDate(d.string("CD_dateRaw") ?: "")?.let { it to d } }
                .groupBy({ it.first }, { it.second })
                .mapNotNull { (date, list) ->
                    val newest = list.maxByOrNull { it.timestamp("CD_updatedAt") ?: Long.MIN_VALUE } ?: return@mapNotNull null
                    val entry = newest.string("CD_payload")?.let(DayEntry::fromJson) ?: return@mapNotNull null
                    date to entry.copy(date = date)
                }
                .toMap()
            val starts = cycles[r.recordName].orEmpty().mapNotNull { parseChartDate(it.string("CD_startDateRaw") ?: "") }.toSortedSet().toList()
            ChartData(info, entries, starts, dayRecords.mapNotNull { it.timestamp("CD_updatedAt") }.maxOrNull())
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
