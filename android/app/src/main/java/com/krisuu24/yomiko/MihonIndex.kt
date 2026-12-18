package com.krisuu24.yomiko

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.decodeFromJsonElement
import java.io.ByteArrayInputStream
import java.util.zip.GZIPInputStream

/**
 * Reads Mihon extension repository indexes in every format seen in the wild:
 *  - `index.pb`        gzip-compressed Protocol Buffers (Keiyoushi's current catalog; `index.min.json` there is only a stub now)
 *  - `index.json`      new JSON format: { extensionList: { extensions: [ { packageName, resources{apkUrl,iconUrl}, extensionLib, ... } ] } }
 *  - `index.min.json`  legacy array: [ { name, pkg, apk, lang, code, version, nsfw, sources } ]
 *
 * The protobuf is decoded structurally (no .proto needed): a message that carries an extension package name is an extension,
 * and its fields are read by their usual numbers with fallbacks by shape, so small schema changes don't break browsing.
 */
object MihonIndex {
    private val json = Json { ignoreUnknownKeys = true }

    fun parse(data: ByteArray): List<MihonIndexEntry> {
        val raw = gunzipIfNeeded(data)
        if (raw.isEmpty()) return emptyList()
        val first = raw[0].toInt().toChar()
        return try {
            if (first == '{' || first == '[') parseJson(String(raw, Charsets.UTF_8)) else parseProto(raw)
        } catch (e: Exception) {
            emptyList()
        }
    }

    private fun gunzipIfNeeded(d: ByteArray): ByteArray {
        if (d.size > 2 && d[0] == 0x1f.toByte() && d[1] == 0x8b.toByte()) {
            return GZIPInputStream(ByteArrayInputStream(d)).use { it.readBytes() }
        }
        return d
    }

    // ------------------------------------------------------------------ JSON

    private fun JsonObject.s(k: String): String? = (this[k] as? JsonPrimitive)?.contentOrNull

    fun parseJson(text: String): List<MihonIndexEntry> {
        val el = json.parseToJsonElement(text)
        if (el is JsonArray) return json.decodeFromJsonElement<List<MihonIndexEntry>>(el)
        val obj = el as? JsonObject ?: return emptyList()
        val exts = (obj["extensionList"] as? JsonObject)?.get("extensions") as? JsonArray ?: return emptyList()
        return exts.mapNotNull { (it as? JsonObject)?.let(::fromNewJson) }
    }

    private fun fromNewJson(o: JsonObject): MihonIndexEntry? {
        val pkg = o.s("packageName") ?: return null
        val res = o["resources"] as? JsonObject
        val srcs = (o["sources"] as? JsonArray).orEmpty().mapNotNull { s ->
            (s as? JsonObject)?.let { MihonIndexSource(it.s("name") ?: "", it.s("language") ?: "", it.s("id") ?: "", it.s("homeUrl") ?: "") }
        }
        val langs = srcs.map { it.lang }.distinct()
        return MihonIndexEntry(
            name = o.s("name") ?: pkg.substringAfterLast('.'),
            pkg = pkg,
            apk = "",
            lang = if (langs.size == 1) langs[0] else "all",
            code = o.s("versionCode")?.toLongOrNull() ?: 0,
            version = o.s("versionName") ?: "",
            nsfw = if (o.s("contentWarning")?.endsWith("NSFW") == true) 1 else 0,
            sources = srcs,
            libVersion = o.s("extensionLib") ?: "",
            apkUrl = res?.s("apkUrl"),
            iconUrl = res?.s("iconUrl")
        )
    }

    // ------------------------------------------------------------------ Protocol Buffers (generic wire format)

    private class PbField(val num: Int, val wire: Int, val v: Long, val b: ByteArray?)

    private class PbMsg(val fields: List<PbField>) {
        fun str(n: Int): String? = fields.firstOrNull { it.num == n && it.wire == 2 }?.b?.let { utf8OrNull(it) }
        fun varint(n: Int): Long? = fields.firstOrNull { it.num == n && it.wire == 0 }?.v
        fun strings(): List<String> = fields.filter { it.wire == 2 }.mapNotNull { f -> f.b?.let { utf8OrNull(it) } }
        fun subMessages(): List<PbMsg> = fields.filter { it.wire == 2 }.mapNotNull { f -> f.b?.let { parseMsg(it) } }
    }

    private fun utf8OrNull(b: ByteArray): String? {
        if (b.isEmpty()) return null
        val s = String(b, Charsets.UTF_8)
        if (s.contains('\uFFFD')) return null
        if (s.any { it.code < 9 || it.code in 14..31 }) return null
        return s
    }

    private fun parseMsg(b: ByteArray): PbMsg? {
        val out = ArrayList<PbField>()
        var p = 0
        fun varint(): Long? {
            var shift = 0
            var r = 0L
            while (p < b.size && shift < 70) {
                val x = b[p++].toInt() and 0xff
                r = r or ((x and 0x7f).toLong() shl shift)
                if (x and 0x80 == 0) return r
                shift += 7
            }
            return null
        }
        while (p < b.size) {
            val key = varint() ?: return null
            val num = (key ushr 3).toInt()
            val wire = (key and 7).toInt()
            if (num <= 0) return null
            when (wire) {
                0 -> out.add(PbField(num, 0, varint() ?: return null, null))
                1 -> { if (p + 8 > b.size) return null; p += 8; out.add(PbField(num, 1, 0, null)) }
                5 -> { if (p + 4 > b.size) return null; p += 4; out.add(PbField(num, 5, 0, null)) }
                2 -> {
                    val len = (varint() ?: return null).toInt()
                    if (len < 0 || p + len > b.size) return null
                    out.add(PbField(num, 2, 0, b.copyOfRange(p, p + len)))
                    p += len
                }
                else -> return null
            }
        }
        return if (out.isEmpty()) null else PbMsg(out)
    }

    private val libRe = Regex("""\d+\.\d+""")
    private val verRe = Regex("""\d+(\.\d+)+""")

    private fun isPkg(s: String) = !s.contains(' ') && !s.startsWith("http") &&
        (s.startsWith("eu.kanade.tachiyomi.extension") || s.contains(".extension."))

    fun parseProto(raw: ByteArray): List<MihonIndexEntry> {
        val root = parseMsg(raw) ?: return emptyList()
        val out = ArrayList<MihonIndexEntry>()
        collect(root, out, 0)
        return out
    }

    private fun collect(m: PbMsg, out: MutableList<MihonIndexEntry>, depth: Int) {
        if (depth > 6) return
        for (f in m.fields) {
            if (f.wire != 2) continue
            val sub = parseMsg(f.b ?: continue) ?: continue
            if (sub.strings().any(::isPkg)) toEntry(sub)?.let { out.add(it) } else collect(sub, out, depth + 1)
        }
    }

    private fun toEntry(m: PbMsg): MihonIndexEntry? {
        val pkg = m.str(2)?.takeIf(::isPkg) ?: m.strings().firstOrNull(::isPkg) ?: return null
        val subs = m.subMessages()
        val res = subs.firstOrNull { s -> s.strings().any { it.startsWith("http") && it.endsWith(".apk") } }
        val apkUrl = res?.strings()?.firstOrNull { it.startsWith("http") && it.endsWith(".apk") }
        val iconUrl = res?.str(2)?.takeIf { it.startsWith("http") }
            ?: res?.strings()?.firstOrNull { it.startsWith("http") && !it.endsWith(".apk") && !it.endsWith(".jar") }
        val sources = subs.filter { s -> s.varint(1) != null && s.str(2) != null && s.str(3) != null }.map { s ->
            MihonIndexSource(s.str(2) ?: "", s.str(3) ?: "", java.lang.Long.toUnsignedString(s.varint(1) ?: 0L), s.str(4) ?: "")
        }
        val strs = m.strings()
        val lib = m.str(4)?.takeIf { libRe.matches(it) } ?: strs.firstOrNull { libRe.matches(it) } ?: ""
        val vname = m.str(6)?.takeIf { verRe.matches(it) } ?: strs.firstOrNull { Regex("""\d+\.\d+\.\d+""").matches(it) } ?: ""
        val vcode = m.varint(5) ?: m.fields.filter { it.wire == 0 }.maxOfOrNull { it.v } ?: 0L
        val warning = m.varint(7) ?: 0L
        val name = m.str(1)?.takeIf { it != pkg && !it.startsWith("http") } ?: pkg.substringAfterLast('.')
        val langs = sources.map { it.lang }.distinct()
        return MihonIndexEntry(
            name = name, pkg = pkg, apk = "", lang = if (langs.size == 1) langs[0] else "all",
            code = vcode, version = vname, nsfw = if (warning == 3L) 1 else 0, sources = sources,
            libVersion = lib, apkUrl = apkUrl, iconUrl = iconUrl
        )
    }
}
