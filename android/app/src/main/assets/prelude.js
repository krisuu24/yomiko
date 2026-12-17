// Yomiko JS prelude for Android (QuickJS). Natives provided by Kotlin:
//   __fetchText(url, headersJson) -> Promise<string>      __fetchRaw(url, optsJson) -> Promise<string>
//   __sleep(ms) -> Promise      __dom(op, handle, a, b) -> string      __selectAll(html, sel) -> string      __log(text)
var console = { log: function () { __log(Array.prototype.slice.call(arguments).join(" ")); } };
console.warn = console.log; console.error = console.log;
var __id = 0, __pending = {};
function __resolve(id, ok, val) {
  var p = __pending[id]; delete __pending[id]; if (!p) return;
  if (ok) p.res(val); else p.rej(new Error(val));
}
function __errText(e) { return String((e && e.message) || e); }
// callback-style hooks used by lnshim.js (shared with the iOS app)
function __nativeFetch(url, hdrs, id) {
  __fetchText(url, hdrs).then(function (v) { __resolve(id, true, v); }, function (e) { __resolve(id, false, __errText(e)); });
}
function __nativeFetchRaw(url, opts, id) {
  __fetchRaw(url, opts).then(function (v) { __resolve(id, true, v); }, function (e) { __resolve(id, false, __errText(e)); });
}
function __nativeTimer(id, ms) { __sleep(ms).then(function () { __timerFire(id); }); }
// Yomiko plugin API
function fetchText(url, headers) {
  return new Promise(function (res, rej) {
    var id = ++__id; __pending[id] = { res: res, rej: rej };
    __nativeFetch(url, JSON.stringify(headers || {}), id);
  });
}
function fetchJSON(url, headers) { return fetchText(url, headers).then(function (t) { return JSON.parse(t); }); }
function selectAll(html, sel) { return JSON.parse(__selectAll(html, sel)); }
function select(html, sel) { return selectAll(html, sel)[0] || null; }
async function __callJson(name, argsJson) {
  var args = JSON.parse(argsJson);
  var v = await source[name].apply(source, args);
  return JSON.stringify(v === undefined ? null : v);
}
