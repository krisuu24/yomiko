package com.krisuu24.yomiko.mihon

import com.krisuu24.yomiko.AppError
import com.krisuu24.yomiko.AppLog
import com.krisuu24.yomiko.ChapterDto
import com.krisuu24.yomiko.EntryDto
import com.krisuu24.yomiko.ListResult
import com.krisuu24.yomiko.SourceEngine
import eu.kanade.tachiyomi.source.CatalogueSource
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.lang.reflect.InvocationTargetException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import kotlin.coroutines.Continuation
import kotlin.coroutines.intrinsics.suspendCoroutineUninterceptedOrReturn

/**
 * Adapts a Mihon source built against extensions-lib 1.4 – 1.6 (including Keiyoushi's KeiSource) to Yomiko's source interface.
 *
 * The 1.6 API moved details + chapters into one `getMangaUpdate(...)` call whose exact shape I could not read when this was
 * written, so those calls are made by reflection and matched by parameter types at run time (the signature is written to the log
 * if nothing matches). Manga / chapter objects returned by the source are kept and passed back, because they carry the
 * source's own "memo" data. Calls for one title are serialised (KeiSource rejects concurrent calls) and cached for 60 s.
 */
class MihonEngine(val source: CatalogueSource) : SourceEngine {
    override val headers: Map<String, String> = emptyMap()

    private class Update(val manga: SManga?, val chapters: List<SChapter>?)

    private val mangaCache = ConcurrentHashMap<String, SManga>()
    private val chapterCache = ConcurrentHashMap<String, SChapter>()
    private val pageCache = ConcurrentHashMap<String, Page>()
    private val locks = ConcurrentHashMap<String, Mutex>()
    private val updates = ConcurrentHashMap<String, Pair<Long, Update>>()

    // ------------------------------------------------------------------ reflection helpers

    private fun boxed(c: Class<*>): Class<*> = when (c) {
        java.lang.Integer.TYPE -> java.lang.Integer::class.java
        java.lang.Boolean.TYPE -> java.lang.Boolean::class.java
        java.lang.Long.TYPE -> java.lang.Long::class.java
        java.lang.Float.TYPE -> java.lang.Float::class.java
        java.lang.Double.TYPE -> java.lang.Double::class.java
        else -> c
    }

    private suspend fun callSuspend(name: String, vararg args: Any?): Any? {
        val m = source.javaClass.methods.firstOrNull { m ->
            m.name == name && m.parameterTypes.size == args.size + 1 && m.parameterTypes.last() == Continuation::class.java &&
                args.indices.all { i -> args[i] == null || boxed(m.parameterTypes[i]).isInstance(args[i]) }
        } ?: run {
            val sigs = source.javaClass.methods.filter { it.name == name }.joinToString("\n") { it.toString() }
            AppLog.add("error", "mihon", "No matching method $name on ${source.javaClass.name}", source = "mihon:${source.id}",
                operation = name, details = "args: ${args.map { it?.javaClass?.name }}\ncandidates:\n$sigs")
            throw AppError("This extension uses an API call Yomiko doesn't know ($name). Check Settings → Logs.")
        }
        return suspendCoroutineUninterceptedOrReturn<Any?> { cont ->
            try {
                m.invoke(source, *args, cont)
            } catch (e: InvocationTargetException) {
                throw e.targetException
            }
        }
    }

    private fun callPlain(name: String): Any? =
        source.javaClass.methods.firstOrNull { it.name == name && it.parameterTypes.isEmpty() }?.invoke(source)

    // ------------------------------------------------------------------ lists

    private fun toResult(p: MangasPage): ListResult {
        val entries = p.mangas.map { m ->
            mangaCache[m.url] = m
            EntryDto(m.url, m.title, m.thumbnail_url, m.author ?: m.artist, m.description)
        }
        return ListResult(entries, p.hasNextPage)
    }

    override suspend fun popular(page: Int): ListResult = toResult(callSuspend("getPopularManga", page) as MangasPage)

    override suspend fun search(query: String, page: Int): ListResult {
        val filters = callPlain("getFilterList")
        return toResult(callSuspend("getSearchManga", page, query, filters) as MangasPage)
    }

    // ------------------------------------------------------------------ details + chapters (getMangaUpdate in 1.6)

    private fun stub(url: String): SManga = SManga.create().apply {
        this.url = url
        title = ""
    }

    private suspend fun fetchUpdate(manga: SManga): Update {
        val m = source.javaClass.methods.firstOrNull { it.name == "getMangaUpdate" && it.parameterTypes.lastOrNull() == Continuation::class.java }
        if (m != null) {
            var bool = 0
            val args = m.parameterTypes.dropLast(1).map { t ->
                when {
                    SManga::class.java.isAssignableFrom(t) -> manga
                    List::class.java.isAssignableFrom(t) -> emptyList<Any>()
                    boxed(t) == java.lang.Boolean::class.java -> { bool++; true }
                    else -> null
                }
            }
            val r = suspendCoroutineUninterceptedOrReturn<Any?> { cont ->
                try {
                    m.invoke(source, *args.toTypedArray(), cont)
                } catch (e: InvocationTargetException) {
                    throw e.targetException
                }
            } ?: throw AppError("The extension returned nothing for this title.")
            var details: SManga? = null
            var chapters: List<SChapter>? = null
            for (g in r.javaClass.methods) {
                if (g.parameterTypes.isNotEmpty() || g.name == "getClass") continue
                val v = try { g.invoke(r) } catch (e: Exception) { null } ?: continue
                if (v is SManga && details == null) details = v
                else if (v is List<*> && chapters == null) {
                    val cs = v.filterIsInstance<SChapter>()
                    if (cs.isNotEmpty() || g.name.contains("chapter", ignoreCase = true)) chapters = cs
                }
            }
            return Update(details, chapters)
        }
        // older sources (API 1.4 / 1.5)
        val d = callSuspend("getMangaDetails", manga) as SManga
        val c = (callSuspend("getChapterList", d) as List<*>).filterIsInstance<SChapter>()
        return Update(d, c)
    }

    private suspend fun update(url: String): Update {
        val lock = locks.getOrPut(url) { Mutex() }
        return lock.withLock {
            val cached = updates[url]
            if (cached != null && System.currentTimeMillis() - cached.first < 60_000) return@withLock cached.second
            val u = fetchUpdate(mangaCache[url] ?: stub(url))
            u.manga?.let { mangaCache[url] = it }
            u.chapters?.forEach { chapterCache[it.url] = it }
            updates[url] = System.currentTimeMillis() to u
            u
        }
    }

    override suspend fun details(url: String): EntryDto {
        val u = update(url)
        val d = u.manga ?: mangaCache[url] ?: stub(url)
        val title = runCatching { d.title }.getOrNull().orEmpty()
        return EntryDto(url, title, d.thumbnail_url, d.author ?: d.artist, d.description)
    }

    override suspend fun chapters(url: String): List<ChapterDto> {
        val list = update(url).chapters ?: emptyList()
        val df = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val dtos = list.mapIndexed { idx, c ->
            idx to ChapterDto(
                c.url, c.name,
                if (c.date_upload > 0) df.format(Date(c.date_upload)) else null,
                if (c.chapter_number >= 0) c.chapter_number.toDouble() else null,
                null
            )
        }
        val ordered = if (dtos.all { it.second.number != null })
            dtos.sortedWith(compareBy<Pair<Int, ChapterDto>> { it.second.number }.thenByDescending { it.first })
        else dtos.sortedByDescending { it.first }
        return ordered.map { it.second }
    }

    // ------------------------------------------------------------------ pages

    override suspend fun pages(url: String): List<String> {
        val ch = chapterCache[url] ?: SChapter.create().apply {
            this.url = url
            name = ""
        }
        val pages = (callSuspend("getPageList", ch) as List<*>).filterIsInstance<Page>()
        val key = Integer.toHexString(url.hashCode())
        return pages.map { p ->
            val u = "mihon://${source.id}/$key/${p.index}"
            pageCache[u] = p
            u
        }
    }

    /** Downloads one page image with the extension's own HTTP client (headers, interceptors, cookies). */
    suspend fun fetchImage(url: String): ByteArray? {
        val page = pageCache[url] ?: return null
        if (page.imageUrl.isNullOrEmpty()) {
            val u = try { callSuspend("getImageUrl", page) as? String } catch (e: AppError) { null }
            if (!u.isNullOrEmpty()) page.imageUrl = u
        }
        val resp = callSuspend("getImage", page) as okhttp3.Response
        return resp.use { it.body.bytes() }
    }
}
