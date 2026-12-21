package com.krisuu24.yomiko.js

import android.util.Base64
import com.dokar.quickjs.*
import com.dokar.quickjs.binding.*
import com.krisuu24.yomiko.AppError
import com.krisuu24.yomiko.AppLog
import com.krisuu24.yomiko.CHECK_LOGS
import com.krisuu24.yomiko.ChapterDto
import com.krisuu24.yomiko.EntryDto
import com.krisuu24.yomiko.JsRuntimeApi
import com.krisuu24.yomiko.ListResult
import com.krisuu24.yomiko.SourceEngine
import com.krisuu24.yomiko.Store
import com.krisuu24.yomiko.shortMessage
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.add
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

/** Entry point found by reflection (see NativeApi.kt). */
class QuickJsRuntime : JsRuntimeApi {
    override suspend fun create(sourceId: String, code: String): SourceEngine = JsSourceEngine.create(sourceId, code)
}

private class MemCookieJar : CookieJar {
    private val jar = ConcurrentHashMap<String, List<Cookie>>()
    override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
        val old = jar[url.host].orEmpty().filter { c -> cookies.none { it.name == c.name } }
        jar[url.host] = old + cookies
    }
    override fun loadForRequest(url: HttpUrl): List<Cookie> {
        val own = jar[url.host].orEmpty().filter { it.matches(url) }
        val session = Store.webCookiesFor(url)                 // cookies saved from the in-app browser win
        return session + own.filter { c -> session.none { it.name == c.name } }
    }
}

/**
 * Runs one Yomiko / LNReader plugin in its own QuickJS instance.
 *
 * The instance lives inside one coroutine (the documented `quickJs { }` form) that answers requests sent through a channel,
 * so every call into QuickJS happens sequentially in the same place - no thread-safety questions, no reliance on how a
 * long-lived instance is created in a given library version.
 */
class JsSourceEngine private constructor(private val sourceId: String) : SourceEngine {
    private class EvalRequest(val code: String, val result: CompletableDeferred<String>)

    private val dom = JsDom()
    private val requests = Channel<EvalRequest>(Channel.UNLIMITED)
    private val ready = CompletableDeferred<Unit>()
    @Volatile private var failure: Throwable? = null
    private val parser = Json { ignoreUnknownKeys = true }
    override var headers: Map<String, String> = emptyMap()
        private set

    companion object {
        private const val UA = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36"
        private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
        private val client: OkHttpClient = OkHttpClient.Builder()
            .cookieJar(MemCookieJar())
            .connectTimeout(30, TimeUnit.SECONDS).readTimeout(60, TimeUnit.SECONDS)
            .build()

        /** User-Agent of a saved in-app-browser session for this URL (clearance cookies only work with the same one). */
        private fun sessionUa(url: String): String? = try {
            java.net.URI(url).host?.let { Store.webSessionFor(it)?.ua }
        } catch (e: Exception) {
            null
        }

        private fun asset(name: String) = Store.appContext().assets.open(name).bufferedReader().use { it.readText() }

        suspend fun create(sourceId: String, code: String): JsSourceEngine {
            val engine = JsSourceEngine(sourceId)
            engine.start(code)
            try {
                engine.ready.await()
            } catch (e: kotlinx.coroutines.CancellationException) {
                throw e
            } catch (e: Throwable) {
                AppLog.add("error", "source", "Could not load the source: ${e.message}", source = sourceId, operation = "load",
                    details = "type: ${if (code.contains("popularNovels")) "LNReader plugin" else "Yomiko plugin"}\n${e.stackTraceToString().take(1500)}")
                throw if (e is AppError) e else AppError(shortMessage(e.message ?: "load failed") + " $CHECK_LOGS", e.message)
            }
            return engine
        }

        private suspend fun fetchText(url: String, headersJson: String): String = withContext(Dispatchers.IO) {
            val rb = Request.Builder().url(url).header("User-Agent", UA)
            Json.parseToJsonElement(headersJson).jsonObject.forEach { (k, v) -> rb.header(k, v.jsonPrimitive.content) }
            sessionUa(url)?.let { rb.header("User-Agent", it) }
            client.newCall(rb.build()).execute().use { r ->
                val text = r.body.string()
                if (r.code >= 400) throw Exception("HTTP ${r.code}")
                text
            }
        }

        private suspend fun fetchRaw(url: String, optsJson: String): String = withContext(Dispatchers.IO) {
            val o = Json.parseToJsonElement(optsJson).jsonObject
            val method = (o["method"] as? JsonPrimitive)?.contentOrNull?.uppercase() ?: "GET"
            val body = (o["body"] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.contentOrNull
            val binary = (o["binary"] as? JsonPrimitive)?.booleanOrNull == true
            val rb = Request.Builder().url(url).header("User-Agent", UA)
            var contentType: String? = null
            (o["headers"] as? JsonObject)?.forEach { (k, v) ->
                val value = (v as? JsonPrimitive)?.contentOrNull ?: return@forEach
                if (k.equals("content-type", ignoreCase = true)) contentType = value
                rb.header(k, value)
            }
            sessionUa(url)?.let { rb.header("User-Agent", it) }
            if (method == "GET" || method == "HEAD") rb.method(method, null)
            else rb.method(method, (body ?: "").toRequestBody((contentType ?: "application/x-www-form-urlencoded").toMediaTypeOrNull()))
            client.newCall(rb.build()).execute().use { r ->
                val bytes = r.body.bytes()
                val charset = r.body.contentType()?.charset(Charsets.UTF_8) ?: Charsets.UTF_8
                buildJsonObject {
                    put("status", r.code)
                    put("url", r.request.url.toString())
                    put("headers", buildJsonObject { r.headers.names().forEach { n -> put(n.lowercase(), r.header(n) ?: "") } })
                    put("body", if (binary) "" else String(bytes, charset))
                    if (binary) put("bodyB64", Base64.encodeToString(bytes, Base64.NO_WRAP))
                }.toString()
            }
        }
    }

    private fun start(code: String) {
        val isLN = code.contains("popularNovels")
        scope.launch {
            try {
                quickJs {
                    function("__log") { args -> android.util.Log.d("YomikoJS[$sourceId]", args.joinToString(" ")); null }
                    function("__dom") { args -> dom.op(args[0] as String, (args[1] as Number).toInt(), args[2] as String, args[3] as String) }
                    function("__selectAll") { args -> dom.selectAll(args[0] as String, args[1] as String) }
                    asyncFunction("__sleep") { args -> delay((args[0] as Number).toLong()); null }
                    asyncFunction("__fetchText") { args -> fetchText(args[0] as String, args[1] as String) }
                    asyncFunction("__fetchRaw") { args -> fetchRaw(args[0] as String, args[1] as String) }

                    evaluate<Any?>(asset("prelude.js"))
                    if (isLN) {                                   // LNReader plugin (CommonJS)
                        evaluate<Any?>(asset("lnshim.js"))
                        evaluate<Any?>(
                            "(function(){ var module = {exports:{}}; (function(exports, module, require){\n" + code +
                                "\n})(module.exports, module, __require); __initLN(module.exports); })();"
                        )
                    } else {
                        evaluate<Any?>(code)                      // Yomiko plugin: var source = {...}
                    }
                    val ok = evaluate<Boolean>("typeof source !== 'undefined' && source !== null")
                    if (!ok) throw AppError("The source did not define a `source` object. $CHECK_LOGS")
                    val h = evaluate<String>("source.headers ? JSON.stringify(source.headers) : '{}'")
                    headers = parser.parseToJsonElement(h).jsonObject.mapValues { it.value.jsonPrimitive.content }
                    ready.complete(Unit)

                    for (r in requests) {
                        try {
                            r.result.complete(evaluate<String>(r.code))
                        } catch (e: Throwable) {
                            r.result.completeExceptionally(e)
                        }
                    }
                }
            } catch (e: Throwable) {
                failure = e
                ready.completeExceptionally(e)
                requests.close()
                while (true) {                                           // nobody left to answer: fail what is waiting
                    val r = requests.tryReceive().getOrNull() ?: break
                    r.result.completeExceptionally(e)
                }
            }
        }
    }

    // ------------------------------------------------------------------ calls

    private suspend fun call(name: String, args: List<Any?>): String {
        try {
            val argsJson = buildJsonArray {
                for (a in args) when (a) {
                    null -> add(JsonNull)
                    is Number -> add(a)
                    is Boolean -> add(a)
                    is JsonElement -> add(a)
                    else -> add(a.toString())
                }
            }.toString()
            failure?.let { throw it }
            val r = EvalRequest("await __callJson(${JsonPrimitive(name)}, ${JsonPrimitive(argsJson)})", CompletableDeferred())
            try {
                requests.send(r)
            } catch (c: kotlinx.coroutines.channels.ClosedSendChannelException) {
                throw failure ?: c
            }
            return kotlinx.coroutines.withTimeout(90_000) { r.result.await() }
        } catch (e: kotlinx.coroutines.CancellationException) {
            if (e is kotlinx.coroutines.TimeoutCancellationException) {
                AppLog.add("error", "source", "The source did not answer within 90 seconds", source = sourceId, operation = name,
                    details = "source: $sourceId\nmethod: $name")
                throw AppError("The source did not answer in time. $CHECK_LOGS")
            }
            throw e                                   // the screen was closed - not an error
        } catch (e: Throwable) {
            AppLog.add("error", "source", e.message ?: "plugin error", source = sourceId, operation = name,
                details = "source: $sourceId\nmethod: $name\nargs: ${args.toString().take(300)}\n${e.stackTraceToString().take(1200)}")
            throw AppError(shortMessage(e.message ?: "plugin error") + " $CHECK_LOGS", e.message)
        } finally {
            dom.clear()
        }
    }

    private fun JsonObject.str(k: String): String? = (this[k] as? JsonPrimitive)?.contentOrNull

    private fun parseList(text: String): ListResult {
        val o = parser.parseToJsonElement(text).jsonObject
        val arr = (o["entries"] as? JsonArray) ?: JsonArray(emptyList())
        val entries = arr.mapNotNull { e ->
            val eo = e as? JsonObject ?: return@mapNotNull null
            val url = eo.str("url") ?: return@mapNotNull null
            EntryDto(url, eo.str("title") ?: "?", eo.str("cover"), eo.str("author"), eo.str("summary"))
        }
        return ListResult(entries, (o["hasNext"] as? JsonPrimitive)?.booleanOrNull ?: entries.isNotEmpty())
    }

    override suspend fun popular(page: Int) = parseList(call("popular", listOf(page, JsonObject(emptyMap()))))
    override suspend fun search(query: String, page: Int) = parseList(call("search", listOf(query, page, JsonObject(emptyMap()))))

    override suspend fun details(url: String): EntryDto {
        val o = parser.parseToJsonElement(call("details", listOf(url))).jsonObject
        return EntryDto(url, o.str("title") ?: "", o.str("cover"), o.str("author"), o.str("summary"))
    }

    override suspend fun chapters(url: String): List<ChapterDto> {
        val arr = parser.parseToJsonElement(call("chapters", listOf(url))).jsonArray
        return arr.mapNotNull { c ->
            val co = c as? JsonObject ?: return@mapNotNull null
            val u = co.str("url") ?: return@mapNotNull null
            ChapterDto(u, co.str("name") ?: "Chapter", co.str("date"),
                (co["number"] as? JsonPrimitive)?.doubleOrNull, (co["locked"] as? JsonPrimitive)?.booleanOrNull)
        }
    }

    override suspend fun content(url: String): String =
        parser.parseToJsonElement(call("content", listOf(url))).jsonPrimitive.content
}
