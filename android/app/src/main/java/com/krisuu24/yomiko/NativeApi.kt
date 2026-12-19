package com.krisuu24.yomiko

import android.content.Context
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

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
    private fun <T> create(cls: String): T? = try {
        @Suppress("UNCHECKED_CAST")
        Class.forName(cls).getDeclaredConstructor().newInstance() as T
    } catch (e: Throwable) {
        AppLog.add("warning", "native", "Native component $cls is not available in this build", details = e.toString())
        null
    }

    val js: JsRuntimeApi? by lazy { create<JsRuntimeApi>("com.krisuu24.yomiko.js.QuickJsRuntime") }
    val mihon: MihonHostApi? by lazy { create<MihonHostApi>("com.krisuu24.yomiko.mihon.MihonHost") }
}

/** Creates the JS runtime on first use, so listing sources never starts QuickJS. */
class LazyJsEngine(private val sourceId: String, private val code: String) : SourceEngine {
    private var inner: SourceEngine? = null
    private val mutex = Mutex()

    private suspend fun eng(): SourceEngine = mutex.withLock {
        inner ?: (Native.js?.create(sourceId, code)
            ?: throw AppError("JS / LNReader sources are not included in this build. $CHECK_LOGS",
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
