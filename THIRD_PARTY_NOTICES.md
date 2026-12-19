# Third-party notices

Yomiko is an independent app. It is not affiliated with, endorsed by or sponsored by Mihon, Tachiyomi, Suwayomi or LNReader.
The names are used only to describe compatibility.

## Mihon / Tachiyomi – extension API (Apache License 2.0)

`android/app/src/native/java/eu/kanade/tachiyomi/**` re-implements the public extension API of
[Mihon](https://github.com/mihonapp/mihon) (originally Tachiyomi) so that Mihon extension APKs can run inside Yomiko on Android.
It follows the structure and behaviour of the upstream source-api module and may contain portions derived from it.

* Copyright © 2015 Javier Tomás; Copyright © 2024 Mihon Open Source Project (and contributors)
* Licensed under the Apache License, Version 2.0 – full text in [`LICENSES/Apache-2.0.txt`](LICENSES/Apache-2.0.txt)
* Files in that directory carry a header saying so and were modified / written for Yomiko by Krisuu24.

### Mihon source-api copied at build time (API 1.6)

For extension API 1.6 (Keiyoushi's KeiSource) the CI workflow runs `android/tools/vendor_mihon.py`, which copies Mihon's own `source-api`
module (and the few classes it needs) into the build. Those files are unchanged except for removing multiplatform `expect`/`actual`
modifiers (marked at the top of each changed file), keep their original notices, and the APK includes `mihon-source-notice.txt`
with the Mihon commit they came from. Same license as above.

## Other open-source components (Android)

| Component | License |
|---|---|
| Jetpack Compose, AndroidX, OkHttp, Okio, Kotlin, kotlinx.serialization, kotlinx.coroutines, Coil | Apache License 2.0 |
| Jsoup | MIT |
| quickjs-kt (QuickJS binding) / QuickJS | MIT |
| RxJava 1 | Apache License 2.0 |
| Injekt | MIT |

## Compatibility with other projects (no code copied unless stated above)

* **LNReader plugins** – Yomiko loads plugins written for [LNReader](https://github.com/LNReader/lnreader-plugins) through its own shim
  (`shim/lnshim.js`). Plugins remain under their authors' licenses; check the license of each plugin repository you add.
* **Suwayomi-Server** – used as a separate server you run yourself, through its public GraphQL API. Suwayomi is under MPL 2.0;
  Yomiko does not contain Suwayomi code. If you copy code from Suwayomi, MPL 2.0 requires that modified files stay under MPL 2.0.
* **Extension repositories** (e.g. Keiyoushi) – separate projects with their own licenses; Yomiko only downloads the APKs you choose.
