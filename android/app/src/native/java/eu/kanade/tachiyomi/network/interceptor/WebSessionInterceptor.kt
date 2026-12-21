/*
 * Yomiko: uses the User-Agent of a saved in-app-browser session (Cloudflare clearance cookies only work with the same User-Agent).
 */
package eu.kanade.tachiyomi.network.interceptor

import com.krisuu24.yomiko.Store
import okhttp3.Interceptor
import okhttp3.Response

class WebSessionInterceptor : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val req = chain.request()
        val s = Store.webSessionFor(req.url.host) ?: return chain.proceed(req)
        return chain.proceed(req.newBuilder().header("User-Agent", s.ua).build())
    }
}
