/*
 * Mihon / Tachiyomi extension API compatibility layer for Yomiko.
 * Follows the upstream Mihon project (https://github.com/mihonapp/mihon), Apache License 2.0
 * (Copyright 2015 Javier Tomás; Copyright 2024 Mihon Open Source Project). See THIRD_PARTY_NOTICES.md.
 * Modified and written for Yomiko by Krisuu24.
 */
package eu.kanade.tachiyomi.network.interceptor

import okhttp3.Interceptor
import okhttp3.Response
import java.io.IOException

/** Turns unexpected (non-IO) exceptions thrown further down the chain into IOExceptions so OkHttp reports them instead of crashing the app. */
class UncaughtExceptionInterceptor : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        try {
            return chain.proceed(chain.request())
        } catch (e: Exception) {
            if (e is IOException) {
                throw e
            } else {
                throw IOException(e)
            }
        }
    }
}
