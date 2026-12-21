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
import java.io.IOException

/**
 * Must be part of the default client: KeiSource extensions check for it by class.
 *
 * Mihon solves a Cloudflare challenge in a hidden WebView here. Yomiko does it with the in-app browser instead
 * ("Open the site to pass the check" under the error); the cookies it saves are added to every request by the cookie jar.
 * When a challenge still comes back, this turns it into a clear error that offers exactly that.
 */
@Suppress("UNUSED_PARAMETER")
class CloudflareInterceptor(
    context: Context,
    cookieManager: AndroidCookieJar,
    defaultUserAgentProvider: () -> String,
) : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val response = chain.proceed(chain.request())
        if (response.code !in ERROR_CODES) return response
        val server = response.header("Server").orEmpty()
        if (!SERVER_CHECK.any { server.equals(it, ignoreCase = true) }) return response
        val host = chain.request().url.host
        response.close()
        throw IOException("Cloudflare protection detected (HTTP ${response.code}) on $host. Open the site to pass the check, then try again.")
    }

    companion object {
        private val ERROR_CODES = listOf(403, 503)
        private val SERVER_CHECK = arrayOf("cloudflare-nginx", "cloudflare")
    }
}
