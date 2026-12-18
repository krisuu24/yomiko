<p align="center">
  <img src="icon.png" width="128" alt="Yomiko logo"><br>
  <b>Yomiko</b> – manga &amp; novel reader for iOS<br>
  <sub>Created by <b>Krisuu24</b></sub>
</p>

Yomiko is an iOS reader in the spirit of Mihon and LNReader: add repositories of sources, search all of them at once, download chapters for offline reading, read manga with a smooth reader and translate on the fly. Mihon extensions are supported through your own [Suwayomi](https://github.com/Suwayomi/Suwayomi-Server) server.

See [CHANGELOG.md](CHANGELOG.md) for what changed, [docs/MAKING_REPOS.md](docs/MAKING_REPOS.md) to build your own source repository, and [README.pl.md](README.pl.md) for a Polish summary.

## Features

- **Library** with search, unread counters, **NEW** markers for freshly added chapters, *Check for updates*, *Continue reading*, mark read / unread (per chapter, per title, everything).
- **Browse** sources grouped by type → origin → language, **favourites** (★) on top, **pinned languages** (English by default) listed first.
- **Global search** across every installed source: pinned languages run immediately, other languages start when you expand them, failed sources are collected at the bottom with their error text.
- **Collections** (catalogues) in the library, **reading history** in Settings, **share links** for titles and repositories (via your own `/yomiko/` page, see [docs/SHARING.md](docs/SHARING.md)).
- **Reader** (manga / manhwa): continuous scroll, *tap left/right* to jump to the next image, or **one page at a time** (a single centred image, no sliding); the mode can differ per collection and per title; page counter, saved position (page + place on the page) per chapter, menu hides while you scroll, pages load with automatic retries and without layout jumps.
- **Downloads** with progress bar, page count and speed, automatic retries, list of downloaded titles with their size on disk.
- **Sources**: Yomiko JS plugins, **LNReader plugins** (partial compatibility) and **Suwayomi** (Mihon extensions) incl. source filters.
- **Translator** (iOS 18+): novels paragraph by paragraph, manga via on-device OCR.
- **Backup**: export / import in Yomiko's own `.yomiko` format, import of **Mihon** backups (`.tachibk`).
- **Logs**: every server / source / download error is recorded with technical details; one tap shares a diagnostic report.
- Chapter badges on covers: `CH n` and a lock icon when a title has locked chapters (shown for library titles and for titles you have opened).

## Android

> Full guide: [`android/README.md`](android/README.md) – install, signing key, extensions (LNReader / JS plugins, native Mihon extensions, `index.pb`), what works and what doesn't.

An early Android edition lives in [`android/`](android/README.md) (Kotlin + Jetpack Compose): Suwayomi sources, library with collections, the same three reading modes, global search, downloads, history, backups compatible with iOS, share links. Builds come from the *Build Android APK* workflow as `Yomiko-1.0.N-android.apk` (release tag `android-v1.0.N`). LNReader / JS plugins (QuickJS), the novel reader and native Mihon extensions (API 1.4–1.5, Keiyoushi `index.pb` catalog) are included but still experimental; the translator and source filters are iOS-only for now. Anything that doesn't work natively can still be reached through your Suwayomi server.

## Download and install (AltStore)

> Yomiko is not on the App Store. You install it by sideloading. A free Apple ID works; the signature lasts **7 days** and AltStore refreshes it automatically while AltServer is running on your computer (same Wi-Fi). A free account allows 3 sideloaded apps.

1. **Install AltServer** on your computer from <https://altstore.io>.
   - Windows: install **iTunes** and **iCloud** from apple.com (not the Microsoft Store versions) first.
   - Connect the iPhone by USB, trust the computer, enable *Sync over Wi-Fi* in iTunes / Finder.
2. **Install AltStore on the iPhone**: AltServer icon → *Install AltStore* → your iPhone → Apple ID.
3. On the iPhone enable **Developer Mode** (*Settings → Privacy & Security → Developer Mode*, restarts the phone) and trust your Apple ID (*Settings → General → VPN & Device Management*).
4. **Add the Yomiko source** in AltStore: *Browse → Sources → “+”* and paste

   ```
   https://raw.githubusercontent.com/USER/REPO/altstore/altstore-source.json
   ```

   (replace `USER/REPO` with the repository this project is published in). Then open **Yomiko → Versions** and install the newest version – or any older one, every build stays available.
5. *Alternative without the source:* download `Yomiko-x.y.z-ios.ipa` from the repository's **Releases** page, save it to the Files app, then AltStore → *My Apps → “+”* → pick the file.

**Updating:** install the new version over the old one; your data stays. Export a backup first if you like (*Settings → Backup*).

> **Bundle id changed to `com.krisuu24.yomiko`.** Builds before this change used `com.example.yomiko`; iOS treats them as different apps, so the new one starts empty. Before switching, export a backup in the old app (*Settings → Backup → Export*), install the new one and import the `.yomiko` file (then reinstall your sources and reconnect Suwayomi). You can delete the old app afterwards.

**SideStore:** SideStore reads AltStore-format sources, so the same source URL is expected to work. It has not been tested yet – support is planned.

**“AltServer not found” in AltStore?** AltStore can only refresh while it can see AltServer over Wi-Fi: same network (no guest network / client isolation), no VPN, network profile set to *Private* on Windows, AltServer and *Bonjour Service* allowed through the firewall. If it keeps failing, install the IPA again over USB from AltServer (*Sideload .ipa*) or use Sideloadly.

## First steps

### 1. Add sources
*Settings → Extensions*
- **Add repository** and paste the URL of a Yomiko repository (an `index.json`, see [docs/MAKING_REPOS.md](docs/MAKING_REPOS.md)), or tap **Add LNReader repository (novels)**.
- Open a repository, expand a language and tap **Install**. The search box at the top is always visible. Long-press a language to pin it, tap ★ on an installed source to make it a favourite.

### 2. Simple Suwayomi setup (Mihon extensions)
1. Install **Suwayomi-Server** on a PC / NAS / VPS (needs Java) – see its README.
2. Open its web UI (default `http://HOST:4567`), add an extension repository (for example Keiyoushi) and install the extensions you want.
3. In Yomiko: *Settings → Suwayomi → Connect*, enter the address (and the login if you enabled basic auth). Use **Test connection** to verify it.
4. The server's sources appear in **Browse** under *Suwayomi*.

Notes: only “no login” and **basic auth** are supported. Away from home use a VPN (e.g. Tailscale) or expose the server over HTTPS with a password. Suwayomi serves manga only; novels come from LNReader / JS plugins. Source filters are read from the server and only apply to searches (a Suwayomi limitation).

### 3. Using the app
| Where | What |
|---|---|
| **Library** | Pull down or *⋯ → Check for updates*. Long-press a cover for quick actions. *Continue reading* is on every title page. |
| **Browse** | Open a source, search inside it, use the filter button if the source has filters. Swipe a source right to favourite it. |
| **Search** | Search everything. Expand a language to search it. *N sources failed* at the bottom shows what went wrong. |
| **Reader** | Tap the middle to show/hide the menu. *Tap mode*: right side = next, left side = previous (tall pages scroll first). The counter (e.g. 3 / 25) shows where you are; in scroll mode it follows the page in the middle of the screen. |
| **Downloads** | Swipe a chapter left to download it, or use *Download all / unread*. Cancel / retry from the Downloads tab, delete a title's files by swiping it. |
| **Settings** | Extensions · Suwayomi · Library (collections, sharing) · History · Reader (mode, direction, text size, pinned languages) · Backup · Logs · About. |

### 4. Backup and import
*Settings → Backup*
- **Export Yomiko backup** writes a `.yomiko` file (library, read marks, reading positions, repositories, favourites, pinned languages, source list – no passwords, no downloaded files). **Import** merges it back.
- **Import Mihon backup**: choose a `.tachibk` (Mihon: *More → Settings → Data and storage → Create backup*). Requires a connected Suwayomi server with the same extensions; titles are matched by source and exact title. Unmatched titles are listed.

### 5. When something fails
*Settings → Logs* lists every error with the request, the server's answer and the source. **Share report** copies a complete diagnostic text you can paste into an issue or a chat.

## Building from source

The project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) and built unsigned by GitHub Actions (`.github/workflows/build.yml`):

1. Push to `main` (or run the workflow manually).
2. Each run creates a release `v1.0.N` containing `Yomiko-1.0.N-ios.ipa` and refreshes the AltStore source on the `altstore` branch. The workflow checks that the IPA's bundle id, version and build number match the release, so AltStore never sees a mismatch.
3. Make sure *Settings → Actions → General → Workflow permissions* is **Read and write**.

Locally: `brew install xcodegen && xcodegen generate`, open `Yomiko.xcodeproj`. Requirements: Xcode 16+, iOS 16+ deployment target (translation needs iOS 18). If you edit `shim/lnshim.js`, run `python3 tools/gen_shim.py`.

## Credits

**Yomiko is created and maintained by Krisuu24.**

Thanks to the projects Yomiko builds on or is compatible with: Suwayomi, Mihon and Keiyoushi (extension ecosystem), LNReader (plugin format), SwiftSoup (HTML parsing), Apple Vision / Translation.

## Disclaimer

Yomiko is an independent project, not affiliated with Mihon, Suwayomi, Keiyoushi, LNReader or any content provider. It does not host or provide any content; you are responsible for the sources you add and for complying with their terms and local law.

## License and attribution

Yomiko's own code is © Krisuu24. Some parts follow or derive from other open-source projects and keep their licenses:

* **Mihon / Tachiyomi extension API** (Apache License 2.0, Copyright 2015 Javier Tomás) – re-implemented in
  `android/app/src/native/java/eu/kanade/tachiyomi/` so Mihon extensions can run on Android. Those files keep the upstream
  attribution and state that they were modified. The full license text is in [`LICENSES/Apache-2.0.txt`](LICENSES/Apache-2.0.txt).
* **LNReader plugins** keep their authors' licenses; Suwayomi-Server (MPL 2.0) and extension repositories are separate projects.

See [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) for the full list. Yomiko is not affiliated with Mihon, Tachiyomi, Suwayomi or LNReader.
