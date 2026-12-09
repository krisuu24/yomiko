package com.krisuu24.yomiko

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.put
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit

private fun JsonElement?.obj(): JsonObject? = this as? JsonObject
private fun JsonElement?.arr(): JsonArray? = this as? JsonArray
private fun JsonElement?.str(): String? = (this as? JsonPrimitive)?.contentOrNull
private fun JsonElement?.dbl(): Double? = (this as? JsonPrimitive)?.doubleOrNull
private fun JsonElement?.bool(): Boolean? = (this as? JsonPrimitive)?.booleanOrNull

/** Client for a Suwayomi-Server (GraphQL). Same queries as the iOS app. */
class SuwayomiEngine(base: String, private val auth: String?, private val sourceId: String) : SourceEngine {
    private val base = base.trimEnd('/')
    override val headers: Map<String, String> = if (auth != null) mapOf("Authorization" to auth) else emptyMap()

    companion object {
        val http: OkHttpClient = OkHttpClient.Builder()
            .connectTimeout(30, TimeUnit.SECONDS)
            .readTimeout(120, TimeUnit.SECONDS)
            .build()
        private val parser = Json { ignoreUnknownKeys = true }
    }

    fun absolute(s: String?): String? {
        if (s.isNullOrEmpty()) return null
        if (s.startsWith("http://") || s.startsWith("https://")) return s
        return base + (if (s.startsWith("/")) s else "/$s")
    }

    private fun lit(s: String): String = JsonPrimitive(s).toString()

    // ---------------- transport ----------------

    private fun logFail(op: String, query: String, msg: String, body: String?, status: Int? = null) {
        val d = buildString {
            append("operation: $op\nserver: $base\nsource id: $sourceId\n")
            if (status != null) append("HTTP status: $status\n")
            append("query: ${query.take(500)}\n")
            if (body != null) append("response: ${body.take(700)}")
        }
        AppLog.add("error", "suwayomi", msg, source = "suwayomi:$sourceId", operation = op, details = d)
    }

    private suspend fun send(op: String, query: String, variables: JsonObject? = null): String =
        withContext(Dispatchers.IO) {
            val payload = buildJsonObject {
                put("query", query)
                if (variables != null) put("variables", variables)
            }
            val builder = Request.Builder().url("$base/api/graphql")
                .post(payload.toString().toRequestBody("application/json".toMediaType()))
            headers.forEach { (k, v) -> builder.header(k, v) }
            try {
                http.newCall(builder.build()).execute().use { resp ->
                    val text = resp.body?.string() ?: ""
                    if (resp.code == 401) {
                        logFail(op, query, "HTTP 401 Unauthorized", text, 401)
                        throw AppError("Unauthorized (401). Check the username/password. Only basic auth is supported.")
                    }
                    if (resp.code >= 400) {
                        logFail(op, query, "HTTP ${resp.code}", text, resp.code)
                        throw AppError("Server returned HTTP ${resp.code}. $CHECK_LOGS", "HTTP ${resp.code} for $op\n${text.take(500)}")
                    }
                    text
                }
            } catch (e: IOException) {
                logFail(op, query, e.message ?: "I/O error", null)
                throw AppError("Can't reach the server. $CHECK_LOGS", e.message)
            }
        }

    /** Parses the response; GraphQL errors become short messages (full text goes to the log). */
    private fun envelope(op: String, query: String, text: String): JsonObject {
        val obj = try { parser.parseToJsonElement(text) as? JsonObject } catch (e: Exception) { null }
        if (obj == null) {
            logFail(op, query, "Non-JSON response", text)
            throw AppError("Unexpected response from the server (is this Suwayomi?) $CHECK_LOGS",
                "Non-JSON response for $op:\n${text.take(500)}")
        }
        val errs = obj["errors"].arr()
        if (errs != null && errs.isNotEmpty()) {
            val msg = errs.mapNotNull { it.obj()?.get("message").str() }.joinToString(" | ")
            logFail(op, query, msg.ifEmpty { "GraphQL error" }, text)
            throw AppError("Server error: ${shortMessage(msg.ifEmpty { op })} $CHECK_LOGS", msg)
        }
        return obj
    }

    private suspend fun data(op: String, query: String, variables: JsonObject? = null): JsonObject {
        val text = send(op, query, variables)
        val obj = envelope(op, query, text)
        val d = obj["data"].obj()
        if (d == null) {
            logFail(op, query, "Empty data", text)
            throw AppError("Unexpected response from the server (is this Suwayomi?) $CHECK_LOGS", "Empty data for $op")
        }
        return d
    }

    // ---------------- sources ----------------

    suspend fun sources(): List<SmSource> {
        val d = data("sources", "query { sources { nodes { id name lang displayName iconUrl } } }")
        val nodes = d["sources"].obj()?.get("nodes").arr() ?: throw malformed("sources")
        return nodes.mapNotNull { n ->
            val o = n.obj() ?: return@mapNotNull null
            val id = o["id"].str() ?: return@mapNotNull null
            SmSource(id, o["name"].str() ?: id, o["lang"].str(), o["displayName"].str(), o["iconUrl"].str())
        }
    }

    suspend fun about(): String? = try {
        val d = data("aboutServer", "query { aboutServer { name version buildType } }")
        val a = d["aboutServer"].obj()
        "${a?.get("name").str() ?: "Suwayomi"} ${a?.get("version").str() ?: "?"} ${a?.get("buildType").str() ?: ""}".trim()
    } catch (e: Exception) { null }

    private fun malformed(op: String) =
        AppError("Unexpected response from the server (is this Suwayomi?) $CHECK_LOGS", "Missing fields in $op")

    // ---------------- listing ----------------

    private fun mangaToDto(m: JsonObject): EntryDto? {
        val id = m["id"].str() ?: return null
        return EntryDto(id, m["title"].str() ?: "?", absolute(m["thumbnailUrl"].str()),
            m["author"].str(), m["description"].str())
    }

    private suspend fun list(type: String, page: Int, query: String?): ListResult {
        val sb = StringBuilder("source:${lit(sourceId)}, type:$type, page:$page")
        if (query != null) sb.append(", query:${lit(query)}")
        val q = "mutation { fetchSourceManga(input:{$sb}) { hasNextPage mangas { id title thumbnailUrl author description } } }"
        val d = data("fetchSourceManga", q)
        val inner = d["fetchSourceManga"].obj() ?: throw malformed("fetchSourceManga")
        val mangas = inner["mangas"].arr() ?: throw malformed("fetchSourceManga")
        return ListResult(mangas.mapNotNull { it.obj()?.let(::mangaToDto) }, inner["hasNextPage"].bool() ?: mangas.isNotEmpty())
    }

    override suspend fun popular(page: Int) = list("POPULAR", page, null)
    override suspend fun search(query: String, page: Int) = list("SEARCH", page, query)

    override suspend fun details(url: String): EntryDto {
        val id = url.toIntOrNull() ?: throw AppError("Bad manga id")
        val d = data("manga", "query { manga(id: $id) { id title thumbnailUrl author description } }")
        return mangaToDto(d["manga"].obj() ?: throw malformed("manga")) ?: throw malformed("manga")
    }

    private fun parseChapters(arr: JsonArray?): List<JsonObject> = arr?.mapNotNull { it.obj() } ?: emptyList()

    override suspend fun chapters(url: String): List<ChapterDto> {
        val id = url.toIntOrNull() ?: throw AppError("Bad manga id")
        val fields = "id name chapterNumber uploadDate sourceOrder"
        var list: List<JsonObject>
        try {
            val d = data("fetchChapters", "mutation { fetchChapters(input:{mangaId:$id}) { chapters { $fields } } }")
            list = parseChapters(d["fetchChapters"].obj()?.get("chapters").arr())
        } catch (e: AppError) {
            if ((e.detail ?: e.message ?: "").contains("No chapters found")) {
                // the source returned nothing (e.g. no chapters in its language): try what the server already stores
                val cached = try {
                    parseChapters(data("chapters", "query { chapters(condition: {mangaId: $id}) { nodes { $fields } } }")["chapters"].obj()?.get("nodes").arr())
                } catch (e2: Exception) { emptyList() }
                if (cached.isNotEmpty()) list = cached
                else throw AppError("No chapters found for this title – the source has none in its language, or it was removed. Try the same source in another language. $CHECK_LOGS", e.detail)
            } else throw e
        }
        fun num(o: JsonObject): Double? = o["chapterNumber"].dbl()
        fun order(o: JsonObject): Int = (o["sourceOrder"].dbl() ?: 0.0).toInt()
        val sorted = if (list.all { (num(it) ?: -1.0) >= 0 })
            list.sortedWith(compareBy<JsonObject> { num(it) ?: 0.0 }.thenByDescending { order(it) })
        else list.sortedByDescending { order(it) }
        val df = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        return sorted.mapNotNull { c ->
            val cid = c["id"].str() ?: return@mapNotNull null
            val ms = c["uploadDate"].str()?.toDoubleOrNull() ?: 0.0
            val n = num(c)
            ChapterDto(cid, c["name"].str().orEmpty().ifEmpty { "Chapter ${n ?: 0.0}" },
                if (ms > 0) df.format(Date(ms.toLong())) else null,
                if (n != null && n >= 0) n else null, null)
        }
    }

    override suspend fun pages(url: String): List<String> {
        val id = url.toIntOrNull() ?: throw AppError("Bad chapter id")
        val d = data("fetchChapterPages", "mutation { fetchChapterPages(input:{chapterId:$id}) { pages } }")
        val pages = d["fetchChapterPages"].obj()?.get("pages").arr() ?: throw malformed("fetchChapterPages")
        return pages.mapNotNull { absolute(it.str()) }
    }
}
