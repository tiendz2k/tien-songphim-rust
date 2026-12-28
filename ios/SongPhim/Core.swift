import Foundation
import Security

// FFI tới lõi Rust (static lib libsongphim_core.a)
@_silgen_name("songphim_call")
func songphim_call(_ op: UnsafePointer<CChar>, _ json: UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>?
@_silgen_name("songphim_free")
func songphim_free(_ p: UnsafeMutablePointer<CChar>?)

enum Core {
    static func call(_ op: String, _ payload: [String: Any]) -> Any? {
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return nil }
        guard let ptr = op.withCString({ o in json.withCString { j in songphim_call(o, j) } }) else { return nil }
        defer { songphim_free(ptr) }
        let out = String(cString: ptr)
        guard let d = out.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        return obj["ok"]
    }
    static func callDecoded<T: Decodable>(_ op: String, _ payload: [String: Any], as _: T.Type) -> T? {
        guard let ok = call(op, payload),
              let d = try? JSONSerialization.data(withJSONObject: ok) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }
}

struct Item: Identifiable, Codable, Hashable {
    var id: String; var type: String = "movie"; var name: String = ""
    var poster: String?; var background: String?
    var releaseInfo: String?; var imdbRating: String?
    var description: String?; var genres: [String] = []
    var runtime: String?; var videos: [Episode] = []; var trailers: [Trailer] = []
    init(id: String, type: String = "movie", name: String = "", poster: String? = nil) {
        self.id = id; self.type = type; self.name = name; self.poster = poster
    }
    enum CodingKeys: String, CodingKey {
        case id, type, name, poster, background, releaseInfo, imdbRating, description, genres, runtime, videos, trailers
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = (try? c.decode(String.self, forKey: .type)) ?? "movie"
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        poster = try? c.decode(String.self, forKey: .poster)
        background = try? c.decode(String.self, forKey: .background)
        releaseInfo = try? c.decode(String.self, forKey: .releaseInfo)
        imdbRating = try? c.decode(String.self, forKey: .imdbRating)
        description = try? c.decode(String.self, forKey: .description)
        genres = (try? c.decode([String].self, forKey: .genres)) ?? []
        runtime = try? c.decode(String.self, forKey: .runtime)
        videos = (try? c.decode([Episode].self, forKey: .videos)) ?? []
        trailers = (try? c.decode([Trailer].self, forKey: .trailers)) ?? []
    }
}
struct Trailer: Codable, Hashable { var source: String = ""; var type: String = "" }
struct TrackItem: Codable, Hashable, Identifiable {
    var id: Int; var type: String = ""; var title: String?; var lang: String?
    var selected: Bool = false; var external: Bool = false; var label: String = ""
}
struct Episode: Identifiable, Codable, Hashable {
    var id: String; var title: String = ""
    var season: Int?; var episode: Int?; var released: String?; var thumbnail: String?
    var label: String {
        if let s = season, let e = episode { return "Mùa \(s) · Tập \(e)" + (title.isEmpty ? "" : " — \(title)") }
        return title.isEmpty ? id : title
    }
}
struct StreamItem: Codable, Hashable, Identifiable {
    var name: String?; var title: String?; var description: String?
    var url: String?; var ytId: String?; var infoHash: String?
    var id: String { (url ?? infoHash ?? ytId ?? "") + (name ?? "") + (title ?? "") }
    var label: String { [name, title, description].compactMap { $0 }.joined(separator: "\n") }
    var playable: Bool { url?.hasPrefix("http") == true }
}
struct SubtitleItem: Codable, Hashable { var id: String = ""; var url: String; var lang: String = "" }
struct Cue: Codable, Hashable { var start: Double; var end: Double; var text: String }
struct ProgressItem: Codable, Identifiable {
    var item_id: String; var kind: String = ""; var name: String = ""; var poster: String?
    var position_secs: Double; var duration_secs: Double; var updated_at: Int64
    var id: String { item_id }
    /// id gốc của phim/series (bỏ hậu tố :mùa:tập) để mở lại chi tiết.
    var baseID: String {
        let parts = item_id.split(separator: ":")
        return parts.count >= 3 ? String(parts[0]) : item_id
    }
    var fraction: Double { duration_secs > 0 ? min(max(position_secs / duration_secs, 0), 1) : 0 }
}
struct ManifestInfo: Codable {
    var id: String; var name: String; var version: String = ""
    var catalogs: [CatalogDef] = []
}
struct CatalogDef: Codable, Hashable {
    var type: String; var id: String; var name: String?
    var extra: [ExtraDef] = []
    var displayName: String { name ?? id }
    var supportsSearch: Bool { extra.contains { $0.name == "search" } }
    var hasRequiredExtra: Bool { extra.contains { $0.isRequired == true } }
    enum CodingKeys: String, CodingKey { case type, id, name, extra }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(String.self, forKey: .type)
        id = try c.decode(String.self, forKey: .id)
        name = try? c.decode(String.self, forKey: .name)
        extra = (try? c.decode([ExtraDef].self, forKey: .extra)) ?? []
    }
}
struct ExtraDef: Codable, Hashable { var name: String; var isRequired: Bool?; var options: [String]? }

// Keychain: API key của Tiến, chỉ trên máy, không vào state/IPA.
enum Keychain {
    static func set(_ value: String, for key: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
        if value.isEmpty { return }
        var add = q
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
    static func get(_ key: String) -> String {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrAccount as String: key,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let d = out as? Data else { return "" }
        return String(data: d, encoding: .utf8) ?? ""
    }
}

@MainActor
final class Store: ObservableObject {
    @Published var state: [String: Any] = [:]
    @Published var continueWatching: [ProgressItem] = []
    @Published var catalogs: [(addon: String, manifest: ManifestInfo, catalog: CatalogDef, items: [Item])] = []
    @Published var status = ""
    @Published var loading = false

    private var stateURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("songphim-state.json")
    }
    var settings: [String: Any] { state["settings"] as? [String: Any] ?? [:] }
    var addons: [String] { settings["addons"] as? [String] ?? [] }
    var favorites: [Item] {
        guard let fav = state["favorites"] as? [String: Any],
              let d = try? JSONSerialization.data(withJSONObject: Array(fav.values)) else { return [] }
        return (try? JSONDecoder().decode([Item].self, from: d)) ?? []
    }
    func isFavorite(_ id: String) -> Bool { (state["favorites"] as? [String: Any])?[id] != nil }
    var watched: [Item] {
        guard let w = state["watched"] as? [String: Any],
              let d = try? JSONSerialization.data(withJSONObject: Array(w.values)) else { return [] }
        return (try? JSONDecoder().decode([Item].self, from: d)) ?? []
    }
    func isWatched(_ id: String) -> Bool { (state["watched"] as? [String: Any])?[id] != nil }
    func updateSettings(_ mutate: (inout [String: Any]) -> Void) {
        var s = settings; mutate(&s)
        applyLibrary(action: "set_settings", extra: ["settings": s])
    }
    func playerOptions() -> [String: String] {
        (Core.call("player_options", ["settings": settings]) as? [String: String]) ?? [:]
    }
    func trailerURL(_ item: Item) -> String? {
        (Core.call("trailer_url", ["item": jsonObject(item)]) as? [String: Any])?["url"] as? String
    }
    func filterGenre(_ items: [Item], genre: String) -> [Item] {
        Core.callDecoded("filter_genre", ["items": jsonObject(items), "genre": genre], as: [Item].self) ?? items
    }
    func catalogPage(addon: String, catalog: CatalogDef, skip: Int, genre: String) async -> [Item] {
        var extra: [String: String] = [:]
        if skip > 0 { extra["skip"] = String(skip) }
        if !genre.isEmpty { extra["genre"] = genre }
        guard let url = (Core.call("catalog_url_extra",
                ["manifest": addon, "type": catalog.type, "id": catalog.id, "extra": extra]) as? [String: Any])?["url"] as? String,
              let body = await fetchText(url) else { return [] }
        return Core.callDecoded("parse_catalog", ["json": body], as: [Item].self) ?? []
    }

    init() { loadState() }

    func loadState() {
        if let d = try? Data(contentsOf: stateURL),
           let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            state = obj
        }
        applyLibrary(action: "get", extra: [:], save: false)
    }
    private func persist() {
        if let d = try? JSONSerialization.data(withJSONObject: state) { try? d.write(to: stateURL) }
    }
    @discardableResult
    func applyLibrary(action: String, extra: [String: Any], save: Bool = true) -> [String: Any]? {
        var payload: [String: Any] = ["state": state, "action": action]
        for (k, v) in extra { payload[k] = v }
        guard let ok = Core.call("library", payload) as? [String: Any],
              let newState = ok["state"] as? [String: Any] else { return nil }
        state = newState
        if let cont = ok["continue"],
           let d = try? JSONSerialization.data(withJSONObject: cont) {
            continueWatching = (try? JSONDecoder().decode([ProgressItem].self, from: d)) ?? []
        }
        if save { persist() }
        return ok["extra"] as? [String: Any]
    }
    func jsonObject<T: Encodable>(_ v: T) -> Any {
        guard let d = try? JSONEncoder().encode(v),
              let o = try? JSONSerialization.jsonObject(with: d) else { return [:] }
        return o
    }

    func fetchText(_ urlString: String) async -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("SongPhim/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true
        else { return nil }
        return String(data: data, encoding: .utf8)
    }
    func coreURL(_ op: String, manifest: String, type: String, id: String, search: String? = nil) -> String? {
        var p: [String: Any] = ["manifest": manifest, "type": type, "id": id]
        if let search { p["search"] = search }
        return (Core.call(op, p) as? [String: Any])?["url"] as? String
    }

    func loadCatalogs() async {
        guard !addons.isEmpty else {
            status = "Thêm URL manifest addon của cậu trong Cài đặt để bắt đầu."
            catalogs = []
            return
        }
        loading = true; defer { loading = false }
        var result: [(String, ManifestInfo, CatalogDef, [Item])] = []
        for addon in addons {
            guard let text = await fetchText(addon),
                  let manifest = Core.callDecoded("parse_manifest", ["json": text], as: ManifestInfo.self)
            else { continue }
            for cat in manifest.catalogs.filter({ !$0.hasRequiredExtra }).prefix(6) {
                guard let url = coreURL("catalog_url", manifest: addon, type: cat.type, id: cat.id),
                      let body = await fetchText(url),
                      let items = Core.callDecoded("parse_catalog", ["json": body], as: [Item].self),
                      !items.isEmpty else { continue }
                result.append((addon, manifest, cat, items))
            }
        }
        catalogs = result
        status = result.isEmpty ? "Không đọc được catalog nào từ addon của cậu." : ""
    }

    func search(_ query: String) async -> [Item] {
        var all: [Item] = []
        for addon in addons {
            guard let text = await fetchText(addon),
                  let manifest = Core.callDecoded("parse_manifest", ["json": text], as: ManifestInfo.self)
            else { continue }
            for cat in manifest.catalogs.filter({ $0.supportsSearch }).prefix(4) {
                guard let url = coreURL("catalog_url", manifest: addon, type: cat.type, id: cat.id, search: query),
                      let body = await fetchText(url),
                      let items = Core.callDecoded("parse_catalog", ["json": body], as: [Item].self)
                else { continue }
                all.append(contentsOf: items)
            }
        }
        var seen = Set<String>()
        return all.filter { seen.insert($0.id).inserted }
    }

    func detail(addon: String, item: Item) async -> Item {
        // Thử addon gốc trước, không được thì các addon còn lại
        // (mục yêu thích/tìm kiếm có thể không còn nhớ addon nguồn).
        for candidate in [addon] + addons.filter({ $0 != addon }) where !candidate.isEmpty {
            guard let url = coreURL("meta_url", manifest: candidate, type: item.type, id: item.id),
                  let body = await fetchText(url),
                  let meta = Core.callDecoded("parse_meta", ["json": body], as: Item.self)
            else { continue }
            return meta
        }
        return item
    }
    func streams(addon: String, type: String, id: String) async -> [StreamItem] {
        // Gộp nguồn từ MỌI addon như Nuvio, không chỉ addon đang mở.
        var all: [StreamItem] = []
        for candidate in addons where !candidate.isEmpty {
            guard let url = coreURL("stream_url", manifest: candidate, type: type, id: id),
                  let body = await fetchText(url) else { continue }
            all.append(contentsOf: Core.callDecoded("parse_streams",
                ["json": body, "quality": 0], as: [StreamItem].self) ?? [])
        }
        // Xếp hạng lại toàn bộ qua lõi Rust bằng cách bọc JSON giả lập.
        let quality = settings["preferred_quality"] as? Int ?? 1080
        let wrapped = ["streams": jsonObject(all)]
        if let data = try? JSONSerialization.data(withJSONObject: wrapped),
           let text = String(data: data, encoding: .utf8),
           let ranked = Core.callDecoded("parse_streams",
               ["json": text, "quality": quality], as: [StreamItem].self) {
            return ranked
        }
        return all
    }
    func subtitles(addon: String, type: String, id: String) async -> [SubtitleItem] {
        var all: [SubtitleItem] = []
        for candidate in addons where !candidate.isEmpty {
            guard let url = coreURL("subtitles_url", manifest: candidate, type: type, id: id),
                  let body = await fetchText(url) else { continue }
            all.append(contentsOf: Core.callDecoded("parse_subtitles",
                ["json": body], as: [SubtitleItem].self) ?? [])
        }
        return all
    }
    func pickSubtitle(_ subs: [SubtitleItem]) -> SubtitleItem? {
        let langs = settings["subtitle_langs"] as? [String] ?? ["vi", "vie", "en", "eng"]
        return Core.callDecoded("pick_subtitle",
            ["subtitles": jsonObject(subs), "langs": langs], as: SubtitleItem.self)
    }
    func cues(for sub: SubtitleItem) async -> [Cue] {
        guard let text = await fetchText(sub.url) else { return [] }
        return Core.callDecoded("parse_cues", ["text": text], as: [Cue].self) ?? []
    }

    /// Dịch phụ đề sang tiếng Việt qua API của Tiến (key từ Keychain).
    func translateCues(_ cues: [Cue]) async -> [Cue] {
        guard settings["translate_enabled"] as? Bool == true else { return cues }
        let provider = settings["translate_provider"] as? String ?? "gemini"
        let key = Keychain.get("apiKey-\(provider)")
        guard !key.isEmpty else { return cues }
        let model = settings["translate_model"] as? String ?? ""
        var result = cues
        let batchSize = 40
        var i = 0
        while i < cues.count {
            let slice = Array(cues[i..<min(i + batchSize, cues.count)])
            let lines = slice.map { $0.text }
            let cache = state["translation_cache"] ?? ["map": [:]]
            guard let plan = Core.call("translate_plan",
                ["provider": provider, "model": model, "lines": lines, "cache": cache]) as? [String: Any],
                  let endpoint = plan["endpoint"] as? String,
                  let bodyObj = plan["body"] else { break }
            var translatedLines: [String]? = nil
            let missing = plan["missing_idx"] as? [Int] ?? []
            if missing.isEmpty {
                if let applied = Core.call("translate_apply",
                    ["provider": provider, "json": "{}", "lines": lines,
                     "missing_idx": missing, "cached": plan["cached"] ?? [], "cache": cache]) as? [String: Any] {
                    translatedLines = applied["lines"] as? [String]
                    if let newCache = applied["cache"] {
                        applyLibrary(action: "set_cache", extra: ["cache": newCache])
                    }
                }
            } else if let url = URL(string: endpoint),
                      let bodyData = try? JSONSerialization.data(withJSONObject: bodyObj) {
                var req = URLRequest(url: url)
                req.httpMethod = "POST"
                req.httpBody = bodyData
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                if provider == "Muse" {
                    req.setValue(key, forHTTPHeaderField: "x-api-key")
                    req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
                } else {
                    req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
                }
                if let (data, _) = try? await URLSession.shared.data(for: req),
                   let respText = String(data: data, encoding: .utf8),
                   let applied = Core.call("translate_apply",
                    ["provider": provider, "json": respText, "lines": lines,
                     "missing_idx": missing, "cached": plan["cached"] ?? [], "cache": cache]) as? [String: Any] {
                    translatedLines = applied["lines"] as? [String]
                    if let newCache = applied["cache"] {
                        applyLibrary(action: "set_cache", extra: ["cache": newCache])
                    }
                }
            }
            if let translatedLines {
                for (j, t) in translatedLines.enumerated() { result[i + j].text = t }
            }
            i += batchSize
        }
        return result
    }
}
