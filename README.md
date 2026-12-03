# Yomiko – czytnik manga i nowel na iOS

Biblioteka, wyszukiwanie we wszystkich źródłach naraz, kolejka pobierania z paskiem i prędkością, czytnik z zoomem, tłumacz, repozytoria źródeł (JS), wtyczki LNReader i serwer Suwayomi (rozszerzenia Mihon). Motyw aplikacji jest zawsze ciemny.

## Ważne: ograniczenia
- Rozszerzenia Mihon/Tachiyomi to kod na Androida i **nie uruchomią się na iOS**. Do tego służy serwer **Suwayomi** (patrz sekcja 6).
- Kod **nie był kompilowany** (brak Xcode w środowisku, w którym powstał). Pierwszy build na GitHub Actions może wymagać poprawek – log błędów z kroku *Build* wklej do czatu. Przetestowane zostały tylko: warstwa JS zgodności z LNReader (w Node, z atrapami natywnych funkcji) i generator źródła AltStore.

## 1. Build IPA (bez Maca) i wydania
1. Repozytorium na GitHubie (publiczne = darmowe minuty macOS). Rozpakuj paczkę na zawartość repo (razem z `.github/`, `tools/`, `shim/`), potem:
   ```
   git rm -f altstore-source.json      # stary plik, zastąpiony szablonem
   git add -A && git commit -m "update" && git push
   ```
   Musi to być gałąź `main`.
2. **Actions → Build IPA**. Każdy build tworzy **nowe wydanie** `v1.0.N` z plikiem `Yomiko-1.0.N.ipa`. Stare wydania nigdy nie są nadpisywane ani usuwane, więc wszystkie wersje zostają dostępne w **Releases**. (Stare wydanie `latest` z poprzedniej wersji workflow możesz usunąć ręcznie.)
3. Workflow ma uprawnienia zapisu (`contents: write`). Jeśli krok wydania zgłasza brak uprawnień: **Settings → Actions → General → Workflow permissions → Read and write**.

## 2. Instalacja na iPhonie (AltStore)
Szczegóły AltServer/AltStore (Windows/macOS, Tryb programisty, „Sync over Wi‑Fi”, ważność podpisu 7 dni) – jak w poprzedniej instrukcji. Skrót: AltStore → **My Apps → „+”** → wybierz pobrany `Yomiko-1.0.N.ipa`.

### Źródło AltStore z listą wszystkich wersji
Po pierwszym udanym buildzie workflow tworzy gałąź **`altstore`** z plikiem `altstore-source.json` (autor: **Krisuu24**, ikona = logo Yomiko) i listą wszystkich wydań. W AltStore: **Browse → Sources → „+”** i wklej:
```
https://raw.githubusercontent.com/USER/REPO/altstore/altstore-source.json
```
(`USER/REPO` = Twoje repozytorium). W AltStore możesz wtedy wybrać dowolną starszą wersję z listy *Versions*. Aktualizuje się samo przy każdym buildzie.

## 3. Funkcje
- **Search** (zakładka): jedno zapytanie do wszystkich zainstalowanych źródeł (5 naraz), wyniki pogrupowane według źródła; filtr Wszystko / Manga / Nowele.
- **Downloads** (zakładka): kolejka z paskiem postępu, liczbą stron, rozmiarem i **prędkością**; przesunięcie w lewo = anuluj / ponów. Postęp widać też przy rozdziale w widoku tytułu. Plakietka z liczbą zadań na ikonie.
- **Przeczytane / nieprzeczytane:** przesunięcie rozdziału w prawo, menu `…` tytułu (*Mark all as read/unread*), długie przytrzymanie okładki w bibliotece, menu `…` biblioteki (*Mark everything as unread*, z potwierdzeniem).
- **Porządek w źródłach:** Browse = typ → pochodzenie (repo / Suwayomi) → język, zwijane listy + pole filtra. Extensions = repozytorium → język, z wyszukiwarką.
- **Zoom:** manga – szczypanie i podwójne dotknięcie (1×–4×, przewijanie w obu osiach), też z menu `…`; nowele – szczypanie zmienia rozmiar tekstu.
- **Czytnik mangi:** pasek menu i zakładki chowają się przy przewijaniu; pojedyncze dotknięcie pokazuje/chowa je ponownie (podwójne = zoom).
- **Continue reading:** przycisk na górze strony tytułu (*Start reading* / *Continue reading* / *Read again*) otwiera rozdział po ostatnio przeczytanym.
- **Nowe rozdziały (NEW):** po wejściu w tytuł z biblioteki nowo dodane rozdziały dostają zielony znacznik NEW (znika po przeczytaniu); okładka w bibliotece też ma NEW. *Check for updates* w menu biblioteki albo pociągnięcie biblioteki w dół sprawdza wszystkie tytuły naraz.
- **Biblioteka:** wyszukiwarka po tytule i autorze. Usunięcie tytułu z biblioteki kasuje też jego pobrane pliki.
- **Downloads:** oprócz kolejki sekcja *Downloaded* – lista tytułów z liczbą rozdziałów i rozmiarem na dysku, łączny rozmiar, przesunięcie w lewo = usuń pobrane pliki tytułu.
- **Wyszukiwarka** w Library/Browse chowa się po wejściu w tytuł lub źródło.
- **Filtry źródeł:** ikona filtra w widoku źródła (jeśli źródło je udostępnia).
- **Tłumacz** (iOS 18+): menu `…` w czytniku → *Translate chapter* (nowele: akapity; manga: OCR + nakładka).
- Ikona aplikacji i motyw ciemny.

## 4. Repozytoria i źródła
Dodajesz w **Extensions → Add repository** (lub link `yomiko://add-repo?url=…`). Obsługiwane są dwa rodzaje wtyczek, wykrywane automatycznie po kodzie:

**a) Natywne wtyczki Yomiko** (JS, `var source = {...}`, patrz sekcja 7), indeks:
```json
[{ "id":"mangadex", "name":"MangaDex", "lang":"en", "version":"1", "type":"manga", "url":"mangadex.js", "iconUrl":"https://…" }]
```

**b) Wtyczki LNReader (nowele)** – ten sam format indeksu `plugins.min.json` (`id, name, site, lang, version, url, iconUrl`). Przycisk **Add LNReader repository (novels)** dodaje oficjalne repo (adres zbudowany według wzorca z dokumentacji LNReader: `…/LNReader/lnreader-plugins/plugins/v3.0.0/.dist/plugins.min.json`; jeśli się nie wczyta, wklej adres ręcznie). Można też dodać dowolny fork.
Zgodność jest **częściowa**: Yomiko udostępnia wtyczkom `cheerio` (oparte na SwiftSoup, razem z węzłami tekstowymi przez `.contents()`), `fetchApi/fetchText/fetchFile` oraz globalne `fetch`, `htmlparser2` (uproszczony), `dayjs` (uproszczony), `FilterTypes`, `NovelStatus`, `defaultCover`, `URL`, `URLSearchParams`, `FormData`, `Headers`, `TextEncoder/TextDecoder`, `AbortController`, `crypto`, `localStorage/sessionStorage`, `setTimeout`, `atob/btoa`, prosty `storage`. Odpowiedzi serwerów w innym kodowaniu niż UTF-8 (np. GBK) są dekodowane według nagłówka Content-Type. Wtyczka, która używa czegoś spoza tej listy (np. `@libs/aes`, `proseMirrorToHtml`, ustawienia wtyczki), zgłosi błąd „Unsupported LNReader module…” albo nie zadziała. Wtyczki nie były testowane na prawdziwych stronach.

## 5. Tłumacz
Apple Translation (na urządzeniu, wymaga iOS 18+; przy pierwszym użyciu system może pobrać pakiet językowy). Język docelowy – w tym samym menu (domyślnie polski). Manga: Vision OCR łączy linie w „dymki”, tłumaczenie nakładane jest na białe pola; jakość zależy od OCR.

## 6. Rozszerzenia Mihon przez Suwayomi-Server
1. Na serwerze Suwayomi dodaj repozytorium rozszerzeń i zainstaluj rozszerzenia (adres repo wpisujesz **w Suwayomi**). Jeśli Twoja wersja nie przyjmie `index.pb`, użyj `index.min.json` z tego samego repo.
2. W Yomiko: **Extensions → Suwayomi server → Connect** (adres, np. `http://192.168.1.10:4567`; opcjonalnie login/hasło – tylko basic auth, hasło w Keychain).
3. Źródła z serwera pojawiają się w Browse (pochodzenie „Suwayomi”). Po zmianach na serwerze: *Refresh sources*.
4. **Filtry Suwayomi:** pobierane z serwera (`source { filters }`) i wysyłane w `fetchSourceManga`. Serwer stosuje filtry **tylko przy wyszukiwaniu**, więc zastosowanie filtrów uruchamia wyszukiwanie (z pustym zapytaniem, jeśli nic nie wpisano). Schemat zapytania o filtry wzorowany na publicznych klientach; jeśli Twoja wersja Suwayomi go nie przyjmie, ikona filtra się nie pojawi (reszta działa).
5. Test serwera z komputera (przy logowaniu dodaj `-u login:hasło`):
   ```bash
   curl -s http://SERWER:4567/api/graphql -H 'Content-Type: application/json' \
     -d '{"query":"{ sources { nodes { id displayName lang } } }"}'
   ```

## 7. API natywnej wtyczki Yomiko (JavaScript)
```js
var source = {
  headers: { Referer: "https://site/" },                 // opcjonalnie (obrazki, pobieranie)
  filters: [                                             // opcjonalnie
    { key:"sort", label:"Sort", type:"picker", options:[{label:"A",value:"a"}], value:"a" },
    { key:"tags", label:"Tags", type:"checkbox", options:[…], value:[] },      // → tablica wartości
    { key:"genre", label:"Genre", type:"xcheckbox", options:[…], value:{include:[],exclude:[]} },
    { key:"adult", label:"Adult", type:"switch", value:false },                // typy: text|picker|checkbox|xcheckbox|switch
    { key:"q", label:"Author", type:"text", value:"" }
  ],
  popular(page, filters)  { /* → { entries:[{url,title,cover,author,summary}], hasNext:true } */ },
  search(query, page, filters) { /* jak wyżej */ },
  details(url)            { /* → { title, cover, author, summary } (opcjonalne) */ },
  chapters(url)           { /* → [{ url, name, date }] od NAJSTARSZEGO do najnowszego */ },
  pages(chapterUrl)       { /* manga → ["https://…/1.jpg", …] */ },
  content(chapterUrl)     { /* nowela → string z HTML rozdziału */ }
};
```
Pomocnicze: `fetchText(url, headers?)`, `fetchJSON(url, headers?)`, `selectAll(html, "css")` → `[{text, html, inner, attrs}]`, `select(html, sel)`, `console.log`.

## Struktura projektu
`project.yml` (XcodeGen), `Yomiko/` (SwiftUI; `Assets.xcassets` z ikoną), `shim/lnshim.js` → `Yomiko/LNShim.swift` (po zmianie JS uruchom `python3 tools/gen_shim.py`), `plugins/` (przykładowe repo), `tools/make_altstore_source.py` + `altstore-source.template.json` (źródło AltStore), `.github/workflows/build.yml`.
Zależność: SwiftSoup. Minimalny iOS: 16.
