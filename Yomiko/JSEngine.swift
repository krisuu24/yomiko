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
}

let defaultUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

/// Uruchamia wtyczkę źródła (JavaScript) w JavaScriptCore.
final class JSEngine {
    private let queue = DispatchQueue(label: "yomiko.js")
    private let context: JSContext
    private var continuations: [Int: CheckedContinuation<String, Error>] = [:]
    private var nextId = 0
    private let session = URLSession(configuration: .default)
    private(set) var headers: [String: String] = [:]

    init(code: String) {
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

    private func setup(_ code: String) {
        context.exceptionHandler = { _, e in print("[JS error]", e?.toString() ?? "unknown") }

        let log: @convention(block) (String) -> Void = { print("[plugin]", $0) }
        context.setObject(unsafeBitCast(log, to: AnyObject.self), forKeyedSubscript: "__log" as NSString)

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
                    let text = String(data: d, encoding: .utf8) ?? String(decoding: d, as: UTF8.self)
                    self.resolveFetch(id, true, text)
                }
            }.resume()
        }
        context.setObject(unsafeBitCast(nativeFetch, to: AnyObject.self), forKeyedSubscript: "__nativeFetch" as NSString)

        let selectAll: @convention(block) (String, String) -> String = { html, sel in
            guard let doc = try? SwiftSoup.parse(html), let els = try? doc.select(sel) else { return "[]" }
            var out: [[String: Any]] = []
            for el in els.array() {
                var attrs: [String: String] = [:]
                for name in ["href", "src", "data-src", "data-lazy-src", "content", "title", "alt", "class", "id", "value"] {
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
        context.setObject(unsafeBitCast(selectAll, to: AnyObject.self), forKeyedSubscript: "__selectAll" as NSString)

        let done: @convention(block) (Int, Bool, String) -> Void = { [weak self] id, ok, val in
            guard let self = self, let c = self.continuations.removeValue(forKey: id) else { return }
            if ok { c.resume(returning: val) } else { c.resume(throwing: AppError(val)) }
        }
        context.setObject(unsafeBitCast(done, to: AnyObject.self), forKeyedSubscript: "__done" as NSString)

        context.evaluateScript(JSEngine.prelude)
        context.evaluateScript(code)

        if let s = context.evaluateScript("(typeof source!=='undefined' && source.headers) ? JSON.stringify(source.headers) : '{}'")?.toString(),
           let d = s.data(using: .utf8),
           let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            for (k, v) in o { headers[k] = "\(v)" }
        }
    }

    private func resolveFetch(_ id: Int, _ ok: Bool, _ val: String) {
        context.objectForKeyedSubscript("__resolve")?.call(withArguments: [id, ok, val])
    }

    private func call<T: Decodable>(_ name: String, _ args: [Any]) async throws -> T {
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

    func popular(_ page: Int) async throws -> ListDTO { try await call("popular", [page]) }
    func search(_ q: String, _ page: Int) async throws -> ListDTO { try await call("search", [q, page]) }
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
