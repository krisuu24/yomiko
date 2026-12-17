package com.krisuu24.yomiko

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.util.concurrent.TimeUnit

/** Page images for the reader: size probing (no full download), decoding with downsampling, LRU cache. */
object PageLoader {
    private val http = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(45, TimeUnit.SECONDS)
        .build()

    private val cache = object : LruCache<String, Bitmap>(160 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap): Int = value.byteCount
    }

    fun cached(url: String): Bitmap? = cache.get(url)

    /** Pages that can be measured from their first bytes (plain http(s) / file URLs). */
    fun canProbe(url: String): Boolean = url.startsWith("http://") || url.startsWith("https://") || url.startsWith("file:")

    /** Raw image bytes: file, Mihon extension (needs the extension's own client) or plain HTTP. */
    suspend fun fetchBytes(url: String, headers: Map<String, String>): ByteArray? = withContext(Dispatchers.IO) {
        try {
            val path = filePath(url)
            when {
                path != null -> File(path).readBytes()
                url.startsWith("mihon://") -> Native.mihon?.fetchImage(url)
                else -> {
                    val b = Request.Builder().url(url)
                    headers.forEach { (k, v) -> b.header(k, v) }
                    http.newCall(b.build()).execute().use { resp ->
                        if (resp.code >= 400) null else resp.body.bytes()
                    }
                }
            }
        } catch (e: Exception) {
            null
        }
    }

    private fun filePath(url: String): String? =
        if (url.startsWith("file:")) android.net.Uri.parse(url).path else null

    /** Reads only the first bytes of the image to learn its pixel size. */
    suspend fun probe(url: String, headers: Map<String, String>): Pair<Int, Int>? = withContext(Dispatchers.IO) {
        if (!canProbe(url)) return@withContext null
        try {
            val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            val path = filePath(url)
            if (path != null) {
                BitmapFactory.decodeFile(path, opts)
            } else {
                val b = Request.Builder().url(url).header("Range", "bytes=0-65535")
                headers.forEach { (k, v) -> b.header(k, v) }
                http.newCall(b.build()).execute().use { resp ->
                    if (resp.code >= 400) return@withContext null
                    val src = resp.body?.byteStream() ?: return@withContext null
                    val buf = ByteArray(65536)
                    var n = 0
                    while (n < buf.size) {
                        val r = src.read(buf, n, buf.size - n)
                        if (r <= 0) break
                        n += r
                    }
                    BitmapFactory.decodeByteArray(buf, 0, n, opts)
                }
            }
            if (opts.outWidth > 0 && opts.outHeight > 0) opts.outWidth to opts.outHeight else null
        } catch (e: Exception) {
            null
        }
    }

    /** Downloads (or reads) and decodes a page; null on failure. */
    suspend fun load(url: String, headers: Map<String, String>): Bitmap? = withContext(Dispatchers.IO) {
        cache.get(url)?.let { return@withContext it }
        try {
            val bytes = fetchBytes(url, headers) ?: return@withContext null
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            var sample = 1
            while (bounds.outWidth / (sample * 2) >= 1800 && bounds.outHeight / (sample * 2) >= 1) sample *= 2
            val opts = BitmapFactory.Options().apply { inSampleSize = sample }
            val bmp = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts) ?: return@withContext null
            cache.put(url, bmp)
            bmp
        } catch (e: Exception) {
            null
        }
    }
}
