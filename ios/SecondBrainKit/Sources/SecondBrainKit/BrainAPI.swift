import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum BrainError: LocalizedError, Equatable, Sendable {
    case badURL
    case unauthorized
    case server(status: Int, message: String)
    case transport(String)
    case decoding(String)

    public var errorDescription: String? {
        switch self {
        case .badURL: return "That server address doesn't look right."
        case .unauthorized: return "Wrong password for this server."
        case .server(_, let message): return message
        case .transport(let m): return m
        case .decoding(let m): return "Unexpected reply from the server (\(m)). Is the brain up to date?"
        }
    }
}

/// Where the brain lives and how to sign in. The password is the dashboard password, if one is set.
public struct ServerConfig: Codable, Hashable, Sendable {
    public var baseURL: URL
    public var password: String?

    public init(baseURL: URL, password: String? = nil) {
        self.baseURL = baseURL
        self.password = password
    }

    /// Accepts "brain:8080", "100.64.0.1:8080", "https://brain.tail1234.ts.net" …
    public static func parse(_ text: String, password: String? = nil) -> ServerConfig? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if !s.contains("://") { s = "http://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        guard let url = URL(string: s), let scheme = url.scheme, ["http", "https"].contains(scheme),
              url.host != nil else { return nil }
        let pw = password?.isEmpty == false ? password : nil
        return ServerConfig(baseURL: url, password: pw)
    }
}

/// Talks to the brain's HTTP API. Every call is async and throws `BrainError`.
public final class BrainAPI: @unchecked Sendable {
    public let config: ServerConfig
    private let session: URLSession
    public static let decoder: JSONDecoder = {
        JSONDecoder()  // keys are mapped explicitly in Models.swift
    }()

    public init(config: ServerConfig, session: URLSession? = nil) {
        self.config = config
        if let session {
            self.session = session
        } else {
            let c = URLSessionConfiguration.default
            c.timeoutIntervalForRequest = 20
            c.requestCachePolicy = .reloadIgnoringLocalCacheData
            self.session = URLSession(configuration: c)
        }
    }

    // MARK: plumbing

    public func url(_ path: String, query: [String: String?] = [:]) throws -> URL {
        guard var comps = URLComponents(url: config.baseURL, resolvingAgainstBaseURL: false) else { throw BrainError.badURL }
        let base = comps.percentEncodedPath.hasSuffix("/") ? String(comps.percentEncodedPath.dropLast()) : comps.percentEncodedPath
        // `path` may carry its own query ("/avatars/x.jpg?v=1")
        let parts = path.split(separator: "?", maxSplits: 1).map(String.init)
        comps.percentEncodedPath = base + parts[0]
        var items = parts.count > 1 ? (URLComponents(string: "?" + parts[1])?.queryItems ?? []) : []
        items += query.compactMap { k, v in v.map { URLQueryItem(name: k, value: $0) } }.sorted { $0.name < $1.name }
        comps.queryItems = items.isEmpty ? nil : items
        guard let u = comps.url else { throw BrainError.badURL }
        return u
    }

    /// Encodes one path segment (event ids contain ":" and maybe "/").
    public static func seg(_ s: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    public func request(_ method: String, _ path: String, query: [String: String?] = [:], body: Data? = nil,
                        contentType: String = "application/json") throws -> URLRequest {
        var r = URLRequest(url: try url(path, query: query))
        r.httpMethod = method
        r.setValue("fetch", forHTTPHeaderField: "X-Requested-With")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            r.httpBody = body
            r.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        if let pw = config.password {
            let token = Data("app:\(pw)".utf8).base64EncodedString()
            r.setValue("Basic \(token)", forHTTPHeaderField: "Authorization")
        }
        return r
    }

    public func raw(_ req: URLRequest) async throws -> Data {
        let data: Data, resp: URLResponse
        do {
            (data, resp) = try await session.data(for: req)
        } catch {
            throw BrainError.transport(Self.describe(error))
        }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw BrainError.unauthorized }
        guard (200..<300).contains(status) else {
            throw BrainError.server(status: status, message: Self.message(from: data) ?? "The server said \(status).")
        }
        // Action endpoints answer 200 with {"ok": false, "error": …} in a few places.
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any], obj["ok"] as? Bool == false {
            throw BrainError.server(status: status, message: (obj["error"] as? String) ?? "That didn't work.")
        }
        return data
    }

    static func message(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let e = obj["error"] as? String { return e }
        if let d = obj["detail"] as? String { return d }
        if let d = obj["detail"] as? [[String: Any]], let m = d.first?["msg"] as? String { return m }
        return nil
    }

    static func describe(_ error: Error) -> String {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            switch ns.code {
            case NSURLErrorNotConnectedToInternet: return "You're offline."
            case NSURLErrorTimedOut: return "The brain didn't answer in time. Is Tailscale connected?"
            case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed:
                return "Can't reach the brain. Is Tailscale connected?"
            case NSURLErrorAppTransportSecurityRequiresSecureConnection: return "This address needs https://."
            default: break
            }
        }
        return error.localizedDescription
    }

    public func get<T: Decodable>(_ path: String, query: [String: String?] = [:], as: T.Type = T.self) async throws -> T {
        try decode(try await raw(try request("GET", path, query: query)))
    }

    @discardableResult
    public func send<T: Decodable>(_ method: String, _ path: String, json: JSONValue? = nil, as: T.Type = T.self) async throws -> T {
        let body = try json.map { try JSONEncoder().encode($0) }
        return try decode(try await raw(try request(method, path, body: body ?? (method == "GET" ? nil : Data("{}".utf8)))))
    }

    public func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try Self.decoder.decode(T.self, from: data)
        } catch let DecodingError.keyNotFound(key, ctx) {
            throw BrainError.decoding("missing \(key.stringValue) at \(ctx.codingPath.map(\.stringValue).joined(separator: "."))")
        } catch let DecodingError.typeMismatch(_, ctx) {
            throw BrainError.decoding("wrong type at \(ctx.codingPath.map(\.stringValue).joined(separator: "."))")
        } catch let DecodingError.valueNotFound(_, ctx) {
            throw BrainError.decoding("null at \(ctx.codingPath.map(\.stringValue).joined(separator: "."))")
        } catch {
            throw BrainError.decoding(String(describing: error))
        }
    }

    // MARK: screens

    public func info() async throws -> Info { try await get("/api/v1/info") }
    public func home() async throws -> Home { try await get("/api/v1/home") }
    public func today() async throws -> Today { try await get("/api/v1/today") }
    /// Plan my day as cards (brain 0.23+).
    public func plan() async throws -> PlanCards { try await get("/api/v1/plan") }
    public func weekly() async throws -> Weekly { try await get("/api/v1/weekly") }
    public func people() async throws -> [Person] { try await get("/api/v1/people", as: PeopleList.self).people }
    public func person(_ key: String) async throws -> PersonDetail { try await get("/api/v1/people/" + Self.seg(key)) }
    /// `apple` (tab "history", brain ≥ 0.32): also your own reminders ticked in the app, as rows with an
    /// `appleId`, and the newest first. An older brain ignores it.
    public func items(tab: String, apple: Bool = false) async throws -> ItemsPage {
        try await get("/api/v1/items", query: ["tab": tab, "apple": apple ? "1" : nil])
    }
    public func review() async throws -> [ReviewEntry] { try await get("/api/v1/review", as: ReviewList.self).items }
    public func activity(query: String? = nil, status: String? = nil, source: String? = nil) async throws -> Activity {
        try await get("/api/v1/activity", query: ["q": query?.isEmpty == true ? nil : query, "status": status, "source": source])
    }
    public func event(_ id: String) async throws -> EventDetail { try await get("/api/v1/events/" + Self.seg(id)) }
    public func system() async throws -> SystemStatus { try await get("/api/v1/system") }
    public func notifications(after: Int) async throws -> NotificationFeed {
        try await get("/api/v1/notifications", query: ["after": String(after)])
    }
    public func settings() async throws -> SettingsSnapshot { try await get("/api/settings") }

    @discardableResult
    public func patchSettings(_ patch: JSONValue) async throws -> SettingsSnapshot { try await send("PATCH", "/api/settings", json: patch) }

    /// Raw bytes of an image path the server gave us (e.g. "/avatars/abc.jpg?v=12").
    public func imageData(_ path: String) async throws -> Data { try await raw(try request("GET", path)) }

    // MARK: actions

    @discardableResult
    /// `via: "share"` marks it as shared from another app (share sheet).
    public func capture(_ text: String, via: String? = nil) async throws -> ActionReply {
        var o: [String: JSONValue] = ["text": .string(text)]
        if let via { o["via"] = .string(via) }
        return try await send("POST", "/api/capture", json: .object(o))
    }

    @discardableResult
    public func setDone(_ itemId: String, _ done: Bool = true) async throws -> ActionReply {
        try await send("POST", "/api/items/\(Self.seg(itemId))/done", json: ["done": .bool(done)])
    }

    public func snoozeOptions(_ itemId: String) async throws -> SnoozeOptions {
        try await get("/api/items/\(Self.seg(itemId))/snooze-options")
    }

    /// The same presets with no item, for one of your own reminders (brain 0.32+). Tomorrow and Next Week keep
    /// the reminder's own time: name it with `appleId`, or pass `dueTime` ("HH:MM").
    public func moveOptions(appleId: String? = nil, dueTime: String? = nil) async throws -> MoveOptions {
        try await get("/api/v1/move-options", query: ["apple_id": appleId, "due_time": dueTime])
    }

    @discardableResult
    public func snooze(_ itemId: String, key: String) async throws -> ActionReply {
        try await send("POST", "/api/items/\(Self.seg(itemId))/snooze", json: ["key": .string(key)])
    }

    /// Reminders: `due` (YYYY-MM-DD) + optional `dueTime` (HH:MM); nil due removes the date.
    /// Events: `start` (local ISO "YYYY-MM-DDTHH:MM").
    @discardableResult
    public func reschedule(_ itemId: String, due: String?, dueTime: String? = nil, start: String? = nil) async throws -> ActionReply {
        try await send("POST", "/api/items/\(Self.seg(itemId))/reschedule",
                       json: ["due": .from(due), "due_time": .from(dueTime), "start": .from(start)])
    }

    @discardableResult
    public func delete(_ itemId: String) async throws -> ActionReply { try await send("POST", "/api/items/\(Self.seg(itemId))/delete") }

    @discardableResult
    public func restore(_ itemId: String) async throws -> ActionReply { try await send("POST", "/api/items/\(Self.seg(itemId))/restore") }

    public func breakdown(_ itemId: String) async throws -> Breakdown { try await send("POST", "/api/items/\(Self.seg(itemId))/breakdown") }

    public func focus(_ itemId: String) async throws -> FocusDetail { try await get("/api/focus/" + Self.seg(itemId)) }

    @discardableResult
    public func startTimer(_ itemId: String, minutes: Int) async throws -> ActionReply {
        try await send("POST", "/api/focus/timer", json: ["item_id": .string(itemId), "minutes": .from(minutes)])
    }

    @discardableResult
    public func stopTimer() async throws -> ActionReply { try await send("POST", "/api/focus/timer", json: ["stop": true]) }

    @discardableResult
    public func weeklyKeep(_ itemId: String) async throws -> ActionReply { try await send("POST", "/api/weekly/\(Self.seg(itemId))/keep") }

    @discardableResult
    public func weeklyFinish(_ counts: [String: Int]) async throws -> ActionReply {
        try await send("POST", "/api/weekly/finish", json: ["counts": .object(counts.mapValues { .from($0) })])
    }

    /// Tick off one of your own iCloud reminders (not made by Second Brain).
    @discardableResult
    public func externalDone(_ appleId: String) async throws -> ActionReply { try await send("POST", "/api/external/\(Self.seg(appleId))/done") }

    /// approve | reject | undo | retry on a message.
    @discardableResult
    public func eventAction(_ action: String, _ eventId: String) async throws -> ActionReply {
        try await send("POST", "/actions/\(action)/\(Self.seg(eventId))")
    }

    /// Reprocess a message with an edited extraction (JSON text).
    @discardableResult
    public func reprocess(_ eventId: String, extraction: String) async throws -> ActionReply {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let body = "extraction=" + (extraction.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")
        let req = try request("POST", "/actions/reprocess/\(Self.seg(eventId))", body: Data(body.utf8),
                              contentType: "application/x-www-form-urlencoded")
        return try decode(try await raw(req))
    }

    /// repick | morning | evening | tomorrow (with item ids).
    @discardableResult
    public func todayAction(_ what: String, itemIds: [String]? = nil) async throws -> ActionReply {
        try await send("POST", "/api/today/\(what)", json: itemIds.map { ["item_ids": .array($0.map { .string($0) })] } ?? [:])
    }

    @discardableResult
    public func post(_ path: String, json: JSONValue? = nil) async throws -> ActionReply { try await send("POST", path, json: json) }

    // MARK: Today timeline & "Show on Today"

    /// One day's timeline; `day` is "YYYY-MM-DD" (nil = today on the brain's clock).
    public func timeline(day: String? = nil) async throws -> Timeline { try await get("/api/v1/timeline", query: ["day": day]) }

    /// Approve what's waiting for review, after changing who a saved item is for or a title.
    public func approve(_ eventId: String, edits: [String: ProposalEdit]) async throws -> ActionReply {
        var e: [String: JSONValue] = [:]
        for (id, edit) in edits where !edit.isEmpty {
            var o: [String: JSONValue] = [:]
            if let p = edit.person, !p.isEmpty { o["person"] = .string(p) }
            if let t = edit.title, !t.isEmpty { o["title"] = .string(t) }
            e[id] = .object(o)
        }
        return try await send("POST", "/api/v1/review/approve",
                              json: .object(["event_id": .string(eventId), "edits": .object(e)]))
    }

    // MARK: editing

    public func item(_ id: String) async throws -> Item {
        try await get("/api/v1/items/" + Self.seg(id), as: ItemReply.self).item
    }

    /// Change a title, who it's tied to (`clearPerson` unties it), or add a note. Omitted = unchanged.
    public func editItem(_ id: String, title: String? = nil, person: String? = nil, clearPerson: Bool = false,
                         notes: String? = nil) async throws -> Item {
        var o: [String: JSONValue] = [:]
        if let title { o["title"] = .string(title) }
        if clearPerson { o["person"] = .null } else if let person { o["person"] = .string(person) }
        if let notes { o["notes"] = .string(notes) }
        return try await send("PATCH", "/api/v1/items/" + Self.seg(id), json: .object(o), as: ItemReply.self).item
    }

    /// Make a reminder repeat, or stop it (nil). A reminder without a date gets today.
    /// Your own Lock Screen title (nil or "" = let the model write one).
    public func setShortTitle(_ id: String, _ text: String?) async throws -> Item {
        let body: JSONValue = .object(["short_title": text.map { JSONValue.string($0) } ?? .null])
        return try await send("PATCH", "/api/v1/items/" + Self.seg(id), json: body, as: ItemReply.self).item
    }

    /// Mark it as done outdoors (weather-sensitive) or not; nil = let the model decide.
    public func setOutdoor(_ id: String, _ outdoor: Bool?) async throws -> Item {
        let body: JSONValue = .object(["outdoor": outdoor.map { JSONValue.bool($0) } ?? .null])
        return try await send("PATCH", "/api/v1/items/" + Self.seg(id), json: body, as: ItemReply.self).item
    }

    public func setRepeat(_ id: String, _ rule: RepeatRule?) async throws -> Item {
        let r: JSONValue = rule.map { .object(["freq": .string($0.freq), "interval": .number(Double($0.interval))]) } ?? .null
        return try await send("PATCH", "/api/v1/items/" + Self.seg(id), json: .object(["repeat": r]), as: ItemReply.self).item
    }

    /// Tick a step off (or back on).
    public func steps(_ id: String, toggle: Int) async throws -> Item {
        try await stepsCall(id, ["toggle": .number(Double(toggle))])
    }

    public func steps(_ id: String, add: String) async throws -> Item {
        try await stepsCall(id, ["add": .string(add)])
    }

    public func steps(_ id: String, remove: Int) async throws -> Item {
        try await stepsCall(id, ["remove": .number(Double(remove))])
    }

    private func stepsCall(_ id: String, _ body: [String: JSONValue]) async throws -> Item {
        try await send("POST", "/api/v1/items/\(Self.seg(id))/steps", json: .object(body), as: ItemReply.self).item
    }

    /// Re-tie everything about a person to another name ("Alex's brother" → "Nick"); merging is fine.
    public func renamePerson(_ key: String, to: String) async throws -> Person {
        try await send("POST", "/api/v1/people/\(Self.seg(key))/rename", json: .object(["to": .string(to)]),
                       as: PersonReply.self).person
    }

    /// A JPEG (≤ 200 KB) that beats the Contacts photo; nil removes it.
    public func setPersonPhoto(_ key: String, photo: Data?) async throws -> Person {
        if let photo {
            return try await send("POST", "/api/v1/people/\(Self.seg(key))/photo",
                                  json: .object(["photo": .string(photo.base64EncodedString())]), as: PersonReply.self).person
        }
        return try await send("DELETE", "/api/v1/people/\(Self.seg(key))/photo", as: PersonReply.self).person
    }

    public func me() async throws -> Profile { try await get("/api/v1/me") }

    public func setMe(name: String? = nil, photo: Data? = nil, removePhoto: Bool = false) async throws -> Profile {
        var o: [String: JSONValue] = [:]
        if let name { o["name"] = .string(name) }
        if let photo { o["photo"] = .string(photo.base64EncodedString()) }
        if removePhoto { o["remove_photo"] = .bool(true) }
        return try await send("POST", "/api/v1/me", json: .object(o))
    }

    /// Ask your brain: a short answer from what's saved, and where it came from.
    public func ask(_ question: String, person: String? = nil) async throws -> AskAnswer {
        var o: [String: JSONValue] = ["question": .string(question)]
        if let person { o["person"] = .string(person) }
        return try await send("POST", "/api/v1/ask", json: .object(o))
    }

    // MARK: People v2

    /// People with Needs attention and sections.
    public func peopleHome() async throws -> PeopleList { try await get("/api/v1/people") }

    /// Keep in touch every `days` days (nil = off).
    public func setCadence(_ key: String, days: Int?) async throws -> ActionReply {
        try await send("PUT", "/api/v1/people/\(Self.seg(key))/cadence", json: .object(["days": days.map { JSONValue.number(Double($0)) } ?? JSONValue.null]))
    }

    /// Makes "Call <name>", "Text <name>" or "Reply to <name>" (`how`: call | text | reply; reply needs
    /// brain ≥ 0.32), due today unless `due`.
    public func checkin(_ key: String, how: String = "call", due: String? = nil, dueTime: String? = nil) async throws -> ActionReply {
        var o: [String: JSONValue] = ["how": .string(how)]
        if let due { o["due"] = .string(due) }
        if let dueTime { o["due_time"] = .string(dueTime) }
        return try await post("/api/v1/people/\(Self.seg(key))/checkin", json: .object(o))
    }

    /// Needs attention / a "Call Mom" card: snooze for `days`, dismiss (a keep-in-touch one waits a whole
    /// cycle; anything else is gone), or clear to bring it back. Brain ≥ 0.25.
    @discardableResult
    public func nudge(_ id: String, _ action: NudgeAction, days: Int? = nil) async throws -> NudgeReply {
        var o: [String: JSONValue] = ["id": .string(id), "action": .string(action.rawValue)]
        if let days { o["days"] = .number(Double(days)) }
        return try await send("POST", "/api/v1/people/attention", json: .object(o))
    }

    // MARK: People v3 (brain ≥ 0.32)

    /// Pin someone to the top of People (eight at most) or unpin them; they stay in the order pinned.
    @discardableResult
    public func pin(_ key: String, pinned: Bool = true) async throws -> PinReply {
        try await send("PUT", "/api/v1/people/\(Self.seg(key))/pin", json: .object(["pinned": .bool(pinned)]))
    }

    /// "Show Earlier": the moments older than `before` (the `at` of the oldest one you hold).
    public func personTimeline(_ key: String, before: String? = nil, limit: Int = 20) async throws -> PersonTimeline {
        try await get("/api/v1/people/\(Self.seg(key))/timeline", query: ["before": before, "limit": String(limit)])
    }

    // MARK: Lists v2

    public func listsHome() async throws -> ListsHome { try await get("/api/v1/lists") }
    public func smartList(_ key: String) async throws -> SmartListPage { try await get("/api/v1/lists/smart/" + Self.seg(key)) }
    public func myList(_ name: String) async throws -> ListDetail { try await get("/api/v1/lists/mine/" + Self.seg(name)) }

    public func setListHidden(_ name: String, _ hidden: Bool) async throws -> ActionReply {
        try await send("PUT", "/api/v1/lists/mine/" + Self.seg(name), json: .object(["hidden": .bool(hidden)]))
    }

    // MARK: Lists v3 (brain ≥ 0.32)

    /// Everything open in one payload, to keep and search on the device. An older brain answers 404.
    public func listsAll() async throws -> ListsAll { try await get("/api/v1/lists/all") }

    /// The order of your lists on the Lists home, by name. Shopping lists stay first as a group.
    @discardableResult
    public func setListOrder(_ names: [String]) async throws -> ListOrderReply {
        try await send("PUT", "/api/v1/lists/order", json: .object(["names": .array(names.map { JSONValue.string($0) })]))
    }

    /// "Shopping List": true or false is your choice for this list and beats the brain's guess from its
    /// name; nil goes back to the guess. An older brain refuses it (400).
    @discardableResult
    public func setListShopping(_ name: String, _ shopping: Bool?) async throws -> ListSettingReply {
        try await send("PUT", "/api/v1/lists/mine/" + Self.seg(name),
                       json: .object(["shopping": shopping.map { JSONValue.bool($0) } ?? JSONValue.null]))
    }

    /// Adds to the list unless something like it is already there (`merged`); `force` adds anyway.
    public func addToList(_ name: String, title: String, force: Bool = false) async throws -> ListAddReply {
        try await send("POST", "/api/v1/lists/mine/\(Self.seg(name))/items",
                       json: .object(["title": .string(title), "force": .bool(force)]))
    }

    public func setAisle(_ name: String, title: String, aisle: String) async throws -> ActionReply {
        try await post("/api/v1/lists/mine/\(Self.seg(name))/aisle", json: .object(["title": .string(title), "aisle": .string(aisle)]))
    }

    public func savedCards(_ key: String) async throws -> SavedCards { try await get("/api/v1/lists/saved/" + Self.seg(key)) }

    /// want / done / loved
    public func setSavedStatus(_ itemId: String, _ status: String) async throws -> ActionReply {
        try await post("/api/v1/items/\(Self.seg(itemId))/saved_status", json: .object(["status": .string(status)]))
    }

    // MARK: Apple push

    /// Tells the brain where to send Apple push for this phone.
    public func registerAPNs(token: String, bundleId: String, env: String, name: String?) async throws -> ActionReply {
        var o: [String: JSONValue] = ["token": .string(token), "bundle_id": .string(bundleId), "env": .string(env)]
        if let name { o["name"] = .string(name) }
        return try await send("POST", "/api/v1/push/apns", json: .object(o))
    }

    // MARK: mail accounts

    public func mail() async throws -> MailSettings { try await get("/api/v1/mail") }

    /// Logs in once (the brain checks the password), then starts watching the account.
    public func addMailAccount(provider: String, name: String?, username: String, password: String,
                               host: String? = nil, port: Int? = nil) async throws -> MailSettings {
        var o: [String: JSONValue] = ["provider": .string(provider), "username": .string(username), "password": .string(password)]
        if let name, !name.isEmpty { o["name"] = .string(name) }
        if let host, !host.isEmpty { o["host"] = .string(host) }
        if let port { o["port"] = .number(Double(port)) }
        return try await send("POST", "/api/v1/mail/accounts", json: .object(o))
    }

    public func editMailAccount(_ id: String, enabled: Bool? = nil, password: String? = nil) async throws -> MailSettings {
        var o: [String: JSONValue] = [:]
        if let enabled { o["enabled"] = .bool(enabled) }
        if let password { o["password"] = .string(password) }
        return try await send("PATCH", "/api/v1/mail/accounts/" + Self.seg(id), json: .object(o))
    }

    /// From "Recently skipped": `list` is "always" or "never".
    public func mailSender(_ sender: String, list: String) async throws -> MailSettings {
        try await send("POST", "/api/v1/mail/sender", json: .object(["sender": .string(sender), "list": .string(list)]))
    }

    public func removeMailAccount(_ id: String) async throws -> MailSettings {
        try await send("DELETE", "/api/v1/mail/accounts/" + Self.seg(id))
    }

    public func widget() async throws -> WidgetData { try await get("/api/v1/widget") }
    /// The iPad Week widget (brain 0.20+).
    public func widgetWeek() async throws -> WeekWidgetData { try await get("/api/v1/widget/week") }

    public func sources() async throws -> Sources { try await get("/api/v1/sources") }

    /// kind: "calendar" | "list". Second Brain's own calendars and lists stay shown.
    @discardableResult
    public func setSource(kind: String, name: String, shown: Bool) async throws -> Sources {
        try await send("POST", "/api/v1/sources", json: ["kind": .string(kind), "name": .string(name), "shown": .bool(shown)])
    }

    /// Read again every message the model failed on in the last 14 days, with today's model.
    @discardableResult
    public func retryFailed() async throws -> RetryFailedReply {
        try await send("POST", "/api/v1/activity/retry-failed", json: .object([:]))
    }

    /// The MCP connector: on/off, what it may do, its private URL (brain ≥ 0.30).
    public func connector() async throws -> ConnectorStatus { try await get("/api/v1/connector") }

    /// A new private URL; the old one stops working.
    public func rotateConnector() async throws -> ConnectorStatus { try await send("POST", "/api/v1/connector/rotate") }

    /// The newest signed build the brain can install (checked against GitHub at most every 30 minutes).
    public func appBuild() async throws -> AppBuild { try await get("/api/v1/app/build") }

    /// Check GitHub for a new signed build now.
    public func checkAppBuild() async throws -> AppBuild { try await send("POST", "/api/v1/app/build/check") }

    /// The model, its thinking level and the server's model list (asked live; `reachable` false if it's down).
    public func modelSettings() async throws -> ModelSettings { try await get("/api/v1/llm") }

    /// Change the model and/or how hard it thinks ("off", "default", "low", "medium", "high").
    @discardableResult
    public func setModel(_ model: String? = nil, thinking: String? = nil) async throws -> ModelSettings {
        var o: [String: JSONValue] = [:]
        if let model { o["model"] = .string(model) }
        if let thinking { o["thinking"] = .string(thinking) }
        return try await send("PUT", "/api/v1/llm", json: .object(o))
    }

    /// Hide a shared-calendar event when it duplicates one Second Brain made (brain ≥ 0.26).
    @discardableResult
    public func setHideDuplicates(_ hide: Bool) async throws -> Sources {
        try await send("PUT", "/api/v1/sources/duplicates", json: ["hide": .bool(hide)])
    }

    /// Tick (or untick) one of your own reminders — any list, not only Second Brain's.
    @discardableResult
    public func appleDone(_ appleId: String, done: Bool) async throws -> ActionReply {
        try await send("POST", "/api/v1/apple/\(Self.seg(appleId))/done", json: ["done": .bool(done)])
    }

    /// Move one of your own reminders: `due` "YYYY-MM-DD", `dueTime` "HH:MM" (nil = no time).
    /// A nil `due` removes the date (brain 0.32+; an older brain refuses it).
    @discardableResult
    public func appleMove(_ appleId: String, due: String?, dueTime: String?) async throws -> ActionReply {
        try await send("POST", "/api/v1/apple/\(Self.seg(appleId))/move", json: ["due": .from(due), "due_time": .from(dueTime)])
    }

    /// Start watching someone picked from Contacts. `photo` is JPEG data (keep it under ~200 KB).
    @discardableResult
    public func addPerson(name: String, label: String, handle: String, photo: Data?, isMe: Bool) async throws -> Person {
        try await send("POST", "/api/v1/people", json: [
            "name": .string(name), "label": .string(label), "handle": .string(handle),
            "photo": .from(photo?.base64EncodedString()), "is_me": .bool(isMe),
        ], as: AddedPerson.self).person
    }

    /// Stop watching someone (their items stay).
    @discardableResult
    /// Removes anyone from People (watched or mentioned). Their to-dos stay, untied; undo with restorePerson.
    public func removePerson(_ key: String) async throws -> ActionReply {
        try await send("DELETE", "/api/v1/people/" + Self.seg(key))
    }

    /// Everyone you removed, newest first (brain 0.22+).
    public func removedPeople() async throws -> [RemovedPerson] {
        try await get("/api/v1/people/removed", as: RemovedPeople.self).removed
    }

    /// Undo a removal: back in People (watched again if they were), items re-tied, profile back.
    @discardableResult
    public func restorePerson(label: String) async throws -> ActionReply {
        try await send("POST", "/api/v1/people/restore", json: .object(["label": .string(label)]))
    }

    // MARK: Round 5 — nightly learning

    /// What it has learned: house rules from your corrections, and what changed last night.
    public func learning() async throws -> Learning { try await get("/api/v1/learning") }

    /// Forget a rule (yours or learned).
    @discardableResult
    public func deleteLesson(_ id: String) async throws -> Learning {
        try await send("DELETE", "/api/v1/learning/lessons/" + Self.seg(id))
    }

    /// Add a rule of your own ("Put school stuff on the Kids list."). The night job never changes yours.
    @discardableResult
    public func addLesson(_ text: String) async throws -> Learning {
        try await send("POST", "/api/v1/learning/lessons", json: ["text": .string(text)])
    }

    /// Run tonight's learning now. `error` is set when your model couldn't be reached.
    @discardableResult
    public func runLearning() async throws -> Learning { try await send("POST", "/api/v1/learning/run") }

    /// Keep (used from the next message on) or ignore (never suggested again, in those words or others)
    /// one learned thing. `text` with keep is your own wording of it (brain ≥ 0.34).
    @discardableResult
    public func learned(_ id: String, keep: Bool, text: String? = nil) async throws -> Learning {
        try await send("POST", "/api/v1/learning/pending/" + Self.seg(id), json: .object(Self.learnedBody(keep: keep, text: text)))
    }

    static func learnedBody(keep: Bool, text: String?) -> [String: JSONValue] {
        var o: [String: JSONValue] = ["action": .string(keep ? "keep" : "ignore")]
        if keep, let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty { o["text"] = .string(text) }
        return o
    }

    /// Edit someone's profile. Keys: relationship, summary (string or null), also_called, gift_likes, facts (arrays).
    /// Every field you send is pinned: the nightly job keeps it as you left it.
    @discardableResult
    public func setProfile(_ key: String, _ fields: [String: JSONValue]) async throws -> PersonProfile {
        try await send("PUT", "/api/v1/people/\(Self.seg(key))/profile", json: .object(fields), as: ProfileEnvelope.self).profile
    }

    // MARK: weather

    /// The forecast for home (°F), and outdoor reminders worth moving.
    public func weather() async throws -> WeatherInfo { try await get("/api/v1/weather") }

    /// Move the reminder to the suggested day (`accept`), or keep it where it is (dismissed for good).
    @discardableResult
    public func weatherSuggestion(_ id: String, accept: Bool) async throws -> WeatherInfo {
        try await send("POST", "/api/v1/weather/suggestions/" + Self.seg(id),
                       json: ["action": .string(accept ? "accept" : "dismiss")])
    }

    /// Where home is, for the forecast. The brain fetches a new forecast right away.
    @discardableResult
    public func setHome(lat: Double, lon: Double, label: String?) async throws -> WeatherInfo {
        try await send("PUT", "/api/v1/weather/home",
                       json: .object(["lat": .number(lat), "lon": .number(lon),
                                      "label": label.map { JSONValue.string($0) } ?? .null]))
    }
}
