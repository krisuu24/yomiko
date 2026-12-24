package com.krisuu24.yomiko

import android.content.Context
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** Folder (inside Yomiko's private files) with extension APKs that are loaded without being installed in Android. */
const val PRIVATE_EXT_DIR = "mihon-ext"

/** Runs JavaScript sources (LNReader plugins and Yomiko plugins). Implemented in src/native (QuickJS). */
interface JsRuntimeApi {
    suspend fun create(sourceId: String, code: String): SourceEngine
}

/** Loads Mihon extension APKs installed on the phone. Implemented in src/native. */
interface MihonHostApi {
    /** Highest extension API this build can run (1.5 with Yomiko's own API layer, 1.6 with Mihon's vendored one). */
    val maxLib: Double
    fun refresh(ctx: Context): List<MihonExtension>
    fun engine(sourceId: String): SourceEngine?
    suspend fun fetchImage(url: String): ByteArray?
}

/**
 * The native parts are compiled only when the build has them (see app/build.gradle.kts, -PyomikoNative).
 * They are looked up by reflection so the rest of the app builds either way.
 */
object Native {
    private val errors = HashMap<String, String>()

    private fun <T> create(cls: String): T? = try {
        @Suppress("UNCHECKED_CAST")
        Class.forName(cls).getDeclaredConstructor().newInstance() as T
    } catch (e: ClassNotFoundException) {
        errors[cls] = "not compiled into this build (the native sources failed to build in CI - see the release name and the CI log)"
        AppLog.add("warning", "native", "Native component $cls is not part of this build", details = e.toString())
        null
    } catch (e: Throwable) {
        errors[cls] = e.toString()
        AppLog.add("warning", "native", "Native component $cls could not start: ${e.message}", details = e.stackTraceToString().take(1500))
        null
    }

    val js: JsRuntimeApi? by lazy { create<JsRuntimeApi>(JS_CLASS) }
    val mihon: MihonHostApi? by lazy { create<MihonHostApi>(MIHON_CLASS) }

    private const val JS_CLASS = "com.krisuu24.yomiko.js.QuickJsRuntime"
    private const val MIHON_CLASS = "com.krisuu24.yomiko.mihon.MihonHost"

    /** Why the JS runtime is missing (null when it is there). */
    fun jsReason(): String? = if (js != null) null else errors[JS_CLASS] ?: "not available"

    fun mihonReason(): String? = if (mihon != null) null else errors[MIHON_CLASS] ?: "not available"

    /** One-paragraph summary for Settings → About. */
    fun status(): String =
        "JS / LNReader runtime: " + (jsReason()?.let { "NOT available – $it" } ?: "available") + "\n" +
            "Mihon extension host: " + (mihonReason()?.let { "NOT available – $it" } ?: "available, extension API up to ${mihon?.maxLib}")
}

/**
 * Runs a call into an extension. Normal exceptions are logged with their stack trace and passed on; Errors such as
 * NoSuchMethodError / NoClassDefFoundError (an extension built for another API than the host provides) are turned into a
 * readable AppError instead of crashing the whole app. Cancellation passes through untouched.
 */
suspend fun <T> guardNative(sourceId: String, op: String, block: suspend () -> T): T = try {
    block()
} catch (e: kotlinx.coroutines.CancellationException) {
    throw e
} catch (e: AppError) {
    throw e
} catch (e: Exception) {
    AppLog.add("error", "mihon", "${e.javaClass.simpleName}: ${e.message}", source = sourceId, operation = op,
        details = e.stackTraceToString().take(3000))
    throw e
} catch (e: Throwable) {
    AppLog.add("error", "mihon", "${e.javaClass.simpleName}: ${e.message}", source = sourceId, operation = op,
        details = "The extension called something this host doesn't provide.\n" + e.stackTraceToString().take(3000))
    throw AppError("This extension isn't compatible with Yomiko's host yet (${e.javaClass.simpleName}: ${shortMessage(e.message ?: "")}). $CHECK_LOGS",
        e.stackTraceToString().take(800))
}

/** Wraps an engine so that every call goes through [guardNative]. */
class GuardedEngine(private val id: String, private val inner: SourceEngine) : SourceEngine {
    override val headers: Map<String, String> get() = inner.headers
    override suspend fun popular(page: Int) = guardNative(id, "popular") { inner.popular(page) }
    override suspend fun search(query: String, page: Int) = guardNative(id, "search") { inner.search(query, page) }
    override suspend fun details(url: String) = guardNative(id, "details") { inner.details(url) }
    override suspend fun chapters(url: String) = guardNative(id, "chapters") { inner.chapters(url) }
    override suspend fun pages(url: String) = guardNative(id, "pages") { inner.pages(url) }
    override suspend fun content(url: String) = guardNative(id, "content") { inner.content(url) }
}

/** Creates the JS runtime on first use, so listing sources never starts QuickJS. */
class LazyJsEngine(private val sourceId: String, private val code: String) : SourceEngine {
    private var inner: SourceEngine? = null
    private val mutex = Mutex()

    private suspend fun eng(): SourceEngine = mutex.withLock {
        inner ?: (Native.js?.create(sourceId, code)
            ?: throw AppError("JS / LNReader sources are not available in this build: ${Native.jsReason()}. $CHECK_LOGS",
                "Build was made with -PyomikoNative=false, or the QuickJS component failed to compile.")).also { inner = it }
    }

    override val headers: Map<String, String> get() = inner?.headers ?: emptyMap()
    override suspend fun popular(page: Int) = eng().popular(page)
    override suspend fun search(query: String, page: Int) = eng().search(query, page)
    override suspend fun details(url: String) = eng().details(url)
    override suspend fun chapters(url: String) = eng().chapters(url)
    override suspend fun pages(url: String) = eng().pages(url)
    override suspend fun content(url: String) = eng().content(url)
}
