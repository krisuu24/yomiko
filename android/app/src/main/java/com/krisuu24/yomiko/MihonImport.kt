package com.krisuu24.yomiko

import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import java.io.ByteArrayInputStream
import java.util.zip.GZIPInputStream

class MihonChapter { var url = ""; var name = ""; var read = false; var number = -1f }
class MihonManga {
    var source = 0L; var url = ""; var title = ""; var author = ""; var description = ""; var favorite = true
    val chapters = mutableListOf<MihonChapter>()
}
class MihonBackup { val manga = mutableListOf<MihonManga>(); val sourceNames = mutableMapOf<Long, String>() }

private class ProtoReader(private val data: ByteArray) {
    private var pos = 0
    fun hasMore() = pos < data.size
    fun varint(): Long {
        var result = 0L
        var shift = 0
        while (true) {
            if (pos >= data.size || shift >= 64) throw AppError("Corrupted backup (bad varint)")
            val b = data[pos++].toInt() and 0xff
            result = result or ((b and 0x7f).toLong() shl shift)
            if ((b and 0x80) == 0) return result
            shift += 7
        }
    }
    fun tag(): Pair<Int, Int>? {
        if (!hasMore()) return null
        val v = varint()
        return (v ushr 3).toInt() to (v and 7).toInt()
    }
    fun bytes(): ByteArray {
        val n = varint()
        if (n < 0 || n > data.size - pos) throw AppError("Corrupted backup (bad length)")
        val out = data.copyOfRange(pos, pos + n.toInt())
        pos += n.toInt()
        return out
    }
    fun fixed32(): Int {
        if (pos + 4 > data.size) throw AppError("Corrupted backup (bad fixed32)")
        var v = 0
        for (i in 0 until 4) v = v or ((data[pos + i].toInt() and 0xff) shl (8 * i))
        pos += 4
        return v
    }
    fun skip(wire: Int) {
        when (wire) {
            0 -> varint()
            1 -> { if (pos + 8 > data.size) throw AppError("Corrupted backup"); pos += 8 }
            2 -> bytes()
            5 -> fixed32()
            else -> throw AppError("Unsupported protobuf wire type $wire")
        }
    }
}

object MihonImport {
    private fun text(b: ByteArray) = String(b, Charsets.UTF_8)

    fun parse(file: ByteArray): MihonBackup {
        val raw = if (file.size > 2 && file[0] == 0x1f.toByte() && file[1] == 0x8b.toByte())
            try { GZIPInputStream(ByteArrayInputStream(file)).readBytes() } catch (e: Exception) { throw AppError("Could not decompress the backup: ${e.message}") }
        else file
        val r = ProtoReader(raw)
        val out = MihonBackup()
        while (true) {
            val (f, w) = r.tag() ?: break
            if (f == 1 && w == 2) out.manga.add(parseManga(r.bytes()))
            else if (f == 101 && w == 2) {
                val sr = ProtoReader(r.bytes())
                var name = ""
                var id = 0L
                while (true) {
                    val (sf, sw) = sr.tag() ?: break
                    if (sf == 1 && sw == 2) name = text(sr.bytes())
                    else if (sf == 2 && sw == 0) id = sr.varint()
                    else sr.skip(sw)
                }
                out.sourceNames[id] = name
            } else r.skip(w)
        }
        return out
    }

    private fun parseManga(bytes: ByteArray): MihonManga {
        val m = MihonManga()
        val r = ProtoReader(bytes)
        while (true) {
            val (f, w) = r.tag() ?: break
            when {
                f == 1 && w == 0 -> m.source = r.varint()
                f == 2 && w == 2 -> m.url = text(r.bytes())
                f == 3 && w == 2 -> m.title = text(r.bytes())
                f == 5 && w == 2 -> m.author = text(r.bytes())
                f == 6 && w == 2 -> m.description = text(r.bytes())
                f == 16 && w == 2 -> m.chapters.add(parseChapter(r.bytes()))
                f == 100 && w == 0 -> m.favorite = r.varint() != 0L
                else -> r.skip(w)
            }
        }
        return m
    }

    private fun parseChapter(bytes: ByteArray): MihonChapter {
        val c = MihonChapter()
        val r = ProtoReader(bytes)
        while (true) {
            val (f, w) = r.tag() ?: break
            when {
                f == 1 && w == 2 -> c.url = text(r.bytes())
                f == 2 && w == 2 -> c.name = text(r.bytes())
                f == 4 && w == 0 -> c.read = r.varint() != 0L
                f == 9 && w == 5 -> c.number = java.lang.Float.intBitsToFloat(r.fixed32())
                else -> r.skip(w)
            }
        }
        return c
    }

    class Report(val summary: String, val problems: List<String>)

    /** Matches each Mihon title on the Suwayomi server (same source, exact title) and adds it to the library. */
    suspend fun importBackup(file: ByteArray, onProgress: (Int, Int) -> Unit): Report {
        if (Store.suwayomi == null)
            throw AppError("Connect to your Suwayomi server first (Settings → Suwayomi). Mihon sources are served through it.")
        val backup = try { parse(file) } catch (e: AppError) {
            AppLog.add("error", "import", e.message ?: "parse error", operation = "mihon-parse", details = "file size: ${file.size} bytes")
            throw e
        }
        val favs = backup.manga.filter { it.favorite }
        var done = 0
        onProgress(0, favs.size)
        val problems = mutableListOf<String>()
        val missing = mutableMapOf<Long, Int>()
        val jobs = mutableListOf<Triple<MihonManga, String, SourceEngine>>()
        for (m in favs) {
            val key = "suwayomi:${m.source}"
            val eng = if (Store.installed.any { it.id == key }) Store.engine(key) else null
            if (eng != null) jobs.add(Triple(m, key, eng)) else { missing[m.source] = (missing[m.source] ?: 0) + 1; done++ }
        }
        var imported = 0; var merged = 0; var notFound = 0; var failed = 0
        for (batch in jobs.chunked(4)) {
            val outcomes = coroutineScope { batch.map { (m, key, eng) -> async { importOne(m, key, eng) } }.awaitAll() }
            val items = mutableListOf<LibraryItem>()
            for (o in outcomes) {
                done++
                when (o) {
                    is Outcome.Ok -> items.add(o.item)
                    is Outcome.NotFound -> { notFound++; problems.add("Not found on the server: ${o.title}") }
                    is Outcome.Failed -> { failed++; problems.add("${o.title}: ${o.message}") }
                }
            }
            val (a, mg) = Store.mergeImported(items)
            imported += a; merged += mg
            onProgress(done, favs.size)
        }
        var missingTitles = 0
        for ((src, n) in missing.entries.sortedByDescending { it.value }) {
            missingTitles += n
            problems.add(0, "Source missing on the server: ${backup.sourceNames[src] ?: src.toString()} ($n titles). Install its extension in Suwayomi and import again.")
        }
        val summary = "Imported $imported, merged $merged, not found $notFound, failed $failed, skipped (missing source) $missingTitles."
        AppLog.add(if (failed + notFound + missingTitles > 0) "warning" else "info", "import", summary,
            operation = "mihon-import", details = problems.take(60).joinToString("\n"))
        return Report(summary, problems)
    }

    private sealed class Outcome {
        class Ok(val item: LibraryItem) : Outcome()
        class NotFound(val title: String) : Outcome()
        class Failed(val title: String, val message: String) : Outcome()
    }

    private suspend fun importOne(m: MihonManga, key: String, eng: SourceEngine): Outcome {
        return try {
            val res = eng.search(m.title, 1)
            val norm = normalizeTitle(m.title)
            val hit = res.entries.firstOrNull { normalizeTitle(it.title) == norm } ?: return Outcome.NotFound(m.title)
            val ch = eng.chapters(hit.url)
            val readNums = HashSet<Long>()
            val readNames = HashSet<String>()
            for (c in m.chapters) if (c.read) {
                if (c.number >= 0) readNums.add(Math.round(c.number.toDouble() * 1000)) else readNames.add(normalizeTitle(c.name))
            }
            val chapters = ch.map { Chapter(it.url, it.name, it.date, it.number, it.locked) }
            val read = HashSet<String>()
            for (c in ch) {
                val n = c.number
                if ((n != null && n >= 0 && Math.round(n * 1000) in readNums) || normalizeTitle(c.name) in readNames) read.add(c.url)
            }
            val entry = Entry(key, hit.url, hit.title, hit.cover, hit.author ?: m.author.ifEmpty { null }, hit.summary ?: m.description.ifEmpty { null })
            Outcome.Ok(LibraryItem(entry, SourceType.MANGA, chapters, read))
        } catch (e: Exception) {
            Outcome.Failed(m.title, e.message ?: "error")
        }
    }
}
