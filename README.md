# Yomiko – czytnik manga i nowel na iOS (w stylu Mihon + LNReader)

Biblioteka, przeglądanie źródeł, pobieranie rozdziałów offline, czytnik (manga: przewijanie pionowe, nowele: tekst z regulacją czcionki), **repozytoria źródeł** dodawane po URL.

## Ważne: czego NIE da się zrobić
- **Rozszerzenia Mihon/Tachiyomi (.apk, Kotlin) nie działają na iOS** – to kod na Androida. Listy z sekcji Android na Wotaku nie zadziałają w tej aplikacji.
- Yomiko ma własny, prosty format źródeł (JavaScript, jak wtyczki LNReadera), a indeks repozytorium ma ten sam kształt co `plugins.min.json` LNReadera (`id, name, lang, version, url, iconUrl, site`). Same pliki JS z LNReadera **nie są** w pełni kompatybilne (używają cheerio/`require`) – trzeba je przepisać na API poniżej. Przykład: `plugins/mangadex.js`.
- Kod nie był kompilowany w tym środowisku (brak Xcode). Pierwszy build na GitHub Actions może wymagać drobnych poprawek – log błędów wklej do czatu.

## 1. Zbudowanie IPA (nie potrzebujesz Maca)
1. Załóż konto na github.com i utwórz repozytorium (**publiczne** = darmowe minuty na macOS; prywatne zużywa je 10x szybciej).
2. Wrzuć do niego zawartość tego folderu (razem z ukrytym folderem `.github`). Najpewniej przez git:
   ```
   git init && git add -A && git commit -m init
   git branch -M main
   git remote add origin https://github.com/TWOJ_LOGIN/yomiko.git
   git push -u origin main
   ```
3. Zakładka **Actions → Build IPA** (uruchomi się sama po pushu; można też „Run workflow"). Trwa ok. 5–10 min.
4. Gotowy plik: Actions → ostatni run → **Artifacts → Yomiko-ipa** (zip z `Yomiko.ipa`) albo **Releases → latest → Yomiko.ipa**.

## 2. Instalacja na iPhonie (AltStore)
Konto Apple ID darmowe wystarczy. Ograniczenia: podpis ważny **7 dni** (AltStore odświeża go sam, gdy telefon i komputer są w tej samej sieci Wi‑Fi), maks. 3 aktywne aplikacje.

**Windows**
1. Zainstaluj iTunes i iCloud ze strony apple.com (wersje *nie* ze Sklepu Microsoft).
2. Pobierz AltServer z altstore.io, zainstaluj, uruchom (ikona przy zegarze).
3. Podłącz iPhone kablem, zaufaj komputerowi, w iTunes włącz „Sync over Wi‑Fi".
4. Ikona AltServer → **Install AltStore** → wybierz iPhone → podaj Apple ID.
**macOS**: AltServer z paska menu → Install AltStore → iPhone. Wymaga Mail plug-in (instrukcja w oknie AltServera).

Na iPhonie:
1. **Ustawienia → Prywatność i bezpieczeństwo → Tryb programisty** → włącz → restart (iOS 16+).
2. **Ustawienia → Ogólne → VPN i zarządzanie urządzeniem** → zaufaj swojemu Apple ID.
3. Pobierz `Yomiko.ipa` na telefon (Safari → pobrane → Pliki).
4. AltStore → **My Apps → „+"** (lewy górny róg) → wybierz `Yomiko.ipa`.

### Opcjonalnie: własne „źródło" AltStore (aktualizacje z poziomu AltStore)
Edytuj `altstore-source.json` (podmień `USER/REPO`, `TWOJ_NICK`, dodaj `icon.png` do repo), wrzuć na GitHub i w AltStore: **Browse → Sources → „+"** → wklej `https://raw.githubusercontent.com/USER/REPO/main/altstore-source.json`.

### Inne metody
Sideloadly (Windows/Mac, wystarczy przeciągnąć IPA), SideStore (odświeżanie bez komputera), TrollStore (tylko na podatnych wersjach iOS, instalacja bez 7‑dniowego limitu).

## 3. Dodanie repozytorium i źródeł
1. Wystaw folder `plugins/` (np. GitHub Pages albo „raw" z repo). Adres indeksu np.:
   `https://raw.githubusercontent.com/USER/REPO/main/plugins/index.json`
2. W aplikacji: **Extensions → Add repository** → wklej URL. Można też otworzyć link:
   `yomiko://add-repo?url=https://…/index.json`
3. Na liście źródeł dotknij **Install**, potem zakładka **Browse** → źródło → dodaj tytuł do biblioteki.
4. Rozdziały: przeciągnij w lewo → **Download**, albo menu `…` → *Download all*.

Format `index.json`:
```json
[{ "id":"mangadex", "name":"MangaDex", "lang":"en", "version":"1",
   "type":"manga", "url":"mangadex.js", "iconUrl":"https://…", "site":"https://…" }]
```
`type`: `"manga"` albo `"novel"`. `url` może być względny (liczony od adresu indeksu). Zmiana `version` pokazuje przycisk **Update**.

## 4. API wtyczki (JavaScript)
Plik definiuje globalny obiekt `source`. Każda funkcja może zwracać wartość lub Promise.
```js
var source = {
  headers: { Referer: "https://site/" },        // opcjonalnie, dla obrazków i pobierania
  popular(page)        { /* → { entries:[{url,title,cover,author,summary}], hasNext:true } */ },
  search(query, page)  { /* → jak wyżej */ },
  details(url)         { /* → { title, cover, author, summary } (opcjonalne) */ },
  chapters(url)        { /* → [{ url, name, date }]  od NAJSTARSZEGO do najnowszego */ },
  pages(chapterUrl)    { /* manga → ["https://…/1.jpg", …] */ },
  content(chapterUrl)  { /* nowela → string z HTML rozdziału */ }
};
```
Funkcje pomocnicze dostępne we wtyczce:
- `fetchText(url, headers?)` → Promise<string>, `fetchJSON(url, headers?)` → Promise<obiekt>
- `selectAll(html, "css selector")` → `[{ text, html, inner, attrs:{href,src,data-src,…} }]`, `select(html, sel)` → pierwszy element lub `null`
- `console.log(...)`

Przykład scrapera HTML:
```js
var source = {
  popular(page) {
    return fetchText("https://example.com/list?page=" + page).then(function (html) {
      return { entries: selectAll(html, ".item").map(function (el) {
        var a = select(el.html, "a"), img = select(el.html, "img");
        return { url: a.attrs.href, title: a.text, cover: img && img.attrs.src };
      }), hasNext: true };
    });
  },
  // search, details, chapters, pages/content analogicznie
};
```
Pamiętaj: odpowiadasz sam za to, z jakich stron i w jakim zakresie korzystasz (prawa autorskie, regulaminy).

## Struktura projektu
`project.yml` (XcodeGen → generuje `.xcodeproj` w CI), `Yomiko/` (SwiftUI), `plugins/` (przykładowe repo), `.github/workflows/build.yml` (budowanie IPA).
Zależność: SwiftSoup (parsowanie HTML dla `selectAll`). Minimalny iOS: 16.

## 5. Tłumaczenie w aplikacji
W czytniku: menu `…` → **Translate chapter** (wybór języka docelowego w tym samym menu; domyślnie polski).
- **Nowele:** tłumaczone są akapity, można przełączać oryginał/tłumaczenie.
- **Manga:** Vision (OCR) rozpoznaje tekst na stronach, linie są łączone w „dymki”, a tłumaczenie jest nakładane na białe pola. Jakość zależy od OCR (pionowy japoński tekst i kroje ręczne bywają rozpoznawane słabo).
- Silnik: Apple Translation (na urządzeniu, darmowy, bez klucza API). **Wymaga iOS 18+**; przy pierwszym użyciu system może poprosić o pobranie pakietu językowego. Na starszym iOS opcja jest nieaktywna.

## 6. Rozszerzenia Mihon przez Suwayomi-Server
Yomiko może używać serwera **Suwayomi** (uruchamia rozszerzenia Mihon, np. Keiyoushi) jako źródła mangi.
1. Na serwerze Suwayomi dodaj repozytorium rozszerzeń (ustawienia rozszerzeń w WebUI; nazwa opcji zależy od wersji) i zainstaluj rozszerzenia. Adres repo wpisujesz **w Suwayomi, nie w Yomiko**. Jeśli Twoja wersja Suwayomi nie przyjmie `index.pb`, użyj `index.min.json` z tego samego repo.
2. W Yomiko: **Extensions → Suwayomi server → Connect**, wpisz adres serwera (np. `http://192.168.1.10:4567`), opcjonalnie login i hasło (tylko basic auth; hasło trafia do Keychain).
3. Zainstalowane na serwerze źródła pojawią się w zakładce **Browse**. Biblioteka, pobieranie, czytnik i tłumacz działają jak dla zwykłych źródeł. Po instalacji nowych rozszerzeń na serwerze: **Refresh sources** albo pociągnij listę w dół w Extensions.
4. Telefon musi mieć dostęp do serwera (ta sama sieć albo VPN, np. Tailscale). Przy pierwszym połączeniu z siecią lokalną iOS zapyta o zgodę.

Test serwera z komputera (wstaw swój adres; przy logowaniu dodaj `-u login:hasło`):
```bash
curl -s http://SERWER:4567/api/graphql -H 'Content-Type: application/json' \
  -d '{"query":"{ sources { nodes { id displayName lang } } }"}'
curl -s http://SERWER:4567/api/graphql -H 'Content-Type: application/json' \
  -d '{"query":"mutation { fetchSourceManga(input:{source:\"ID_ZRODLA\", type:POPULAR, page:1}) { hasNextPage mangas { id title } } }"}'
```
Obsługiwane tylko: brak logowania i basic auth. Tryby `ui_login`/`simple_login` wymagałyby osobnego logowania (do dopisania).
