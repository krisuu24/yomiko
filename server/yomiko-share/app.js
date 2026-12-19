// Yomiko share page: /yomiko/share/t?s=&u=&n=&k=&r=   (title)     -> yomiko://open?...
//                    /yomiko/share/r?u=<repository index URL>       -> yomiko://add-repo?url=...
// Edit CONFIG below.
(function () {
  "use strict";

  var CONFIG = {
    altstoreSource: "https://raw.githubusercontent.com/krisuu24/yomiko/altstore/altstore-source.json",
    releases: "https://github.com/krisuu24/yomiko/releases",
    repo: "https://github.com/krisuu24/yomiko"          // used for the Obtainium link on Android
  };

  function $(id) { return document.getElementById(id); }

  function qs(pairs) {
    return pairs
      .filter(function (p) { return p[1] !== null && p[1] !== undefined && p[1] !== ""; })
      .map(function (p) { return encodeURIComponent(p[0]) + "=" + encodeURIComponent(p[1]); })
      .join("&");
  }

  function isHttpUrl(u) {
    try { var x = new URL(u); return x.protocol === "http:" || x.protocol === "https:"; }
    catch (e) { return false; }
  }

  function isIOS() {
    return /iPhone|iPad|iPod/.test(navigator.userAgent) ||
      (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
  }

  function isAndroid() {
    return /Android/.test(navigator.userAgent);
  }

  var params = new URLSearchParams(location.search);
  var last = location.pathname.replace(/\/+$/, "").split("/").pop();
  var kind = last === "t" ? "title" : (last === "r" ? "repo" : "home");

  // links for people who still need the app
  $("altBtn").setAttribute("href", "altstore://source?url=" + encodeURIComponent(CONFIG.altstoreSource));
  $("relBtn").setAttribute("href", CONFIG.releases);
  $("apkBtn").setAttribute("href", CONFIG.releases);
  $("obtBtn").setAttribute("href", "obtainium://add/" + CONFIG.repo);

  function showError(msg) {
    var e = $("error");
    e.textContent = msg;
    e.hidden = false;
  }

  function showCard(title, meta, deep, hint) {
    $("card").hidden = false;
    $("cardTitle").textContent = title;
    $("cardMeta").textContent = meta;
    $("openBtn").setAttribute("href", deep);
    $("hint").textContent = hint;
    $("copyBtn").addEventListener("click", function () {
      var text = location.href;
      var done = function () { $("copyBtn").textContent = "Copied!"; };
      if (navigator.clipboard && window.isSecureContext) {
        navigator.clipboard.writeText(text).then(done, done);
      } else {
        var ta = document.createElement("textarea");
        ta.value = text;
        document.body.appendChild(ta);
        ta.select();
        try { document.execCommand("copy"); } catch (e) {}
        document.body.removeChild(ta);
        done();
      }
    });
    if (isIOS() || isAndroid()) {
      setTimeout(function () { location.href = deep; }, 350);
    } else {
      $("hint").textContent = "Open this page on your phone to open it in Yomiko.";
    }
  }

  if (kind === "title") {
    var s = params.get("s"), u = params.get("u");
    if (!s || !u) {
      showError("This share link is incomplete.");
    } else {
      var name = params.get("n") || "Shared title";
      var type = params.get("k") === "novel" ? "Novel" : "Manga";
      var deep = "yomiko://open?" + qs([["s", s], ["u", u], ["n", name], ["k", params.get("k")], ["r", params.get("r")]]);
      $("heading").textContent = "Open in Yomiko";
      $("subtitle").textContent = "Someone shared a title with you";
      showCard(name, type + " · source: " + s, deep,
        "If nothing happens, Yomiko may not be installed or you don’t have the source yet.");
    }
  } else if (kind === "repo") {
    var repo = params.get("u") || params.get("url");
    if (!repo || !isHttpUrl(repo)) {
      showError("This repository link is missing a valid address.");
    } else {
      var deepRepo = "yomiko://add-repo?" + qs([["url", repo]]);
      $("heading").textContent = "Add repository";
      $("subtitle").textContent = "Someone shared a source repository with you";
      showCard("Repository", repo, deepRepo,
        "Yomiko will add it under Settings → Extensions. Only add repositories you trust.");
    }
  }
})();
