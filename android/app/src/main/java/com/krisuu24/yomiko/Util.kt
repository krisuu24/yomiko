package com.krisuu24.yomiko

import org.jsoup.Jsoup
import java.text.Normalizer
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.Locale

const val CHECK_LOGS = "Check Settings → Logs."

fun nowIso(): String = Instant.now().truncatedTo(ChronoUnit.SECONDS).toString()

/** English name of the language, independent of the phone's language ("en" and "English" -> "English"). */
fun langCanon(code: String?): String {
    var c = code?.trim() ?: return "Other"
    c = c.replace("\u200E", "").replace("\u200F", "")
    if (c.isEmpty()) return "Other"
    val low = c.lowercase()
    if (low == "all" || low == "multi") return "Multi-language"
    if (c.length <= 3 || (c.contains("-") && c.length <= 7)) {
        val n = Locale.forLanguageTag(c).getDisplayLanguage(Locale.ENGLISH)
        return if (n.isNotEmpty() && !n.equals(c, ignoreCase = true)) n else c.uppercase()
    }
    return c
}

fun langName(code: String?): String {
    var c = code?.trim() ?: return "Other"
    c = c.replace("\u200E", "").replace("\u200F", "")
    if (c.isEmpty()) return "Other"
    val low = c.lowercase()
    if (low == "all" || low == "multi") return "Multi-language"
    if (c.length <= 3 || (c.contains("-") && c.length <= 7)) {
        val n = Locale.forLanguageTag(c).getDisplayLanguage(Locale.getDefault())
        return if (n.isNotEmpty() && !n.equals(c, ignoreCase = true)) n.replaceFirstChar { it.uppercase() } else c.uppercase()
    }
    return c
}

fun shortMessage(s: String, max: Int = 110): String {
    val first = s.lineSequence().map { it.trim() }.firstOrNull { it.isNotEmpty() } ?: s.trim()
    return if (first.length > max) first.take(max) + "…" else first
}

fun normalizeTitle(s: String): String =
    Normalizer.normalize(s, Normalizer.Form.NFD).replace(Regex("\\p{M}+"), "").lowercase().filter { it.isLetterOrDigit() }

fun formatBytes(n: Long): String {
    if (n < 1024) return "$n B"
    val kb = n / 1024.0
    if (kb < 1024) return String.format(Locale.US, "%.0f KB", kb)
    val mb = kb / 1024.0
    if (mb < 1024) return String.format(Locale.US, "%.1f MB", mb)
    return String.format(Locale.US, "%.2f GB", mb / 1024.0)
}

fun formatSpeed(bytesPerSec: Double): String = formatBytes(bytesPerSec.toLong()) + "/s"

fun stableHash(s: String): String {
    var h = -3750763034362895579L          // FNV-1a 64 offset basis
    for (b in s.toByteArray(Charsets.UTF_8)) {
        h = h xor (b.toLong() and 0xff)
        h *= 1099511628211L
    }
    return java.lang.Long.toHexString(h)
}

/** Chapter HTML -> readable paragraphs (novels). */
fun htmlToParagraphs(html: String): List<String> {
    val doc = Jsoup.parse(html)
    val ps = doc.select("p").map { it.text().trim() }.filter { it.isNotEmpty() }
    if (ps.isNotEmpty()) return ps
    val lines = doc.body().wholeText().lines().map { it.trim() }.filter { it.isNotEmpty() }
    return if (lines.isEmpty()) listOf(doc.text()) else lines
}
