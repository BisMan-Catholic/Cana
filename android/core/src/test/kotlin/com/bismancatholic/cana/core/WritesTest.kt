package com.bismancatholic.cana.core

import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import java.time.LocalDate
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertTrue

/** Writing days the way the Apple app's Core Data mirroring expects them. */
class WritesTest {
    private val zone = ZoneId("com.apple.coredata.cloudkit.zone", "_wife")
    private val march1: LocalDate = LocalDate.of(2026, 3, 1)

    private fun record(name: String, type: String, fields: String, tag: String? = "t-$name") =
        CloudRecord.fromJson(
            Json.parseToJsonElement(
                """{"recordName":"$name","recordType":"$type",${tag?.let { "\"recordChangeTag\":\"$it\"," } ?: ""}"fields":{$fields}}""",
            ).jsonObject,
        )!!

    private val chartRecord = record("C1", "CD_CDChart", """
        "CD_entityName":{"value":"CDChart","type":"STRING"}, "CD_wifeRecordName":{"value":"_wife","type":"STRING"},
        "CD_methodRaw":{"value":"creighton","type":"STRING"}""")

    private fun chart(vararg records: CloudRecord): ChartData =
        CanaRecords.charts(CloudDatabase.PRIVATE, zone, listOf(chartRecord) + records).single()

    private fun values(op: RecordOperation): Map<String, CloudValue> = when (op) {
        is RecordOperation.Create -> op.fields
        is RecordOperation.Update -> op.fields
        is RecordOperation.Delete -> emptyMap()
    }

    // Payload JSON

    @Test fun payloadMatchesTheSwiftEncoder() {
        // What CanaKit's DayEntry.jsonString() writes for the same day: sorted keys, every part of the
        // mucus observation, both Booleans, and no keys for values that aren't set.
        val entry = DayEntry(date = march1, bleeding = Bleeding.HEAVY, mucus = MucusObservation())
        assertEquals(
            """{"bleeding":"H","date":"2026-03-01","intercourse":false,"markedPeak":false,""" +
                """"mucus":{"colors":[],"consistencies":[],"lubricative":false,"sensation":"dry","stretch":0},"temperatureExcluded":false}""",
            entry.toJson(),
        )
    }

    @Test fun payloadRoundTripsEveryField() {
        val entry = DayEntry(
            date = march1,
            mucus = MucusObservation(Sensation.SHINY, true, Stretch.STRETCHY, setOf(MucusColor.CLEAR, MucusColor.CLOUDY), setOf(MucusConsistency.GUMMY), ObservationFrequency.ALL_DAY),
            temperatureCelsius = 36.55, temperatureMinutes = 390, temperatureExcluded = true,
            monitor = MonitorReading.PEAK, lhStrip = TestResult.POSITIVE, pdgStrip = TestResult.NEGATIVE,
            lhLevel = 25.0, e3gLevel = 180.5, pdgLevel = 5.0,
            cervix = CervixObservation(CervixPosition.HIGH, CervixFirmness.SOFT, CervixOpening.OPEN),
            intercourse = true, markedPeak = true, pregnancyTest = TestResult.NEGATIVE, note = "Note \"quoted\" / slash",
        )
        val json = entry.toJson()
        assertEquals(entry, DayEntry.fromJson(json))
        assertTrue(json.contains(""""colors":["C","K"]"""), json)
        assertTrue(json.contains(""""stretch":10"""), json)
        // Keys sorted at every level.
        val keys = Json.parseToJsonElement(json).jsonObject.keys.toList()
        assertEquals(keys.sorted(), keys)
    }

    @Test fun typedTemperaturesReadLikeTheAppleApp() {
        assertEquals(36.5, TemperatureUnit.CELSIUS.parseCelsius("36,5")!!, 1e-9)
        assertEquals(36.5, TemperatureUnit.FAHRENHEIT.parseCelsius("97.7")!!, 1e-9)
        // A Celsius reading typed on a Fahrenheit chart is still read as one.
        assertEquals(36.6, TemperatureUnit.FAHRENHEIT.parseCelsius("36.6")!!, 1e-9)
        assertEquals(null, TemperatureUnit.CELSIUS.parseCelsius("12"))
        assertEquals(null, TemperatureUnit.CELSIUS.parseCelsius("abc"))
    }

    // Planning the CloudKit changes

    @Test fun newDayIsACompleteCoreDataRecord() {
        val ops = CanaWrites.planSave(
            chart(), DayEntry(date = march1, bleeding = Bleeding.LIGHT), startsCycle = false, role = ChartRole.HUSBAND,
            nowMillis = 1_000, newRecordName = { "NEW" }, newId = { "ID-1" },
        )
        val create = assertIs<RecordOperation.Create>(ops.single())
        assertEquals("NEW", create.recordName)
        assertEquals("CD_CDDay", create.recordType)
        assertEquals(
            mapOf(
                "CD_entityName" to CloudValue.string("CDDay"),
                "CD_id" to CloudValue.string("ID-1"),
                "CD_dateRaw" to CloudValue.string("2026-03-01"),
                "CD_payload" to CloudValue.string(DayEntry(date = march1, bleeding = Bleeding.LIGHT).toJson()),
                "CD_revision" to CloudValue.int64(1),
                "CD_updatedAt" to CloudValue.timestamp(1_000),
                "CD_chart" to CloudValue.string("C1"),
                "CD_updatedByRole" to CloudValue.string("husband"),
            ),
            create.fields,
        )
    }

    @Test fun newRecordsCopyTheFieldTypesTheAppleAppUsed() {
        val existing = record("D0", "CD_CDDay", """
            "CD_chart":{"value":{"recordName":"C1","action":"NONE"},"type":"REFERENCE"},
            "CD_dateRaw":{"value":"2026-02-01","type":"STRING"},
            "CD_payload":{"value":"{\"date\":\"2026-02-01\",\"bleeding\":\"H\"}","type":"STRING"},
            "CD_updatedAt":{"value":500,"type":"TIMESTAMP"}""")
        val ops = CanaWrites.planSave(chart(existing), DayEntry(date = march1, bleeding = Bleeding.LIGHT), false, null, 1_000)
        assertEquals(CloudValue.reference("C1"), values(ops.single())["CD_chart"])
        assertEquals(CloudValue.timestamp(1_000), values(ops.single())["CD_updatedAt"])
    }

    @Test fun changedDaySendsOnlyWhatChangesWithItsChangeTag() {
        val older = record("D1", "CD_CDDay", """
            "CD_chart":{"value":"C1"}, "CD_dateRaw":{"value":"2026-03-01"},
            "CD_payload":{"value":"{\"date\":\"2026-03-01\",\"bleeding\":\"H\"}"}, "CD_updatedAt":{"value":100}, "CD_revision":{"value":2}""")
        val newer = record("D2", "CD_CDDay", """
            "CD_chart":{"value":"C1"}, "CD_dateRaw":{"value":"2026-03-01"},
            "CD_payload":{"value":"{\"date\":\"2026-03-01\",\"bleeding\":\"M\"}"}, "CD_updatedAt":{"value":200}, "CD_revision":{"value":4},
            "CD_updatedByRole":{"value":"wife"}""")
        val entry = DayEntry(date = march1, bleeding = Bleeding.LIGHT)
        val ops = CanaWrites.planSave(chart(older, newer), entry, startsCycle = false, role = null, nowMillis = 9_000)
        val update = assertIs<RecordOperation.Update>(ops.single())
        assertEquals("D2", update.recordName)
        assertEquals("t-D2", update.recordChangeTag)
        assertEquals(
            mapOf(
                "CD_payload" to CloudValue.string(entry.toJson()),
                "CD_revision" to CloudValue.int64(5),
                "CD_updatedAt" to CloudValue.timestamp(9_000),
            ),
            update.fields,
        )
    }

    @Test fun clearingADayDeletesItsRecordsAndCycleStart() {
        val day = record("D1", "CD_CDDay", """"CD_chart":{"value":"C1"}, "CD_dateRaw":{"value":"2026-03-01"}, "CD_payload":{"value":"{\"date\":\"2026-03-01\",\"bleeding\":\"H\"}"}""")
        val cycle = record("Y1", "CD_CDCycle", """"CD_chart":{"value":"C1"}, "CD_startDateRaw":{"value":"2026-03-01"}""")
        val ops = CanaWrites.planSave(chart(day, cycle), DayEntry(date = march1), startsCycle = false, role = ChartRole.WIFE, nowMillis = 1)
        assertEquals(listOf(RecordOperation.Delete("D1", "t-D1"), RecordOperation.Delete("Y1", "t-Y1")), ops)
    }

    @Test fun firstDayOfACycleAddsACycleRecord() {
        val ops = CanaWrites.planSave(
            chart(), DayEntry(date = march1, bleeding = Bleeding.HEAVY), startsCycle = true, role = ChartRole.WIFE,
            nowMillis = 7, newRecordName = { "N" }, newId = { "I" },
        )
        val cycle = assertIs<RecordOperation.Create>(ops[1])
        assertEquals("CD_CDCycle", cycle.recordType)
        assertEquals(
            mapOf(
                "CD_entityName" to CloudValue.string("CDCycle"),
                "CD_id" to CloudValue.string("I"),
                "CD_createdAt" to CloudValue.timestamp(7),
                "CD_startDateRaw" to CloudValue.string("2026-03-01"),
                "CD_chart" to CloudValue.string("C1"),
            ),
            cycle.fields,
        )
        // Already a cycle start: nothing more to add.
        val existing = record("Y1", "CD_CDCycle", """"CD_chart":{"value":"C1"}, "CD_startDateRaw":{"value":"2026-03-01"}""")
        assertEquals(1, CanaWrites.planSave(chart(existing), DayEntry(date = march1, bleeding = Bleeding.HEAVY), true, null, 7).size)
    }

    @Test fun daysStoredAsAssetsAreLeftAlone() {
        val day = record("D1", "CD_CDDay", """
            "CD_chart":{"value":"C1"}, "CD_dateRaw":{"value":"2026-03-01"},
            "CD_payload":{"value":"{\"date\":\"2026-03-01\",\"bleeding\":\"H\"}"},
            "CD_payload_ckAsset":{"value":{"downloadURL":"https://example.com/a"},"type":"ASSETID"}""")
        assertFailsWith<CannotEditDay> {
            CanaWrites.planSave(chart(day), DayEntry(date = march1, bleeding = Bleeding.LIGHT), false, null, 1)
        }
    }

    @Test fun suggestsANewCycleLikeTheAppleApp() {
        val days = (0..12).map { i ->
            val d = march1.plusDays(i.toLong())
            record("D$i", "CD_CDDay", """"CD_chart":{"value":"C1"}, "CD_dateRaw":{"value":"$d"}, "CD_payload":{"value":"{\"date\":\"$d\"${if (i < 4) ",\\\"bleeding\\\":\\\"H\\\"" else ""}}"}""")
        }
        val start = record("Y1", "CD_CDCycle", """"CD_chart":{"value":"C1"}, "CD_startDateRaw":{"value":"$march1"}""")
        val c = chart(*(days + start).toTypedArray())
        assertTrue(c.suggestsNewCycle(DayEntry(date = march1.plusDays(28), bleeding = Bleeding.HEAVY)))
        assertFalse(c.suggestsNewCycle(DayEntry(date = march1.plusDays(5), bleeding = Bleeding.HEAVY)))
        assertFalse(c.suggestsNewCycle(DayEntry(date = march1.plusDays(28), bleeding = Bleeding.LIGHT)))
        assertTrue(chart().suggestsNewCycle(DayEntry(date = march1, bleeding = Bleeding.MODERATE)))
    }

    // Sending them

    private fun client(server: MockWebServer, environment: String, writes: Boolean) = CloudKitClient(
        CloudKitConfig("iCloud.com.example.cana", environment, "api", server.url("/").toString().trimEnd('/'), writesAllowed = writes),
        MemoryTokenStore("t"),
    )

    @Test fun writesOnlyInDevelopmentAndOnlyWhenAllowed() = runTest {
        MockWebServer().use { server ->
            server.start()
            val op = listOf(RecordOperation.Delete("D1", "tag"))
            assertFailsWith<CloudError.WritesNotAllowed> { client(server, "development", writes = false).modify(CloudDatabase.PRIVATE, zone, op) }
            assertFailsWith<CloudError.WritesNotAllowed> { client(server, "production", writes = true).modify(CloudDatabase.PRIVATE, zone, op) }
            assertEquals(0, server.requestCount)
        }
    }

    @Test fun modifySendsOneAtomicSaveToTheChartsZone() = runTest {
        MockWebServer().use { server ->
            server.start()
            server.enqueue(MockResponse.Builder().code(200).body("""{"records":[{"recordName":"D1","recordType":"CD_CDDay","recordChangeTag":"t2","fields":{}}]}""").build())
            val shared = ZoneId("com.apple.coredata.cloudkit.share.ABC", "_wife")
            val saved = client(server, "development", writes = true).modify(
                CloudDatabase.SHARED, shared,
                listOf(RecordOperation.Update("D1", "CD_CDDay", "t1", mapOf("CD_revision" to CloudValue.int64(3)))),
            )
            assertEquals("t2", saved.single().recordChangeTag)
            val request = server.takeRequest()
            assertEquals("/database/1/iCloud.com.example.cana/development/shared/records/modify", request.url.encodedPath)
            val body = Json.parseToJsonElement(request.body!!.utf8()).jsonObject
            assertEquals(JsonPrimitive(true), body["atomic"])
            assertEquals("_wife", body["zoneID"]!!.jsonObject["ownerRecordName"]!!.jsonPrimitive.content)
            val op = body["operations"]!!.jsonArray.single().jsonObject
            assertEquals("update", op["operationType"]!!.jsonPrimitive.content)
            val rec = op["record"] as JsonObject
            assertEquals("t1", rec["recordChangeTag"]!!.jsonPrimitive.content)
            assertEquals("""{"value":3,"type":"INT64"}""", rec["fields"]!!.jsonObject["CD_revision"].toString())
        }
    }

    @Test fun aChangedRecordFailsWithConflict() = runTest {
        MockWebServer().use { server ->
            server.start()
            server.enqueue(MockResponse.Builder().code(200).body(
                """{"records":[{"recordName":"D1","serverErrorCode":"CONFLICT","reason":"oplock error"},{"recordName":"Y1","serverErrorCode":"ATOMIC_ERROR"}]}""",
            ).build())
            val error = assertFailsWith<CloudError.Server> {
                client(server, "development", writes = true).modify(CloudDatabase.PRIVATE, zone, listOf(RecordOperation.Delete("D1", "old")))
            }
            assertEquals("CONFLICT", error.code)
        }
    }
}
