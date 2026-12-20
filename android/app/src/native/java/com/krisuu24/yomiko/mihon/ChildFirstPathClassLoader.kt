package com.krisuu24.yomiko.mihon

import dalvik.system.PathClassLoader

/**
 * Loads an extension's classes from its own APK first, but always takes the host API
 * (Kotlin, OkHttp, Jsoup, Rx, Injekt, `eu.kanade.tachiyomi.source/network/util`) from Yomiko, so both sides share one copy.
 */
class ChildFirstPathClassLoader(
    dexPath: String,
    librarySearchPath: String?,
    parent: ClassLoader,
) : PathClassLoader(dexPath, librarySearchPath, parent) {

    private val lock = Any()

    private fun isHostClass(name: String): Boolean = HOST_PREFIXES.any { name.startsWith(it) }

    override fun loadClass(name: String, resolve: Boolean): Class<*> {
        synchronized(lock) {
            findLoadedClass(name)?.let { return it }
            if (!isHostClass(name)) {
                try {
                    return findClass(name)
                } catch (e: ClassNotFoundException) {
                    // fall back to the host
                }
            }
            return super.loadClass(name, resolve)
        }
    }

    companion object {
        private val HOST_PREFIXES = listOf(
            "java.", "javax.", "dalvik.", "libcore.", "android.", "androidx.", "org.json.", "org.xmlpull.",
            "kotlin.", "kotlinx.", "okhttp3.", "okio.", "org.jsoup.", "rx.", "uy.kohesive.",
            "eu.kanade.tachiyomi.source.", "eu.kanade.tachiyomi.network.", "eu.kanade.tachiyomi.util.",
            "eu.kanade.tachiyomi.AppInfo", "com.krisuu24.",
        )
    }
}
