# Changelog

All notable changes to Yomiko. CI builds are numbered `1.0.N` automatically; the entries below group them by feature milestone, newest first.

## Unreleased – “Reader & Settings” update
### Added
- **Settings tab** (replaces Extensions) with sections: *Extensions · Suwayomi · Reader · Backup · Logs · About*.
- **Logs**: every Suwayomi, source, download, import and translation error is recorded with request, response snippet and source; share or copy a full diagnostic report.
- **Reader rewrite**: native scroll view with stable layout (page sizes are read from the image headers before the pages load, so nothing jumps), no sideways drifting, pinch / double-tap zoom, automatic retry of every page until it loads, works the same for downloaded chapters.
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
