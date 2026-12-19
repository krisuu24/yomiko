package com.krisuu24.yomiko

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import okhttp3.Request
import java.io.File
import java.io.IOException

@Serializable
data class GhAsset(val name: String = "", val browser_download_url: String = "", val size: Long = 0)

@Serializable
data class GhRelease(
    val tag_name: String,
    val name: String? = null,
    val html_url: String = "",
    val body: String? = null,
    val draft: Boolean = false,
    val prerelease: Boolean = false,
    val assets: List<GhAsset> = emptyList()
)

data class UpdateInfo(val version: String, val notes: String, val pageUrl: String, val apkUrl: String?, val size: Long)

/** Looks for a newer Android release on GitHub (tags `android-v1.0.N`, asset `Yomiko-1.0.N-android.apk`). */
object Updater {
    const val REPO = "krisuu24/yomiko"
    private val json = Json { ignoreUnknownKeys = true }

    private fun parts(v: String): List<Int> = v.trim().removePrefix("v").split('.', '-', ' ').mapNotNull { it.toIntOrNull() }

    fun isNewer(latest: String, current: String): Boolean {
        val a = parts(latest)
        val b = parts(current)
        for (i in 0 until maxOf(a.size, b.size)) {
            val x = a.getOrElse(i) { 0 }
            val y = b.getOrElse(i) { 0 }
            if (x != y) return x > y
        }
        return false
    }

    suspend fun latest(): UpdateInfo? = withContext(Dispatchers.IO) {
        try {
            val req = Request.Builder().url("https://api.github.com/repos/$REPO/releases?per_page=30")
                .header("Accept", "application/vnd.github+json").header("User-Agent", "Yomiko").build()
            val text = SuwayomiEngine.http.newCall(req).execute().use { r ->
                val body = r.body.string()
                if (r.code >= 400) throw AppError("GitHub answered HTTP ${r.code}. $CHECK_LOGS", body.take(300))
                body
            }
            val releases = json.decodeFromString<List<GhRelease>>(text)
                .filter { !it.draft && !it.prerelease && it.tag_name.startsWith("android-v") }
            val best = releases.maxWithOrNull { a, b ->
                if (isNewer(a.tag_name.removePrefix("android-v"), b.tag_name.removePrefix("android-v"))) 1 else -1
            } ?: return@withContext null
            val apk = best.assets.firstOrNull { it.name.endsWith(".apk") }
            UpdateInfo(best.tag_name.removePrefix("android-v"), (best.body ?: "").trim().take(600), best.html_url, apk?.browser_download_url, apk?.size ?: 0)
        } catch (e: IOException) {
            throw AppError("Can't reach GitHub. $CHECK_LOGS", e.message)
        }
    }

    suspend fun download(u: UpdateInfo): File = withContext(Dispatchers.IO) {
        val url = u.apkUrl ?: throw AppError("This release has no APK attached.")
        try {
            val dir = File(Store.appContext().cacheDir, "apk").apply { mkdirs() }
            val out = File(dir, "Yomiko-${u.version}-android.apk")
            val req = Request.Builder().url(url).header("User-Agent", "Yomiko").build()
            SuwayomiEngine.http.newCall(req).execute().use { r ->
                if (r.code >= 400) throw AppError("HTTP ${r.code} while downloading the update. $CHECK_LOGS", url)
                r.body.byteStream().use { input -> out.outputStream().use { input.copyTo(it) } }
            }
            out
        } catch (e: IOException) {
            throw AppError("Download failed. $CHECK_LOGS", "$url\n${e.message}")
        }
    }
}
