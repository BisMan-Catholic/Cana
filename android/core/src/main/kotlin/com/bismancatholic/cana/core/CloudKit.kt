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
 * them. It only reads.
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

    companion object {
        fun fromJson(obj: JsonObject): CloudRecord? {
            val name = obj["recordName"]?.jsonPrimitive?.contentOrNull ?: return null
            val type = obj["recordType"]?.jsonPrimitive?.contentOrNull ?: ""
            val fields = (obj["fields"] as? JsonObject)?.toMap() ?: emptyMap()
            val deleted = (obj["deleted"] as? JsonPrimitive)?.booleanOrNull ?: false
            return CloudRecord(name, type, fields, deleted)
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
)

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
