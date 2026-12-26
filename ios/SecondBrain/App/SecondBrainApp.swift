import SecondBrainKit
import SwiftUI

/// Only for Apple push: iOS hands the device token to the app delegate.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Notifier.shared.didRegister(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Notifier.shared.didFail(error)
    }
}

@main
struct SecondBrainApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var app = AppModel()
    @AppStorage("appearance") private var appearance = "system"
    @Environment(\.scenePhase) private var phase

    init() {
        Notifier.shared.setUp()
    }

    /// Settings → Appearance: follow iOS, or always light / always dark.
    private var scheme: ColorScheme? {
        if ProcessInfo.processInfo.arguments.contains("-SecondBrainDark") { return .dark }
        switch appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .tint(.blue)
                .preferredColorScheme(scheme)
                .onChange(of: appearance) { _, _ in Store.savePreferences() }
                .onOpenURL { app.open(link: $0.absoluteString) }
                .task {
                    Notifier.shared.onOpen = { [app] link in app.open(link: link) }
                }
                // The Control Center / Lock Screen control ran its intent in this process.
                .onReceive(NotificationCenter.default.publisher(for: CaptureRouter.requested)) { _ in
                    if let dictate = CaptureRouter.take(), app.isConnected { app.startCapture(dictate: dictate) }
                    if CaptureRouter.takeAsk(), app.isConnected { app.showAsk = true }
                }
        }
        .commands { BrainCommands(app: app) }
        .onChange(of: phase) { _, now in
            switch now {
            case .active:
                if let dictate = CaptureRouter.take(), app.isConnected { app.startCapture(dictate: dictate) }
                if CaptureRouter.takeAsk(), app.isConnected { app.showAsk = true }
                app.changed()
                app.startLive()
                Task {
                    await Notifier.shared.registerForPush()   // refreshes the token (it can change)
                    await Notifier.shared.poll(foreground: true)
                }
            case .background:
                app.stopLive()
                Notifier.shared.schedule()
            default:
                break
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Group {
            if app.isConnected {
                MainTabs()
            } else {
                ConnectView()
            }
        }
        .overlay(alignment: .top) { ToastView() }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var portrait = true

    private var wide: Bool { sizeClass == .regular }
    /// iPad in portrait (tabs along the top, no sidebar with its own Capture): a floating glass +.
    /// On iPhone the + sits beside the tab capsule in the bottom bar.
    private var floatingCapture: Bool { wide && portrait }
    @State private var keyboardUp = false

    private var selection: Binding<AppTab> {
        Binding(get: { app.tab }, set: { app.tab = $0 })
    }

    private func sizeChanged(_ w: Bool) {
        app.wide = w
        if !w && app.tab == .review { app.tab = .home; app.showReview = true }
        if !w { app.inspect = nil }
    }

    /// iPhone (and a narrow iPad window): the four screens with our own bottom bar — the tabs in a compact
    /// glass capsule and the + as a separate round button beside it. The system tab bar can only detach a
    /// button that is itself a tab, which would make Capture a page instead of a sheet. The screens still
    /// live in a TabView (its own bar hidden), so only the one in front is on screen and read by VoiceOver.
    private var phone: some View {
        TabView(selection: Binding(get: { shownTab }, set: { app.tab = $0 })) {
            Tab("Today", systemImage: "calendar.day.timeline.left", value: AppTab.home) { phonePage(.home) }
            Tab("People", systemImage: "person.2", value: AppTab.people) { phonePage(.people) }
            Tab("Lists", systemImage: "square.grid.2x2", value: AppTab.lists) { phonePage(.lists) }
            Tab("Settings", systemImage: "gearshape", value: AppTab.more) { phonePage(.more) }
        }
        // Every screen leaves this much room at the bottom for the bar (see `underPhoneBar`).
        .environment(\.phoneBarInset, keyboardUp ? 0 : PhoneBar.height)
        .overlay(alignment: .bottom) {
            if !keyboardUp { PhoneBar(selected: shownTab) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardUp = false
        }
    }

    private func phonePage(_ tab: AppTab) -> some View {
        phoneScreen(tab).toolbarVisibility(.hidden, for: .tabBar)
    }

    /// The iPhone screen for the selected tab (Review is an iPad sidebar page: Today stands in).
    private var shownTab: AppTab {
        PhoneBar.tabs.contains { $0.tab == app.tab } ? app.tab : .home
    }

    @ViewBuilder
    private func phoneScreen(_ tab: AppTab) -> some View {
        switch tab {
        case .people:
            SplitTab(tab: .people) { PeopleView() } placeholder: { PeoplePlaceholder() }
        case .lists:
            SplitTab(tab: .lists) { ListsView() } placeholder: {
                ContentUnavailableView("Pick a list", systemImage: "square.grid.2x2")
            }
        case .more:
            NavigationStack(path: app.path(.more)) { SettingsView().withRoutes() }
        default:
            NavigationStack(path: app.path(.home)) { TimelineHome().withRoutes() }
        }
    }

    /// iPad: a sidebar in landscape, tabs along the top in portrait.
    private var tabs: some View {
        TabView(selection: selection) {
            Tab("Today", systemImage: "calendar.day.timeline.left", value: AppTab.home) {
                NavigationStack(path: app.path(.home)) {
                    TimelineHome().withRoutes()
                }
            }
            Tab("People", systemImage: "person.2", value: AppTab.people) {
                SplitTab(tab: .people) { PeopleView() } placeholder: { PeoplePlaceholder() }
            }
            Tab("Lists", systemImage: "square.grid.2x2", value: AppTab.lists) {
                SplitTab(tab: .lists) { ListsView() } placeholder: {
                    ContentUnavailableView("Pick a list", systemImage: "square.grid.2x2")
                }
            }
            // iPad sidebar only. On iPhone, review lives in Settings (and the card on Today) — a fifth tab
            // would turn the tab bar's last slot into "More".
            if wide {
                Tab("Review", systemImage: "tray", value: AppTab.review) {
                    ReviewSheet(inTab: true)
                }
                .badge(app.info?.reviewCount ?? 0)
                .tabPlacement(.sidebarOnly)
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.more) {
                NavigationStack(path: app.path(.more)) {
                    SettingsView().withRoutes()
                }
            }
            .badge(wide ? 0 : (app.info?.reviewCount ?? 0) + (app.info?.learned?.count ?? 0))
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabViewSidebarHeader { SidebarHeader() }
        .tabViewSidebarFooter { SidebarShortcuts() }
        .tabViewSidebarBottomBar { SidebarActions() }
        .overlay(alignment: .bottomTrailing) {
            if floatingCapture && app.tab != .more {   // nothing to capture on Settings; the + only covered rows
                CaptureButton()
                    .padding(.trailing, 20)
                    .padding(.bottom, 24)
            }
        }
    }

    var body: some View {
        @Bindable var app = app
        Group {
            if wide { tabs } else { phone }
        }
        .onGeometryChange(for: Bool.self) { $0.size.height >= $0.size.width } action: { portrait = $0 }
        .dropDestination(for: String.self) { texts, _ in app.captureDropped(texts) }
        .onChange(of: wide, initial: true) { _, w in sizeChanged(w) }
        .sheet(isPresented: $app.showAsk) { AskView() }
        .sheet(isPresented: $app.showLearned) { LearnedSheet() }
        .sheet(item: $app.planSheet, onDismiss: { app.changed() }) { k in
            switch k {
            case .plan: PlanTodaySheet()
            case .wrapup: WrapUpSheet()
            }
        }
        .sheet(isPresented: $app.showReview, onDismiss: { app.changed() }) {
            // Full height: the card deck (hint, card, Skip/Add) doesn't fit in a half sheet.
            ReviewSheet()
                .presentationDetents([.large])
        }
        .sheet(isPresented: $app.showCapture) {
            CaptureSheet()
                .presentationDetents([.medium, .large])
        }
        .fullScreenCover(item: Binding(get: { app.focusItem.map(FocusID.init) },
                                       set: { app.focusItem = $0?.id })) { f in
            FocusView(itemId: f.id)
        }
    }
}

private struct PeoplePlaceholder: View {
    var body: some View {
        ContentUnavailableView("Pick Someone", systemImage: "person.2")
    }
}

/// iPhone's bottom bar: the tabs in a compact Liquid Glass capsule, and the + as its own round button.
private struct PhoneBar: View {
    @Environment(AppModel.self) private var app
    let selected: AppTab

    struct Item: Identifiable {
        let tab: AppTab
        let title: String
        let symbol: String
        var id: AppTab { tab }
    }

    static let tabs = [
        Item(tab: .home, title: "Today", symbol: "calendar.day.timeline.left"),
        Item(tab: .people, title: "People", symbol: "person.2.fill"),
        Item(tab: .lists, title: "Lists", symbol: "square.grid.2x2.fill"),
        Item(tab: .more, title: "Settings", symbol: "gearshape.fill"),
    ]
    /// The room screens leave for the bar.
    static let height: CGFloat = 60

    private var waiting: Int { (app.info?.reviewCount ?? 0) + (app.info?.learned?.count ?? 0) }

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 2) {
                ForEach(shown) { t in
                    Button { tap(t.tab) } label: {
                        Image(systemName: t.symbol)
                            .font(.system(size: 21, weight: .medium))
                            .foregroundStyle(selected == t.tab ? Color.accentColor : Color.primary)
                            .frame(width: collapsed ? 44 : 58, height: 44)
                            .background(selected == t.tab && !collapsed ? Color.primary.opacity(0.1) : Color.clear,
                                        in: .capsule)
                            .overlay(alignment: .topTrailing) {
                                if t.tab == .more && waiting > 0 {
                                    Text("\(waiting)")
                                        .font(.caption2.weight(.bold)).foregroundStyle(.white)
                                        .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                                        .background(Color.red, in: .capsule)
                                        .offset(x: -6, y: 2)
                                }
                            }
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t.title)
                    .accessibilityHint(collapsed ? "Shows all tabs" : "")
                    .accessibilityIdentifier(collapsed ? "tab-bar-collapsed" : "tab-\(t.title)")
                    .accessibilityAddTraits(selected == t.tab ? [.isSelected] : [])
                }
            }
            .padding(6)
            .glassEffect(.regular, in: .capsule)
            Spacer(minLength: 0)
            CaptureButton()
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 2)
        // What scrolls under the bar fades into the page's own background (black in Dark Mode), so no
        // text shows through the glass and nothing lighter sits at the bottom of the screen.
        .background(alignment: .bottom) {
            LinearGradient(stops: [.init(color: Self.page.opacity(0), location: 0),
                                   .init(color: Self.page, location: 0.45),
                                   .init(color: Self.page, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 110)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
        .onChange(of: selected) { app.barReset() }
    }

    /// The background every tab's screens sit on.
    private static let page = Color(.systemGroupedBackground)

    private var collapsed: Bool { app.barCollapsed }
    /// Scrolled down: only the tab you're on, like the system tab bar. Tap it for the rest.
    private var shown: [Item] { collapsed ? Self.tabs.filter { $0.tab == selected } : Self.tabs }

    /// Tapping the tab you're on goes back to its first screen, like the system tab bar.
    private func tap(_ tab: AppTab) {
        if collapsed { app.setBarCollapsed(false); return }
        if selected == tab { app.paths[tab] = [] } else { app.tab = tab }
    }
}

/// The round + (press and hold to start talking): the same clear glass as the bars.
private struct CaptureButton: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Button { app.startCapture(dictate: false) } label: {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 56, height: 56)
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in app.startCapture(dictate: true) })
        .accessibilityLabel("Capture")
        .accessibilityHint("Press and hold to talk")
        .accessibilityIdentifier("capture-button")
    }
}

struct FocusID: Identifiable {
    let id: String
}

extension View {
    /// Every tab can push every screen.
    func withRoutes() -> some View {
        navigationDestination(for: Route.self) { route in
            Group {
            switch route {
            case .event(let id): EventView(eventId: id)
            case .person(let key): PersonView(key: key)
            case .today: PlanHubView()
            case .weekly: WeeklyView()
            case .activity(let status): ActivityView(initialStatus: status)
            case .status: StatusView()
            case .settings: SettingsView()
            case .server: ServerView()
            case .list(let key): ListDetailView(key: key)
            case .hub(let name): SettingsHubView(hub: name)
            }
            }
            .underPhoneBar()
        }
        .underPhoneBar()
    }
}

extension View {
    /// For a screen inside a tab: on iPhone it leaves room at the bottom for our own bar (`PhoneBar`) and
    /// keeps the system tab bar hidden. Pages opened by a route get it from `withRoutes`; a page pushed by
    /// a plain NavigationLink has to ask for it.
    func underPhoneBar() -> some View { modifier(UnderPhoneBar()) }
}

private struct UnderPhoneBar: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.phoneBarInset) private var inset

    func body(content: Content) -> some View {
        content
            // Lists scroll clear of the bar; their backgrounds still run under it.
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: inset) }
            .toolbarVisibility(app.wide ? .automatic : .hidden, for: .tabBar)
            // How far this screen is scrolled, kept within what it can scroll (no bounce at either end).
            .onScrollGeometryChange(for: CGFloat.self) { g in
                let most = g.contentSize.height + g.contentInsets.top + g.contentInsets.bottom - g.containerSize.height
                return min(max(g.contentOffset.y + g.contentInsets.top, 0), max(most, 0))
            } action: { _, y in
                app.barScrolled(to: y)
            }
            .onAppear { app.barReset() }
    }
}

private struct PhoneBarInsetKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// The room iPhone's bottom bar takes (0 on iPad, and while the keyboard is up).
    var phoneBarInset: CGFloat {
        get { self[PhoneBarInsetKey.self] }
        set { self[PhoneBarInsetKey.self] = newValue }
    }
}
