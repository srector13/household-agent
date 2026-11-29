import BackgroundTasks
import Foundation
import SecondBrainKit
import UIKit
import UserNotifications

/// Two ways notifications arrive:
/// - Apple push (when the app is signed with a push-enabled profile and the brain has an APNs key):
///   the brain sends each one through Apple the moment it happens. Then the app never posts copies.
/// - Otherwise, a fallback: the app reads the brain's notification feed on background refresh and posts
///   only recent ones (never a pile of stale ones when you open the app).
/// Focus timers are scheduled on the phone itself, so they always fire on time.
final class Notifier: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = Notifier()
    static let refreshTask = "PolarReality.SecondBrain.refresh"
    private let lastKey = "notifications.lastId"
    private let tokenKey = "apns.token"
    private let activeKey = "apns.active"
    /// Why Apple push isn't available (e.g. the build isn't signed with push), for Server & notifications.
    private(set) var pushProblem: String?
    /// Set by the app: what to do when a notification is tapped.
    var onOpen: (@MainActor (String) -> Void)?

    private var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    func setUp() {
        center.delegate = self
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTask, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            self.handle(task)
        }
    }

    func requestPermission() async -> Bool {
        let ok = (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) ?? false
        if ok { await registerForPush() }
        return ok
    }

    // MARK: Apple push

    /// Asks iOS for a device token (only works when the app is signed with the push entitlement).
    @MainActor
    func registerForPush() async {
        let s = await status()
        guard s == .authorized || s == .provisional else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// True once the brain has this phone's token and can send through Apple: no local copies then.
    var nativePush: Bool { UserDefaults.standard.bool(forKey: activeKey) }
    var deviceToken: String? { UserDefaults.standard.string(forKey: tokenKey) }

    func didRegister(_ token: Data) {
        let hex = token.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(hex, forKey: tokenKey)
        pushProblem = nil
        Task { await sendToken() }
    }

    func didFail(_ error: Error) {
        let t = error.localizedDescription
        pushProblem = t.contains("aps-environment")
            ? "This copy of the app isn't signed with push. Sign it with a profile whose App ID has Push Notifications on."
            : t
        UserDefaults.standard.set(false, forKey: activeKey)
    }

    /// Hands the token to the brain. Push counts as on only when the brain also has an APNs key.
    func sendToken() async {
        guard let token = deviceToken, let cfg = Store.load() else { return }
        let api = BrainAPI(config: cfg)
        do {
            _ = try await api.registerAPNs(token: token, bundleId: Bundle.main.bundleIdentifier ?? "",
                                           env: Self.apnsEnvironment, name: await MainActor.run { UIDevice.current.name })
            let info = try await api.info()
            UserDefaults.standard.set(info.apns ?? false, forKey: activeKey)
        } catch {
            UserDefaults.standard.set(false, forKey: activeKey)
        }
    }

    /// "sandbox" for development-signed builds, else "production" (read from the embedded profile).
    static let apnsEnvironment: String = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1),
              let start = text.range(of: "<?xml"), let end = text.range(of: "</plist>") else { return "production" }
        let xml = Data(text[start.lowerBound..<end.upperBound].utf8)
        guard let plist = try? PropertyListSerialization.propertyList(from: xml, format: nil) as? [String: Any],
              let ent = plist["Entitlements"] as? [String: Any],
              let env = ent["aps-environment"] as? String else { return "production" }
        return env == "development" ? "sandbox" : "production"
    }()

    func status() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func setBadge(_ n: Int) {
        center.setBadgeCount(n) { _ in }
    }

    // MARK: background refresh

    func schedule() {
        let r = BGAppRefreshTaskRequest(identifier: Self.refreshTask)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(r)
    }

    private func handle(_ task: BGAppRefreshTask) {
        schedule()
        let work = Task {
            await self.poll(foreground: false)
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = { work.cancel() }
    }

    /// Catches up on the brain's notification feed. With Apple push on, it only updates the badge (Apple
    /// already delivered them). Without it, it posts only fresh ones: when you open the app, anything older
    /// than 10 minutes is already on screen, so it's skipped; in the background, the last 3 hours, at most
    /// three, then one "and N more". The first run only remembers where the feed is.
    @discardableResult
    func poll(foreground: Bool = true) async -> Int {
        guard let cfg = Store.load() else { return 0 }
        let api = BrainAPI(config: cfg)
        let defaults = UserDefaults.standard
        let last = defaults.object(forKey: lastKey) as? Int
        guard let feed = try? await api.notifications(after: last ?? 0) else { return 0 }
        defaults.set(feed.lastId, forKey: lastKey)
        setBadge(feed.badge)
        guard last != nil, !nativePush else { return 0 }
        let maxAge: TimeInterval = foreground ? 10 * 60 : 3 * 3600
        let fresh = feed.items.filter { n in
            guard n.kind != "focus", n.kind != "test" else { return false }  // focus timers fire locally
            guard let at = BrainDate.parse(n.at) else { return false }
            return Date().timeIntervalSince(at) < maxAge
        }
        let shownItems = fresh.suffix(3)
        for n in shownItems {
            let c = UNMutableNotificationContent()
            c.title = n.title ?? "Second Brain"
            c.body = n.body ?? ""
            c.sound = .default
            c.badge = NSNumber(value: feed.badge)
            c.userInfo = ["url": n.url ?? "/"]
            c.threadIdentifier = n.kind
            try? await center.add(UNNotificationRequest(identifier: "feed-\(n.id)", content: c, trigger: nil))
        }
        let rest = fresh.count - shownItems.count
        if rest > 0 {
            let c = UNMutableNotificationContent()
            c.title = "Second Brain"
            c.body = "And \(rest) more update\(rest == 1 ? "" : "s") — open the app to see them."
            c.userInfo = ["url": "/"]
            c.threadIdentifier = "more"
            try? await center.add(UNNotificationRequest(identifier: "feed-more-\(feed.lastId)", content: c, trigger: nil))
        }
        return fresh.count
    }

    // MARK: focus timer

    func scheduleFocus(itemId: String, title: String, minutes: Int, endsAt: Date) {
        cancelFocus()
        let c = UNMutableNotificationContent()
        c.title = "⏰ \(minutes) minutes — nice work"
        c.body = "“\(title)”. Done, or keep going?"
        c.sound = .default
        c.interruptionLevel = .timeSensitive
        c.userInfo = ["url": "/?focus=\(itemId)"]
        let secs = max(1, endsAt.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: secs, repeats: false)
        center.add(UNNotificationRequest(identifier: "focus", content: c, trigger: trigger))
    }

    func cancelFocus() {
        center.removePendingNotificationRequests(withIdentifiers: ["focus"])
    }

    func test() {
        let c = UNMutableNotificationContent()
        c.title = "Second Brain"
        c.body = "Notifications work. 🎉"
        c.sound = .default
        center.add(UNNotificationRequest(identifier: "test-\(UUID())", content: c,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)))
    }

    // MARK: delegate

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let url = response.notification.request.content.userInfo["url"] as? String ?? "/"
        Task { @MainActor in self.onOpen?(url) }
        completionHandler()
    }
}
