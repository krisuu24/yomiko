/*
 * Mihon / Tachiyomi extension API compatibility layer for Yomiko.
 * Follows the upstream Mihon project (https://github.com/mihonapp/mihon), Apache License 2.0
 * (Copyright 2015 Javier Tomás; Copyright 2024 Mihon Open Source Project). See THIRD_PARTY_NOTICES.md.
 * Modified and written for Yomiko by Krisuu24.
 */
package eu.kanade.tachiyomi.network.interceptor

import android.content.Context
import eu.kanade.tachiyomi.network.AndroidCookieJar
import okhttp3.Interceptor
import okhttp3.Response

/**
 * Placeholder with Mihon's constructor so extensions (and KeiSource) that refer to this class by name find it.
 * Yomiko does not solve Cloudflare challenges: requests pass through unchanged.
 */
@Suppress("UNUSED_PARAMETER")
class CloudflareInterceptor(
    context: Context,
    cookieManager: AndroidCookieJar,
    defaultUserAgentProvider: () -> String,
) : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response = chain.proceed(chain.request())
}
