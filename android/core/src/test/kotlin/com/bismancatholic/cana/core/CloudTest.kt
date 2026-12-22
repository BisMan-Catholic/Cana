package com.bismancatholic.cana.core

import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import java.time.LocalDate
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class CloudTest {
    private lateinit var server: MockWebServer
    private val tokens = MemoryTokenStore()
    private lateinit var client: CloudKitClient

    @BeforeTest fun start() {
        server = MockWebServer()
        server.start()
        val config = CloudKitConfig(
            containerId = "iCloud.com.example.cana",
            environment = "production",
            apiToken = "api-token",
            baseUrl = server.url("/").toString().trimEnd('/'),
        )
        client = CloudKitClient(config, tokens)
    }

    @AfterTest fun stop() = server.close()

    private fun json(body: String, vararg headers: Pair<String, String>): MockResponse {
        val builder = MockResponse.Builder().code(200).body(body).addHeader("Content-Type", "application/json")
        headers.forEach { (k, v) -> builder.addHeader(k, v) }
        return builder.build()
    }

    @Test fun signInPageComesFromAuthenticationRequired() = runTest {
        server.enqueue(MockResponse.Builder().code(421).body(
            """{"uuid":"x","serverErrorCode":"AUTHENTICATION_REQUIRED","reason":"request needs authorization","redirectURL":"https://idmsa.apple.com/sign-in?x=1"}""",
        ).build())
        assertEquals("https://idmsa.apple.com/sign-in?x=1", client.signInUrl())
        val request = server.takeRequest()
        assertEquals("/database/1/iCloud.com.example.cana/production/public/users/caller", request.url.encodedPath)
        assertEquals("api-token", request.url.queryParameter("ckAPIToken"))
        assertNull(request.url.queryParameter("ckWebAuthToken"))
    }

    @Test fun tokensAreEncodedAndRotated() = runTest {
        client.signedIn("a+b/c=")
        server.enqueue(json("""{"userRecordName":"_abc"}""", "X-Apple-CloudKit-Web-Auth-Token" to "next+token"))
        assertEquals("_abc", client.currentUserRecordName())
        val request = server.takeRequest()
        assertTrue(request.url.toString().contains("ckWebAuthToken=a%2Bb%2Fc%3D"), request.url.toString())
        assertEquals("next+token", tokens.token)
    }

    @Test fun expiredSessionAsksToSignInAgain() = runTest {
        client.signedIn("old")
        server.enqueue(MockResponse.Builder().code(421).body("""{"serverErrorCode":"AUTHENTICATION_REQUIRED","redirectURL":"https://idmsa.apple.com/x"}""").build())
        val error = assertFailsWith<CloudError.SignInNeeded> { client.currentUserRecordName() }
        assertEquals("https://idmsa.apple.com/x", error.redirectUrl)
        assertFalse(client.isSignedIn)
    }

    @Test fun serverErrorsCarryTheirCode() = runTest {
        client.signedIn("t")
        server.enqueue(MockResponse.Builder().code(403).body("""{"serverErrorCode":"ACCESS_DENIED","reason":"nope"}""").build())
        val error = assertFailsWith<CloudError.Server> { client.zones(CloudDatabase.PRIVATE) }
        assertEquals("ACCESS_DENIED", error.code)
        assertTrue(client.isSignedIn)
    }

    @Test fun zoneRecordsFollowMoreComing() = runTest {
        client.signedIn("t")
        server.enqueue(json("""{"zones":[{"zoneID":{"zoneName":"com.apple.coredata.cloudkit.zone","ownerRecordName":"_abc"}}],"syncToken":"s1","moreComing":false}"""))
        server.enqueue(json("""{"zones":[{"zoneID":{"zoneName":"com.apple.coredata.cloudkit.zone"},"syncToken":"z1","moreComing":true,
            "records":[{"recordName":"A","recordType":"CD_CDDay","fields":{"CD_dateRaw":{"value":"2026-03-01","type":"STRING"}}}]}]}"""))
        server.enqueue(json("""{"zones":[{"zoneID":{"zoneName":"com.apple.coredata.cloudkit.zone"},"syncToken":"z2","moreComing":false,
            "records":[{"recordName":"A","recordType":"CD_CDDay","fields":{"CD_dateRaw":{"value":"2026-03-02"}}},
                       {"recordName":"B","recordType":"CD_CDDay","deleted":true,"fields":{}}]}]}"""))
        val zones = client.zones(CloudDatabase.PRIVATE)
        assertEquals(listOf(ZoneId("com.apple.coredata.cloudkit.zone", "_abc")), zones)
        val records = client.records(CloudDatabase.PRIVATE, zones[0], CanaSchema.readTypes)
        assertEquals(1, records.size)
        assertEquals("2026-03-02", records[0].string("CD_dateRaw"))

        server.takeRequest()
        val first = Json.parseToJsonElement(server.takeRequest().body!!.utf8()).jsonObject
        assertTrue(first.toString().contains("\"desiredRecordTypes\":[\"CD_CDChart\",\"CD_CDDay\",\"CD_CDCycle\"]"), first.toString())
        assertFalse(first.toString().contains("syncToken"))
        val second = server.takeRequest().body!!.utf8()
        assertTrue(second.contains("\"syncToken\":\"z1\""), second)
    }

    @Test fun callbackTokenKeepsPlusSigns() {
        assertEquals("ab+c/d=", WebAuthCallback.token("https://example.com/cana-sign-in?ckWebAuthToken=ab+c%2Fd%3D&x=1"))
        assertEquals("tok", WebAuthCallback.token("https://example.com/cb#ckWebAuthToken=tok"))
        assertNull(WebAuthCallback.token("https://example.com/cb?other=1"))
        assertNull(WebAuthCallback.token("https://example.com/cb?ckWebAuthToken="))
    }

    // Records as Core Data's CloudKit mirroring writes them

    private val zone = ZoneId("com.apple.coredata.cloudkit.share.1234", "_wife")

    private fun record(name: String, type: String, fields: String) =
        CloudRecord.fromJson(Json.parseToJsonElement("""{"recordName":"$name","recordType":"$type","fields":{$fields}}""").jsonObject)!!

    @Test fun buildsChartsFromMirroredRecords() {
        val records = listOf(
            record("C1", "CD_CDChart", """
                "CD_entityName":{"value":"CDChart"},
                "CD_id":{"value":"11111111-2222-3333-4444-555555555555"},
                "CD_wifeName":{"value":"Mary"}, "CD_wifeRecordName":{"value":"_wife"},
                "CD_husbandRecordName":{"value":"_husband"},
                "CD_isSolo":{"value":0,"type":"INT64"},
                "CD_methodRaw":{"value":"symptoThermal"}, "CD_temperatureUnitRaw":{"value":"celsius"},
                "CD_optionsJSON":{"value":"{\"yellowStamps\":false,\"extraBiomarkers\":[\"cervix\"]}"},
                "CD_createdAt":{"value":1767225600000,"type":"TIMESTAMP"}"""),
            record("D1", "CD_CDDay", """
                "CD_chart":{"value":"C1"}, "CD_dateRaw":{"value":"2026-03-01"},
                "CD_payload":{"value":"{\"bleeding\":\"H\",\"date\":\"2026-03-01\"}"},
                "CD_updatedAt":{"value":1000}"""),
            // The same day created twice offline: the newer one wins.
            record("D2", "CD_CDDay", """
                "CD_chart":{"value":"C1"}, "CD_dateRaw":{"value":"2026-03-02"},
                "CD_payload":{"value":"{\"bleeding\":\"L\",\"date\":\"2026-03-02\"}"}, "CD_updatedAt":{"value":2000}"""),
            record("D3", "CD_CDDay", """
                "CD_chart":{"value":"C1"}, "CD_dateRaw":{"value":"2026-03-02"},
                "CD_payload":{"value":"{\"bleeding\":\"M\",\"date\":\"2026-03-02\"}"}, "CD_updatedAt":{"value":3000}"""),
            record("D4", "CD_CDDay", """"CD_chart":{"value":"OTHER"}, "CD_dateRaw":{"value":"2026-03-03"}, "CD_payload":{"value":"{\"date\":\"2026-03-03\"}"}"""),
            record("Y1", "CD_CDCycle", """"CD_chart":{"value":"C1"}, "CD_startDateRaw":{"value":"2026-03-01"}"""),
        )
        val charts = CanaRecords.charts(CloudDatabase.SHARED, zone, records)
        assertEquals(1, charts.size)
        val chart = charts[0]
        assertEquals("Mary's chart", chart.info.title)
        assertEquals(ChartMethod.SYMPTO_THERMAL, chart.info.method)
        assertEquals(TemperatureUnit.CELSIUS, chart.info.unit)
        assertEquals(setOf(Biomarker.CERVIX), chart.info.options.extraBiomarkers)
        assertFalse(chart.info.isSolo)
        assertTrue(chart.info.isSharedWithMe)
        assertEquals(ChartRole.HUSBAND, chart.info.role("_husband"))
        assertNull(chart.info.role("_someoneElse"))
        assertEquals(2, chart.entries.size)
        assertEquals(Bleeding.MODERATE, chart.entries[LocalDate.of(2026, 3, 2)]?.bleeding)
        assertEquals(listOf(LocalDate.of(2026, 3, 1)), chart.cycleStarts)
        assertEquals(3000, chart.lastUpdatedMillis)
        val cycles = chart.interpret(LocalDate.of(2026, 3, 5))
        assertEquals(1, cycles.size)
        assertEquals(5, cycles[0].interpretation.days.size)

        val snapshot = CloudSnapshot("_husband", charts)
        assertNotNull(snapshot.pick(null))
        assertEquals(chart, snapshot.pick("11111111-2222-3333-4444-555555555555"))
    }

    @Test fun loadsBothDatabases() = runTest {
        client.signedIn("t")
        server.enqueue(json("""{"userRecordName":"_wife"}"""))
        server.enqueue(json("""{"zones":[{"zoneID":{"zoneName":"com.apple.coredata.cloudkit.zone","ownerRecordName":"_wife"}}],"moreComing":false}"""))
        server.enqueue(json("""{"zones":[{"zoneID":{"zoneName":"com.apple.coredata.cloudkit.zone"},"moreComing":false,"records":[
            {"recordName":"C1","recordType":"CD_CDChart","fields":{"CD_wifeRecordName":{"value":"_wife"},"CD_createdAt":{"value":5}}}]}]}"""))
        server.enqueue(json("""{"zones":[],"moreComing":false}"""))
        val snapshot = CanaCloud(client).load()
        assertEquals("_wife", snapshot.userRecordName)
        assertEquals(1, snapshot.charts.size)
        assertEquals(ChartRole.WIFE, snapshot.pick(null)?.info?.role("_wife"))
        server.takeRequest(); server.takeRequest(); server.takeRequest()
        assertEquals("/database/1/iCloud.com.example.cana/production/shared/changes/database", server.takeRequest().url.encodedPath)
    }
}
