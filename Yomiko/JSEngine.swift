import Foundation
import JavaScriptCore
import SwiftSoup

struct EntryDTO: Decodable {
    var url: String?
    var title: String
    var cover: String?
    var author: String?
    var summary: String?
}
struct ListDTO: Decodable {
    var entries: [EntryDTO]
    var hasNext: Bool?
}
struct ChapterDTO: Decodable {
    var url: String
    var name: String
    var date: String?
    var number: Double?
    var locked: Bool?

    init(url: String, name: String, date: String? = nil, number: Double? = nil, locked: Bool? = nil) {
        self.url = url
        self.name = name
        self.date = date
        self.number = number
        self.locked = locked
    }

    enum CodingKeys: String, CodingKey { case url, name, date, number, locked }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        url = try c.decode(String.self, forKey: .url)
        name = try c.decode(String.self, forKey: .name)
        date = try? c.decode(String.self, forKey: .date)
        if let d = try? c.decode(Double.self, forKey: .number) { number = d }
        else if let s = try? c.decode(String.self, forKey: .number), let d = Double(s) { number = d }
        else { number = nil }
        locked = try? c.decode(Bool.self, forKey: .locked)
    }
}

let defaultUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

func jsonString(_ s: String) -> String {
    guard let d = try? JSONEncoder().encode(s), let t = String(data: d, encoding: .utf8) else { return "\"\"" }
    return t
}

/// Uruchamia wtyczkę źródła (JavaScript) w JavaScriptCore.
/// Obsługuje natywny format Yomiko (`var source = {...}`) oraz wtyczki LNReader (CommonJS).
final class JSEngine {
    private let queue = DispatchQueue(label: "yomiko.js")
    private let context: JSContext
    private var continuations: [Int: CheckedContinuation<String, Error>] = [:]
    private var nextId = 0
    private let session = URLSession(configuration: .default)
    private let isLN: Bool
    private var lastError: String?
    private var loadError: String?
    private(set) var headers: [String: String] = [:]
    private(set) var filterDefs: [FilterDef] = []
    /// id źródła (do logów błędów)
    var label = ""

    // uchwyty do elementów DOM (SwiftSoup) używane przez shim cheerio
    private var nodes: [Int: Node] = [:]
    private var nodeIds: [ObjectIdentifier: Int] = [:]
    private var nextNode = 0

    init(code: String) {
        isLN = code.contains("popularNovels")
        let ctx: JSContext = JSContext()
        context = ctx
        queue.sync { self.setup(code) }
    }

    private static let prelude = """
    var console = { log: function(){ __log(Array.prototype.slice.call(arguments).join(" ")); } };
    console.warn = console.log; console.error = console.log;
    var __id = 0, __pending = {};
    function fetchText(url, headers) {
      return new Promise(function(res, rej) {
        var id = ++__id; __pending[id] = {res: res, rej: rej};
        __nativeFetch(url, JSON.stringify(headers || {}), id);
      });
    }
    function fetchJSON(url, headers) { return fetchText(url, headers).then(function(t){ return JSON.parse(t); }); }
    function __resolve(id, ok, val) {
      var p = __pending[id]; delete __pending[id]; if (!p) return;
      if (ok) p.res(val); else p.rej(new Error(val));
    }
    function selectAll(html, sel) { return JSON.parse(__selectAll(html, sel)); }
    function select(html, sel) { return selectAll(html, sel)[0] || null; }
    function __run(id, name, argsJson) {
      try {
        var args = JSON.parse(argsJson);
        Promise.resolve(source[name].apply(source, args)).then(
          function(v){ __done(id, true, JSON.stringify(v === undefined ? null : v)); },
          function(e){ __done(id, false, String((e && e.message) || e)); });
      } catch (e) { __done(id, false, String((e && e.message) || e)); }
    }
    """

    private static let attrNames = ["href", "src", "data-src", "data-lazy-src", "data-original", "content", "title", "alt",
                                    "class", "id", "value", "style", "name", "rel", "type", "target", "property", "itemprop",
                                    "datetime", "srcset", "width", "height", "action", "method", "data-id", "data-url",
                                    "data-chapter", "data-novel-id", "data-cfsrc", "data-lazy-src"]

    private func setup(_ code: String) {
        context.exceptionHandler = { [weak self] _, e in
            let msg = e?.toString() ?? "unknown"
            self?.lastError = msg
            print("[JS error]", msg)
        }

        func reg(_ name: String, _ obj: AnyObject) {
            context.setObject(obj, forKeyedSubscript: name as NSString)
        }

        let log: @convention(block) (String) -> Void = { print("[plugin]", $0) }
        reg("__log", unsafeBitCast(log, to: AnyObject.self))

        // GET z nagłówkami -> tekst (API natywnych wtyczek Yomiko)
        let nativeFetch: @convention(block) (String, String, Int) -> Void = { [weak self] urlStr, hdrs, id in
            guard let self = self else { return }
            guard let url = URL(string: urlStr) else {
                self.resolveFetch(id, false, "Bad URL: \(urlStr)")
                return
            }
            var req = URLRequest(url: url)
            req.timeoutInterval = 30
            req.setValue(defaultUserAgent, forHTTPHeaderField: "User-Agent")
            if let d = hdrs.data(using: .utf8),
               let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                for (k, v) in o { req.setValue("\(v)", forHTTPHeaderField: k) }
            }
            self.session.dataTask(with: req) { data, resp, err in
                self.queue.async {
                    if let err = err { self.resolveFetch(id, false, err.localizedDescription); return }
                    if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
                        self.resolveFetch(id, false, "HTTP \(http.statusCode)")
                        return
                    }
                    let d = data ?? Data()
                    self.resolveFetch(id, true, JSEngine.decodeBody(d, resp))
                }
            }.resume()
        }
        reg("__nativeFetch", unsafeBitCast(nativeFetch, to: AnyObject.self))

        // pełny fetch (metoda, nagłówki, body) -> JSON {status,url,headers,body}; używany przez shim LNReader
        let fetchRaw: @convention(block) (String, String, Int) -> Void = { [weak self] urlStr, optsJSON, id in
            guard let self = self else { return }
            guard let url = URL(string: urlStr) else {
                self.resolveFetch(id, false, "Bad URL: \(urlStr)")
                return
            }
            var req = URLRequest(url: url)
            req.timeoutInterval = 30
            req.setValue(defaultUserAgent, forHTTPHeaderField: "User-Agent")
            var wantsBinary = false
            if let d = optsJSON.data(using: .utf8),
               let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                wantsBinary = (o["binary"] as? Bool) ?? false
                if let m = o["method"] as? String { req.httpMethod = m }
                if let h = o["headers"] as? [String: Any] {
                    for (k, v) in h { req.setValue("\(v)", forHTTPHeaderField: k) }
                }
                if let b = o["body"] as? String { req.httpBody = Data(b.utf8) }
            }
            self.session.dataTask(with: req) { data, resp, err in
                self.queue.async {
                    if let err = err { self.resolveFetch(id, false, err.localizedDescription); return }
                    let http = resp as? HTTPURLResponse
                    var hdrs: [String: String] = [:]
                    for (k, v) in http?.allHeaderFields ?? [:] { hdrs["\(k)".lowercased()] = "\(v)" }
                    let d = data ?? Data()
                    var out: [String: Any] = ["status": http?.statusCode ?? 0,
                                              "url": resp?.url?.absoluteString ?? urlStr,
                                              "headers": hdrs,
                                              "body": wantsBinary ? "" : JSEngine.decodeBody(d, resp)]
                    if wantsBinary { out["bodyB64"] = d.base64EncodedString() }
                    let js = (try? JSONSerialization.data(withJSONObject: out)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
                    self.resolveFetch(id, true, js)
                }
            }.resume()
        }
        reg("__nativeFetchRaw", unsafeBitCast(fetchRaw, to: AnyObject.self))

        let timer: @convention(block) (Int, Double) -> Void = { [weak self] id, ms in
            guard let self = self else { return }
            self.queue.asyncAfter(deadline: .now() + ms / 1000) {
                self.context.objectForKeyedSubscript("__timerFire")?.call(withArguments: [id])
            }
        }
        reg("__nativeTimer", unsafeBitCast(timer, to: AnyObject.self))

        let selectAll: @convention(block) (String, String) -> String = { html, sel in
            guard let doc = try? SwiftSoup.parse(html), let els = try? doc.select(sel) else { return "[]" }
            var out: [[String: Any]] = []
            for el in els.array() {
                var attrs: [String: String] = [:]
                for name in JSEngine.attrNames {
                    if let v = try? el.attr(name), !v.isEmpty { attrs[name] = v }
                }
                out.append([
                    "text": (try? el.text()) ?? "",
                    "html": (try? el.outerHtml()) ?? "",
                    "inner": (try? el.html()) ?? "",
                    "attrs": attrs
                ])
            }
            let data = (try? JSONSerialization.data(withJSONObject: out)) ?? Data("[]".utf8)
            return String(data: data, encoding: .utf8) ?? "[]"
        }
        reg("__selectAll", unsafeBitCast(selectAll, to: AnyObject.self))

        // operacje DOM dla shimu cheerio
        let dom: @convention(block) (String, Int, String, String) -> String = { [weak self] op, h, a, b in
            guard let self = self else { return "null" }
            return self.domOp(op, h, a, b)
        }
        reg("__dom", unsafeBitCast(dom, to: AnyObject.self))

        let done: @convention(block) (Int, Bool, String) -> Void = { [weak self] id, ok, val in
            guard let self = self, let c = self.continuations.removeValue(forKey: id) else { return }
            if ok { c.resume(returning: val) } else { c.resume(throwing: AppError(val)) }
            if self.continuations.isEmpty {   // zwolnij uchwyty DOM, gdy nic nie trwa
                self.nodes.removeAll()
                self.nodeIds.removeAll()
            }
        }
        reg("__done", unsafeBitCast(done, to: AnyObject.self))

        context.evaluateScript(JSEngine.prelude)
        if isLN {
            context.evaluateScript(lnShimJS)
            let wrapped = "(function(){ var module = {exports:{}}; (function(exports, module, require){\n"
                + code
                + "\n})(module.exports, module, __require); __initLN(module.exports); })();"
            context.evaluateScript(wrapped)
        } else {
            context.evaluateScript(code)
        }

        let loaded = context.evaluateScript("typeof source !== 'undefined' && source !== null")?.toBool() ?? false
        if !loaded {
            loadError = lastError ?? "The source failed to load."
            return
        }
        if let s = context.evaluateScript("source.headers ? JSON.stringify(source.headers) : '{}'")?.toString(),
           let d = s.data(using: .utf8),
           let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            for (k, v) in o { headers[k] = "\(v)" }
        }
        if let s = context.evaluateScript("source.filters ? JSON.stringify(source.filters) : '[]'")?.toString(),
           let d = s.data(using: .utf8),
           let defs = try? JSONDecoder().decode([FilterDef].self, from: d) {
            filterDefs = defs
        }
    }

    /// UTF-8, a potem kodowanie z nagłówka Content-Type (np. GBK, Shift_JIS), na końcu Latin-1.
    static func decodeBody(_ d: Data, _ resp: URLResponse?) -> String {
        if let s = String(data: d, encoding: .utf8) { return s }
        if let name = resp?.textEncodingName {
            let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
            if cf != kCFStringEncodingInvalidId {
                let enc = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
                if let s = String(data: d, encoding: enc) { return s }
            }
        }
        return String(data: d, encoding: .isoLatin1) ?? String(decoding: d, as: UTF8.self)
    }

    private func resolveFetch(_ id: Int, _ ok: Bool, _ val: String) {
        context.objectForKeyedSubscript("__resolve")?.call(withArguments: [id, ok, val])
    }

    // MARK: DOM

    private func handle(_ e: Node) -> Int {
        let oid = ObjectIdentifier(e)
        if let h = nodeIds[oid] { return h }
        nextNode += 1
        nodes[nextNode] = e
        nodeIds[oid] = nextNode
        return nextNode
    }

    private func ints(_ a: [Int]) -> String {
        "[" + a.map { String($0) }.joined(separator: ",") + "]"
    }

    private func domOp(_ op: String, _ h: Int, _ a: String, _ b: String) -> String {
        switch op {
        case "parse":
            guard let doc = try? SwiftSoup.parse(a) else { return "0" }
            return String(handle(doc))
        case "fragment":
            guard let doc = try? SwiftSoup.parseBodyFragment(a), let body = doc.body() else { return "0" }
            return String(handle(body))
        default:
            break
        }
        guard let node = nodes[h] else { return "null" }
        switch op {
        case "ntype":
            if node is TextNode { return "\"text\"" }
            return node is Element ? "\"tag\"" : "\"comment\""
        case "contents":
            return ints((0..<node.childNodeSize()).map { handle(node.childNode($0)) })
        default:
            break
        }
        if let t = node as? TextNode {
            switch op {
            case "text", "html": return jsonString(t.getWholeText())
            case "outer": return jsonString((try? t.outerHtml()) ?? t.getWholeText())
            case "tag": return jsonString("#text")
            case "parent":
                if let p = t.parent() { return ints([handle(p)]) }
                return "[]"
            case "children", "select", "next", "prev": return "[]"
            case "attrs": return "{}"
            case "is", "hasclass": return "false"
            case "remove": _ = try? t.remove()
            default: break
            }
            return "null"
        }
        guard let el = node as? Element else { return "null" }
        switch op {
        case "select":
            guard let els = try? el.select(a) else { return "[]" }
            return ints(els.array().map { handle($0) })
        case "text": return jsonString((try? el.text()) ?? "")
        case "html": return jsonString((try? el.html()) ?? "")
        case "outer": return jsonString((try? el.outerHtml()) ?? "")
        case "tag": return jsonString(el.tagName())
        case "attr":
            if el.hasAttr(a) { return jsonString((try? el.attr(a)) ?? "") }
            return "null"
        case "attrs":
            var d: [String: String] = [:]
            for name in JSEngine.attrNames where el.hasAttr(name) { d[name] = (try? el.attr(name)) ?? "" }
            guard let data = try? JSONSerialization.data(withJSONObject: d),
                  let t = String(data: data, encoding: .utf8) else { return "{}" }
            return t
        case "children": return ints(el.children().array().map { handle($0) })
        case "parent":
            if let p = el.parent() { return ints([handle(p)]) }
            return "[]"
        case "next":
            if let n = try? el.nextElementSibling() { return ints([handle(n)]) }
            return "[]"
        case "prev":
            if let n = try? el.previousElementSibling() { return ints([handle(n)]) }
            return "[]"
        case "is": return ((try? el.iS(a)) ?? false) ? "true" : "false"
        case "hasclass": return el.hasClass(a) ? "true" : "false"
        case "settext": _ = try? el.text(a)
        case "sethtml": _ = try? el.html(a)
        case "setattr": _ = try? el.attr(a, b)
        case "rmattr": _ = try? el.removeAttr(a)
        case "addclass": _ = try? el.addClass(a)
        case "rmclass": _ = try? el.removeClass(a)
        case "append": _ = try? el.append(a)
        case "prepend": _ = try? el.prepend(a)
        case "before": _ = try? el.before(a)
        case "after": _ = try? el.after(a)
        case "replace":
            _ = try? el.before(a)
            _ = try? el.remove()
        case "remove": _ = try? el.remove()
        default: break
        }
        return "null"
    }

    // MARK: calls

    private func call<T: Decodable>(_ name: String, _ args: [Any]) async throws -> T {
        do {
            return try await callInner(name, args)
        } catch {
            var d = "source: \(label)\nmethod: \(name)\nargs: \(String(describing: args).prefix(300))\ntype: \(isLN ? "LNReader plugin" : "Yomiko plugin")"
            if let le = lastError { d += "\nlast JS error: \(le)" }
            appLog("error", "source", source: label, operation: name, error.localizedDescription, details: d)
            throw AppError(shortMessage(error.localizedDescription) + " " + checkLogsHint, detail: error.localizedDescription)
        }
    }

    private func callInner<T: Decodable>(_ name: String, _ args: [Any]) async throws -> T {
        if let e = loadError { throw AppError(e) }
        let argsData = try JSONSerialization.data(withJSONObject: args)
        let argsJson = String(data: argsData, encoding: .utf8) ?? "[]"
        let text: String = try await withCheckedThrowingContinuation { cont in
            queue.async {
                self.nextId += 1
                let id = self.nextId
                self.continuations[id] = cont
                self.context.objectForKeyedSubscript("__run")?.call(withArguments: [id, name, argsJson])
            }
        }
        return try JSONDecoder().decode(T.self, from: Data(text.utf8))
    }

    func loadFilters() async throws -> [FilterDef] { filterDefs }

    func popular(_ page: Int, filters: [String: FilterValue]) async throws -> ListDTO {
        try await call("popular", [page, filters.mapValues { $0.json }])
    }
    func search(_ q: String, _ page: Int, filters: [String: FilterValue]) async throws -> ListDTO {
        try await call("search", [q, page, filters.mapValues { $0.json }])
    }
    func details(_ url: String) async throws -> EntryDTO { try await call("details", [url]) }
    func chapters(_ url: String) async throws -> [ChapterDTO] { try await call("chapters", [url]) }
    func pages(_ url: String) async throws -> [String] { try await call("pages", [url]) }
    func content(_ url: String) async throws -> String { try await call("content", [url]) }
}

func htmlToParagraphs(_ html: String) -> [String] {
    guard let doc = try? SwiftSoup.parse(html) else { return [html] }
    if let ps = try? doc.select("p"), ps.size() > 0 {
        let list = ps.array().compactMap { try? $0.text() }.filter { !$0.isEmpty }
        if !list.isEmpty { return list }
    }
    let t = (try? doc.body()?.text()) ?? html
    return [t]
}
