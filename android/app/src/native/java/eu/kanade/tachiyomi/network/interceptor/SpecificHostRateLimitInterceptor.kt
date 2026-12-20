/*
 * Mihon / Tachiyomi extension API compatibility layer for Yomiko.
 *
 * Re-implements the public extension API of Mihon (https://github.com/mihonapp/mihon) and Tachiyomi so that
 * extension APKs written for them can run inside Yomiko. Structure and behaviour follow the upstream project,
 * which is licensed under the Apache License 2.0 (Copyright 2015 Javier Tomás; Copyright 2024 Mihon Open Source Project). See THIRD_PARTY_NOTICES.md.
 * Modified and written for Yomiko by Krisuu24.
 */

package eu.kanade.tachiyomi.network.interceptor

import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import java.util.concurrent.TimeUnit

/** Adds a rate limit for requests to [httpUrl]'s host only. */
fun OkHttpClient.Builder.rateLimitHost(httpUrl: HttpUrl, permits: Int, period: Long = 1, unit: TimeUnit = TimeUnit.SECONDS) =
    addInterceptor(RateLimitInterceptor(httpUrl.host, permits, period, unit))

fun OkHttpClient.Builder.rateLimitHost(url: String, permits: Int, period: Long = 1, unit: TimeUnit = TimeUnit.SECONDS) =
    addInterceptor(RateLimitInterceptor(url.toHttpUrl().host, permits, period, unit))

@Deprecated("Use rateLimitHost() instead")
class SpecificHostRateLimitInterceptor(
    httpUrl: HttpUrl,
    permits: Int,
    period: Long,
    unit: TimeUnit,
) : okhttp3.Interceptor by RateLimitInterceptor(httpUrl.host, permits, period, unit)
