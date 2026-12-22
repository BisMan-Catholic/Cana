package com.bismancatholic.cana.core

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.net.URLEncoder

/*
 * A small client for CloudKit Web Services, the REST interface Apple offers for reaching an app's
 * iCloud container from the web and other platforms. It signs in as the person themselves (their
 * Apple Account, through Apple's own sign-in page) with an API token for Cana's container, so it
 * reads exactly what the Apple app syncs: their private database and what their spouse shared with
 * them. It writes only when its configuration allows it (see [CloudKitConfig.writesAllowed]).
 *
 * https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitWebServicesReference/
 */

enum class CloudDatabase(val path: String) {
    /** This account's own charts (and the zones it shares with a spouse). */
    PRIVATE("private"),
    /** Charts another account shared with this one. */
    SHARED("shared"),
}

data class ZoneId(val zoneName: String, val ownerRecordName: String?) {
    fun toJson(): JsonObject = buildJsonObject {
        put("zoneName", zoneName)
        ownerRecordName?.let { put("ownerRecordName", it) }
    }

    companion object {
        fun fromJson(obj: JsonObject): ZoneId? {
            val name = obj["zoneName"]?.jsonPrimitive?.contentOrNull ?: return null
            return ZoneId(name, obj["ownerRecordName"]?.jsonPrimitive?.contentOrNull)
        }
    }
}

/** One CloudKit record as Web Services returns it: its name, type and fields. */
data class CloudRecord(
    val recordName: String,
    val recordType: String,
    val fields: Map<String, JsonElement>,
    val deleted: Boolean = false,
    /** The server's version of the record. Sending it back with a change makes the save fail if the record changed since. */
    val recordChangeTag: String? = null,
) {
    private fun value(key: String): JsonElement? = (fields[key] as? JsonObject)?.get("value")?.takeUnless { it is JsonNull }

    fun string(key: String): String? = (value(key) as? JsonPrimitive)?.takeIf { it.isString }?.content

    fun long(key: String): Long? = (value(key) as? JsonPrimitive)?.let { it.longOrNull ?: it.doubleOrNull?.toLong() ?: it.content.toLongOrNull() }

    /** Core Data stores a Boolean as a number (0 or 1). */
    fun bool(key: String): Boolean? = (value(key) as? JsonPrimitive)?.let { it.booleanOrNull ?: long(key)?.let { n -> n != 0L } }

    /** A Date/Time field: milliseconds since 1970. */
    fun timestamp(key: String): Long? = long(key)

    /** An asset field's download address, for a value Core Data moved out of the record because it was too large. */
    fun assetUrl(key: String): String? = ((value(key) as? JsonObject)?.get("downloadURL") as? JsonPrimitive)?.contentOrNull

    /** The field's CloudKit type as the server reported it (STRING, INT64, TIMESTAMP, REFERENCE, ASSETID...). */
    fun fieldType(key: String): String? = ((fields[key] as? JsonObject)?.get("type") as? JsonPrimitive)?.contentOrNull

    /** The record name a field points at, whether it's stored as a plain string or as a reference. */
    fun linkedRecordName(key: String): String? =
        string(key) ?: ((value(key) as? JsonObject)?.get("recordName") as? JsonPrimitive)?.contentOrNull

    companion object {
        fun fromJson(obj: JsonObject): CloudRecord? {
            val name = obj["recordName"]?.jsonPrimitive?.contentOrNull ?: return null
            val type = obj["recordType"]?.jsonPrimitive?.contentOrNull ?: ""
            val fields = (obj["fields"] as? JsonObject)?.toMap() ?: emptyMap()
            val deleted = (obj["deleted"] as? JsonPrimitive)?.booleanOrNull ?: false
            val tag = (obj["recordChangeTag"] as? JsonPrimitive)?.contentOrNull
            return CloudRecord(name, type, fields, deleted, tag)
        }
    }
}

/** What went wrong talking to iCloud. */
sealed class CloudError(message: String) : Exception(message) {
    /** The person needs to sign in (again). [redirectUrl] is Apple's sign-in page, when the server gave one. */
    class SignInNeeded(val redirectUrl: String?) : CloudError("Sign in to iCloud")

    /** The server answered with an error code, such as ACCESS_DENIED or ZONE_NOT_FOUND. */
    class Server(val code: String, val reason: String?, val httpStatus: Int) :
        CloudError("iCloud error $code${reason?.let { ": $it" } ?: ""}")

    /** This build isn't allowed to change iCloud data. */
    class WritesNotAllowed : CloudError("This build can't change iCloud data")

    class Network(cause: Throwable) : CloudError(cause.message ?: "Network error") {
        init { initCause(cause) }
    }
}

/** Where the web sign-in token lives between launches (encrypted on the phone). */
interface WebAuthTokenStore {
    var token: String?
}

class MemoryTokenStore(override var token: String? = null) : WebAuthTokenStore

data class CloudKitConfig(
    val containerId: String,
    /** `production` (TestFlight and App Store data) or `development`. */
    val environment: String,
    val apiToken: String,
    val baseUrl: String = "https://api.apple-cloudkit.com",
    /**
     * Whether this build may change iCloud data. Even when set, writes go only to the Development
     * environment unless [productionWritesAllowed] is set too, so a release build can't change real
     * charts by accident.
     */
    val writesAllowed: Boolean = false,
    val productionWritesAllowed: Boolean = false,
) {
    val canWrite: Boolean get() = writesAllowed && (environment == "development" || productionWritesAllowed)
}

/** One change to send with [CloudKitClient.modify]. */
sealed class RecordOperation {
    abstract val recordName: String

    /** A new record. Fails with EXISTS if the name is taken. */
    data class Create(override val recordName: String, val recordType: String, val fields: Map<String, CloudValue>) : RecordOperation()

    /** Changes only the given fields. Fails with CONFLICT if the record changed since [recordChangeTag] was read. */
    data class Update(
        override val recordName: String,
        val recordType: String,
        val recordChangeTag: String,
        val fields: Map<String, CloudValue>,
    ) : RecordOperation()

    /** Deletes a record. Fails with CONFLICT if it changed since [recordChangeTag] was read. */
    data class Delete(override val recordName: String, val recordChangeTag: String) : RecordOperation()

    internal fun toJson(): JsonObject = buildJsonObject {
        when (val op = this@RecordOperation) {
            is Create -> {
                put("operationType", "create")
                put("record", buildJsonObject {
                    put("recordName", op.recordName)
                    put("recordType", op.recordType)
                    put("fields", JsonObject(op.fields.mapValues { it.value.toJson() }))
                })
            }
            is Update -> {
                put("operationType", "update")
                put("record", buildJsonObject {
                    put("recordName", op.recordName)
                    put("recordType", op.recordType)
                    put("recordChangeTag", op.recordChangeTag)
                    put("fields", JsonObject(op.fields.mapValues { it.value.toJson() }))
                })
            }
            is Delete -> {
                put("operationType", "delete")
                put("record", buildJsonObject {
                    put("recordName", op.recordName)
                    put("recordChangeTag", op.recordChangeTag)
                })
            }
        }
    }
}

/** A field value to write, with its CloudKit type. */
data class CloudValue(val type: String, val value: JsonElement) {
    internal fun toJson(): JsonObject = buildJsonObject {
        put("value", value)
        put("type", type)
    }

    companion object {
        fun string(value: String) = CloudValue("STRING", JsonPrimitive(value))
        fun int64(value: Long) = CloudValue("INT64", JsonPrimitive(value))
        /** Milliseconds since 1970. */
        fun timestamp(millis: Long) = CloudValue("TIMESTAMP", JsonPrimitive(millis))
        fun reference(recordName: String) = CloudValue("REFERENCE", buildJsonObject {
            put("recordName", recordName)
            put("action", "NONE")
        })
    }
}

class CloudKitClient(
    private val config: CloudKitConfig,
    private val tokens: WebAuthTokenStore,
    private val http: OkHttpClient = OkHttpClient(),
) {
    private val json = Json { ignoreUnknownKeys = true }

    val isSignedIn: Boolean get() = tokens.token != null

    fun signOut() {
        tokens.token = null
    }

    /** Saves the token Apple's sign-in page handed back. */
    fun signedIn(webAuthToken: String) {
        tokens.token = webAuthToken
    }

    /**
     * Apple's sign-in page for this container. Asking who's signed in without a token answers
     * AUTHENTICATION_REQUIRED with the page's address.
     */
    suspend fun signInUrl(): String {
        try {
            call("GET", "public", "users/caller", null, signedIn = false)
        } catch (e: CloudError.SignInNeeded) {
            e.redirectUrl?.let { return it }
        }
        throw CloudError.Server("NO_REDIRECT", "iCloud gave no sign-in page", 0)
    }

    /** The signed-in account's user record name, the same one the Apple app stores as the wife's or husband's. */
    suspend fun currentUserRecordName(): String {
        val body = call("GET", "public", "users/caller", null)
        return body["userRecordName"]?.jsonPrimitive?.contentOrNull
            ?: throw CloudError.Server("BAD_RESPONSE", "No user record name", 200)
    }

    /** Every zone in a database (the first page of its change history lists them all). */
    suspend fun zones(database: CloudDatabase): List<ZoneId> {
        val out = mutableListOf<ZoneId>()
        var syncToken: String? = null
        do {
            val request = buildJsonObject { syncToken?.let { put("syncToken", it) } }
            val body = call("POST", database.path, "changes/database", request)
            body["zones"]?.jsonArray?.forEach { zone ->
                val obj = zone as? JsonObject ?: return@forEach
                if ((obj["deleted"] as? JsonPrimitive)?.booleanOrNull == true) return@forEach
                obj["zoneID"]?.jsonObject?.let(ZoneId::fromJson)?.let(out::add)
            }
            syncToken = body["syncToken"]?.jsonPrimitive?.contentOrNull
            val more = (body["moreComing"] as? JsonPrimitive)?.booleanOrNull == true
        } while (more && syncToken != null)
        return out.distinct()
    }

    /** Every record in a zone, read through its change history, which needs no query indexes. */
    suspend fun records(database: CloudDatabase, zone: ZoneId, recordTypes: List<String>? = null): List<CloudRecord> {
        val out = mutableListOf<CloudRecord>()
        var syncToken: String? = null
        while (true) {
            val zoneRequest = buildJsonObject {
                put("zoneID", zone.toJson())
                syncToken?.let { put("syncToken", it) }
                recordTypes?.let { types -> put("desiredRecordTypes", buildJsonArray { types.forEach { add(JsonPrimitive(it)) } }) }
            }
            val request = buildJsonObject { put("zones", JsonArray(listOf(zoneRequest))) }
            val body = call("POST", database.path, "changes/zone", request)
            val result = body["zones"]?.jsonArray?.firstOrNull() as? JsonObject
                ?: throw CloudError.Server("BAD_RESPONSE", "No zone in the answer", 200)
            result["serverErrorCode"]?.jsonPrimitive?.contentOrNull?.let { code ->
                throw CloudError.Server(code, result["reason"]?.jsonPrimitive?.contentOrNull, 200)
            }
            result["records"]?.jsonArray?.forEach { r -> (r as? JsonObject)?.let(CloudRecord::fromJson)?.let(out::add) }
            val more = (result["moreComing"] as? JsonPrimitive)?.booleanOrNull == true
            syncToken = result["syncToken"]?.jsonPrimitive?.contentOrNull
            if (!more || syncToken == null) break
        }
        // The change history lists a record once per change; the last one is current.
        return out.associateBy { it.recordName }.values.filterNot { it.deleted }
    }

    /**
     * Saves changes to records in one zone, all or nothing. Returns the saved records (with their new
     * change tags). A record that changed since it was read fails the whole save with CONFLICT.
     */
    suspend fun modify(database: CloudDatabase, zone: ZoneId, operations: List<RecordOperation>): List<CloudRecord> {
        if (!config.canWrite) throw CloudError.WritesNotAllowed()
        if (operations.isEmpty()) return emptyList()
        val request = buildJsonObject {
            put("zoneID", zone.toJson())
            put("atomic", true)
            put("operations", JsonArray(operations.map { it.toJson() }))
        }
        val body = call("POST", database.path, "records/modify", request)
        val results = body["records"]?.jsonArray.orEmpty().mapNotNull { it as? JsonObject }
        // With an atomic save, the record that failed carries the reason; the rest say ATOMIC_ERROR.
        val failures = results.filter { it["serverErrorCode"] != null }
        if (failures.isNotEmpty()) {
            val first = failures.firstOrNull { it["serverErrorCode"]?.jsonPrimitive?.contentOrNull != "ATOMIC_ERROR" } ?: failures.first()
            throw CloudError.Server(
                first["serverErrorCode"]?.jsonPrimitive?.contentOrNull ?: "UNKNOWN_ERROR",
                first["reason"]?.jsonPrimitive?.contentOrNull,
                200,
            )
        }
        return results.mapNotNull(CloudRecord::fromJson)
    }

    /** Downloads an asset (a value Core Data moved out of its record). */
    suspend fun download(url: String): String = withContext(Dispatchers.IO) {
        try {
            http.newCall(Request.Builder().url(url).build()).execute().use { response ->
                if (!response.isSuccessful) throw CloudError.Server("ASSET_DOWNLOAD", "HTTP ${response.code}", response.code)
                response.body.string()
            }
        } catch (e: CloudError) {
            throw e
        } catch (e: Exception) {
            throw CloudError.Network(e)
        }
    }

    internal fun url(database: String, subpath: String, webAuthToken: String?): HttpUrl {
        val base = "${config.baseUrl}/database/1/${config.containerId}/${config.environment}/$database/$subpath".toHttpUrl()
        val builder = base.newBuilder().addEncodedQueryParameter("ckAPIToken", encode(config.apiToken))
        webAuthToken?.let { builder.addEncodedQueryParameter("ckWebAuthToken", encode(it)) }
        return builder.build()
    }

    private suspend fun call(
        method: String,
        database: String,
        subpath: String,
        body: JsonObject?,
        signedIn: Boolean = true,
    ): JsonObject =
        withContext(Dispatchers.IO) {
            val sent = if (signedIn) tokens.token else null
            val request = Request.Builder().url(url(database, subpath, sent)).apply {
                if (method == "POST") post((body ?: JsonObject(emptyMap())).toString().toRequestBody(JSON))
            }.build()
            val (status, text, rotated) = try {
                http.newCall(request).execute().use { r -> Triple(r.code, r.body.string(), r.header(ROTATED_TOKEN_HEADER)) }
            } catch (e: Exception) {
                throw CloudError.Network(e)
            }
            // Each web auth token is good for one round trip; the answer carries the next one.
            if (sent != null && !rotated.isNullOrBlank()) tokens.token = rotated
            val obj = runCatching { json.parseToJsonElement(text).jsonObject }.getOrNull() ?: JsonObject(emptyMap())
            val code = obj["serverErrorCode"]?.jsonPrimitive?.contentOrNull
            if (code == "AUTHENTICATION_REQUIRED" || code == "AUTHENTICATION_FAILED" || status == 421 || status == 401) {
                if (sent != null) tokens.token = null
                throw CloudError.SignInNeeded(obj["redirectURL"]?.jsonPrimitive?.contentOrNull)
            }
            if (code != null || status !in 200..299) {
                throw CloudError.Server(code ?: "HTTP_$status", obj["reason"]?.jsonPrimitive?.contentOrNull, status)
            }
            obj
        }

    private companion object {
        val JSON = "application/json; charset=utf-8".toMediaType()
        const val ROTATED_TOKEN_HEADER = "X-Apple-CloudKit-Web-Auth-Token"

        /** CloudKit wants +, / and = in tokens percent-encoded. */
        fun encode(value: String): String = URLEncoder.encode(value, "UTF-8").replace("+", "%20")
    }
}

/** Finding the token in the address Apple's sign-in page sends the browser to. */
object WebAuthCallback {
    /**
     * The `ckWebAuthToken` in [url], decoded, or null when it has none. Only `%XX` escapes are decoded:
     * a `+` in a token is part of the token, never a space.
     */
    fun token(url: String): String? {
        val match = Regex("[?&#]ckWebAuthToken=([^&#]*)").find(url) ?: return null
        return percentDecode(match.groupValues[1]).takeIf { it.isNotEmpty() }
    }

    internal fun percentDecode(text: String): String {
        val bytes = java.io.ByteArrayOutputStream()
        var i = 0
        while (i < text.length) {
            val c = text[i]
            if (c == '%' && i + 2 < text.length) {
                val hex = text.substring(i + 1, i + 3).toIntOrNull(16)
                if (hex != null) {
                    bytes.write(hex)
                    i += 3
                    continue
                }
            }
            bytes.write(c.toString().toByteArray(Charsets.UTF_8))
            i++
        }
        return String(bytes.toByteArray(), Charsets.UTF_8)
    }
}
