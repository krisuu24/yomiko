# Yomiko for Android (early edition)

Kotlin + Jetpack Compose. Same package id as the iOS app (`com.krisuu24.yomiko`), same `.yomiko` backup format (a backup made on iOS imports here and the other way round) and the same share links.

> **Status: early.** This first edition was written without being compiled on the machine that produced it, so the first CI build may need a few fixes. Report compile errors from the *Build release APK* step (lines starting with `e:`).

## What works / what doesn't

| | Android |
|---|---|
| Suwayomi server (Mihon extensions through your server): browse, search, details, chapters, covers | ✅ |
| Library, collections, NEW markers, *Check for updates*, continue reading, mark read/unread | ✅ |
| Reader: scroll, tap left/right, **one page at a time**; per title / per collection mode; page counter; saved position; pages retry until they load; stable layout (sizes read from image headers) | ✅ |
| Global search (pinned languages first, others on expand, failed sources list) | ✅ |
| Downloads (manga) with progress, speed, retries, sizes | ✅ |
| Reading history, favourites, pinned languages | ✅ |
| `.yomiko` backup export / import, Mihon `.tachibk` import (via Suwayomi) | ✅ |
| Logs with a shareable diagnostic report | ✅ |
| Share links (`yomiko://` + your `/yomiko/` page) | ✅ |
| Yomiko JS sources and LNReader plugins, novels | ⏳ planned (QuickJS) |
| Translator, source filters | ⏳ planned |
| Zoom | – (not planned for now) |
| Mihon extensions *natively* (APK extensions) | ❌ not possible in a separate app – use the Suwayomi route above, or use Mihon itself with the “Tachiyomi: Suwayomi” extension |

## Install

1. Open the repository's **Releases** page and download `Yomiko-1.0.N-android.apk` from the newest `android-v1.0.N` release.
2. Allow “install unknown apps” for your browser / file manager and open the APK.
3. Optional: add the repository to **Obtainium** to get updates automatically.

Android builds are versioned separately from iOS (`android-v…` tags), so the AltStore source is not affected.

## Signing key (important for updates)

Android only installs an update over an app signed with the **same key**. Create the key once:

```bash
cd android
./make-keystore.sh
```

Then add the four GitHub secrets it prints (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`). Keep `yomiko.keystore` somewhere safe – if you lose it you can't publish updates to existing installs. Without the secrets CI signs with a throw-away debug key (the build works, but each build must be uninstalled before installing the next).

## Build

* **CI:** push to `main` (changes under `android/`) or run *Build Android APK* manually. Result: release `android-v1.0.N` with `Yomiko-1.0.N-android.apk`.
* **Locally:** JDK 17 + Android SDK, then `gradle :app:assembleRelease -PyomikoVersionName=1.0.0` (Gradle 8.10).

## Using it

1. *Settings → Suwayomi*: enter your server address (and basic-auth login if you use one), **Connect**.
2. *Browse*: your server's sources, English (and other pinned languages) first; ★ marks favourites; long-press a language header to pin / unpin it.
3. Open a title → *Add to library*. Long-press a cover or use ⋮ → *Collections & reading mode…*.
4. *Settings → Reader*: default reading mode. *Settings → Library → Sharing*: set the address of your share page (`https://your-site/yomiko`) so *Share link* produces links that open the app.
5. Something fails? *Settings → Logs → Share report*.

## Deep links

`yomiko://open?s=<source>&u=<title url>&n=<name>` opens a title; `yomiko://add-repo?url=…` saves a repository address (JS repositories are not usable on Android yet). The share page in `server/yomiko-share/` turns `https://your-site/yomiko/t?…` into these links on iPhone and Android.
