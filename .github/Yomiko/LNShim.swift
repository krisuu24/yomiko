// GENERATED from shim/lnshim.js by tools/gen_shim.py - do not edit by hand
let lnShimJS = #"""
// ===== Yomiko: LNReader plugin compatibility shim =====
// Runs inside JavaScriptCore. Native hooks provided by Swift:
//   __nativeFetchRaw(url, optsJson, id), __nativeTimer(id, ms), __dom(op, handle, a, b) -> json string
(function () {
  var g = globalThis;

  // ---------- base64 ----------
  var B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  g.btoa = g.btoa || function (s) {
    s = String(s);
    var out = '', i = 0;
    while (i < s.length) {
      var a = s.charCodeAt(i++), b = s.charCodeAt(i++), c = s.charCodeAt(i++);
      var e1 = a >> 2;
      var e2 = ((a & 3) << 4) | (b >> 4);
      var e3 = isNaN(b) ? 64 : (((b & 15) << 2) | (c >> 6));
      var e4 = isNaN(c) ? 64 : (c & 63);
      out += B64.charAt(e1) + B64.charAt(e2) + (e3 === 64 ? '=' : B64.charAt(e3)) + (e4 === 64 ? '=' : B64.charAt(e4));
    }
    return out;
  };
  g.atob = g.atob || function (s) {
    s = String(s).replace(/[^A-Za-z0-9+\/]/g, '');
    var out = '', buf = 0, bits = 0;
    for (var i = 0; i < s.length; i++) {
      buf = (buf << 6) | B64.indexOf(s.charAt(i));
      bits += 6;
      if (bits >= 8) {
        bits -= 8;
        out += String.fromCharCode((buf >> bits) & 255);
        buf &= (1 << bits) - 1;
      }
    }
    return out;
  };

  // ---------- timers ----------
  var timers = {}, tid = 0;
  g.setTimeout = function (fn, ms) {
    var id = ++tid, extra = Array.prototype.slice.call(arguments, 2);
    timers[id] = function () { fn.apply(null, extra); };
    __nativeTimer(id, ms || 0);
    return id;
  };
  g.clearTimeout = function (id) { delete timers[id]; };
  g.setInterval = function () { return 0; };
  g.clearInterval = function () {};
  g.__timerFire = function (id) { var f = timers[id]; delete timers[id]; if (f) f(); };
  g.queueMicrotask = g.queueMicrotask || function (f) { Promise.resolve().then(f); };

  // ---------- misc browser-ish globals ----------
  g.window = g.window || g;
  g.self = g.self || g;
  g.navigator = g.navigator || { userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1', language: 'en-US', languages: ['en-US'] };
  g.performance = g.performance || { now: function () { return Date.now(); } };
  g.structuredClone = g.structuredClone || function (o) { return o === undefined ? o : JSON.parse(JSON.stringify(o)); };
  g.crypto = g.crypto || {
    getRandomValues: function (a) {
      var max = Math.pow(2, 8 * (a.BYTES_PER_ELEMENT || 1));
      for (var i = 0; i < a.length; i++) a[i] = Math.floor(Math.random() * max);
      return a;
    },
    randomUUID: function () {
      return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, function (c) {
        var r = Math.floor(Math.random() * 16);
        return (c === 'x' ? r : ((r & 3) | 8)).toString(16);
      });
    }
  };
  function webStore() {
    var m = {};
    return {
      getItem: function (k) { return Object.prototype.hasOwnProperty.call(m, k) ? m[k] : null; },
      setItem: function (k, v) { m[k] = String(v); },
      removeItem: function (k) { delete m[k]; },
      clear: function () { m = {}; },
      key: function (i) { return Object.keys(m)[i] || null; },
      get length() { return Object.keys(m).length; }
    };
  }
  g.localStorage = g.localStorage || webStore();
  g.sessionStorage = g.sessionStorage || webStore();

  // ---------- TextEncoder / TextDecoder ----------
  function utf8Encode(str) {
    var out = [];
    for (var i = 0; i < str.length; i++) {
      var c = str.charCodeAt(i);
      if (c >= 0xD800 && c <= 0xDBFF && i + 1 < str.length) {
        var d = str.charCodeAt(i + 1);
        if (d >= 0xDC00 && d <= 0xDFFF) { c = 0x10000 + ((c - 0xD800) << 10) + (d - 0xDC00); i++; }
      }
      if (c < 0x80) out.push(c);
      else if (c < 0x800) out.push(0xC0 | (c >> 6), 0x80 | (c & 63));
      else if (c < 0x10000) out.push(0xE0 | (c >> 12), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
      else out.push(0xF0 | (c >> 18), 0x80 | ((c >> 12) & 63), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
    }
    return new Uint8Array(out);
  }
  function utf8Decode(u8) {
    var out = '', i = 0;
    if (u8.length >= 3 && u8[0] === 0xEF && u8[1] === 0xBB && u8[2] === 0xBF) i = 3;
    while (i < u8.length) {
      var b = u8[i++], cp;
      if (b < 0x80) cp = b;
      else if (b >= 0xC2 && b < 0xE0 && i < u8.length) cp = ((b & 31) << 6) | (u8[i++] & 63);
      else if (b >= 0xE0 && b < 0xF0 && i + 1 < u8.length) cp = ((b & 15) << 12) | ((u8[i++] & 63) << 6) | (u8[i++] & 63);
      else if (b >= 0xF0 && b < 0xF5 && i + 2 < u8.length) cp = ((b & 7) << 18) | ((u8[i++] & 63) << 12) | ((u8[i++] & 63) << 6) | (u8[i++] & 63);
      else cp = 0xFFFD;
      out += String.fromCodePoint(cp);
    }
    return out;
  }
  function TextEncoder() { this.encoding = 'utf-8'; }
  TextEncoder.prototype.encode = function (s) { return utf8Encode(s === undefined ? '' : String(s)); };
  TextEncoder.prototype.encodeInto = function (s, dest) {
    var b = utf8Encode(String(s)), n = Math.min(b.length, dest.length);
    for (var i = 0; i < n; i++) dest[i] = b[i];
    return { read: String(s).length, written: n };
  };
  function TextDecoder(label) { this.encoding = String(label || 'utf-8').toLowerCase(); }
  TextDecoder.prototype.decode = function (buf) {
    if (buf == null) return '';
    var u8 = buf instanceof ArrayBuffer ? new Uint8Array(buf)
      : (ArrayBuffer.isView(buf) ? new Uint8Array(buf.buffer, buf.byteOffset, buf.byteLength) : new Uint8Array(buf));
    if (/^(latin1|iso-8859-1|windows-1252|ascii|us-ascii)$/.test(this.encoding)) {
      var s = '';
      for (var i = 0; i < u8.length; i++) s += String.fromCharCode(u8[i]);
      return s;
    }
    return utf8Decode(u8);
  };
  g.TextEncoder = g.TextEncoder || TextEncoder;
  g.TextDecoder = g.TextDecoder || TextDecoder;

  // ---------- Headers / AbortController ----------
  function Headers(init) {
    this._m = {};
    var self = this;
    if (init) {
      if (Array.isArray(init)) init.forEach(function (p) { self.append(p[0], p[1]); });
      else if (typeof init.forEach === 'function') init.forEach(function (v, k) { self.set(k, v); });
      else Object.keys(init).forEach(function (k) { self.set(k, init[k]); });
    }
  }
  Headers.prototype.append = function (k, v) { k = String(k).toLowerCase(); this._m[k] = this._m[k] !== undefined ? this._m[k] + ', ' + v : String(v); };
  Headers.prototype.set = function (k, v) { this._m[String(k).toLowerCase()] = String(v); };
  Headers.prototype.get = function (k) { var v = this._m[String(k).toLowerCase()]; return v === undefined ? null : v; };
  Headers.prototype.has = function (k) { return this._m[String(k).toLowerCase()] !== undefined; };
  Headers.prototype['delete'] = function (k) { delete this._m[String(k).toLowerCase()]; };
  Headers.prototype.forEach = function (f) { var m = this._m; Object.keys(m).forEach(function (k) { f(m[k], k); }); };
  Headers.prototype.keys = function () { return Object.keys(this._m)[Symbol.iterator](); };
  Headers.prototype.values = function () { var m = this._m; return Object.keys(m).map(function (k) { return m[k]; })[Symbol.iterator](); };
  Headers.prototype.entries = function () { var m = this._m; return Object.keys(m).map(function (k) { return [k, m[k]]; })[Symbol.iterator](); };
  Headers.prototype[Symbol.iterator] = Headers.prototype.entries;
  g.Headers = g.Headers || Headers;

  function AbortController() {
    this.signal = { aborted: false, addEventListener: function () {}, removeEventListener: function () {} };
  }
  AbortController.prototype.abort = function () { this.signal.aborted = true; };
  g.AbortController = g.AbortController || AbortController;

  // ---------- URLSearchParams / URL / FormData ----------
  function dec(s) { try { return decodeURIComponent(String(s).replace(/\+/g, ' ')); } catch (e) { return s; } }
  function enc(s) { return encodeURIComponent(s).replace(/%20/g, '+'); }

  function URLSearchParams(init) {
    this._l = [];
    var self = this;
    if (typeof init === 'string') {
      if (init.charAt(0) === '?') init = init.slice(1);
      init.split('&').forEach(function (p) {
        if (!p) return;
        var i = p.indexOf('=');
        self._l.push([dec(i < 0 ? p : p.slice(0, i)), dec(i < 0 ? '' : p.slice(i + 1))]);
      });
    } else if (init && typeof init === 'object') {
      if (init instanceof URLSearchParams) self._l = init._l.map(function (e) { return e.slice(); });
      else if (Array.isArray(init)) init.forEach(function (e) { self._l.push([String(e[0]), String(e[1])]); });
      else Object.keys(init).forEach(function (k) { self._l.push([k, String(init[k])]); });
    }
  }
  URLSearchParams.prototype.append = function (k, v) { this._l.push([String(k), String(v)]); };
  URLSearchParams.prototype['delete'] = function (k) { this._l = this._l.filter(function (e) { return e[0] !== k; }); };
  URLSearchParams.prototype.get = function (k) { for (var i = 0; i < this._l.length; i++) if (this._l[i][0] === k) return this._l[i][1]; return null; };
  URLSearchParams.prototype.getAll = function (k) { return this._l.filter(function (e) { return e[0] === k; }).map(function (e) { return e[1]; }); };
  URLSearchParams.prototype.has = function (k) { return this.get(k) !== null; };
  URLSearchParams.prototype.set = function (k, v) {
    var done = false, out = [];
    this._l.forEach(function (e) { if (e[0] === k) { if (!done) { out.push([k, String(v)]); done = true; } } else out.push(e); });
    if (!done) out.push([String(k), String(v)]);
    this._l = out;
  };
  URLSearchParams.prototype.forEach = function (f) { this._l.forEach(function (e) { f(e[1], e[0]); }); };
  URLSearchParams.prototype.keys = function () { return this._l.map(function (e) { return e[0]; })[Symbol.iterator](); };
  URLSearchParams.prototype.values = function () { return this._l.map(function (e) { return e[1]; })[Symbol.iterator](); };
  URLSearchParams.prototype.entries = function () { return this._l.map(function (e) { return [e[0], e[1]]; })[Symbol.iterator](); };
  URLSearchParams.prototype[Symbol.iterator] = URLSearchParams.prototype.entries;
  URLSearchParams.prototype.toString = function () { return this._l.map(function (e) { return enc(e[0]) + '=' + enc(e[1]); }).join('&'); };
  g.URLSearchParams = g.URLSearchParams || URLSearchParams;
  URLSearchParams = g.URLSearchParams;

  function parseURL(u) {
    var m = /^([a-zA-Z][a-zA-Z0-9+.\-]*:)?(?:\/\/([^\/?#]*))?([^?#]*)(\?[^#]*)?(#.*)?$/.exec(u);
    return { protocol: m[1] || '', host: m[2] != null ? m[2] : null, path: m[3] || '', search: m[4] || '', hash: m[5] || '' };
  }
  function normPath(p) {
    var segs = p.split('/'), out = [];
    for (var i = 0; i < segs.length; i++) {
      var s = segs[i], last = i === segs.length - 1;
      if (s === '..') { if (out.length > 1) out.pop(); if (last) out.push(''); }
      else if (s === '.') { if (last) out.push(''); }
      else out.push(s);
    }
    return out.join('/') || '/';
  }
  function URL(u, base) {
    u = String(u);
    var p = parseURL(u);
    if (!p.protocol) {
      if (!base) throw new TypeError('Invalid URL: ' + u);
      var b = parseURL(String(base));
      p.protocol = b.protocol;
      if (p.host == null) {
        p.host = b.host;
        if (p.path === '') { p.path = b.path; if (!p.search) p.search = b.search; }
        else if (p.path.charAt(0) !== '/') p.path = b.path.replace(/[^\/]*$/, '') + p.path;
      }
    }
    var host = p.host || '';
    this.protocol = p.protocol;
    this.host = host;
    this.hostname = host.replace(/:\d+$/, '');
    this.port = (/:(\d+)$/.exec(host) || [])[1] || '';
    this.pathname = normPath(p.path || '/');
    this.hash = p.hash === '#' ? '' : p.hash;
    this.username = ''; this.password = '';
    this.origin = this.protocol + '//' + this.host;
    this.searchParams = new URLSearchParams(p.search);
  }
  Object.defineProperty(URL.prototype, 'search', { get: function () { var s = this.searchParams.toString(); return s ? '?' + s : ''; } });
  Object.defineProperty(URL.prototype, 'href', { get: function () { return this.protocol + '//' + this.host + this.pathname + this.search + this.hash; } });
  URL.prototype.toString = function () { return this.href; };
  URL.prototype.toJSON = function () { return this.href; };
  g.URL = g.URL || URL;

  function FormData() { this._l = []; }
  FormData.prototype.append = function (k, v, fn) { this._l.push([String(k), v, fn]); };
  FormData.prototype.set = function (k, v, fn) { this._l = this._l.filter(function (e) { return e[0] !== k; }); this.append(k, v, fn); };
  FormData.prototype.get = function (k) { for (var i = 0; i < this._l.length; i++) if (this._l[i][0] === k) return this._l[i][1]; return null; };
  FormData.prototype.getAll = function (k) { return this._l.filter(function (e) { return e[0] === k; }).map(function (e) { return e[1]; }); };
  FormData.prototype.has = function (k) { return this.get(k) !== null; };
  FormData.prototype['delete'] = function (k) { this._l = this._l.filter(function (e) { return e[0] !== k; }); };
  FormData.prototype.__multipart = function () {
    var boundary = '----YomikoFormBoundary' + Math.random().toString(16).slice(2), body = '';
    this._l.forEach(function (e) {
      body += '--' + boundary + '\r\nContent-Disposition: form-data; name="' + e[0] + '"' +
        (e[2] ? '; filename="' + e[2] + '"' : '') + '\r\n\r\n' + String(e[1]) + '\r\n';
    });
    body += '--' + boundary + '--\r\n';
    return { type: 'multipart/form-data; boundary=' + boundary, body: body };
  };
  g.FormData = FormData;   // always ours: fetchApi needs __multipart()

  // ---------- fetch (LNReader's @libs/fetch) ----------
  function hasHeader(h, name) {
    for (var k in h) if (k.toLowerCase() === name) return true;
    return false;
  }
  function makeResponse(r) {
    var hdrs = r.headers || {};
    return {
      ok: r.status >= 200 && r.status < 300, status: r.status, statusText: '', url: r.url,
      headers: {
        get: function (k) { var v = hdrs[String(k).toLowerCase()]; return v === undefined ? null : v; },
        has: function (k) { return hdrs[String(k).toLowerCase()] !== undefined; },
        forEach: function (f) { Object.keys(hdrs).forEach(function (k) { f(hdrs[k], k); }); }
      },
      text: function () { return Promise.resolve(r.body); },
      json: function () { return Promise.resolve().then(function () { return JSON.parse(r.body); }); },
      arrayBuffer: function () { return Promise.resolve(utf8Encode(String(r.body)).buffer); },
      clone: function () { return makeResponse(r); }
    };
  }
  function plainHeaders(ih) {
    var headers = {};
    ih = ih || {};
    if (Array.isArray(ih)) ih.forEach(function (p) { headers[p[0]] = p[1]; });
    else if (typeof ih.forEach === 'function') ih.forEach(function (v, k) { headers[k] = v; });
    else Object.keys(ih).forEach(function (k) { headers[k] = ih[k]; });
    return headers;
  }
  function fetchApi(url, init) {
    init = init || {};
    var headers = plainHeaders(init.headers);
    var body = init.body;
    if (body instanceof FormData) {
      var mp = body.__multipart();
      headers['Content-Type'] = mp.type;
      body = mp.body;
    } else if (body instanceof URLSearchParams) {
      body = body.toString();
      if (!hasHeader(headers, 'content-type')) headers['Content-Type'] = 'application/x-www-form-urlencoded;charset=UTF-8';
    } else if (body != null && typeof body !== 'string') {
      body = String(body);
    }
    return new Promise(function (res, rej) {
      var id = ++__id;
      __pending[id] = {
        res: function (v) { try { res(makeResponse(JSON.parse(v))); } catch (e) { rej(e); } },
        rej: rej
      };
      __nativeFetchRaw(String(url), JSON.stringify({ method: init.method || 'GET', headers: headers, body: body == null ? null : body }), id);
    });
  }
  function lnFetchText(url, init) { return fetchApi(url, init).then(function (r) { return r.text(); }); }
  function fetchFile(url, init) {
    init = init || {};
    return new Promise(function (res, rej) {
      var id = ++__id;
      __pending[id] = {
        res: function (v) { try { res(JSON.parse(v).bodyB64 || ''); } catch (e) { rej(e); } },
        rej: rej
      };
      __nativeFetchRaw(String(url), JSON.stringify({ method: init.method || 'GET', headers: plainHeaders(init.headers),
        body: init.body == null ? null : String(init.body), binary: true }), id);
    });
  }
  g.fetch = g.fetch || fetchApi;
  function unsupported(name) { return function () { return Promise.reject(new Error(name + ' is not supported in Yomiko')); }; }

  // ---------- dayjs (minimal) ----------
  var MONTHS = ['january', 'february', 'march', 'april', 'may', 'june', 'july', 'august', 'september', 'october', 'november', 'december'];
  function pad(n, l) { n = String(n); while (n.length < (l || 2)) n = '0' + n; return n; }
  function monthIndex(v) {
    var s = String(v).toLowerCase().slice(0, 3);
    for (var i = 0; i < 12; i++) if (MONTHS[i].slice(0, 3) === s) return i;
    return 0;
  }
  function parseWithFormat(str, fmt) {
    var parts = [], re = '^\\s*';
    var map = { YYYY: '(\\d{4})', YY: '(\\d{2})', MMMM: '([A-Za-z]+)', MMM: '([A-Za-z]{3,})', MM: '(\\d{1,2})', M: '(\\d{1,2})',
      DD: '(\\d{1,2})', D: '(\\d{1,2})', HH: '(\\d{1,2})', H: '(\\d{1,2})', hh: '(\\d{1,2})', h: '(\\d{1,2})',
      mm: '(\\d{1,2})', m: '(\\d{1,2})', ss: '(\\d{1,2})', s: '(\\d{1,2})', A: '(AM|PM|am|pm)', a: '(AM|PM|am|pm)' };
    fmt.replace(/YYYY|YY|MMMM|MMM|MM|M|DD|D|HH|H|hh|h|mm|m|ss|s|A|a|\[[^\]]*\]|[^YMDHhmsAa\[]+/g, function (t) {
      if (map[t]) { re += map[t]; parts.push(t); }
      else { var lit = t.charAt(0) === '[' ? t.slice(1, -1) : t; re += lit.replace(/[.*+?^${}()|\[\]\\\/]/g, '\\$&'); }
      return t;
    });
    var m = new RegExp(re).exec(String(str));
    if (!m) return new Date(NaN);
    var Y = new Date().getFullYear(), Mo = 0, D = 1, H = 0, Mi = 0, S = 0, pm = null;
    parts.forEach(function (t, i) {
      var v = m[i + 1];
      switch (t) {
        case 'YYYY': Y = +v; break;
        case 'YY': Y = 2000 + +v; break;
        case 'MM': case 'M': Mo = +v - 1; break;
        case 'MMM': case 'MMMM': Mo = monthIndex(v); break;
        case 'DD': case 'D': D = +v; break;
        case 'HH': case 'H': case 'hh': case 'h': H = +v; break;
        case 'mm': case 'm': Mi = +v; break;
        case 'ss': case 's': S = +v; break;
        case 'A': case 'a': pm = /pm/i.test(v); break;
      }
    });
    if (pm !== null) { if (pm && H < 12) H += 12; if (!pm && H === 12) H = 0; }
    return new Date(Y, Mo, D, H, Mi, S);
  }
  function formatDate(d, f) {
    f = f || 'YYYY-MM-DDTHH:mm:ssZ';
    var h12 = d.getHours() % 12 || 12;
    return f.replace(/YYYY|YY|MMMM|MMM|MM|M|DD|D|HH|H|hh|h|mm|m|ss|s|A|a|Z|\[[^\]]*\]/g, function (t) {
      switch (t) {
        case 'YYYY': return d.getFullYear();
        case 'YY': return String(d.getFullYear()).slice(2);
        case 'MMMM': return MONTHS[d.getMonth()].charAt(0).toUpperCase() + MONTHS[d.getMonth()].slice(1);
        case 'MMM': return MONTHS[d.getMonth()].charAt(0).toUpperCase() + MONTHS[d.getMonth()].slice(1, 3);
        case 'MM': return pad(d.getMonth() + 1);
        case 'M': return d.getMonth() + 1;
        case 'DD': return pad(d.getDate());
        case 'D': return d.getDate();
        case 'HH': return pad(d.getHours());
        case 'H': return d.getHours();
        case 'hh': return pad(h12);
        case 'h': return h12;
        case 'mm': return pad(d.getMinutes());
        case 'm': return d.getMinutes();
        case 'ss': return pad(d.getSeconds());
        case 's': return d.getSeconds();
        case 'A': return d.getHours() < 12 ? 'AM' : 'PM';
        case 'a': return d.getHours() < 12 ? 'am' : 'pm';
        case 'Z': return '+00:00';
        default: return t.slice(1, -1);
      }
    });
  }
  function dayjs(x, fmt) {
    var d;
    if (x === undefined) d = new Date();
    else if (x instanceof Date) d = new Date(x.getTime());
    else if (x && x.$d) d = new Date(x.$d.getTime());
    else if (typeof x === 'string' && typeof fmt === 'string') d = parseWithFormat(x, fmt);
    else d = new Date(x);
    var o = {
      $d: d,
      isValid: function () { return !isNaN(d.getTime()); },
      toDate: function () { return new Date(d.getTime()); },
      toISOString: function () { return d.toISOString(); },
      toJSON: function () { return d.toISOString(); },
      valueOf: function () { return d.getTime(); },
      unix: function () { return Math.floor(d.getTime() / 1000); },
      format: function (f) { return formatDate(d, f); },
      isBefore: function (o2) { return d.getTime() < dayjs(o2).valueOf(); },
      isAfter: function (o2) { return d.getTime() > dayjs(o2).valueOf(); },
      add: function (n, u) { return shift(d, n, u); },
      subtract: function (n, u) { return shift(d, -n, u); }
    };
    return o;
  }
  function shift(d, n, u) {
    var r = new Date(d.getTime());
    u = String(u || 'ms').replace(/s$/, '');
    if (u === 'year' || u === 'y') r.setFullYear(r.getFullYear() + n);
    else if (u === 'month' || u === 'M') r.setMonth(r.getMonth() + n);
    else if (u === 'week' || u === 'w') r.setDate(r.getDate() + 7 * n);
    else if (u === 'day' || u === 'd') r.setDate(r.getDate() + n);
    else if (u === 'hour' || u === 'h') r.setHours(r.getHours() + n);
    else if (u === 'minute' || u === 'm') r.setMinutes(r.getMinutes() + n);
    else if (u === 'second' || u === 's') r.setSeconds(r.getSeconds() + n);
    else r.setTime(r.getTime() + n);
    return dayjs(r);
  }
  dayjs.extend = function () {};
  dayjs.unix = function (s) { return dayjs(s * 1000); };

  // ---------- htmlparser2 (minimal SAX) ----------
  var VOID = { area: 1, base: 1, br: 1, col: 1, embed: 1, hr: 1, img: 1, input: 1, link: 1, meta: 1, param: 1, source: 1, track: 1, wbr: 1 };
  function decodeEntities(s) {
    return String(s).replace(/&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);/g, function (m, e) {
      if (e.charAt(0) === '#') {
        var code = e.charAt(1).toLowerCase() === 'x' ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10);
        return isNaN(code) ? m : String.fromCodePoint(code);
      }
      var t = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: '\u00a0', hellip: '\u2026', mdash: '\u2014', ndash: '\u2013', lsquo: '\u2018', rsquo: '\u2019', ldquo: '\u201c', rdquo: '\u201d' }[e];
      return t === undefined ? m : t;
    });
  }
  function Parser(cbs, opts) { this.cbs = cbs || {}; this.buf = ''; }
  Parser.prototype.write = function (s) { this.buf += s; };
  Parser.prototype.end = function (s) {
    if (s) this.buf += s;
    var cbs = this.cbs, src = this.buf, stack = [];
    var re = /<!--[\s\S]*?-->|<!\[CDATA\[[\s\S]*?\]\]>|<![^>]*>|<\/([a-zA-Z][^\s>\/]*)\s*>|<([a-zA-Z][^\s>\/]*)((?:\s+[^\s=>\/]+(?:\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+))?)*)\s*(\/?)>|[^<]+|</g;
    var m;
    if (cbs.onparserinit) cbs.onparserinit(this);
    while ((m = re.exec(src)) !== null) {
      var t = m[0];
      if (m[1]) {
        var cn = m[1].toLowerCase();
        for (var i = stack.length - 1; i >= 0; i--) {
          if (stack[i] === cn) { while (stack.length > i) { var n = stack.pop(); if (cbs.onclosetag) cbs.onclosetag(n, false); } break; }
        }
      } else if (m[2]) {
        var name = m[2].toLowerCase(), attribs = {};
        var are = /([^\s=>\/]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+)))?/g, am;
        while ((am = are.exec(m[3] || '')) !== null) {
          var v = am[2] !== undefined ? am[2] : (am[3] !== undefined ? am[3] : (am[4] !== undefined ? am[4] : ''));
          attribs[am[1].toLowerCase()] = decodeEntities(v);
        }
        if (cbs.onopentagname) cbs.onopentagname(name);
        if (cbs.onopentag) cbs.onopentag(name, attribs, false);
        if (m[4] || VOID[name]) { if (cbs.onclosetag) cbs.onclosetag(name, true); }
        else stack.push(name);
      } else if (t.slice(0, 4) === '<!--') {
        if (cbs.oncomment) cbs.oncomment(t.slice(4, -3));
      } else if (t.charAt(0) === '<' && t.length > 1 && t.charAt(1) === '!') {
        // doctype / cdata ignored
      } else {
        if (cbs.ontext) cbs.ontext(decodeEntities(t));
      }
    }
    while (stack.length) { var nn = stack.pop(); if (cbs.onclosetag) cbs.onclosetag(nn, false); }
    if (cbs.onend) cbs.onend();
    this.buf = '';
  };
  Parser.prototype.parseComplete = function (s) { this.end(s); };
  Parser.prototype.reset = function () { this.buf = ''; };

  // ---------- cheerio (backed by SwiftSoup through __dom) ----------
  function D(op, h, a, b) {
    var r = __dom(op, h || 0, a == null ? '' : String(a), b == null ? '' : String(b));
    return JSON.parse(r);
  }
  var nodeCache = {};
  function nodeFor(h) {
    var n = nodeCache[h];
    if (n) return n;
    n = { __h: h };
    Object.defineProperty(n, 'type', { get: function () { return D('ntype', h); }, enumerable: true });
    Object.defineProperty(n, 'data', { get: function () { return D('text', h); } });
    Object.defineProperty(n, 'name', { get: function () { return D('tag', h); }, enumerable: true });
    Object.defineProperty(n, 'tagName', { get: function () { return String(D('tag', h)).toUpperCase(); } });
    Object.defineProperty(n, 'attribs', { get: function () { return D('attrs', h) || {}; }, enumerable: true });
    Object.defineProperty(n, 'children', { get: function () { return (D('contents', h) || []).map(nodeFor); } });
    Object.defineProperty(n, 'parent', { get: function () { var p = D('parent', h) || []; return p.length ? nodeFor(p[0]) : null; } });
    nodeCache[h] = n;
    return n;
  }
  function Cheerio(hs) {
    this._hs = hs;
    this.length = hs.length;
    for (var i = 0; i < hs.length; i++) this[i] = nodeFor(hs[i]);
  }
  function Mapped(a) { this._a = a; this.length = a.length; for (var i = 0; i < a.length; i++) this[i] = a[i]; }
  Mapped.prototype.get = function (i) { return i === undefined ? this._a.slice() : this._a[i]; };
  Mapped.prototype.toArray = function () { return this._a.slice(); };
  Mapped.prototype.each = function (fn) { for (var i = 0; i < this._a.length; i++) if (fn.call(this._a[i], i, this._a[i]) === false) break; return this; };

  function wrap(hs) { return new Cheerio(hs); }
  function uniq(a) { var seen = {}, out = []; a.forEach(function (x) { if (!seen[x]) { seen[x] = 1; out.push(x); } }); return out; }
  function toHandles(x) {
    if (x == null) return [];
    if (x instanceof Cheerio) return x._hs.slice();
    if (Array.isArray(x)) { var o = []; x.forEach(function (e) { o = o.concat(toHandles(e)); }); return o; }
    if (typeof x === 'object' && x.__h != null) return [x.__h];
    return [];
  }
  function htmlOf(x) {
    if (typeof x === 'string') return x;
    return toHandles(x).map(function (h) { return D('outer', h); }).join('');
  }
  function parentOf(h) { var p = D('parent', h) || []; return p.length ? p[0] : 0; }
  function siblingsOf(h) { var p = parentOf(h); return p ? (D('children', p) || []) : [h]; }

  var CP = Cheerio.prototype;
  CP.find = function (sel) {
    var out = [];
    this._hs.forEach(function (h) { (D('select', h, sel) || []).forEach(function (x) { if (x !== h) out.push(x); }); });
    return wrap(uniq(out));
  };
  CP.each = function (fn) { for (var i = 0; i < this.length; i++) { if (fn.call(this[i], i, this[i]) === false) break; } return this; };
  CP.map = function (fn) {
    var out = [];
    for (var i = 0; i < this.length; i++) {
      var r = fn.call(this[i], i, this[i]);
      if (r != null) { if (Array.isArray(r)) out = out.concat(r); else out.push(r); }
    }
    return new Mapped(out);
  };
  CP.filter = function (s) {
    var out = [], self = this;
    this._hs.forEach(function (h, i) {
      var keep = typeof s === 'function' ? !!s.call(self[i], i, self[i]) : !!D('is', h, s);
      if (keep) out.push(h);
    });
    return wrap(out);
  };
  CP.not = function (s) {
    var out = [], self = this;
    this._hs.forEach(function (h, i) {
      var match = typeof s === 'function' ? !!s.call(self[i], i, self[i]) : !!D('is', h, s);
      if (!match) out.push(h);
    });
    return wrap(out);
  };
  CP.is = function (s) { for (var i = 0; i < this._hs.length; i++) if (D('is', this._hs[i], s)) return true; return false; };
  CP.first = function () { return wrap(this._hs.slice(0, 1)); };
  CP.last = function () { return wrap(this._hs.slice(-1)); };
  CP.eq = function (i) { if (i < 0) i += this.length; return wrap(this._hs.slice(i, i + 1)); };
  CP.slice = function (a, b) { return wrap(this._hs.slice(a, b)); };
  CP.get = function (i) { return i === undefined ? this.toArray() : this[i < 0 ? this.length + i : i]; };
  CP.toArray = function () { var a = []; for (var i = 0; i < this.length; i++) a.push(this[i]); return a; };
  CP.text = function (v) {
    if (v !== undefined) { this._hs.forEach(function (h) { D('settext', h, v); }); return this; }
    return this._hs.map(function (h) { return D('text', h); }).join('');
  };
  CP.html = function (v) {
    if (v !== undefined) { this._hs.forEach(function (h) { D('sethtml', h, htmlOf(v)); }); return this; }
    return this._hs.length ? D('html', this._hs[0]) : null;
  };
  CP.outerHtml = function () { return this._hs.map(function (h) { return D('outer', h); }).join(''); };
  CP.attr = function (name, v) {
    if (v !== undefined) { this._hs.forEach(function (h) { D('setattr', h, name, v); }); return this; }
    if (name && typeof name === 'object') { var self = this; Object.keys(name).forEach(function (k) { self.attr(k, name[k]); }); return this; }
    if (!this._hs.length) return undefined;
    var r = D('attr', this._hs[0], name);
    return r === null ? undefined : r;
  };
  CP.removeAttr = function (name) { this._hs.forEach(function (h) { D('rmattr', h, name); }); return this; };
  CP.prop = function (name) {
    if (name === 'tagName' || name === 'nodeName') return this._hs.length ? String(D('tag', this._hs[0])).toUpperCase() : undefined;
    if (name === 'innerHTML') return this.html();
    if (name === 'outerHTML') return this.outerHtml();
    return this.attr(name);
  };
  CP.data = function (k) { return this.attr('data-' + k); };
  CP.val = function () { return this.attr('value'); };
  CP.hasClass = function (c) { for (var i = 0; i < this._hs.length; i++) if (D('hasclass', this._hs[i], c)) return true; return false; };
  CP.addClass = function (c) { this._hs.forEach(function (h) { D('addclass', h, c); }); return this; };
  CP.removeClass = function (c) { this._hs.forEach(function (h) { D('rmclass', h, c); }); return this; };
  CP.children = function (sel) {
    var out = [];
    this._hs.forEach(function (h) { out = out.concat(D('children', h) || []); });
    var r = wrap(uniq(out));
    return sel ? r.filter(sel) : r;
  };
  CP.contents = function () {
    var out = [];
    this._hs.forEach(function (h) { out = out.concat(D('contents', h) || []); });
    return wrap(uniq(out));
  };
  CP.parent = function (sel) {
    var out = [];
    this._hs.forEach(function (h) { var p = parentOf(h); if (p) out.push(p); });
    var r = wrap(uniq(out));
    return sel ? r.filter(sel) : r;
  };
  CP.parents = function (sel) {
    var out = [];
    this._hs.forEach(function (h) { var p = parentOf(h); while (p) { out.push(p); p = parentOf(p); } });
    var r = wrap(uniq(out));
    return sel ? r.filter(sel) : r;
  };
  CP.closest = function (sel) {
    var out = [];
    this._hs.forEach(function (h) {
      var cur = h;
      while (cur) { if (D('is', cur, sel)) { out.push(cur); break; } cur = parentOf(cur); }
    });
    return wrap(uniq(out));
  };
  CP.next = function (sel) {
    var out = [];
    this._hs.forEach(function (h) { var r = D('next', h) || []; if (r.length) out.push(r[0]); });
    var r2 = wrap(out);
    return sel ? r2.filter(sel) : r2;
  };
  CP.prev = function (sel) {
    var out = [];
    this._hs.forEach(function (h) { var r = D('prev', h) || []; if (r.length) out.push(r[0]); });
    var r2 = wrap(out);
    return sel ? r2.filter(sel) : r2;
  };
  CP.nextAll = function (sel) {
    var out = [];
    this._hs.forEach(function (h) { var s = siblingsOf(h), i = s.indexOf(h); out = out.concat(s.slice(i + 1)); });
    var r = wrap(uniq(out));
    return sel ? r.filter(sel) : r;
  };
  CP.prevAll = function (sel) {
    var out = [];
    this._hs.forEach(function (h) { var s = siblingsOf(h), i = s.indexOf(h); out = out.concat(s.slice(0, i).reverse()); });
    var r = wrap(uniq(out));
    return sel ? r.filter(sel) : r;
  };
  CP.siblings = function (sel) {
    var out = [];
    this._hs.forEach(function (h) { siblingsOf(h).forEach(function (x) { if (x !== h) out.push(x); }); });
    var r = wrap(uniq(out));
    return sel ? r.filter(sel) : r;
  };
  CP.index = function () { if (!this._hs.length) return -1; var h = this._hs[0]; return siblingsOf(h).indexOf(h); };
  CP.remove = function () { this._hs.forEach(function (h) { D('remove', h); }); return this; };
  CP.empty = function () { this._hs.forEach(function (h) { D('sethtml', h, ''); }); return this; };
  CP.append = function (x) { var s = htmlOf(x); this._hs.forEach(function (h) { D('append', h, s); }); return this; };
  CP.prepend = function (x) { var s = htmlOf(x); this._hs.forEach(function (h) { D('prepend', h, s); }); return this; };
  CP.before = function (x) { var s = htmlOf(x); this._hs.forEach(function (h) { D('before', h, s); }); return this; };
  CP.after = function (x) { var s = htmlOf(x); this._hs.forEach(function (h) { D('after', h, s); }); return this; };
  CP.replaceWith = function (x) { var s = htmlOf(x); this._hs.forEach(function (h) { D('replace', h, s); }); return this; };
  CP.clone = function () {
    var out = [];
    this._hs.forEach(function (h) { var b = D('fragment', 0, D('outer', h)); out = out.concat(D('children', b) || []); });
    return wrap(out);
  };
  CP.toString = function () { return this.outerHtml(); };

  function load(html) {
    var root = D('parse', 0, html == null ? '' : html);
    function $(sel, ctx) {
      if (sel == null) return wrap([]);
      if (typeof sel === 'string') {
        if (/^\s*</.test(sel)) { var b = D('fragment', 0, sel); return wrap(D('children', b) || []); }
        var base = ctx != null ? toHandles(ctx) : [root], out = [];
        base.forEach(function (h) { out = out.concat(D('select', h, sel) || []); });
        return wrap(uniq(out));
      }
      return wrap(toHandles(sel));
    }
    $.root = function () { return wrap([root]); };
    $.html = function (x) { return x == null ? D('outer', root) : htmlOf(x); };
    $.text = function (x) { return x == null ? D('text', root) : toHandles(x).map(function (h) { return D('text', h); }).join(''); };
    $.xml = $.html;
    return $;
  }

  // ---------- storage ----------
  function makeStore() {
    var m = {};
    return {
      get: function (k) { return m[k] === undefined ? undefined : m[k]; },
      set: function (k, v) { m[k] = v; },
      'delete': function (k) { delete m[k]; },
      clearAll: function () { m = {}; },
      getAllKeys: function () { return Object.keys(m); }
    };
  }

  // ---------- module registry ----------
  var htmlparser2Mod = { Parser: Parser, decodeEntities: decodeEntities };
  var modules = {
    'cheerio': { load: load, default: { load: load } },
    'htmlparser2': htmlparser2Mod,
    '@libs/htmlparser2': htmlparser2Mod,
    'dayjs': dayjs,
    '@libs/fetch': { fetchApi: fetchApi, fetchText: lnFetchText, fetchFile: fetchFile, fetchProto: unsupported('fetchProto') },
    '@libs/novelStatus': { NovelStatus: { Unknown: 'Unknown', Ongoing: 'Ongoing', Completed: 'Completed', Licensed: 'Licensed', PublishingFinished: 'Publishing Finished', Cancelled: 'Cancelled', OnHiatus: 'On Hiatus' } },
    '@libs/defaultCover': { defaultCover: 'https://github.com/LNReader/lnreader-plugins/blob/main/public/static/coverNotAvailable.webp?raw=true' },
    '@libs/filterInputs': { FilterTypes: { TextInput: 'Text', Picker: 'Picker', CheckboxGroup: 'Checkbox', Switch: 'Switch', ExcludableCheckboxGroup: 'XCheckbox' } },
    '@libs/isAbsoluteUrl': { isUrlAbsolute: function (u) { return /^(?:[a-z][a-z0-9+.\-]*:)?\/\//i.test(String(u)); } },
    '@libs/storage': { storage: makeStore(), localStorage: makeStore(), sessionStorage: makeStore() },
    'urlencode': (function () { var f = function (s) { return encodeURIComponent(s); }; f.encode = f; f.decode = function (s) { return decodeURIComponent(s); }; f.default = f; return f; })(),
    'qs': { stringify: function (o) { return new URLSearchParams(o).toString(); }, parse: function (s) { var r = {}; new URLSearchParams(s).forEach(function (v, k) { r[k] = v; }); return r; } }
  };
  modules['@/types/constants'] = { defaultCover: modules['@libs/defaultCover'].defaultCover };
  modules['@libs/utils'] = {};
  modules['@libs/aes'] = { __unsupported: true };

  g.__require = function (name) {
    var m = modules[name];
    if (!m) throw new Error('Unsupported LNReader module: ' + name);
    return m;
  };

  // ---------- plugin adapter: LNReader plugin -> Yomiko source ----------
  g.__initLN = function (mod) {
    var P = mod && (mod.default || mod);
    if (typeof P === 'function') { try { P = new P(); } catch (e) {} }
    if (!P || typeof P.popularNovels !== 'function') throw new Error('Not an LNReader plugin');
    var site = String(P.site || '').replace(/\/$/, '');
    function absUrl(u) {
      if (!u) return null;
      u = String(u);
      if (/^(https?:|data:)/i.test(u)) return u;
      if (u.indexOf('//') === 0) return 'https:' + u;
      if (u.charAt(0) === '/') return site + u;
      return u;
    }
    function mapItem(n) { return { url: n.path, title: n.name, cover: absUrl(n.cover) }; }

    var fdefs = P.filters || {}, defs = [];
    var typeMap = { Text: 'text', Picker: 'picker', Checkbox: 'checkbox', Switch: 'switch', XCheckbox: 'xcheckbox' };
    Object.keys(fdefs).forEach(function (k) {
      var f = fdefs[k], t = typeMap[f.type];
      if (!t) return;
      defs.push({ key: k, label: f.label || k, type: t,
        options: (f.options || []).map(function (o) { return { label: String(o.label), value: String(o.value) }; }),
        value: f.value === undefined ? null : f.value });
    });
    defs.unshift({ key: '__latest', label: 'Show latest instead of popular', type: 'switch', value: false });

    function buildFilters(state) {
      var out = {};
      Object.keys(fdefs).forEach(function (k) {
        var f = fdefs[k];
        out[k] = { type: f.type, value: (state && state[k] !== undefined) ? state[k] : f.value, label: f.label, options: f.options };
      });
      return out;
    }

    var cache = {};
    function loadNovel(path, fresh) {
      if (fresh) delete cache[path];
      if (cache[path]) return cache[path];
      var p = Promise.resolve(P.parseNovel(path)).then(function (n) {
        n = n || {};
        n.chapters = n.chapters || [];
        var total = parseInt(n.totalPages, 10) || 0;
        if (total > 1 && typeof P.parsePage === 'function') {
          var jobs = [];
          for (var i = n.chapters.length ? 2 : 1; i <= total; i++) jobs.push(P.parsePage(path, String(i)));
          return Promise.all(jobs).then(function (pages) {
            pages.forEach(function (pg) { n.chapters = n.chapters.concat((pg && pg.chapters) || []); });
            return n;
          });
        }
        return n;
      });
      cache[path] = p;
      p['catch'](function () { delete cache[path]; });
      return p;
    }

    var headers = (P.imageRequestInit && P.imageRequestInit.headers) || {};
    g.source = {
      headers: headers,
      filters: defs,
      popular: function (page, state) {
        return Promise.resolve(P.popularNovels(page, { showLatestNovels: !!(state && state.__latest), filters: buildFilters(state) }))
          .then(function (list) { list = list || []; return { entries: list.map(mapItem), hasNext: list.length > 0 }; });
      },
      search: function (q, page) {
        return Promise.resolve(P.searchNovels(q, page))
          .then(function (list) { list = list || []; return { entries: list.map(mapItem), hasNext: list.length > 0 }; });
      },
      details: function (path) {
        return loadNovel(path, true).then(function (n) {
          return { title: n.name, cover: absUrl(n.cover), author: n.author, summary: n.summary };
        });
      },
      chapters: function (path) {
        return loadNovel(path, false).then(function (n) {
          return n.chapters.map(function (c) {
            return { url: c.path, name: c.name || ('Chapter ' + (c.chapterNumber || '')), date: c.releaseTime || null,
              number: (c.chapterNumber !== undefined && c.chapterNumber !== null && !isNaN(Number(c.chapterNumber))) ? Number(c.chapterNumber) : null };
          });
        });
      },
      content: function (path) { return Promise.resolve(P.parseChapter(path)); }
    };
  };
})();

"""#
