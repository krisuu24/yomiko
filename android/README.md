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
| **LNReader plugins and Yomiko JS plugins** (QuickJS) – browse, search, details, chapters, **novel reader** (text size), novel downloads | ✅ new, unverified |
| **Mihon extensions, natively** (install the extension APK, Yomiko loads it) | ✅ new, experimental |
| Translator, source filters, extension settings screens | ⏳ planned |
| Zoom | – (not planned for now) |

## Install

1. Open the **Releases** page ([github.com/krisuu24/yomiko/releases](https://github.com/krisuu24/yomiko/releases)) and download `Yomiko-1.0.N-android.apk` from the newest `android-v1.0.N` release.
2. Allow “install unknown apps” for your browser / file manager and open the APK.
3. Optional: add `https://github.com/krisuu24/yomiko` to **Obtainium** to get updates automatically (it follows the `android-v…` releases).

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
4. *Settings → Reader*: default reading mode. *Settings → Library → Sharing*: set the address of your share page (`https://terazbedzie.zapto.org/yomiko/share`) so *Share link* produces links that open the app.
5. Something fails? *Settings → Logs → Share report*.

## Deep links

`yomiko://open?s=<source>&u=<title url>&n=<name>` opens a title; `yomiko://add-repo?url=…` saves a repository address (JS repositories are not usable on Android yet). The share page in `server/yomiko-share/` turns `https://terazbedzie.zapto.org/yomiko/share/t?…` into these links on iPhone and Android.

## Updates

Yomiko checks GitHub for a newer `android-v…` release on start (at most every 6 hours) and shows an **Update available** popup: *Download & install*
(Android asks you to confirm; the APK must be signed with the same key – see *Signing key*), *Release page*, *Skip this version* or *Later*.
Settings → About has *Check for updates* and a switch to turn the automatic check off. The check only contacts `api.github.com`.

## Cloudflare and other site checks

When a source fails with “Cloudflare protection detected”, HTTP 403 or 503, the error shows **Open the site to pass the check**. It opens the site in an
in-app browser; once the real page is visible tap **Done**. Yomiko saves the cookies and the browser's User-Agent for that site (clearance cookies only work
with the same User-Agent) and uses them for LNReader / JS sources and Mihon extensions; go back and the source reloads. Sessions expire like any cookie –
repeat the step if the error returns. *Settings → About → Web sessions* clears them. Sites that need a login or a captcha you can't solve may still fail.

## Novels: reading position

The text reader remembers where you stopped (paragraph + scroll offset). A chapter counts as read only when you reach its end; *Continue reading*
then reopens the chapter you were in, at that spot, instead of jumping to the next chapter (the detail screen shows e.g. “Continue reading · 42%”).
Re-opening a finished chapter starts from the top. Same behaviour in the iOS app.

## Extensions (Settings → Extensions)

**JS & LNReader sources.** Add a repository address (a JSON index like LNReader's `plugins.min.json`) or tap *Add LNReader repository*.
Pick sources by language, *Install*. Novels open in the built-in text reader (*Settings → Reader* for text size).

**Mihon extensions (native).** Add an extension repository (button for *Keiyoushi*), tap *Install*. By default Yomiko downloads the APK into its own
private folder and loads it from there – **no Android installer and no confirmation popup**, so installing many extensions is just taps. The sources
appear in *Browse* right away; *Remove* deletes the file. The switch *Install without the Android installer* (top of the Mihon section) turns this off:
then each extension goes through the normal Android installer (one popup each, first time you must also allow “install unknown apps” for Yomiko).
Private extensions can't use resources stored in their APK (rare); if one doesn't work that way, install it with the system installer instead.
Extensions already installed in Android (e.g. for Mihon) are still found and used.

**Keiyoushi and `index.pb`.** Keiyoushi's real catalog is `index.pb` (gzip-compressed Protocol Buffers; their `index.min.json` is only a stub now).
*Add Keiyoushi repository* uses `https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.pb`. Yomiko reads `index.pb`, the new
`index.json` and the legacy `index.min.json`; if you paste a stub address it automatically uses the neighbouring `index.pb`. Entries show their
extension API (`API 1.4`, `API 1.6`…). The protobuf is decoded structurally, so if Keiyoushi changes the format and the list comes up empty,
send the log (*Settings → Logs*).

**Extension API 1.6 (`KeiSource`).** Keiyoushi's current extensions need Mihon's newer API (a combined `getMangaUpdate` call, memo data,
related manga, …). To get the exact API, CI copies Mihon's own `source-api` module at build time (`android/tools/vendor_mihon.py`, Apache-2.0, see
`THIRD_PARTY_NOTICES.md`) and builds Yomiko's host against it; a small adapter (`src/mihon16`) talks to it by reflection where the 1.6 shapes
aren't certain. CI tries three builds in order and ships the first that compiles – the release name tells which one you got:

| Release name | What it is |
|---|---|
| `Yomiko Android 1.0.N (Mihon API 1.6)` | Mihon's real API, extensions 1.4 – 1.6 can load |
| `… (Mihon API 1.4-1.5)` | Yomiko's own API layer, extensions 1.4 – 1.5 only; 1.6 entries are listed but not installable |
| `… (no native sources)` | no LNReader/JS plugins and no Mihon extensions |

The *Vendor Mihon source-api* step uploads an artifact `vendor-report` (file tree of `source-api`, copied files, imports that couldn't be
resolved, and the API signatures) – send it together with the `e:` lines of the failed build step if the 1.6 build doesn't compile.
Memo data of a title is kept in memory only (lost when the app restarts).

Limits of the native host (first edition): extension API 1.4–1.5 only, Cloudflare challenges are not
solved, source filters and per-source settings screens are not available yet, extensions run inside Yomiko with its permissions – install
only from repositories you trust. For anything that doesn't work natively, the Suwayomi server route still does.

**Build note.** CI first builds with the native parts; if they fail to compile it ships an APK without them and says so in the release
name ("no native sources") – then *Settings → Extensions* shows a notice. Send the `e:` lines from the *Build release APK (full)* step.
