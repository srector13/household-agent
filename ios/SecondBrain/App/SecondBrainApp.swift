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
    /// On iPhone the + is docked at the end of the tab bar instead.
    private var floatingCapture: Bool { wide && portrait }
    /// The tab you were on before the docked +, to go back to after Cancel or Add.
    @State private var beforeCapture: AppTab = .home

    private var selection: Binding<AppTab> {
        Binding(get: { app.tab }, set: { new in
            if new == .capture, app.tab != .capture { beforeCapture = app.tab }
            app.tab = new
        })
    }

    private func sizeChanged(_ w: Bool) {
        app.wide = w
        if w && app.tab == .capture { app.tab = beforeCapture }   // the docked + is iPhone-only
        if !w && app.tab == .review { app.tab = .home; app.showReview = true }
        if !w { app.inspect = nil }
    }

    /// iPhone: a tab bar. iPad: a sidebar in landscape, tabs along the top in portrait, and the
    /// iPhone layout again in a narrow Split View / Stage Manager window.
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
            // iPhone: the round + docked beside the tab bar, where other apps put Search. iOS treats that
            // spot as a tab, so Capture is its page (a sheet here would sit on an empty screen).
            if !wide {
                Tab("Capture", systemImage: "plus", value: AppTab.capture, role: .search) {
                    CaptureSheet(onClose: { app.tab = beforeCapture })
                }
            }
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
        .onGeometryChange(for: Bool.self) { $0.size.height >= $0.size.width } action: { portrait = $0 }
    }

    var body: some View {
        @Bindable var app = app
        tabs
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

/// iPad portrait's floating + (press and hold to start talking): the same clear glass as the bars.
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
            }
        }
    }
}
