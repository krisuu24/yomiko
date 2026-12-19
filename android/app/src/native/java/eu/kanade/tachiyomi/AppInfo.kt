/*
 * Mihon / Tachiyomi extension API compatibility layer for Yomiko.
 *
 * Re-implements the public extension API of Mihon (https://github.com/mihonapp/mihon) and Tachiyomi so that
 * extension APKs written for them can run inside Yomiko. Structure and behaviour follow the upstream project,
 * which is licensed under the Apache License 2.0 (Copyright 2015 Javier Tomás; Copyright 2024 Mihon Open Source Project). See THIRD_PARTY_NOTICES.md.
 * Modified and written for Yomiko by Krisuu24.
 */

package eu.kanade.tachiyomi

/** Information about the host app, as seen by extensions. */
object AppInfo {
    private var versionCode = 1
    private var versionName = "1.0.0"
    private var supportedImageTypes = listOf("image/jpeg", "image/png", "image/webp", "image/gif", "image/avif")

    fun init(code: Int, name: String) {
        versionCode = code
        versionName = name
    }

    fun getVersionCode() = versionCode
    fun getVersionName() = versionName
    fun getSupportedImageMimeTypes(): List<String> = supportedImageTypes
}
