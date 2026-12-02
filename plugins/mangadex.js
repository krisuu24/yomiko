// Przykładowa wtyczka: MangaDex (publiczne API JSON).
var BASE = "https://api.mangadex.org";
var LANG = "en";
var RATING = "&contentRating%5B%5D=safe&contentRating%5B%5D=suggestive";

function mapManga(m) {
  var t = m.attributes.title || {};
  var title = t.en || Object.values(t)[0] || "?";
  var cover = null, author = null;
  (m.relationships || []).forEach(function (r) {
    if (r.type === "cover_art" && r.attributes && r.attributes.fileName)
      cover = "https://uploads.mangadex.org/covers/" + m.id + "/" + r.attributes.fileName + ".256.jpg";
    if (r.type === "author" && r.attributes && !author) author = r.attributes.name;
  });
  var d = m.attributes.description || {};
  return { url: m.id, title: title, cover: cover, author: author, summary: d.en || "" };
}

function list(extra, page) {
  var url = BASE + "/manga?limit=30&offset=" + ((page - 1) * 30) +
    "&includes%5B%5D=cover_art&includes%5B%5D=author" + RATING + extra;
  return fetchJSON(url).then(function (j) {
    return { entries: j.data.map(mapManga), hasNext: j.offset + j.limit < j.total };
  });
}

var source = {
  headers: {},
  popular: function (page) { return list("&order%5BfollowedCount%5D=desc", page); },
  search: function (q, page) { return list("&title=" + encodeURIComponent(q) + "&order%5Brelevance%5D=desc", page); },
  details: function (id) {
    return fetchJSON(BASE + "/manga/" + id + "?includes%5B%5D=cover_art&includes%5B%5D=author")
      .then(function (j) { return mapManga(j.data); });
  },
  // kolejność: od najstarszego do najnowszego
  chapters: function (id) {
    var out = [], seen = {};
    function go(off) {
      var url = BASE + "/manga/" + id + "/feed?limit=500&offset=" + off +
        "&translatedLanguage%5B%5D=" + LANG + "&order%5Bchapter%5D=asc&includeExternalUrl=0" + RATING;
      return fetchJSON(url).then(function (j) {
        j.data.forEach(function (c) {
          var a = c.attributes;
          var key = a.chapter || c.id;
          if (seen[key]) return;
          seen[key] = true;
          out.push({ url: c.id, name: "Ch. " + (a.chapter || "?") + (a.title ? " - " + a.title : ""),
                     date: (a.publishAt || "").slice(0, 10) });
        });
        if (j.offset + j.limit < j.total) return go(off + 500);
        return out;
      });
    }
    return go(0);
  },
  pages: function (id) {
    return fetchJSON(BASE + "/at-home/server/" + id).then(function (j) {
      return j.chapter.data.map(function (f) { return j.baseUrl + "/data/" + j.chapter.hash + "/" + f; });
    });
  }
};
