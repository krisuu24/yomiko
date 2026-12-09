package com.krisuu24.yomiko

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.util.concurrent.TimeUnit
import kotlin.math.pow

/** Chapter download queue with progress, speed and retries (manga). */
object DownloadManager {
    class DlJob(val entry: Entry, val type: SourceType, val chapter: Chapter) {
        var state by mutableStateOf("queued")          // queued | running | failed
        var error by mutableStateOf<String?>(null)
        var done by mutableIntStateOf(0)
        var total by mutableIntStateOf(0)
        var bytes by mutableLongStateOf(0L)
        var speed by mutableDoubleStateOf(0.0)
        @Volatile var cancelled = false
        val fraction: Float get() = if (total > 0) done.toFloat() / total else 0f
    }

    val jobs = mutableStateListOf<DlJob>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var worker: Job? = null
    private val http = OkHttpClient.Builder().connectTimeout(20, TimeUnit.SECONDS).readTimeout(45, TimeUnit.SECONDS).build()

    fun job(entryId: String, chapterUrl: String): DlJob? = jobs.firstOrNull { it.entry.id == entryId && it.chapter.url == chapterUrl }

    fun enqueue(entry: Entry, type: SourceType, chapter: Chapter, chapters: List<Chapter>) {
        if (type != SourceType.MANGA) { Store.message = "Only manga can be downloaded on Android for now."; return }
        if (job(entry.id, chapter.url) != null || Store.isDownloaded(entry, chapter)) return
        if (Store.item(entry.id) == null) Store.toggleLibrary(entry, type, chapters)
        jobs.add(DlJob(entry, type, chapter))
        pump()
    }

    fun cancel(j: DlJob) { j.cancelled = true; jobs.remove(j) }
    fun cancelAll() { jobs.toList().forEach { cancel(it) } }
    fun retry(j: DlJob) { j.state = "queued"; j.error = null; j.done = 0; j.bytes = 0; j.speed = 0.0; pump() }

    private fun pump() {
        if (worker?.isActive == true) return
        worker = scope.launch {
            while (true) {
                val j = jobs.firstOrNull { it.state == "queued" } ?: break
                run(j)
            }
        }
    }

    private suspend fun run(j: DlJob) {
        j.state = "running"
        val dir = Store.chapterDir(j.entry, j.chapter)
        try {
            val eng = Store.engine(j.entry.sourceId) ?: throw AppError("Source is not available.")
            dir.mkdirs()
            val pages = eng.pages(j.chapter.url)
            j.total = pages.size
            val start = System.currentTimeMillis()
            var bytes = 0L
            var offset = 0
            while (offset < pages.size) {
                if (j.cancelled) { dir.deleteRecursively(); return }
                val end = minOf(offset + 3, pages.size)
                val sizes = coroutineScope {
                    (offset until end).map { i -> async { fetchPage(pages[i], i, dir, eng.headers) } }.awaitAll()
                }
                bytes += sizes.sum()
                offset = end
                j.done = end
                j.bytes = bytes
                j.speed = bytes / maxOf(0.3, (System.currentTimeMillis() - start) / 1000.0)
            }
            if (j.cancelled) { dir.deleteRecursively(); return }
            withContext(Dispatchers.Main) {
                Store.markDownloaded(j.entry.id, j.chapter.url)
                jobs.remove(j)
            }
        } catch (e: Exception) {
            dir.deleteRecursively()
            j.state = "failed"
            j.error = e.message ?: "download failed"
            AppLog.add("error", "download", e.message ?: "download failed", source = j.entry.sourceId, operation = "download",
                details = "title: ${j.entry.title}\nchapter: ${j.chapter.name}\nchapter url: ${j.chapter.url}")
        }
    }

    private suspend fun fetchPage(url: String, i: Int, dir: File, headers: Map<String, String>): Long {
        var last = "unknown error"
        for (attempt in 0 until 12) {
            try {
                val b = Request.Builder().url(url)
                headers.forEach { (k, v) -> b.header(k, v) }
                http.newCall(b.build()).execute().use { resp ->
                    if (resp.code >= 400) last = "HTTP ${resp.code}"
                    else {
                        val bytes = resp.body?.bytes() ?: ByteArray(0)
                        if (bytes.isEmpty()) last = "empty response"
                        else {
                            File(dir, String.format("%04d.img", i)).writeBytes(bytes)
                            return bytes.size.toLong()
                        }
                    }
                }
            } catch (e: Exception) { last = e.message ?: "I/O error" }
            delay((1.7.pow(attempt + 1.0).coerceAtMost(15.0) * 1000).toLong())
        }
        throw AppError("Page ${i + 1} failed after retries: $last")
    }

    fun dirSize(f: File): Long = f.walkTopDown().filter { it.isFile }.sumOf { it.length() }
}
