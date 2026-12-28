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
                    if let link = CaptureRouter.takeLink(), app.isConnected { app.open(link: link.absoluteString) }
                }
        }
        .commands { BrainCommands(app: app) }
        .onChange(of: phase) { _, now in
            switch now {
            case .active:
                if let dictate = CaptureRouter.take(), app.isConnected { app.startCapture(dictate: dictate) }
                if CaptureRouter.takeAsk(), app.isConnected { app.showAsk = true }
                if let link = CaptureRouter.takeLink(), app.isConnected { app.open(link: link.absoluteString) }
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
        // What an action says ("Done", "Moved to Tomorrow") sits just above the bar. An error stays at
        // the top, where a half sheet cannot cover it.
        .overlay(alignment: .top) { ToastView(errors: true) }
        .overlay(alignment: .bottom) { ToastView(errors: false).padding(.bottom, toastLift) }
    }

    /// 8 pt above iPhone's bar; where there is no bar, 8 pt above the bottom safe area.
    private var toastLift: CGFloat {
        app.isConnected && !app.wide ? PhoneBar.glassHeight + PhoneBar.lift + 8 : 8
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
    /// Nothing to capture on Settings; the + only covered rows.
    private var showsFloatingCapture: Bool { floatingCapture && app.tab != .more }
    private static let floatingLift: CGFloat = 24
    /// The floating +, its lift and 10 pt of air.
    private static let floatingClearance: CGFloat = PhoneBar.glassHeight + floatingLift + 10
    @State private var keyboardUp = false

    private var selection: Binding<AppTab> {
        Binding(get: { app.tab }, set: { app.tab = $0 })
    }

    private func sizeChanged(_ w: Bool) {
        app.wide = w
        if !w && app.tab == .review { app.tab = .home; app.showReview = true }
        if !w {
            app.inspect = nil
            for (t, route) in app.autoPicked where app.paths[t] == [route] { app.paths[t] = [] }
        }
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
        // Every screen ends this far above the bottom safe area (see `underPhoneBar`).
        .environment(\.phoneBarInset, keyboardUp ? 0 : PhoneBar.clearance)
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
                ListsPlaceholder()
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
                    ListsPlaceholder()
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
        // The last row of a screen can be scrolled clear of the floating +.
        .environment(\.phoneBarInset, showsFloatingCapture ? Self.floatingClearance : 0)
        .overlay(alignment: .bottomTrailing) {
            if showsFloatingCapture {
                CaptureButton()
                    .padding(.trailing, 20)
                    .padding(.bottom, Self.floatingLift)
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
/// Nothing is drawn behind either shape: the page scrolls beneath the glass and shows between them.
private struct PhoneBar: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let selected: AppTab
    /// Under 360 pt across the slots narrow, so the capsule, a gap and the + still fit.
    @State private var narrow = false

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
    /// The glass is this tall and floats `lift` above the bottom safe area.
    static let glassHeight: CGFloat = 56
    static let lift: CGFloat = 2
    /// How far above the safe area a screen's last row stops: the glass, its lift and 10 pt of air.
    static let clearance: CGFloat = glassHeight + lift + 10

    private var waiting: Int { (app.info?.reviewCount ?? 0) + (app.info?.learned?.count ?? 0) }

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 0) {
                HStack(spacing: 2) {
                    ForEach(shown) { t in slot(t) }
                }
                .padding(6)
                .barGlass()
                // Reduce Motion: the two states cross-fade instead of the capsule changing shape.
                .id(reduceMotion && collapsed)
                .transition(.opacity)
                Spacer(minLength: 12)
                CaptureButton()
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, Self.lift)
        .onGeometryChange(for: Bool.self) { $0.size.width < 360 } action: { narrow = $0 }
        .onChange(of: selected) { app.barReset() }
    }

    private func slot(_ t: Item) -> some View {
        let on = selected == t.tab
        return Button { tap(t.tab) } label: {
            Image(systemName: t.symbol)
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(on ? Color.accentColor : Color.primary)
                .frame(width: collapsed ? 44 : (narrow ? 48 : 58), height: 44)
                .background(on && !collapsed ? Color.primary.opacity(scheme == .dark ? 0.14 : 0.1) : Color.clear,
                            in: .capsule)
                .overlay(alignment: .topTrailing) {
                    if t.tab == .more && waiting > 0 { badge }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.title)
        .accessibilityHint(collapsed ? "Shows all tabs" : "")
        .accessibilityIdentifier(collapsed ? "tab-bar-collapsed" : "tab-\(t.title)")
        .accessibilityAddTraits(on ? [.isSelected] : [])
        // The icons carry no words: touch and hold shows the name at large text sizes.
        .accessibilityShowsLargeContentViewer { Label(t.title, systemImage: t.symbol) }
    }

    /// What is waiting in Settings: the shared count badge in the one red.
    private var badge: some View {
        CountBadge(waiting, kind: .red).offset(x: -5, y: 1)
    }

    private var collapsed: Bool { app.barCollapsed }
    /// Scrolled down: only the tab you're on, like the system tab bar. Tap it for the rest.
    private var shown: [Item] { collapsed ? Self.tabs.filter { $0.tab == selected } : Self.tabs }

    /// Tapping the tab you're on goes back to its first screen, like the system tab bar; already there,
    /// it asks that screen for its top.
    private func tap(_ tab: AppTab) {
        if collapsed { app.setBarCollapsed(false); return }
        guard selected == tab else { app.tab = tab; return }
        if (app.paths[tab] ?? []).isEmpty { app.barAskedForTop() } else { app.paths[tab] = [] }
    }
}

private extension View {
    /// The bar's glass. Reduce Transparency makes it opaque in the surface colour (still with nothing
    /// behind it); Increase Contrast outlines it.
    func barGlass(interactive: Bool = false) -> some View { modifier(BarGlass(interactive: interactive)) }
}

private struct BarGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    let interactive: Bool

    func body(content: Content) -> some View {
        Group {
            if opaque {
                content.background(Color(.secondarySystemGroupedBackground), in: .capsule)
            } else {
                content.glassEffect(.regular.interactive(interactive), in: .capsule)
            }
        }
        .overlay {
            if contrast == .increased {
                Capsule().strokeBorder(Color(.separator), lineWidth: 1).allowsHitTesting(false)
            }
        }
    }
}

/// The round + (press and hold to start talking): the same glass as the tab capsule.
private struct CaptureButton: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Button { app.startCapture(dictate: false) } label: {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: PhoneBar.glassHeight, height: PhoneBar.glassHeight)
                .barGlass(interactive: true)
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

/// The screen a route stands for.
struct RoutePage: View {
    let route: Route

    var body: some View {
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
}

extension View {
    /// Every tab can push every screen.
    func withRoutes() -> some View {
        navigationDestination(for: Route.self) { route in
            RoutePage(route: route).underPhoneBar()
        }
        .underPhoneBar()
    }
}

extension View {
    /// For a screen inside a tab: on iPhone it ends 68 pt above the bottom safe area, so its last row
    /// clears our own bar (`PhoneBar`), and keeps the system tab bar hidden. This is the only place that
    /// room is made: no screen adds a spacer of its own. Pages opened by a route get it from `withRoutes`;
    /// a page pushed by a plain NavigationLink has to ask for it.
    func underPhoneBar() -> some View { modifier(UnderPhoneBar()) }
}

private struct UnderPhoneBar: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.phoneBarInset) private var inset

    func body(content: Content) -> some View {
        content
            // Clear room at the end of every screen: rows are drawn, and seen, beneath the glass, and the
            // last one can always be scrolled above it. An inset (not content margins) so screens that
            // don't scroll are lifted too.
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: inset) }
            // No system fade at the bottom either, under the bar or under iPad's floating +; the top
            // keeps its own.
            .scrollEdgeEffectHidden(!app.wide || inset > 0, for: .bottom)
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
    /// The room a screen leaves at its end for what floats over it: iPhone's bottom bar (0 while the
    /// keyboard is up), or iPad's + in portrait.
    var phoneBarInset: CGFloat {
        get { self[PhoneBarInsetKey.self] }
        set { self[PhoneBarInsetKey.self] = newValue }
    }
}
