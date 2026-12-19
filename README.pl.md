# Yomiko – czytnik manga i nowel na iOS (po polsku)

Pełna dokumentacja (po angielsku): [README.md](README.md) · lista zmian: [CHANGELOG.md](CHANGELOG.md) · tworzenie własnych repozytoriów: [docs/MAKING_REPOS.md](docs/MAKING_REPOS.md).

Autor: **Krisuu24**.

**Linki:** repozytorium <https://github.com/krisuu24/yomiko> · wydania <https://github.com/krisuu24/yomiko/releases> · źródło AltStore `https://raw.githubusercontent.com/krisuu24/yomiko/altstore/altstore-source.json` (na iPhonie: `altstore://source?url=https://raw.githubusercontent.com/krisuu24/yomiko/altstore/altstore-source.json`) · strona udostępniania <https://terazbedzie.zapto.org/yomiko/share/>

## Instalacja (AltStore)
1. Zainstaluj **AltServer** na komputerze (altstore.io; na Windows najpierw iTunes i iCloud ze strony apple.com), podłącz iPhone’a kablem i włącz *Sync over Wi‑Fi*.
2. Zainstaluj **AltStore** na iPhonie (ikona AltServer → *Install AltStore*), włącz **Tryb programisty** i zaufaj swojemu Apple ID.
3. W AltStore: **Browse → Sources → „+”** i wklej
   `https://raw.githubusercontent.com/krisuu24/yomiko/altstore/altstore-source.json`
   (źródło generuje workflow budowania iOS w repozytorium [krisuu24/yomiko](https://github.com/krisuu24/yomiko)). Otwórz **Yomiko → Versions** i zainstaluj najnowszą albo dowolną starszą wersję – każdy build zostaje dostępny.
4. Bez źródła: pobierz `Yomiko-x.y.z-ios.ipa` z **Releases**, zapisz w Plikach i dodaj przez AltStore → *My Apps → „+”*.

**Uwaga: identyfikator aplikacji zmienił się na `com.krisuu24.yomiko`** – iOS traktuje to jako nową aplikację (puste dane). Przed przejściem wyeksportuj kopię w starej wersji (*Settings → Backup → Export*) i zaimportuj ją w nowej, potem zainstaluj ponownie źródła i połącz Suwayomi.

Podpis darmowego Apple ID ważny jest **7 dni** (AltStore odświeża go sam, gdy AltServer działa w tej samej sieci Wi‑Fi). **SideStore** powinien działać z tym samym adresem źródła – jeszcze nie testowane.

## Pierwsze kroki
- **Settings → Extensions:** *Add repository* (adres `index.json`) albo *Add LNReader repository (novels)*; rozwiń język i dotknij *Install*. Pole wyszukiwania jest zawsze widoczne. Przytrzymaj język, aby go przypiąć (domyślnie English jest na górze); gwiazdka ★ przy zainstalowanym źródle = ulubione.
- **Suwayomi (rozszerzenia Mihon):** zainstaluj Suwayomi-Server (Java) na PC/serwerze, w jego panelu WWW (domyślnie `http://HOST:4567`) dodaj repozytorium rozszerzeń (np. Keiyoushi) i zainstaluj rozszerzenia. W Yomiko: **Settings → Suwayomi → Connect**, wpisz adres (i login, jeśli włączone jest basic auth), sprawdź *Test connection*. Źródła pojawią się w Browse pod „Suwayomi”. Poza domem użyj VPN (np. Tailscale) albo HTTPS z hasłem.
- **Czytnik:** tryb *Scroll* (domyślnie) albo *Tap left / right* (kliknięcie po prawej = dalej, po lewej = wstecz; wysokie strony najpierw się przewijają); środek ekranu pokazuje / chowa menu; zoom szczypaniem lub dwukrotnym dotknięciem; licznik stron (np. 3 / 25); zapamiętywana jest strona i miejsce na stronie.
- **Search:** języki przypięte szukają od razu, pozostałe dopiero po rozwinięciu; źródła z błędem są na dole z pełnym tekstem błędu.
- **Library:** katalogi (kolekcje) w bibliotece, historia czytania (Settings → History), tryb czytania per katalog / tytuł (Scroll, Tap, *Per page* = jeden wyśrodkowany obraz na ekranie).
- **Udostępnianie:** *Share link* przy tytule i repozytorium; własna strona `/yomiko/` przekierowuje na `yomiko://` (patrz `docs/SHARING.md`, konfiguracja nginx w `server/yomiko-share/`).
- **Settings → Backup:** eksport / import własnego formatu `.yomiko` oraz import kopii Mihon (`.tachibk`) przez Suwayomi.
- **Settings → Logs:** każdy błąd z danymi technicznymi; *Share report* tworzy raport do wklejenia w czacie.

## Budowanie
Push na `main` (albo ręczne uruchomienie workflow) tworzy wydanie `v1.0.N` z plikiem IPA i odświeża źródło AltStore na gałęzi `altstore`. W *Settings → Actions → General → Workflow permissions* ustaw **Read and write**.

## Android

Wczesna wersja na Androida (Kotlin + Jetpack Compose) jest w folderze [`android/`](android/README.md): źródła z serwera Suwayomi, biblioteka z katalogami, trzy tryby
czytania, wyszukiwanie globalne, pobieranie, historia, kopie `.yomiko` zgodne z iOS, linki udostępniania. Dochodzą wtyczki LNReader / JS (QuickJS), czytnik nowel
(z zapamiętywaniem miejsca) i natywne rozszerzenia Mihon (API 1.4–1.5, katalog Keiyoushi z `index.pb`) – wszystko jeszcze eksperymentalne.
APK buduje workflow *Build Android APK* (`Yomiko-1.0.N-android.apk`, tag `android-vN`). Pełny opis: [`android/README.md`](android/README.md).

## Licencje i atrybucja

Własny kod Yomiko © Krisuu24. Warstwa zgodności z API rozszerzeń Mihon/Tachiyomi (`android/app/src/native/java/eu/kanade/tachiyomi/`) opiera się na projekcie
Mihon (Apache License 2.0, Copyright 2015 Javier Tomás) – pliki zachowują atrybucję i oznaczenie zmian, pełny tekst w `LICENSES/Apache-2.0.txt`, lista w
`THIRD_PARTY_NOTICES.md`. Yomiko nie jest powiązane z Mihon, Tachiyomi, Suwayomi ani LNReader.
