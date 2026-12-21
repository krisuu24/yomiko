package com.krisuu24.yomiko

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.util.UUID

// The JSON shapes below are identical to the iOS app, so .yomiko backups work on both platforms.

@Serializable
enum class SourceType {
    @SerialName("manga") MANGA,
    @SerialName("novel") NOVEL
}

@Serializable
data class Entry(
    val sourceId: String,
    val url: String,
    val title: String,
    val cover: String? = null,
    val author: String? = null,
    val summary: String? = null
) {
    val id: String get() = "$sourceId|$url"
}

@Serializable
data class Chapter(
    val url: String,
    val name: String,
    val date: String? = null,
    val number: Double? = null,
    val locked: Boolean? = null
)

fun chapterLocked(c: Chapter): Boolean {
    if (c.locked == true) return true
    val n = c.name.lowercase()
    return n.contains("\uD83D\uDD12") || n.contains("locked") || n.contains("premium") || n.contains("paid")
}

@Serializable
data class LibraryItem(
    val entry: Entry,
    val type: SourceType,
    val chapters: List<Chapter> = emptyList(),
    val read: Set<String> = emptySet(),
    val downloaded: Set<String> = emptySet(),
    val fresh: Set<String>? = null,
    val collections: Set<String>? = null
) {
    val id: String get() = entry.id
}

@Serializable
data class ReadProgress(val page: Int, val frac: Double, val total: Int, val updated: String)

@Serializable
data class ChapterInfo(val count: Int, val locked: Boolean)

@Serializable
data class HistoryItem(
    val entry: Entry,
    val type: SourceType,
    val chapterURL: String,
    val chapterName: String,
    val date: String,
    val page: Int? = null,
    val total: Int? = null
) {
    val id: String get() = entry.id + "||" + chapterURL
}

@Serializable
data class Repo(val url: String, val name: String)

@Serializable
data class InstalledSource(
    val id: String,
    val name: String,
    val lang: String? = null,
    val version: String,
    val type: SourceType,
    val iconUrl: String? = null,
    val site: String? = null,
    val origin: String? = null,
    val repoURL: String? = null
)

@Serializable
data class LibraryCollection(val id: String = UUID.randomUUID().toString(), val name: String)

@Serializable
data class YomikoBackup(
    val format: String = "yomiko-backup",
    val version: Int = 1,
    val exportedAt: String = "",
    val app: String? = null,
    val library: List<LibraryItem> = emptyList(),
    val progress: Map<String, ReadProgress> = emptyMap(),
    val repos: List<Repo> = emptyList(),
    val sources: List<InstalledSource> = emptyList(),
    val favoriteSources: List<String> = emptyList(),
    val pinnedLangs: List<String> = emptyList(),
    val collections: List<LibraryCollection>? = null,
    val readerOverrides: Map<String, String>? = null,
    val history: List<HistoryItem>? = null
)

@Serializable
data class SuwayomiConfig(val url: String, val username: String)

data class PendingOpen(val entry: Entry, val type: SourceType)

// ---- source layer DTOs (not serialized) ----

class AppError(message: String, val detail: String? = null) : Exception(message)

data class EntryDto(val url: String, val title: String, val cover: String?, val author: String?, val summary: String?)
data class ChapterDto(val url: String, val name: String, val date: String?, val number: Double?, val locked: Boolean?)
data class ListResult(val entries: List<EntryDto>, val hasNext: Boolean)
data class SmSource(val id: String, val name: String, val lang: String?, val displayName: String?, val iconUrl: String?)

interface SourceEngine {
    val headers: Map<String, String>
    suspend fun popular(page: Int): ListResult
    suspend fun search(query: String, page: Int): ListResult
    suspend fun details(url: String): EntryDto
    suspend fun chapters(url: String): List<ChapterDto>
    suspend fun pages(url: String): List<String> = throw AppError("This source has no page images.")
    suspend fun content(url: String): String = throw AppError("This source has no text content.")
}

/** What the in-app browser learned while the user passed a site's check (Cloudflare etc.): its cookies and the exact User-Agent. */
@Serializable
data class WebSession(val cookie: String, val ua: String, val time: Long = 0)

/** Entry of a Yomiko / LNReader repository index (same shape as LNReader's plugins.min.json). */
@Serializable
data class RemoteSource(
    val id: String,
    val name: String,
    val lang: String? = null,
    val version: String,
    val type: SourceType? = null,
    val url: String,
    val iconUrl: String? = null,
    val site: String? = null
)

/** Entry of a Mihon extension repository index (index.min.json). */
@Serializable
data class MihonIndexSource(val name: String = "", val lang: String = "", val id: String = "", val baseUrl: String = "")

@Serializable
data class MihonIndexEntry(
    val name: String,
    val pkg: String,
    val apk: String = "",
    val lang: String = "",
    val code: Long = 0,
    val version: String = "",
    val nsfw: Int = 0,
    val sources: List<MihonIndexSource> = emptyList(),
    val libVersion: String = "",          // extension API, e.g. "1.4" / "1.6" (new index formats)
    val apkUrl: String? = null,           // absolute APK address (new index formats)
    val iconUrl: String? = null
)

/** An installed Mihon extension APK that Yomiko loaded. */
data class MihonExtension(
    val pkg: String,
    val name: String,
    val versionName: String,
    val versionCode: Long,
    val libVersion: Double,
    val nsfw: Boolean,
    val sources: List<InstalledSource>,
    val error: String? = null,
    val isPrivate: Boolean = false        // loaded from Yomiko's own storage (no system install)
)
