# Making your own repository

A Yomiko repository is just static files: an `index.json` and one JavaScript file per source. Host it anywhere that serves files over HTTP(S): GitHub Pages / raw.githubusercontent.com, your own web server (the `yomiko-ext` service that comes with this project also serves a ready page with an **Add to Yomiko** button), a NAS…

```
my-repo/
  index.json
  mysource.js
  another.js
```

## index.json

A JSON **array**; the shape is the same as LNReader's `plugins.min.json`:

```json
[
  {
    "id": "mysource",
    "name": "My Source",
    "lang": "en",
    "version": "1",
    "type": "manga",
    "url": "mysource.js",
    "iconUrl": "icon.png",
    "site": "https://example.com"
  }
]
```

| field | meaning |
|---|---|
| `id` | unique id (letters, digits, `-`, `_`) |
| `name`, `lang` | shown in the app; `lang` is a code (`en`, `pl`…), `all` / `multi` or a language name |
| `version` | any string; change it to make the app show **Update** |
| `type` | `manga` or `novel` (LNReader plugins are detected automatically) |
| `url`, `iconUrl` | absolute, or relative to the index URL |

Add it in the app with *Settings → Extensions → Add repository*, or open `yomiko://add-repo?url=<url-encoded index url>`.

## A source file

One global object named `source`. Every function may return a value or a Promise.

```js
var source = {
  headers: { Referer: "https://example.com/" },   // optional: sent with image requests and downloads

  filters: [                                       // optional (see below)
    { key: "sort", label: "Sort", type: "picker",
      options: [{ label: "Popular", value: "pop" }, { label: "New", value: "new" }], value: "pop" }
  ],

  popular(page, filters)       { /* → { entries: [...], hasNext: true } */ },
  search(query, page, filters) { /* → same shape */ },
  details(url)                 { /* → { title, cover, author, summary }   (optional) */ },
  chapters(url)                { /* → [{ url, name, date, number, locked }]  OLDEST first */ },
  pages(chapterUrl)            { /* manga: → ["https://…/1.jpg", …] */ },
  content(chapterUrl)          { /* novel: → "<p>chapter html…</p>" */ }
};
```

* **entries**: `{ url, title, cover, author, summary }` – `url` is whatever you need later to open the title (an id or path).
* **chapters**: oldest → newest. `date` is shown as text, `number` (float) is used for imports from Mihon, `locked: true` shows a lock icon and skips the chapter in *Download all*. (Names containing 🔒, “locked”, “premium” or “paid” are treated as locked too.)
* `hasNext: false` stops infinite scrolling.

### Helpers available inside a source

| helper | description |
|---|---|
| `fetchText(url, headers?)` | GET → `Promise<string>` (rejects on HTTP ≥ 400) |
| `fetchJSON(url, headers?)` | GET → `Promise<object>` |
| `selectAll(html, "css")` | → `[{ text, html, inner, attrs: { href, src, … } }]` |
| `select(html, "css")` | first match or `null` |
| `console.log(…)` | goes to the Xcode console |

### Filters

`filters` is an array; the app shows a filter button and passes a plain object `{ key: value }` as the last argument of `popular` / `search`.

| type | `value` | passed back as |
|---|---|---|
| `text` | `""` | string |
| `picker` | `"a"` (one of `options[].value`) | string |
| `switch` | `false` | boolean |
| `checkbox` | `[]` | array of selected option values |
| `xcheckbox` | `{ include: [], exclude: [] }` | `{ include: [...], exclude: [...] }` |

### Example: HTML scraper

```js
var source = {
  popular(page) {
    return fetchText("https://example.com/list?page=" + page).then(function (html) {
      var items = selectAll(html, ".item").map(function (el) {
        var a = select(el.html, "a"), img = select(el.html, "img");
        return { url: a.attrs.href, title: a.text, cover: img && img.attrs.src };
      });
      return { entries: items, hasNext: items.length > 0 };
    });
  },
  search(q, page) { return this.popular(page); },   // replace with a real search URL
  chapters(url) {
    return fetchText("https://example.com" + url).then(function (html) {
      return selectAll(html, ".chapter a").reverse().map(function (a) {
        return { url: a.attrs.href, name: a.text };
      });
    });
  },
  pages(url) {
    return fetchText("https://example.com" + url).then(function (html) {
      return selectAll(html, ".reader img").map(function (i) { return i.attrs["data-src"] || i.attrs.src; });
    });
  }
};
```

`plugins/mangadex.js` in this project is a complete JSON-API example.

## LNReader plugins

Yomiko can also run LNReader plugins (`exports.default = new Plugin()` with `popularNovels`, `parseNovel`, `parseChapter`, `searchNovels`, `filters`). Add an LNReader-style `plugins.min.json` like any other repository. Compatibility is partial: `cheerio`, `fetchApi` / `fetchText` / `fetchFile`, `fetch`, `htmlparser2`, `dayjs`, `FilterTypes`, `NovelStatus`, `defaultCover`, `URL`, `URLSearchParams`, `FormData`, `Headers`, `TextEncoder` / `TextDecoder`, `localStorage` and a few more are provided. Not supported: `@libs/aes`, `proseMirrorToHtml`, plugin settings. A failing plugin reports its error under *Settings → Logs*.

## Testing

* Install the source, open it in **Browse**, and watch *Settings → Logs* – every failure is logged with the method, arguments and the error.
* Keep `version` unchanged while testing; bump it to publish an update.
