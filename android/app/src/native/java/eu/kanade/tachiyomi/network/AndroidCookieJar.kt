/*
 * Mihon / Tachiyomi extension API compatibility layer for Yomiko.
 *
 * Re-implements the public extension API of Mihon (https://github.com/mihonapp/mihon) and Tachiyomi so that
 * extension APKs written for them can run inside Yomiko. Structure and behaviour follow the upstream project,
 * which is licensed under the Apache License 2.0 (Copyright 2015 Javier Tomás; Copyright 2024 Mihon Open Source Project). See THIRD_PARTY_NOTICES.md.
 * Modified and written for Yomiko by Krisuu24.
 */

package eu.kanade.tachiyomi.network

import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl
import java.util.concurrent.ConcurrentHashMap

/** In-memory cookie jar (the upstream one shares cookies with the system WebView). */
class AndroidCookieJar : CookieJar {
    private val store = ConcurrentHashMap<String, List<Cookie>>()

    override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
        val old = store[url.host].orEmpty().filter { c -> cookies.none { it.name == c.name } }
        store[url.host] = old + cookies
    }

    override fun loadForRequest(url: HttpUrl): List<Cookie> {
        val own = store[url.host].orEmpty().filter { it.matches(url) }
        val session = com.krisuu24.yomiko.Store.webCookiesFor(url)       // cookies saved from the in-app browser win
        return session + own.filter { c -> session.none { it.name == c.name } }
    }

    fun get(url: HttpUrl): List<Cookie> = loadForRequest(url)

    fun remove(url: HttpUrl, cookieNames: List<String>? = null, maxAge: Int = -1) {
        val cookies = store[url.host].orEmpty()
        store[url.host] = cookies.filterNot { c -> cookieNames == null || c.name in cookieNames }
    }

    fun removeAll() = store.clear()
}
