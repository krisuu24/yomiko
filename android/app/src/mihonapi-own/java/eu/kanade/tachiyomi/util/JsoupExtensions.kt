/*
 * Mihon / Tachiyomi extension API compatibility layer for Yomiko.
 *
 * Re-implements the public extension API of Mihon (https://github.com/mihonapp/mihon) and Tachiyomi so that
 * extension APKs written for them can run inside Yomiko. Structure and behaviour follow the upstream project,
 * which is licensed under the Apache License 2.0 (Copyright 2015 Javier Tomás; Copyright 2024 Mihon Open Source Project). See THIRD_PARTY_NOTICES.md.
 * Modified and written for Yomiko by Krisuu24.
 */

package eu.kanade.tachiyomi.util

import okhttp3.Response
import org.jsoup.Jsoup
import org.jsoup.nodes.Document
import org.jsoup.nodes.Element

/** Returns a Jsoup document for this response. */
fun Response.asJsoup(html: String? = null): Document {
    return Jsoup.parse(html ?: body.string(), request.url.toString())
}

fun Element.selectText(css: String, defaultValue: String? = null): String? {
    return select(css).first()?.text() ?: defaultValue
}

fun Element.selectInt(css: String, defaultValue: Int = 0): Int {
    return select(css).first()?.text()?.toInt() ?: defaultValue
}

fun Element.attrOrText(css: String): String {
    return if (css != "text") attr(css) else text()
}

fun Element.ownTextOrText(): String {
    val own = ownText()
    return own.ifEmpty { text() }
}
