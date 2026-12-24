# Changelog

All notable changes to Yomiko. CI builds are numbered `1.0.N` automatically; the entries below group them by feature milestone, newest first.

## Unreleased – “Collections & sharing” update
### Sharing
- Both apps now default to the share page `https://terazbedzie.zapto.org/yomiko/share/` (Settings → Library → Sharing; clear the field to share plain `yomiko://` links). The share page files live in `…/yomiko/share/`; `nginx-yomiko-share.conf` and the docs are updated, README/AltStore links point to `krisuu24/yomiko`.
### Android – crashes
- Calls into Mihon extensions are guarded: `NoSuchMethodError` / `NoClassDefFoundError` (an extension using something the host doesn't provide) become a readable error in the app instead of crashing it, and every exception from an extension is logged with its stack trace.
- Uncaught crashes are written to a file and added to Settings → Logs (category `crash`) the next time Yomiko starts.
### Android – KeiSource: “CloudflareInterceptor must be present in default client”
- The default HTTP client now contains `CloudflareInterceptor` (KeiSource checks for it by class). It turns a Cloudflare challenge response (403/503 from Cloudflare) into a clear error, which offers *Open the site to pass the check*.
### Android – Cloudflare / site checks
- New in-app browser: under a source error that looks like a Cloudflare / 403 / 503 check there is *Open the site to pass the check*. Pass the check, tap *Done* – Yomiko keeps the site's cookies and the browser's User-Agent and uses them for LNReader / JS sources and for Mihon extensions. Settings → About shows the saved sessions and can clear them.
### Android – Mihon extensions without the install popup
- New default: extension APKs are stored in Yomiko's private folder and loaded from there (same idea as Mihon's private extensions) – no Android installer popup per extension. Switch in Extensions to go back to the system installer. Extensions installed in Android are still loaded; if the same package exists twice, the newer one is used.
### Android – extension host
- Added `UncaughtExceptionInterceptor` (also used by the shared HTTP client, like in Mihon), a pass-through `CloudflareInterceptor` placeholder and the rate-limit interceptors as always-present host classes: extensions / KeiSource that refer to them by name no longer fail with a missing-class error, and unexpected exceptions inside OkHttp interceptors become normal errors instead of crashing.
### Android – logs
- Closing a screen while a source is loading is no longer logged as an error (cancellation is passed on instead of being swallowed); JS source calls time out after 90 s with a clear message; the log report lists sources by name (`Name [id] vX`).
### Android – build fixes (from the first full CI log)
- Old copies of moved files (`native/java/eu/kanade/tachiyomi/source|util|network/…`, `native/…/mihon/MihonEngine.kt`) made every class compile twice in both Mihon API modes; Gradle now deletes them automatically (you can also `git rm` them).
- Fixed: nested class `Request` shadowing OkHttp's in the JS engine, `getClassLoadingLock` (not in the Android SDK), missing `jspecify` and `kotlinx-serialization-json-okio` dependencies, redundant `-Xcontext-parameters`.
- Share page: assets are referenced as `./style.css`, `./app.js`, `./yomiko.png` (works from any folder).
### Android – Kotlin 2.4.21
- Kotlin, Compose compiler and serialization plugins updated to 2.4.21 (libraries such as quickjs-kt are built with Kotlin 2.4, which older compilers can't read; that made hundreds of unrelated `Unresolved reference` errors). Android Gradle Plugin 8.7.3 stays (Kotlin 2.4 needs AGP ≥ 8.5.2); CI now uses Gradle 8.14.4 (Kotlin warns that 8.10.2 is deprecated). Removed `-Xcontext-receivers` (can't be combined with context parameters). Gradle cache disabled in CI for the first build.
### Android – fix: native build dependency
- Injekt is now taken from Maven Central (`uy.kohesive.injekt:injekt-core:1.16.1`, what Mihon uses too). The old JitPack coordinates no longer resolve, which made every native build fail before compiling and left CI with the “no native sources” APK.
### Android – fix: LNReader / JS runtime
- QuickJS code reworked to the documented `quickJs { }` form with wildcard imports (the old import of `evaluate` didn't exist in current library versions and made the native build fail, so CI shipped the “no native sources” APK). Settings → About → *This build* and the Extensions tab now say exactly why JS / Mihon support is missing.
### Update popup (iOS and Android)
- On start (at most every 6 hours) Yomiko asks GitHub (`api.github.com/repos/krisuu24/yomiko/releases`) for a newer release and shows an **“Update available”** popup with the release notes. Android: *Download & install* straight from the release (or *Release page*); iOS: *Open AltStore* / *Release page*. *Skip this version* silences that version; *Later* asks again next time.
- Settings → About: *Check for updates* and an on/off switch for the automatic check. iOS releases are `v1.0.N`, Android releases `android-v1.0.N`; each app only looks at its own.
### Novels (iOS and Android)
- The text reader **saves where you stopped** (paragraph; Android also the scroll offset) and restores it. A chapter is marked read only when you reach its end.
- *Continue reading* reopens the chapter you were in at that spot (label shows the percentage) instead of jumping to the next chapter.
### Android – extension API 1.6
- CI copies Mihon's real `source-api` (Apache-2.0) at build time and builds the native host against it so Keiyoushi's API 1.6 (KeiSource) extensions can load; three build tiers with automatic fallback (vendored 1.6 → own 1.4–1.5 layer → no native). Diagnostics: `vendor-report` artifact.
### Android – extension catalogs
- Mihon repositories: support for Keiyoushi's **`index.pb`** (gzip protobuf), the new `index.json` and the legacy `index.min.json`; stub `index.min.json` falls back to `index.pb`. Entries show their extension API; API 1.6 (KeiSource) extensions are listed but not installable yet.
### Android (new, early)
- **Yomiko for Android** (Kotlin + Jetpack Compose) in `android/`: Suwayomi sources, library with collections and NEW markers, reader with scroll / tap / one-page modes, global search, downloads, history, favourites, pinned languages, `.yomiko` backups shared with iOS, Mihon backup import, logs and share links. CI: *Build Android APK* → `Yomiko-1.0.N-android.apk` (tag `android-v1.0.N`).
- Android: **LNReader / Yomiko JS plugins** (QuickJS), **novel reader**, **native Mihon extensions** (extension host + installer), Extensions tab in Settings.
- Not yet on Android: translator, source filters, extension settings screens.
### Removed
- Pinch / double-tap zoom in the iOS reader (it conflicted with scrolling and paging); text size for novels is set in the reader menu and *Settings → Reader*.
### Added
- **Collections** (catalogues) in the library: filter chips, assign a title to several collections (long-press a cover or title menu), rename / reorder / delete in *Settings → Library*.
- **Reading history** in *Settings → History*, grouped by day, with page progress; swipe to remove, clear all.
- **One page at a time** reading mode: a single image, centred and fitted to the screen, changed by tapping the sides or swiping (no sliding); .
- **Reading mode per title and per collection** (title > collection > global default).
- **Share links**: *Share link* on a title and on a repository. With your own `/yomiko/` page (see `docs/SHARING.md`, nginx config and page included) links open straight in Yomiko; without it direct `yomiko://` links are shared. Opening a link for a missing source adds its repository and tells you what to install.
- **Simple error messages** (e.g. “Unexpected response from the server (is this Suwayomi?) Check Settings → Logs.”); full text stays in Logs and in the opened entry of the failed-sources list in Search.
- Friendly handling of Suwayomi “No chapters found” (falls back to chapters already stored on the server, otherwise explains that the source has none in its language).
### Changed
- **Bundle identifier is now `com.krisuu24.yomiko`** (export a backup from the old app first – iOS sees it as a new app).
- IPA files are named `Yomiko-1.0.N-ios.ipa`.
- The share page (`/yomiko/`) also redirects Android phones and offers the APK / Obtainium.
### Fixed
- AltStore “version doesn't match” error: the IPA's `Info.plist` now carries the release version and build number, and the workflow verifies bundle id, version and build before publishing.

## 1.0.8 – “Reader & Settings” update
### Added
- **Settings tab** (replaces Extensions) with sections: *Extensions · Suwayomi · Reader · Backup · Logs · About*.
- **Logs**: every Suwayomi, source, download, import and translation error is recorded with request, response snippet and source; share or copy a full diagnostic report.
- **Reader rewrite**: native scroll view with stable layout (page sizes are read from the image headers before the pages load, so nothing jumps), no sideways drifting, automatic retry of every page until it loads, works the same for downloaded chapters.
- **Reading modes**: scroll (default) or *tap left / right* to go to the next image (tall pages scroll first), optional right-to-left direction, tap the middle to show / hide the menu.
- **Page counter** (current / total) in the title bar and as a floating pill; in scroll mode it follows the page in the middle of the screen.
- **Saved position** per chapter (page + place on the page); chapters are marked read when you reach the last page; *Continue reading* resumes where you stopped (“Continue reading · page 5/20”).
- Titles that are a single gallery now always open at the top the first time.
- **Global search** by language: pinned languages (English by default) first and searched immediately, other languages start when expanded, failed sources collected at the bottom with their full error.
- **Favourite sources** (★) and **pinned languages** (long-press a language, or Settings → Reader); pinned languages are listed first everywhere.
- **Chapter badges** on covers: `CH n` and a lock icon for titles with locked chapters; lock icon on locked chapters.
- **Backup**: export / import in the Yomiko `.yomiko` format; import of Mihon `.tachibk` backups through Suwayomi.
- **Credits** (Krisuu24) in *Settings → About*; English README, `docs/MAKING_REPOS.md`.
### Changed
- The extension search box is part of the list and always visible; Library, Browse and Search show their search bars without scrolling.
- Failed downloads retry pages with back-off before giving up.
- Suwayomi errors now show the server's real message instead of a generic “unexpected response”.

## Milestone 4 – Library & sources
### Added
- *Continue reading*, **NEW** chapter markers and *Check for updates*, library search, list of downloaded titles with sizes.
- Search bars hide after opening a title or source.
### Fixed
- LNReader plugins: `TextEncoder` / `TextDecoder`, `fetch`, `Headers`, `AbortController`, `crypto`, binary `fetchFile`, text nodes in cheerio, non-UTF-8 pages.

## Milestone 3 – Power features
### Added
- Global search, download queue with progress and speed, mark read / unread everywhere, grouped extension lists.
- Zoom, auto-hiding menu in the manga reader.
- LNReader repositories (compatibility layer), source filters (Yomiko plugins, LNReader, Suwayomi).
- Dark theme, app icon, AltStore source with every build kept as its own release.

## Milestone 2 – Mihon extensions
### Added
- Suwayomi server support (browse, search, chapters, pages, covers) with Keychain-stored credentials.
- On-device translator (novels and manga OCR, iOS 18+).

## Milestone 1 – First build
### Added
- Library, repositories of JavaScript sources (`index.json`), MangaDex example source, chapter downloads, manga and novel readers.
- Unsigned IPA build on GitHub Actions for sideloading with AltStore.
