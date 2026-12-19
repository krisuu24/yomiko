/*
 * Mihon / Tachiyomi extension API compatibility layer for Yomiko.
 *
 * Re-implements the public extension API of Mihon (https://github.com/mihonapp/mihon) and Tachiyomi so that
 * extension APKs written for them can run inside Yomiko. Structure and behaviour follow the upstream project,
 * which is licensed under the Apache License 2.0 (Copyright 2015 Javier Tomás; Copyright 2024 Mihon Open Source Project). See THIRD_PARTY_NOTICES.md.
 * Modified and written for Yomiko by Krisuu24.
 */

package eu.kanade.tachiyomi.network.interceptor

import android.os.SystemClock
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.Response
import java.io.IOException
import java.util.concurrent.TimeUnit

/** Adds a rate limit for all requests: at most [permits] requests per [period]. */
fun OkHttpClient.Builder.rateLimit(permits: Int, period: Long = 1, unit: TimeUnit = TimeUnit.SECONDS) =
    addInterceptor(RateLimitInterceptor(null, permits, period, unit))

class RateLimitInterceptor(
    private val host: String?,
    private val permits: Int,
    period: Long,
    unit: TimeUnit,
) : Interceptor {

    private val requestQueue = ArrayList<Long>(permits)
    private val rateLimitMillis = unit.toMillis(period)

    override fun intercept(chain: Interceptor.Chain): Response {
        if (host != null && chain.request().url.host != host) return chain.proceed(chain.request())
        if (chain.call().isCanceled()) throw IOException("Canceled")

        synchronized(requestQueue) {
            val now = SystemClock.elapsedRealtime()
            val waitTime = if (requestQueue.size < permits) {
                0
            } else {
                val oldestReq = requestQueue[0]
                val newestReq = requestQueue[permits - 1]
                if (newestReq - oldestReq > rateLimitMillis) 0 else oldestReq + rateLimitMillis - now
            }
            if (requestQueue.size == permits) requestQueue.removeAt(0)
            if (waitTime > 0) {
                requestQueue.add(now + waitTime)
                Thread.sleep(waitTime)
            } else {
                requestQueue.add(now)
            }
        }
        return chain.proceed(chain.request())
    }
}
