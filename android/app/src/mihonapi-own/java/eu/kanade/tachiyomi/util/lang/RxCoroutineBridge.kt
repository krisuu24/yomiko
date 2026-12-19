/*
 * Mihon / Tachiyomi extension API compatibility layer for Yomiko.
 *
 * Re-implements the public extension API of Mihon (https://github.com/mihonapp/mihon) and Tachiyomi so that
 * extension APKs written for them can run inside Yomiko. Structure and behaviour follow the upstream project,
 * which is licensed under the Apache License 2.0 (Copyright 2015 Javier Tomás; Copyright 2024 Mihon Open Source Project). See THIRD_PARTY_NOTICES.md.
 * Modified and written for Yomiko by Krisuu24.
 */

package eu.kanade.tachiyomi.util.lang

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import rx.Observable

/** Waits for the single value of an RxJava 1 observable (extensions written for older APIs still use Rx). */
suspend fun <T> Observable<T>.awaitSingle(): T = withContext(Dispatchers.IO) {
    this@awaitSingle.toBlocking().single()
}
