import Foundation
import Security
import Observation
import SecondBrainKit
import SwiftUI
import WidgetKit

enum AppTab: String, Hashable, CaseIterable {
    case home, people, lists, more
    /// iPad sidebar only: the review queue as its own page (iPhone keeps it a sheet over Today).
    case review
}

/// Screens pushed onto a tab's navigation stack.
enum Route: Hashable {
    case event(String)
    case person(String)
    case today
    case weekly
    case activity(status: String?)
    case status
    case settings
    case server
    case list(String)
    /// A Settings menu page: "routines", "reads", "makes" or "advanced".
    case hub(String)
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    var message: String
    var isError = false
    var undo: (@MainActor () async -> Void)?

    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

/// App-wide state: the server, navigation, the shared toast, and a tick that tells screens to reload.
@MainActor
@Observable
final class AppModel {
    // connection
    private(set) var config: ServerConfig?
    private(set) var api: BrainAPI?
    var info: Info?
    var connectionError: String?

    // navigation
    var tab: AppTab = .home
    var paths: [AppTab: [Route]] = [:]
    var focusItem: String?
    var showCapture = false
    /// The review sheet over Today (from the banner or a "Check this" notification).
    var showReview = false
    /// "Ask your brain" (Today's ✦ button, Siri, or secondbrain://ask).
    var showAsk = false
    /// "Learned N things last night".
    var showLearned = false

    /// Plan today (morning) / Wrap up (evening).
    var planSheet: PlanKind?
    /// Bumped when a plan card is dismissed, so Today redraws.
    private(set) var planTick = 0
    /// The next capture sheet opens listening (from the Control Center / Lock Screen control).
    var captureDictate = false
    /// Text the capture sheet starts with ("For Sarah: ") — from a person's Add button.
    var captureSeed: String?

    /// Today's selected day ("YYYY-MM-DD"), nil for today. Here so the menu bar (⌘[ ⌘] ⌘T) can move it.
    var timelineDay: String?
    /// iPad: the reminder shown in the panel on the right of Today.
    var inspect: SecondBrainKit.TimelineEntry?
    /// ⌘E from the menu bar: open the editor for the inspected item.
    var inspectEdit = false
    /// iPad: the learned-things cards in the panel on the right of Today.
    var learnedInline = false
    /// ⌘F: People and Lists open their search field each time this goes up.
    private(set) var findTaps = 0
    /// ⌘D: Today opens Pick a Date each time this goes up.
    private(set) var pickDateTaps = 0

    /// "Add to Groceries": that list's add field takes the cursor each time this goes up.
    private(set) var addTaps = 0
    private(set) var addTo: String?

    func find() {
        if tab != .people { tab = .lists }
        findTaps += 1
    }

    func pickDate() {
        tab = .home
        pickDateTaps += 1
    }

    /// iPad: the page a split view opened by itself. If the window narrows to one column it is let go, so
    /// you land on the list and not on a page you never picked.
    @ObservationIgnored var autoPicked: [AppTab: Route] = [:]

    /// iPad: this row's page is the one open beside the column.
    func isOpen(_ route: Route, in t: AppTab) -> Bool {
        wide && paths[t]?.first == route
    }

    /// Regular width (iPad full screen or a wide window): sidebars, split views and the inspector.
    var wide = false

    /// iPhone: the bottom bar is down to the selected tab's icon (after scrolling down a screen).
    var barCollapsed = false
    /// Where the scroll last turned around, to tell a real scroll from a wobble (nil until a screen moves).
    @ObservationIgnored private var barAnchor: CGFloat?

    /// A screen scrolled to `y` points from its top: the bar collapses once you've gone down a little,
    /// and comes back once you've come up a little, or reached the top.
    func barScrolled(to y: CGFloat) {
        guard !wide else { return }
        let turn: CGFloat = 28
        guard y > 4, let anchor = barAnchor else {
            barAnchor = y
            if y <= 4 { setBarCollapsed(false) }
            return
        }
        if barCollapsed {
            if y > anchor { barAnchor = y } else if anchor - y > turn { barAnchor = y; setBarCollapsed(false) }
        } else {
            if y < anchor { barAnchor = y } else if y - anchor > turn { barAnchor = y; setBarCollapsed(true) }
        }
    }

    /// A screen appeared, or the tab changed: the bar starts open, wherever that screen is scrolled to.
    func barReset() {
        barAnchor = nil
        setBarCollapsed(false)
    }

    func setBarCollapsed(_ on: Bool) {
        guard barCollapsed != on else { return }
        withAnimation(.snappy(duration: 0.3)) { barCollapsed = on }
    }

    /// Goes up each time the tab in front is tapped again at its first screen: that screen scrolls to its top.
    private(set) var barTopTaps = 0

    func barAskedForTop() { barTopTaps += 1 }

    // feedback
    var toast: Toast?
    /// Bumped after anything changes; screens reload when it moves.
    private(set) var tick = 0

    private var streamTask: Task<Void, Never>?
    private var tickDebounce: Task<Void, Never>?

    static let screenshotMode = ProcessInfo.processInfo.arguments.contains("-SecondBrainScreenshots")

    init() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-SecondBrainReset") { Store.clear() }
        if let i = args.firstIndex(of: "-SecondBrainServer"), i + 1 < args.count, let cfg = ServerConfig.parse(args[i + 1]) {
            Store.save(cfg)
        }
        if let cfg = Store.load() { use(cfg) }
    }

    var isConnected: Bool { api != nil }

    func path(_ tab: AppTab) -> Binding<[Route]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }

    // MARK: connection

    func use(_ cfg: ServerConfig) {
        config = cfg
        api = BrainAPI(config: cfg)
        Store.save(cfg)
        Task { await refreshInfo() }
    }

    /// Checks a server before saving it. Returns an error message, or nil when it works.
    func connect(address: String, password: String) async -> String? {
        guard let cfg = ServerConfig.parse(address, password: password) else {
            return "Enter the brain's address, like 100.101.102.103:8080 or https://brain.your-tailnet.ts.net"
        }
        do {
            let i = try await BrainAPI(config: cfg).info()
            use(cfg)
            info = i
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func disconnect() {
        streamTask?.cancel()
        Store.clear()
        config = nil
        api = nil
        info = nil
        paths = [:]
    }

    func refreshInfo() async {
        guard let api else { return }
        do {
            info = try await api.info()
            connectionError = nil
            Notifier.shared.setBadge(info?.badge ?? 0)
        } catch {
            connectionError = error.localizedDescription
        }
    }

    // MARK: change + live updates

    /// Something changed (an action, a notification, the live stream): reload what's on screen.
    func changed() {
        tick += 1
        WidgetCenter.shared.reloadAllTimelines()
        Task { await refreshInfo() }
    }

    private func changedSoon() {
        tickDebounce?.cancel()
        tickDebounce = Task {
            try? await Task.sleep(for: .milliseconds(900))
            if !Task.isCancelled { changed() }
        }
    }

    /// Listens to the brain's live stream while the app is open.
    func startLive() {
        guard streamTask == nil, let api else { return }
        streamTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let req = try api.request("GET", "/api/stream")
                    let (bytes, _) = try await URLSession.shared.bytes(for: req)
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else { continue }
                        let body = line.dropFirst(5)
                        if body.contains("\"type\"") || body.contains("\"status\"") {
                            await MainActor.run { self?.changedSoon() }
                        }
                    }
                } catch {
                    if Task.isCancelled { return }
                }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    func stopLive() {
        streamTask?.cancel()
        streamTask = nil
    }

    // MARK: feedback

    func show(_ message: String, error: Bool = false, undo: (@MainActor () async -> Void)? = nil) {
        toast = Toast(message: message, isError: error, undo: undo)
        let id = toast?.id
        Task {
            try? await Task.sleep(for: .seconds(undo == nil ? (error ? 4.5 : 2.4) : 6))
            if toast?.id == id { withAnimation { toast = nil } }
        }
    }

    /// Runs an API call, shows its error if it fails, and reloads screens when it succeeds.
    @discardableResult
    func run(_ success: String? = nil, undo: (@MainActor () async -> Void)? = nil,
             _ body: (BrainAPI) async throws -> Void) async -> Bool {
        guard let api else { return false }
        do {
            try await body(api)
            if let success { show(success, undo: undo) }
            changed()
            return true
        } catch {
            show(error.localizedDescription, error: true)
            return false
        }
    }

    // MARK: learned last night

    /// How many things last night's run learned, if that card hasn't been dismissed.
    var learnedToShow: Int? {
        _ = planTick
        guard let l = info?.learned, l.count > 0 else { return nil }
        return UserDefaults.standard.string(forKey: "learned.dismissed") == l.at ? nil : l.count
    }

    func dismissLearned() {
        if let at = info?.learned?.at { UserDefaults.standard.set(at, forKey: "learned.dismissed") }
        planTick += 1
    }

    // MARK: plan & wrap up

    func markPlanned(_ k: PlanKind) {
        UserDefaults.standard.set(BrainDate.dayString(Date()), forKey: "planned.\(k.rawValue)")
        planTick += 1
    }

    /// Already planned / wrapped up (or dismissed) today?
    func planned(_ k: PlanKind) -> Bool {
        _ = planTick
        return UserDefaults.standard.string(forKey: "planned.\(k.rawValue)") == BrainDate.dayString(Date())
    }

    // MARK: deep links ("/review", "/?focus=itm_…", "/events/imessage:1", "/people/h-…")

    /// Opens the capture sheet, optionally already listening.
    func startCapture(dictate: Bool, seed: String? = nil) {
        captureDictate = dictate
        captureSeed = seed
        if showCapture {  // already open: reopen so it starts listening
            showCapture = false
            Task { try? await Task.sleep(for: .milliseconds(350)); showCapture = true }
        } else {
            showCapture = true
        }
    }

    /// Shows a screen in a tab. On iPad, People and Lists are split views: picking a person or a list
    /// replaces what the detail column shows instead of stacking another page on it.
    func navigate(_ route: Route, in t: AppTab) {
        if wide, t == .people || t == .lists {
            switch route {
            case .person, .list: paths[t] = [route]; return
            default: break
            }
        }
        paths[t, default: []].append(route)
    }

    /// Opens the review queue: a page in the iPad sidebar, a sheet on iPhone.
    func openReview() {
        if wide { tab = .review } else { showReview = true }
    }

    // MARK: reminder actions (the iPad inspector and the menu bar)

    @discardableResult
    func setDone(_ e: SecondBrainKit.TimelineEntry, _ on: Bool) async -> Bool {
        if let id = e.itemId {
            return await run(on ? "Nice — one down" : nil) { try await $0.setDone(id, on) }
        } else if let apple = e.appleId {
            return await run(on ? "Done" : nil) { try await $0.appleDone(apple, done: on) }
        }
        return false
    }

    func move(_ e: SecondBrainKit.TimelineEntry, to date: Date) async {
        let dueDay = BrainDate.dayString(date)
        let dueTime = String(BrainDate.timeString(date).prefix(5))
        let label = "Moved to \(BrainDate.niceDay(date)), \(BrainDate.time(date))"
        if let id = e.itemId {
            await run(label) { try await $0.reschedule(id, due: dueDay, dueTime: dueTime) }
        } else if let apple = e.appleId {
            await run(label) { try await $0.appleMove(apple, due: dueDay, dueTime: dueTime) }
        }
    }

    /// Where a move starts from: its own time, or the next quarter hour for carried / untimed things.
    func moveBase(_ e: SecondBrainKit.TimelineEntry, now: Date = Date()) -> Date {
        if !e.carried, let a = e.atDate, a > now.addingTimeInterval(-86_400) { return a }
        let cal = Calendar.current
        let m = cal.component(.minute, from: now)
        return cal.date(byAdding: .minute, value: (15 - m % 15) % 15, to: now) ?? now
    }

    func moveQuick(_ e: SecondBrainKit.TimelineEntry, _ how: String) async {
        let cal = Calendar.current
        let now = Date()
        let base = moveBase(e, now: now)
        switch how {
        case "later":
            await move(e, to: max(base, now).addingTimeInterval(7200))
        case "tonight":
            let d = cal.date(bySettingHour: 19, minute: 0, second: 0, of: now) ?? now
            await move(e, to: d < now ? now.addingTimeInterval(3600) : d)
        case "tomorrow":
            let t = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: max(base, now))) ?? now
            let hm = cal.dateComponents([.hour, .minute], from: e.carried ? now : base)
            await move(e, to: cal.date(bySettingHour: hm.hour ?? 9, minute: hm.minute ?? 0, second: 0, of: t) ?? t)
        case "nextweek":
            let d = cal.date(byAdding: .day, value: 7, to: cal.startOfDay(for: now)) ?? now
            await move(e, to: cal.date(bySettingHour: 9, minute: 0, second: 0, of: d) ?? d)
        default:
            break
        }
    }

    /// ⌘[ / ⌘]: the day before or after the one shown.
    func shiftDay(_ by: Int) {
        let cur = timelineDay.flatMap(BrainDate.day) ?? Date()
        guard let d = Calendar.current.date(byAdding: .day, value: by, to: cur) else { return }
        let s = BrainDate.dayString(d)
        timelineDay = s == BrainDate.dayString(Date()) ? nil : s
        tab = .home
    }

    /// The learned-things cards: a sheet on iPhone, the panel beside Today on iPad.
    func openLearned() {
        if wide {
            tab = .home
            inspect = nil
            learnedInline = true
        } else {
            showLearned = true
        }
    }

    func open(link: String) {
        // "secondbrain://ask" and "secondbrain:///day/…" both start with one slash from here on.
        let scheme = "secondbrain://"
        let s = link.hasPrefix(scheme) ? "/" + link.dropFirst(scheme.count).drop { $0 == "/" } : link
        if let r = s.range(of: "focus=") {
            let id = String(s[r.upperBound...].prefix { $0 != "&" })
            tab = .home
            focusItem = id.removingPercentEncoding ?? id
            return
        }
        let path = s.split(separator: "?").first.map(String.init) ?? s
        if path.hasPrefix("/ask") { showAsk = true; return }
        if path.hasPrefix("/learned") { tab = .home; openLearned(); return }
        if path.hasPrefix("/plan") { tab = .home; planSheet = .plan; return }
        if path.hasPrefix("/wrapup") { tab = .home; planSheet = .wrapup; return }
        if path.hasPrefix("/install") {   // "Second Brain 1.0.N is ready — tap to install" (brain ≥ 0.30)
            tab = .more
            Task {
                if let b = try? await api?.appBuild(), b.available, let u = b.installUrl.flatMap({ URL(string: $0) }) {
                    _ = await UIApplication.shared.open(u)
                }
            }
            return
        }
        if path.hasPrefix("/capture") {
            startCapture(dictate: s.contains("dictate=1"))
            return
        }
        func push(_ t: AppTab, _ route: Route) { tab = t; paths[t] = [route] }
        if path.hasPrefix("/day/") {   // a day on the Week widget
            let d = String(path.dropFirst("/day/".count))
            tab = .home; paths[.home] = []
            timelineDay = d == BrainDate.dayString(Date()) ? nil : d
            return
        }
        if path == "/" || path.isEmpty { tab = .home; paths[.home] = [] }
        else if path.hasPrefix("/review") {
            if wide { tab = .review } else { tab = .home; paths[.home] = []; showReview = true }
        }
        else if path.hasPrefix("/lists/smart/") { push(.lists, .list("smart:" + path.dropFirst("/lists/smart/".count))) }
        else if path.hasPrefix("/lists/mine/") {   // the List widget; ?add=1 is the Add to List control
            let raw = String(path.dropFirst("/lists/mine/".count))
            let name = raw.removingPercentEncoding ?? raw
            let route = Route.list("mine:" + name)
            if s.contains("add=1") {
                if tab != .lists || paths[.lists]?.last != route { ListsKnown.focusAdd = name }
                addTo = name
                addTaps += 1
            }
            push(.lists, route)
        }
        else if path.hasPrefix("/items") || path == "/lists" { tab = .lists; paths[.lists] = [] }
        else if path.hasPrefix("/people/") { push(.people, .person(String(path.dropFirst("/people/".count)))) }
        else if path.hasPrefix("/people") { tab = .people; paths[.people] = [] }
        else if path.hasPrefix("/events/") {
            let id = String(path.dropFirst("/events/".count))
            push(.home, .event(id.removingPercentEncoding ?? id))
        }
        else if path.hasPrefix("/today") { tab = .home; planSheet = PlanKind.now }
        else if path.hasPrefix("/weekly") { push(.more, .weekly) }
        else if path.hasPrefix("/system") { push(.more, .status) }
        else if path.hasPrefix("/settings") { tab = .more; paths[.more] = [] }
        else if path.hasPrefix("/activity") { push(.more, .activity(status: nil)) }
        else { tab = .home }
    }
}

/// The list pickers in the app's own Shortcuts actions use the app's connection.
enum ListConnection {
    static func config() -> ServerConfig? { Store.load() }
}

/// Server address and password. Kept in two places: UserDefaults (fast, but deleted with the app) and a
/// Keychain backup, which iOS keeps when the app is deleted — so reinstalling through Feather (same
/// certificate and bundle ID) reconnects on its own. Appearance and similar choices ride along.
enum Store {
    private static let urlKey = "server.url"
    private static let pwKey = "server.password"
    private static let backupKey = "secondbrain.backup"
    /// UserDefaults keys worth keeping across a reinstall (everything else is cache).
    static let preferenceKeys = ["appearance"]

    private struct Backup: Codable {
        var url: String
        var password: String?
        var prefs: [String: String] = [:]
    }

    static func load() -> ServerConfig? {
        if let s = UserDefaults.standard.string(forKey: urlKey), let url = URL(string: s) {
            return ServerConfig(baseURL: url, password: Keychain.get(pwKey) ?? UserDefaults.standard.string(forKey: pwKey))
        }
        // Fresh install: bring back what the Keychain kept.
        guard let b = backup(), let url = URL(string: b.url) else { return nil }
        for (k, v) in b.prefs where UserDefaults.standard.object(forKey: k) == nil { UserDefaults.standard.set(v, forKey: k) }
        let cfg = ServerConfig(baseURL: url, password: b.password)
        save(cfg)
        return cfg
    }

    static func save(_ cfg: ServerConfig) {
        UserDefaults.standard.set(cfg.baseURL.absoluteString, forKey: urlKey)
        if let pw = cfg.password {
            if !Keychain.set(pw, for: pwKey) { UserDefaults.standard.set(pw, forKey: pwKey) }
        } else {
            Keychain.delete(pwKey)
            UserDefaults.standard.removeObject(forKey: pwKey)
        }
        writeBackup(cfg)
    }

    /// Call after a preference changes (e.g. appearance) so a reinstall keeps it.
    static func savePreferences() {
        guard let cfg = load() else { return }
        writeBackup(cfg)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: urlKey)
        UserDefaults.standard.removeObject(forKey: pwKey)
        Keychain.delete(pwKey)
        Keychain.delete(backupKey)   // disconnecting on purpose: don't come back after a reinstall
    }

    private static func writeBackup(_ cfg: ServerConfig) {
        var prefs: [String: String] = [:]
        for k in preferenceKeys { if let v = UserDefaults.standard.string(forKey: k) { prefs[k] = v } }
        let b = Backup(url: cfg.baseURL.absoluteString, password: cfg.password, prefs: prefs)
        if let d = try? JSONEncoder().encode(b), let s = String(data: d, encoding: .utf8) { Keychain.set(s, for: backupKey) }
    }

    private static func backup() -> Backup? {
        guard let s = Keychain.get(backupKey), let d = s.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(Backup.self, from: d)
    }
}

enum Keychain {
    static func get(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    @discardableResult
    static func set(_ value: String, for key: String) -> Bool {
        delete(key)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key,
                                kSecValueData as String: Data(value.utf8),
                                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func delete(_ key: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
    }
}
