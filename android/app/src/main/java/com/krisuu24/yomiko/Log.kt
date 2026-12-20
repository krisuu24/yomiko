package com.krisuu24.yomiko

import android.os.Build
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.serialization.Serializable
import java.util.UUID

@Serializable
data class LogEntry(
    val id: String = UUID.randomUUID().toString(),
    val date: String = nowIso(),
    val level: String,
    val category: String,
    val source: String? = null,
    val operation: String? = null,
    val message: String,
    val details: String? = null
)

object AppLog {
    var entries by mutableStateOf(listOf<LogEntry>())
        private set

    fun load(list: List<LogEntry>) { entries = list }

    @Synchronized
    fun add(level: String, category: String, message: String, source: String? = null,
            operation: String? = null, details: String? = null) {
        // leaving a screen cancels its coroutines - that is not a failure of the source
        if (message.contains("left the composition") || details?.contains("CancellationException") == true) return
        val e = LogEntry(level = level, category = category, source = source, operation = operation,
            message = message, details = details)
        entries = (listOf(e) + entries).take(300)
        Store.saveLogs(entries)
    }

    fun clear() {
        entries = emptyList()
        Store.saveLogs(entries)
    }

    fun report(list: List<LogEntry>): String {
        val sb = StringBuilder()
        sb.append("Yomiko ${Store.versionName()} (Android) by Krisuu24\n")
        sb.append("Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT}) · ${Build.MANUFACTURER} ${Build.MODEL}\n")
        val s = Store.suwayomi
        if (s != null) {
            val host = runCatching { java.net.URI(s.url).host }.getOrNull() ?: s.url
            sb.append("Suwayomi server: $host (auth: ${if (s.username.isEmpty()) "none" else "basic"})\n")
        } else sb.append("Suwayomi server: not configured\n")
        sb.append("Library: ${Store.library.size} titles\n")
        sb.append("Installed sources (${Store.installed.size}): ")
        sb.append(Store.installed.take(80).joinToString(", ") { "${it.name} [${it.id}] v${it.version}" }).append("\n")
        sb.append("Generated: ${nowIso()}\n")
        sb.append("\n===== LOG (${list.size} entries, newest first) =====\n")
        for (e in list) {
            sb.append("\n[${e.date}] ${e.level.uppercase()} ${e.category}")
            e.source?.let { sb.append(" source=$it") }
            e.operation?.let { sb.append(" op=$it") }
            sb.append("\n  ${e.message}\n")
            e.details?.let { d -> sb.append(d.lines().joinToString("\n") { "    $it" }).append("\n") }
        }
        return sb.toString()
    }
}
