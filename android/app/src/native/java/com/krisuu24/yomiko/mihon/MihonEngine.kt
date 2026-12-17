package com.krisuu24.yomiko.mihon

import com.krisuu24.yomiko.ChapterDto
import com.krisuu24.yomiko.EntryDto
import com.krisuu24.yomiko.ListResult
import com.krisuu24.yomiko.SourceEngine
import eu.kanade.tachiyomi.source.CatalogueSource
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.online.HttpSource
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

/** Adapts a Mihon [CatalogueSource] to Yomiko's source interface. */
class MihonEngine(val source: CatalogueSource) : SourceEngine {
    override val headers: Map<String, String> = emptyMap()

    private val titles = ConcurrentHashMap<String, String>()
    private val pageCache = ConcurrentHashMap<String, Page>()

    private fun toResult(p: MangasPage): ListResult {
        val entries = p.mangas.map { m ->
            titles[m.url] = m.title
            EntryDto(m.url, m.title, m.thumbnail_url, m.author ?: m.artist, m.description)
        }
        return ListResult(entries, p.hasNextPage)
    }

    override suspend fun popular(page: Int): ListResult = toResult(source.getPopularManga(page))

    override suspend fun search(query: String, page: Int): ListResult =
        toResult(source.getSearchManga(page, query, source.getFilterList()))

    private fun stub(url: String): SManga = SManga.create().apply {
        this.url = url
        title = titles[url] ?: ""
    }

    override suspend fun details(url: String): EntryDto {
        val m = stub(url)
        val d = source.getMangaDetails(m)
        val title = runCatching { d.title }.getOrNull()?.takeIf { it.isNotEmpty() } ?: m.title
        return EntryDto(url, title, d.thumbnail_url, d.author ?: d.artist, d.description)
    }

    override suspend fun chapters(url: String): List<ChapterDto> {
        val list = source.getChapterList(stub(url))
        val df = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val dtos = list.mapIndexed { idx, c ->
            idx to ChapterDto(
                c.url, c.name,
                if (c.date_upload > 0) df.format(Date(c.date_upload)) else null,
                if (c.chapter_number >= 0) c.chapter_number.toDouble() else null,
                null
            )
        }
        // Yomiko wants oldest first; sources return newest first
        val ordered = if (dtos.all { it.second.number != null })
            dtos.sortedWith(compareBy<Pair<Int, ChapterDto>> { it.second.number }.thenByDescending { it.first })
        else dtos.sortedByDescending { it.first }
        return ordered.map { it.second }
    }

    override suspend fun pages(url: String): List<String> {
        val ch = SChapter.create().apply {
            this.url = url
            name = ""
        }
        val pages = source.getPageList(ch)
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
        val http = source as? HttpSource ?: return null
        if (page.imageUrl.isNullOrEmpty()) page.imageUrl = http.getImageUrl(page)
        return http.getImage(page).use { it.body.bytes() }
    }
}
