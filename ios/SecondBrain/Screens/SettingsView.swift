import SecondBrainKit
import SwiftUI
import UserNotifications

/// Holds the brain's settings while you edit them; every change is saved right away (like iOS Settings).
@MainActor
@Observable
final class SettingsStore {
    var values: [String: JSONValue]
    var sources: [String: String]
    var saving = false
    @ObservationIgnored weak var app: AppModel?

    init(_ s: SettingsSnapshot, app: AppModel) {
        values = s.values
        sources = s.sources
        self.app = app
    }

    subscript(path: String) -> JSONValue { values[path] ?? .null }

    func string(_ p: String) -> String { values[p]?.string ?? "" }
    func bool(_ p: String) -> Bool { values[p]?.bool ?? false }
    func int(_ p: String) -> Int { values[p]?.int ?? 0 }
    func double(_ p: String) -> Double { values[p]?.double ?? 0 }
    func isFromFile(_ p: String) -> Bool { sources[p] == "file" || sources[p] == "env" }

    /// Saves one setting. On failure the old value comes back and the reason is shown.
    func set(_ path: String, _ value: JSONValue) {
        let old = values[path]
        values[path] = value
        Task { await save(.nested(path, value), revert: { self.values[path] = old }) }
    }

    /// Re-reads everything (after a change made through another endpoint).
    func reload() async {
        guard let v = try? await app?.api?.settings() else { return }
        values = v.values
        sources = v.sources
    }

    func save(_ patch: JSONValue, revert: (() -> Void)? = nil) async {
        guard let api = app?.api else { return }
        saving = true
        defer { saving = false }
        do {
            let v = try await api.patchSettings(patch)
            values = v.values
            sources = v.sources
            app?.show("Saved")
            app?.changed()
        } catch {
            revert?()
            app?.show(error.localizedDescription, error: true)
        }
    }
}

/// The Settings tab: you at the top, then everything grouped by what it's about.
struct SettingsView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Loader({ try await $0.settings() }) { s in SettingsRoot(store: SettingsStore(s, app: app), heroGone: $heroGone) }
            .navigationTitle("Settings")
            // The page says its own name at 48 pt; the bar takes it over once that has scrolled away.
            .toolbarTitleDisplayMode(.inline)
            .toolbar(removing: app.wide ? .title : nil)
            .toolbar {
                if !app.wide {
                    ToolbarItem(placement: .principal) { HeroBarTitle(title: "Settings", shown: heroGone) }
                }
            }
            .ambientGround(.neutral)
    }

    /// True while no 48 pt "Settings" is on screen: scrolled away, or still loading.
    @State private var heroGone = true
}

private struct SettingsRoot: View {
    @Environment(AppModel.self) private var app
    @AppStorage("appearance") private var appearance = "system"
    @State var store: SettingsStore
    @Binding var heroGone: Bool

    var body: some View {
        List {
            Section {
                HeroHeader(title: "Settings")
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .listSectionSpacing(Space.m)

            // What's waiting for a yes or no — the same swipe cards as on Today. Only shown when there's something.
            // It is the page's one bright panel.
            let review = app.info?.reviewCount ?? 0, learned = app.info?.learned?.count ?? 0
            if review + learned > 0 {
                Section {
                    if review > 0 {
                        waiting("To Review", "tray.fill", .orange, review, id: "settings-review") { app.openReview() }
                    }
                    if learned > 0 {
                        waiting("What I Learned", "brain.head.profile", .teal, learned, id: "settings-learned") { app.openLearned() }
                    }
                }
                .listRowBackground(Tone.focus)
            }

            Section { ProfileCard() }
                .listRowBackground(Tone.surface)

            rest
                .listRowBackground(Tone.surface)
        }
        .listStyle(.insetGrouped)
        .ambientList(.neutral)
        .heroGone($heroGone)
        .onAppear { heroGone = false }
        .onDisappear { heroGone = true }
    }

    @ViewBuilder private var rest: some View {
            Section {
                page("Notifications", "bell.badge.fill", .red) { NotificationsPage(store: store) }
                hub("Routines", "sun.horizon.fill", .orange, "routines")
                hub("What It Reads", "tray.and.arrow.down.fill", .green, "reads")
                hub("What It Makes", "checklist", .blue, "makes")
            }

            Section {
                Picker(selection: $appearance) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                } label: {
                    Label { Text("Appearance") } icon: { IconTile(symbol: "circle.lefthalf.filled", color: .slate, size: 29) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("appearance")
                NavigationLink { AppIconPage().underPhoneBar().ambientList(.neutral) } label: {
                    Label { Text("App Icon") } icon: { LogoMark(size: 29) }
                }
                NavigationLink { WidgetSetupView().underPhoneBar().ambientList(.neutral) } label: {
                    Label { Text("Widgets & Share") } icon: { IconTile(symbol: "square.and.arrow.up.fill", color: .blue, size: 29) }
                }
            }

            Section {
                page("Assistants & Glasses", "eyeglasses", .blue) { ConnectorPage(store: store) }
                page("App Updates", "arrow.down.app.fill", .green) { AppUpdatesPage(store: store) }
                hub("Advanced", "gearshape.2.fill", .gray, "advanced")
            } footer: {
                Text(versions)
            }
    }

    private var versions: String {
        let appV = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        return "Second Brain \(appV)" + (app.info.map { " · brain \($0.version)" } ?? "")
    }

    private func waiting(_ title: String, _ symbol: String, _ color: Color, _ n: Int, id: String,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                HStack {
                    Text(title).foregroundStyle(.primary)
                    Spacer()
                    Text("\(n)").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(color, in: .capsule)
                }
            } icon: { IconTile(symbol: symbol, color: color, size: 29) }
        }
        .tint(.primary)   // a row, not a blue link
        .accessibilityIdentifier(id)
    }
}

/// A settings row that opens a page: tile icon, title, chevron.
private func page<V: View>(_ title: String, _ symbol: String, _ color: Color, @ViewBuilder _ dest: @escaping () -> V) -> some View {
    NavigationLink {
        dest().navigationTitle(title).navigationBarTitleDisplayMode(.inline).underPhoneBar().ambientList(.neutral)
    } label: {
        Label { Text(title) } icon: { IconTile(symbol: symbol, color: color, size: 29) }
    }
}

/// A settings row that opens a menu page by route. The menus hold rows that open by route too
/// (Connection, Activity, Status, the Weekly Reset); a menu pushed any other way ends up on top of them.
private func hub(_ title: String, _ symbol: String, _ color: Color, _ name: String) -> some View {
    NavigationLink(value: Route.hub(name)) {
        Label { Text(title) } icon: { IconTile(symbol: symbol, color: color, size: 29) }
    }
}

// MARK: - Hubs

/// A Settings menu page, opened by route. Loads the settings itself, so it also works from a link.
struct SettingsHubView: View {
    @Environment(AppModel.self) private var app
    let hub: String

    var body: some View {
        Loader({ try await $0.settings() }) { s in HubHost(store: SettingsStore(s, app: app), hub: hub) }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .ambientList(.neutral)
    }

    private var title: String {
        switch hub {
        case "routines": return "Routines"
        case "reads": return "What It Reads"
        case "makes": return "What It Makes"
        default: return "Advanced"
        }
    }
}

private struct HubHost: View {
    @State var store: SettingsStore
    let hub: String

    var body: some View {
        switch hub {
        case "routines": RoutinesPage(store: store)
        case "reads": ReadsPage(store: store)
        case "makes": MakesPage(store: store)
        default: AdvancedPage(store: store)
        }
    }
}

/// Morning and evening nudges, the weekly reset and nightly learning on one page.
private struct RoutinesPage: View {
    @Environment(AppModel.self) private var app
    let store: SettingsStore
    private let days = [("mon", "Monday"), ("tue", "Tuesday"), ("wed", "Wednesday"), ("thu", "Thursday"),
                        ("fri", "Friday"), ("sat", "Saturday"), ("sun", "Sunday")]

    var body: some View {
        Form {
            Section("Every Day") {
                ToggleField(store: store, path: "daily.enabled", label: "Morning & Evening Nudges")
                TimeField(store: store, path: "daily.morning_time", label: "Plan My Day")
                TimeField(store: store, path: "daily.evening_time", label: "Wrap Up")
            }
            Section {
                Button { app.planSheet = .plan } label: { Label("Plan Today", systemImage: "sun.max") }
                Button { app.planSheet = .wrapup } label: { Label("Wrap Up Today", systemImage: "moon.stars") }
            }
            Section("Weekly Reset") {
                Picker("Day", selection: Binding(get: { store.string("daily.weekly_day") },
                                                 set: { store.set("daily.weekly_day", .string($0)) })) {
                    ForEach(days, id: \.0) { d in Text(d.1).tag(d.0) }
                }
                TimeField(store: store, path: "daily.weekly_time", label: "Time")
                NavigationLink(value: Route.weekly) { Label("Start the Weekly Reset", systemImage: "sparkles") }
            }
            Section {
                page("Nightly Learning", "brain.head.profile", .teal) { NightlyLearningPage(store: store) }
            }
        }
    }
}

/// Where it reads from: messages, mail, screenshots, missed calls.
private struct ReadsPage: View {
    let store: SettingsStore

    var body: some View {
        Form {
            Section {
                page("Messages", "message.fill", .green) { PeoplePage(store: store) }
                page("Mail", "envelope.fill", .blue) { MailPage(store: store) }
                page("Screenshots", "camera.viewfinder", .orange) { ScreenshotsPage(store: store) }
                page("Missed Calls", "phone.arrow.down.left.fill", .green) { CallsPage(store: store) }
            }
            Section {
                NavigationLink { RemovedPeoplePage().underPhoneBar() } label: {
                    Label { Text("Removed People") } icon: { IconTile(symbol: "person.crop.circle.badge.minus", color: .gray, size: 29) }
                }
                .accessibilityIdentifier("removed-people")
            }
        }
    }
}

/// What it does with what it reads: reminders, events, saved things, and what Today shows.
private struct MakesPage: View {
    let store: SettingsStore
    @State private var showSources = false

    var body: some View {
        Form {
            Section {
                page("Reminders & Calendar", "checklist", .red) { RulesPage(store: store) }
                page("Collections", "gift.fill", .orange) { CollectionsPage(store: store) }
            }
            Section {
                Button { showSources = true } label: {
                    Label { Text("Shown on Today").foregroundStyle(.primary) } icon: {
                        IconTile(symbol: "calendar.day.timeline.left", color: .blue, size: 29)
                    }
                }
                .tint(.primary)   // a row like the others, not a blue link
                .accessibilityIdentifier("more-sources")
                page("Weather", "cloud.sun.fill", .blue) { WeatherPage(store: store) }
            }
        }
        .sheet(isPresented: $showSources) { SourcesSheet() }
    }
}

/// The things you set once: where the brain is, which model it uses, push keys, and the logs.
private struct AdvancedPage: View {
    let store: SettingsStore

    var body: some View {
        Form {
            Section {
                NavigationLink(value: Route.server) {
                    Label { Text("Connection") } icon: { IconTile(symbol: "antenna.radiowaves.left.and.right", color: .blue, size: 29) }
                }
                page("Model", "sparkles", .teal) { ModelPage(store: store) }
                page("Fine-Tuning", "slider.horizontal.3", .orange) { FineTuningPage(store: store) }
            }
            Section {
                page("Apple Push", "app.badge.fill", .red) { ApplePushPage(store: store) }
                page("Discord & Alerts", "exclamationmark.bubble.fill", .gray) { AlertsPage(store: store) }
            }
            Section {
                NavigationLink(value: Route.activity(status: nil)) {
                    Label { Text("Activity") } icon: { IconTile(symbol: "list.bullet.rectangle", color: .cyan, size: 29) }
                }
                NavigationLink(value: Route.status) {
                    Label { Text("Status") } icon: { IconTile(symbol: "server.rack", color: .gray, size: 29) }
                }
            }
        }
    }
}

struct ToggleField: View {
    let store: SettingsStore
    let path: String
    let label: String
    var help: String?

    var body: some View {
        Toggle(isOn: Binding(get: { store.bool(path) }, set: { store.set(path, .bool($0)) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                if let help { Text(help).font(.footnote).foregroundStyle(.secondary) }
            }
        }
    }
}

private struct TextFieldRow: View {
    let store: SettingsStore
    let path: String
    let label: String
    var placeholder = ""
    var help: String?
    var keyboard: UIKeyboardType = .default
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            LabeledContent(label) {
                TextField(placeholder, text: $text)
                    .multilineTextAlignment(.trailing)
                    .keyboardType(keyboard)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focused)
                    .onSubmit(commit)
                    .onChange(of: focused) { _, f in if !f { commit() } }
            }
            if let help { Text(help).font(.footnote).foregroundStyle(.secondary) }
        }
        .onAppear { text = shown }
        // Changed somewhere else (a picker, another device): show it, unless you're typing here.
        .onChange(of: store[path]) { _, _ in if !focused { text = shown } }
    }

    private var shown: String { store[path].string ?? store[path].display.replacingOccurrences(of: "—", with: "") }

    private func commit() {
        let cur = store[path].string ?? ""
        guard text != cur else { return }
        store.set(path, .string(text))
    }
}

struct NumberField: View {
    let store: SettingsStore
    let path: String
    let label: String
    var decimal = false
    var help: String?
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label)
                Spacer()
                TextField("0", text: $text)
                    .keyboardType(decimal ? .decimalPad : .numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 110)
                    .focused($focused)
                    .onChange(of: focused) { _, f in if !f { commit() } }
            }
            if let help { Text(help).font(.footnote).foregroundStyle(.secondary) }
        }
        .onAppear { text = store[path].display == "—" ? "" : store[path].display }
    }

    private func commit() {
        guard let n = Double(text.replacingOccurrences(of: ",", with: ".")), n != store[path].double else { return }
        store.set(path, .number(decimal ? n : n.rounded()))
    }
}

struct TimeField: View {
    let store: SettingsStore
    let path: String
    let label: String

    var body: some View {
        DatePicker(label, selection: Binding(get: { date(store.string(path)) }, set: { store.set(path, .string(BrainDate.timeString($0))) }),
                   displayedComponents: .hourAndMinute)
    }

    private func date(_ hhmm: String) -> Date {
        let p = hhmm.split(separator: ":").compactMap { Int($0) }
        var c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        c.hour = p.first ?? 9
        c.minute = p.count > 1 ? p[1] : 0
        return Calendar.current.date(from: c) ?? Date()
    }
}

private struct SecretField: View {
    let store: SettingsStore
    let path: String
    let label: String
    var help: String?
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            LabeledContent(label) {
                SecureField(store[path].isNull ? "Not Set" : "Saved", text: $text)
                    .multilineTextAlignment(.trailing)
                    .onSubmit {
                        guard !text.isEmpty else { return }
                        store.set(path, .string(text))
                        text = ""
                    }
            }
            if let help { Text(help).font(.footnote).foregroundStyle(.secondary) }
        }
        .swipeActions {
            if !store[path].isNull { Button("Clear", role: .destructive) { store.set(path, .null) } }
        }
    }
}

private struct ListField: View {
    let store: SettingsStore
    let path: String
    let label: String
    var placeholder = "Add…"
    @State private var newValue = ""

    var items: [String] { store[path].array?.compactMap(\.string) ?? [] }

    var body: some View {
        Section(label) {
            ForEach(items, id: \.self) { v in Text(v).font(.body.monospaced()) }
                .onDelete { idx in
                    var a = items
                    a.remove(atOffsets: idx)
                    store.set(path, .array(a.map { .string($0) }))
                }
            HStack {
                TextField(placeholder, text: $newValue).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .onSubmit(add)
                Button("Add", action: add).disabled(newValue.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func add() {
        let v = newValue.trimmingCharacters(in: .whitespaces)
        guard !v.isEmpty else { return }
        store.set(path, .array((items + [v]).map { .string($0) }))
        newValue = ""
    }
}

// MARK: - Pages

private struct PeoplePage: View {
    let store: SettingsStore
    @State private var editing: EditEntry?

    struct EditEntry: Identifiable {
        let id = UUID()
        var index: Int?
        var entry: [String: JSONValue]
    }

    var entries: [[String: JSONValue]] { store["watch.imessage.allow"].array?.compactMap(\.object) ?? [] }

    var body: some View {
        Form {
            Section {
                ForEach(Array(entries.enumerated()), id: \.offset) { i, e in
                    Button { editing = EditEntry(index: i, entry: e) } label: {
                        HStack(spacing: 12) {
                            AvatarView(name: e["label"]?.string, size: 34, symbol: e["chat_id"]?.string != nil ? "person.3.fill" : nil)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(e["label"]?.string ?? "Unnamed").foregroundStyle(.primary)
                                    if e["is_me"]?.bool == true { Pill(text: "Me", color: .blue) }
                                    if e["enabled"]?.bool == false { Pill(text: "Paused") }
                                }
                                Text(e["handle"]?.string ?? (e["chat_id"]?.string != nil ? "Group chat" : "")).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete { idx in
                    var a = entries
                    a.remove(atOffsets: idx)
                    store.set("watch.imessage.allow", .array(a.map { .object($0) }))
                }
                Button { editing = EditEntry(index: nil, entry: ["enabled": true, "is_me": false]) } label: {
                    Label("Add Person or Group Chat", systemImage: "plus")
                }
            } header: {
                Text("Watched")
            } footer: {
                Text("Only these conversations are read.")
            }
            Section {
                ToggleField(store: store, path: "watch.imessage.allow_self_notes", label: "Read My Replies Too")
            }
        }
        .sheet(item: $editing) { e in
            EntrySheet(entry: e.entry) { new in
                var a = entries
                if let i = e.index { a[i] = new } else { a.append(new) }
                store.set("watch.imessage.allow", .array(a.map { .object($0) }))
            }
        }
    }
}

private struct EntrySheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var entry: [String: JSONValue]
    let onSave: ([String: JSONValue]) -> Void

    private func text(_ k: String) -> Binding<String> {
        Binding(get: { entry[k]?.string ?? "" }, set: { entry[k] = $0.isEmpty ? .null : .string($0) })
    }

    private func flag(_ k: String) -> Binding<Bool> {
        Binding(get: { entry[k]?.bool ?? false }, set: { entry[k] = .bool($0) })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: text("label"))
                    TextField("Phone or Email", text: text("handle"))
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section {
                    TextField("Group Chat ID", text: text("chat_id"))
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                } footer: {
                    Text("For a group chat, leave the phone empty.")
                }
                Section {
                    Toggle("Watching", isOn: flag("enabled"))
                    Toggle("This Is Me", isOn: flag("is_me"))
                }
            }
            .navigationTitle(entry["label"]?.string ?? "New Person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(entry); dismiss() }
                        .bold()
                        .disabled((entry["handle"]?.string ?? entry["chat_id"]?.string ?? "").isEmpty)
                }
            }
        }
    }
}

private struct NotificationsPage: View {
    let store: SettingsStore
    @State private var permission: UNAuthorizationStatus?

    var body: some View {
        Form {
            // Off for this iPhone or iPad: say so here, where you'd look first.
            if permission == .denied || permission == .notDetermined {
                Section {
                    Button(permission == .denied ? "Open iOS Settings" : "Turn On Notifications") {
                        if permission == .denied {
                            if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                        } else {
                            Task { _ = await Notifier.shared.requestPermission(); permission = await Notifier.shared.status() }
                        }
                    }
                } footer: {
                    Text("Notifications are off on this device.")
                }
            }
            Section {
                ToggleField(store: store, path: "push.enabled", label: "Notifications")
            }
            Section("Notify Me About") {
                ToggleField(store: store, path: "push.new_items", label: "New Reminders & Events")
                ToggleField(store: store, path: "push.daily", label: "Morning Plan & Evening Recap")
                ToggleField(store: store, path: "push.review", label: "Things to Review")
                ToggleField(store: store, path: "push.followups", label: "Follow-Ups That Are Due")
                ToggleField(store: store, path: "push.weekly", label: "Weekly Reset")
                ToggleField(store: store, path: "push.system", label: "Problems")
            }
            Section {
                Toggle("Quiet Hours", isOn: Binding(
                    get: { !store.string("push.quiet_start").isEmpty },
                    set: { on in
                        Task {
                            await store.save(.nested("push.quiet_start", .string(on ? "22:00" : ""))
                                .merged(with: .nested("push.quiet_end", .string(on ? "07:00" : ""))))
                        }
                    }))
                if !store.string("push.quiet_start").isEmpty {
                    TimeField(store: store, path: "push.quiet_start", label: "From")
                    TimeField(store: store, path: "push.quiet_end", label: "Until")
                }
            } footer: {
                Text("Problems still come through.")
            }
        }
        .task { permission = await Notifier.shared.status() }
    }
}

/// Advanced → Apple Push: the key the brain uses to send notifications to this app.
private struct ApplePushPage: View {
    let store: SettingsStore

    var body: some View {
        Form {
            Section {
                TextFieldRow(store: store, path: "push.apns_key_id", label: "Key ID")
                TextFieldRow(store: store, path: "push.apns_team_id", label: "Team ID")
                SecretField(store: store, path: "push.apns_key", label: "APNs Key (.p8)")
            } footer: {
                Text("An APNs key from your Apple Developer account. Paste the whole .p8 file.")
            }
        }
    }
}

private struct RulesPage: View {
    let store: SettingsStore

    var body: some View {
        Form {
            Section("Reminders") {
                TextFieldRow(store: store, path: "rules.reminder_list", label: "List")
                ToggleField(store: store, path: "rules.no_time_due_now", label: "No Time Means Now")
                TimeField(store: store, path: "rules.default_alert_time", label: "Default Reminder Time")
            }
            Section("Promises & Follow-Ups") {
                ToggleField(store: store, path: "rules.track_promises", label: "Track My Promises")
                TextFieldRow(store: store, path: "rules.waiting_list", label: "Waiting-On List")
                NumberField(store: store, path: "rules.waiting_default_days", label: "Follow Up After (Days)")
            }
            Section("Calendar") {
                TextFieldRow(store: store, path: "rules.calendars.default", label: "Calendar")
                NumberField(store: store, path: "rules.calendars.default_duration_min", label: "Default Length (Minutes)")
                NumberField(store: store, path: "rules.calendars.alert_minutes_before", label: "Alert Before (Minutes)")
            }
        }
    }
}

/// Advanced → Fine-Tuning: the knobs most people never touch.
private struct FineTuningPage: View {
    let store: SettingsStore

    var body: some View {
        Form {
            Section("Reminders") {
                ToggleField(store: store, path: "rules.create_missing_lists", label: "Create Missing Lists")
                ToggleField(store: store, path: "rules.person_tags", label: "File Under the Person")
                ToggleField(store: store, path: "rules.person_in_title", label: "Name in the Title")
                ToggleField(store: store, path: "rules.breakdown", label: "First Step for Big Tasks")
            }
            Section("Messages") {
                ToggleField(store: store, path: "rules.self_updates", label: "My Replies Update Items")
                NumberField(store: store, path: "rules.open_item_days", label: "Items Stay Linkable (Days)")
            }
            Section {
                NumberField(store: store, path: "rules.review_threshold", label: "Ask Me Below Confidence", decimal: true)
            } footer: {
                Text("0–1. Lower asks less often.")
            }
        }
    }
}

private struct CollectionsPage: View {
    let store: SettingsStore
    @State private var editing: EditCol?

    struct EditCol: Identifiable {
        let id = UUID()
        var index: Int?
        var c: [String: JSONValue]
    }

    var cols: [[String: JSONValue]] { store["collections"].array?.compactMap(\.object) ?? [] }

    var body: some View {
        Form {
            Section {
                ForEach(Array(cols.enumerated()), id: \.offset) { i, c in
                    HStack {
                        Button { editing = EditCol(index: i, c: c) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c["label"]?.string ?? c["key"]?.string ?? "?").foregroundStyle(.primary)
                                Text((c["list"]?.string ?? "") + (c["group_by_person"]?.bool == true ? " · By Person" : ""))
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Toggle("", isOn: Binding(get: { c["enabled"]?.bool ?? true }, set: { on in
                            var a = cols
                            a[i]["enabled"] = .bool(on)
                            store.set("collections", .array(a.map { .object($0) }))
                        }))
                        .labelsHidden()
                    }
                }
                Button { editing = EditCol(index: nil, c: ["enabled": true, "group_by_person": false]) } label: {
                    Label("Add Collection", systemImage: "plus")
                }
            }
        }
        .sheet(item: $editing) { e in
            CollectionSheet(c: e.c, isNew: e.index == nil) { new in
                var a = cols
                if let i = e.index { a[i] = new } else { a.append(new) }
                store.set("collections", .array(a.map { .object($0) }))
            }
        }
    }
}

private struct CollectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var c: [String: JSONValue]
    let isNew: Bool
    let onSave: ([String: JSONValue]) -> Void

    private func text(_ k: String) -> Binding<String> {
        Binding(get: { c[k]?.string ?? "" }, set: { c[k] = .string($0) })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if isNew {
                        TextField("Key", text: text("key")).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    TextField("Name", text: text("label"))
                    TextField("Reminders List", text: text("list"))
                }
                Section {
                    TextField("What Belongs Here", text: text("description"), axis: .vertical).lineLimit(3...8)
                } footer: {
                    Text("Your model reads this to decide what to save.")
                }
                Section {
                    Toggle("Group by Person", isOn: Binding(get: { c["group_by_person"]?.bool ?? false }, set: { c["group_by_person"] = .bool($0) }))
                    Toggle("On", isOn: Binding(get: { c["enabled"]?.bool ?? true }, set: { c["enabled"] = .bool($0) }))
                }
            }
            .navigationTitle(isNew ? "New Collection" : (c["label"]?.string ?? "Collection"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(c); dismiss() }.bold()
                        .disabled((c["key"]?.string ?? "").isEmpty || (c["label"]?.string ?? "").isEmpty)
                }
            }
        }
    }
}

private struct ModelPage: View {
    @Environment(AppModel.self) private var app
    let store: SettingsStore
    /// What the server offers, asked live (brain ≥ 0.27). nil while loading, or on an older brain.
    @State private var info: ModelSettings?
    @State private var loading = false
    @State private var unsupported = false
    @State private var saving = false

    var body: some View {
        Form {
            if let info {
                Section {
                    Picker("Model", selection: Binding(get: { info.model }, set: { m in change { try await $0.setModel(m) } })) {
                        ForEach(info.choices, id: \.self) { Text($0).tag($0) }
                    }
                    .accessibilityIdentifier("model-picker")
                    Picker("Thinking", selection: Binding(get: { info.thinking }, set: { t in change { try await $0.setModel(thinking: t) } })) {
                        ForEach(info.levels, id: \.self) { Text(ModelSettings.label($0)).tag($0) }
                    }
                    .accessibilityIdentifier("model-thinking")
                } footer: {
                    status(info)
                }
            } else if loading {
                Section { HStack(spacing: 10) { ProgressView(); Text("Checking…").foregroundStyle(.secondary) } }
            } else if unsupported {
                Section {
                    Text("Update the brain to pick a model from a list.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    ToggleField(store: store, path: "llm.disable_thinking", label: "Skip Thinking")
                }
            }
            Section {
                TextFieldRow(store: store, path: "llm.base_url", label: "Address", keyboard: .URL)
                TextFieldRow(store: store, path: "llm.model", label: "Model Name")
                SecretField(store: store, path: "llm.api_key", label: "API Key")
            } header: { Text("Server") }
            Section {
                NumberField(store: store, path: "llm.temperature", label: "Temperature", decimal: true)
                NumberField(store: store, path: "llm.timeout_s", label: "Timeout (Seconds)", decimal: true)
                NumberField(store: store, path: "llm.max_tokens", label: "Max Tokens")
            } header: { Text("Advanced") }
        }
        .disabled(saving)
        .task(id: store.string("llm.base_url") + store.string("llm.model")) { await load() }
        .refreshable { await load() }
    }

    @ViewBuilder
    private func status(_ i: ModelSettings) -> some View {
        if !i.reachable {
            Label("Can't reach the server: \(i.error ?? "no answer")", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        } else if i.modelFound == false {
            Label("The server doesn't have “\(i.model)”.", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        } else {
            Label("Connected · \(i.models.count) model\(i.models.count == 1 ? "" : "s")",
                  systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        }
    }

    private func load() async {
        guard let api = app.api else { return }
        loading = info == nil
        defer { loading = false }
        do {
            info = try await api.modelSettings()
            unsupported = false
        } catch {
            if info == nil { unsupported = true }   // an older brain has no /api/v1/llm
        }
    }

    private func change(_ call: @escaping (BrainAPI) async throws -> ModelSettings) {
        guard let api = app.api else { return }
        saving = true
        Task {
            defer { saving = false }
            do {
                info = try await call(api)
                await store.reload()
                app.show("Saved")
                app.changed()
            } catch {
                app.show(error.localizedDescription, error: true)
            }
        }
    }
}

/// Second Brain as an MCP connector: Meta's Muse (and your glasses), Claude or any assistant that takes a
/// custom connector can read your day, add things and ask (brain ≥ 0.30, docs/CONNECTOR.md).
private struct ConnectorPage: View {
    @Environment(AppModel.self) private var app
    let store: SettingsStore
    @State private var status: ConnectorStatus?
    @State private var unsupported = false
    @State private var copied: String?
    @State private var confirmRotate = false

    var body: some View {
        Form {
            if unsupported {
                Section { Text("Update the brain to use this.").foregroundStyle(.secondary) }
            } else {
                Section {
                    ToggleField(store: store, path: "connector.enabled", label: "Allow Assistants")
                        .accessibilityIdentifier("connector-enabled")
                } footer: {
                    Text("For Muse on Meta glasses, Claude and other assistants that take a custom connector.")
                }
                if store.bool("connector.enabled") {
                    address
                    Section {
                        ToggleField(store: store, path: "connector.allow_changes", label: "Add & Tick Off")
                        ToggleField(store: store, path: "connector.allow_ask", label: "Ask & People")
                    } header: {
                        Text("Allow")
                    } footer: {
                        Text("Reading your day is always allowed.")
                    }
                    if let s = status {
                        Section {
                            Text(s.funnelCommand).font(.footnote.monospaced()).textSelection(.enabled)
                            copyButton("Copy Command", s.funnelCommand)
                        } header: {
                            Text("Make It Reachable")
                        } footer: {
                            Text("Run once on the brain's computer.")
                        }
                        Section {
                            if let at = BrainDate.parse(s.lastUsedAt) {
                                LabeledContent("Last Used", value: at.formatted(.relative(presentation: .named)))
                                LabeledContent("Requests", value: "\(s.calls)")
                            } else {
                                Text("Not used yet.").foregroundStyle(.secondary)
                            }
                            Button("New Private Address", role: .destructive) { confirmRotate = true }
                        }
                    }
                }
            }
        }
        .task(id: switches) { await load() }
        .refreshable { await load() }
        .confirmationDialog("The old address stops working.", isPresented: $confirmRotate, titleVisibility: .visible) {
            Button("New Address", role: .destructive) { rotate() }
        }
    }

    /// Reload when a switch changes (the tool list and address follow them).
    private var switches: [Bool] {
        [store.bool("connector.enabled"), store.bool("connector.allow_changes"), store.bool("connector.allow_ask")]
    }

    @ViewBuilder
    private var address: some View {
        Section {
            if let url = status?.url {
                Text(url).font(.footnote.monospaced()).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                copyButton("Copy Address", url)
                    .accessibilityIdentifier("connector-copy")
            } else if status?.needsHttps == true {
                Text("Needs the brain's https:// address (Advanced → Discord & Alerts).")
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        } header: {
            Text("Private Address")
        } footer: {
            Text("Add it as a custom connector in your assistant. Keep it private.")
        }
    }

    private func copyButton(_ title: String, _ value: String) -> some View {
        Button {
            UIPasteboard.general.string = value
            copied = title
            Task { try? await Task.sleep(for: .seconds(2)); if copied == title { copied = nil } }
        } label: {
            Label(copied == title ? "Copied" : title, systemImage: copied == title ? "checkmark" : "doc.on.doc")
        }
    }

    private func load() async {
        guard let api = app.api else { return }
        do {
            status = try await api.connector()
            unsupported = false
        } catch {
            if status == nil { unsupported = true }
        }
    }

    private func rotate() {
        guard let api = app.api else { return }
        Task {
            do {
                status = try await api.rotateConnector()
                app.show("New address made")
            } catch {
                app.show(error.localizedDescription, error: true)
            }
        }
    }
}

/// Install the app from the brain: the release pipeline signs it for your devices (app, widgets and Share
/// each with their own profile), so there's nothing to re-sign in Feather (brain ≥ 0.28, docs/SIGNING.md).
private struct AppUpdatesPage: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    let store: SettingsStore
    @State private var build: AppBuild?
    @State private var loading = false
    @State private var unsupported = false

    private var running: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("This App", value: running.isEmpty ? "—" : running)
                if let b = build, b.available, let v = b.version {
                    LabeledContent("Newest Signed Build", value: v)
                }
            } footer: {
                status
            }
            if let b = build, b.available, let link = b.installUrl.flatMap({ URL(string: $0) }) {
                Section {
                    Button {
                        openURL(link)
                    } label: {
                        Label(b.isNewer(than: running) ? "Install \(b.version ?? "")" : "Reinstall \(b.version ?? "")",
                              systemImage: "arrow.down.app.fill")
                    }
                    .accessibilityIdentifier("install-update")
                }
            }
            if !unsupported {
                Section {
                    SecretField(store: store, path: "app_updates.passphrase", label: "Passphrase")
                    TextFieldRow(store: store, path: "app_updates.repo", label: "GitHub Repo")
                } header: {
                    Text("Setup")
                }
                Section {
                    Button(loading ? "Checking…" : "Check for a New Build") { Task { await load(force: true) } }
                        .disabled(loading)
                }
            }
        }
        .task { await load(force: false) }
        .refreshable { await load(force: true) }
        .onChange(of: store["app_updates.passphrase"]) { _, _ in Task { await load(force: true) } }
    }

    @ViewBuilder
    private var status: some View {
        if unsupported {
            Text("Update the brain to use this.")
        } else if let b = build {
            switch b.problem {
            case "not_set_up":
                Text("Enter your passphrase below.")
            case "not_https":
                Text("Needs the brain's https:// address (Advanced → Discord & Alerts).")
            case "no_signed_build":
                Text("The newest release has no signed build.")
            case "error":
                Label(b.error ?? "Couldn't get the build.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            default:
                if let e = b.error {
                    Label(e, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                } else if b.isNewer(than: running) {
                    Label("Update available", systemImage: "arrow.down.circle.fill").foregroundStyle(.green)
                } else {
                    Label("Up to date", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
            }
        } else if loading {
            Text("Checking…")
        }
    }

    private func load(force: Bool) async {
        guard let api = app.api else { return }
        loading = true
        defer { loading = false }
        do {
            build = force ? try await api.checkAppBuild() : try await api.appBuild()
            unsupported = false
        } catch {
            if build == nil { unsupported = true }
        }
    }
}

private struct AlertsPage: View {
    let store: SettingsStore

    var body: some View {
        Form {
            Section("Discord") {
                SecretField(store: store, path: "alerts.discord_webhook_url", label: "Webhook URL")
                ToggleField(store: store, path: "push.discord_too", label: "Send Notifications")
                ToggleField(store: store, path: "daily.discord", label: "Send Morning & Evening")
            }
            Section("Brain") {
                TextFieldRow(store: store, path: "dashboard.app_name", label: "Name")
                TextFieldRow(store: store, path: "dashboard.public_url", label: "Dashboard URL", keyboard: .URL)
                TextFieldRow(store: store, path: "timezone", label: "Time Zone", placeholder: "America/Chicago")
                NumberField(store: store, path: "alerts.heartbeat_timeout_s", label: "Mac Offline After (Seconds)")
            }
        }
    }
}

private struct MailPage: View {
    @Environment(AppModel.self) private var app
    let store: SettingsStore
    @State private var mail: MailSettings?
    @State private var adding = false

    var body: some View {
        Form {
            Section {
                ToggleField(store: store, path: "watch.mail.enabled", label: "Read Mail")
            }
            Section {
                ForEach(mail?.accounts ?? []) { a in
                    MailAccountRow(account: a, mailOn: store.bool("watch.mail.enabled")) { on in
                        await change { try await $0.editMailAccount(a.id, enabled: on) }
                    }
                    .swipeActions {
                        Button("Remove", role: .destructive) {
                            Task { await change("Removed \(a.username)") { try await $0.removeMailAccount(a.id) } }
                        }
                    }
                }
                Button { adding = true } label: { Label("Add Account", systemImage: "plus") }
                    .accessibilityIdentifier("add-mail-account")
            } header: {
                Text("Accounts")
            }
            Section {
                ToggleField(store: store, path: "watch.mail.read_all", label: "Read Mail From Everyone")
                ToggleField(store: store, path: "watch.mail.skip_marketing", label: "Skip Newsletters & Promotions")
            } footer: {
                Text("Mail is only read, never changed.")
            }
            ListField(store: store, path: "watch.mail.block_senders", label: "Never Read", placeholder: "linkedin.com or *@shop.com")
            ListField(store: store, path: "watch.mail.allow_senders", label: "Always Read", placeholder: "*@school.example.org")
            if let skipped = mail?.skipped, !skipped.isEmpty {
                Section {
                    ForEach(skipped.prefix(15)) { m in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.subject?.nonEmpty ?? "(no subject)").lineLimit(1)
                            Text("\(m.sender) · \(m.reason)").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .swipeActions(edge: .leading) {
                            Button("Always Read") {
                                Task {
                                    await change("Will always read \(m.sender)") { try await $0.mailSender(m.sender, list: "always") }
                                    await store.reload()
                                }
                            }
                            .tint(.green)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("Never Read") {
                                Task {
                                    await change("Won't read \(m.sender)") { try await $0.mailSender(m.sender, list: "never") }
                                    await store.reload()
                                }
                            }
                            .tint(.red)
                        }
                    }
                } header: {
                    Text("Recently Skipped")
                }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $adding) {
            AddMailAccountSheet { added in mail = added; store.values["watch.mail.enabled"] = .bool(true) }
        }
    }

    private func load() async {
        mail = try? await app.api?.mail()
    }

    private func change(_ done: String? = nil, _ body: @escaping (BrainAPI) async throws -> MailSettings) async {
        guard let api = app.api else { return }
        do {
            mail = try await body(api)
            if let done { app.show(done) }
        } catch {
            app.show(error.localizedDescription, error: true)
        }
    }
}

private struct MailAccountRow: View {
    let account: MailAccountInfo
    let mailOn: Bool
    var toggle: (Bool) async -> Void
    @State private var on: Bool?

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: account.provider == "icloud" ? "icloud.fill" : "envelope.fill",
                     color: account.provider == "icloud" ? .blue : account.provider == "gmail" ? .red : .gray, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(account.name)
                Text(account.username).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                if let s = status { Text(s.0).font(.footnote).foregroundStyle(s.1).lineLimit(3) }
            }
            Spacer()
            Toggle("Watch \(account.name)", isOn: Binding(get: { on ?? account.enabled }, set: { v in
                on = v
                Task { await toggle(v); on = nil }
            }))
            .labelsHidden()
        }
    }

    private var status: (String, Color)? {
        guard mailOn, account.enabled else { return nil }
        switch account.state {
        case "idle": return ("Watching", .green)
        case "error": return (account.error ?? "Can't connect", .red)
        case "connecting", "starting": return ("Connecting…", .secondary)
        default: return nil
        }
    }
}

/// iCloud or Gmail: just the address and an app-specific password (the brain checks it before saving).
private struct AddMailAccountSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    var added: (MailSettings) -> Void
    @State private var provider = "icloud"
    @State private var name = ""
    @State private var username = ""
    @State private var password = ""
    @State private var host = ""
    @State private var port = "993"
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Provider", selection: $provider) {
                        Text("iCloud").tag("icloud")
                        Text("Gmail").tag("gmail")
                        Text("Other").tag("other")
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                Section {
                    TextField("Name", text: $name, prompt: Text(provider == "gmail" ? "Family Gmail" : provider == "icloud" ? "iCloud" : "Work"))
                    TextField("Email", text: $username, prompt: Text(provider == "gmail" ? "family@gmail.com" : "you@me.com"))
                        .keyboardType(.emailAddress).textContentType(.username)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("App-specific password", text: $password)
                        .textContentType(.password)
                    if provider == "other" {
                        TextField("IMAP Server", text: $host, prompt: Text("imap.example.com"))
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        TextField("Port", text: $port).keyboardType(.numberPad)
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(help)
                        if let url = helpURL { Link(provider == "gmail" ? "Make a Gmail app password" : "Make an iCloud app-specific password", destination: url) }
                    }
                }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                }
            }
            .navigationTitle("Add Mail Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() } else {
                        Button("Add") { Task { await add() } }
                            .disabled(username.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty
                                      || (provider == "other" && host.isEmpty))
                    }
                }
            }
        }
    }

    private var help: String {
        switch provider {
        case "icloud":
            return "Needs an app-specific password from account.apple.com."
        case "gmail":
            return "Needs an app password, not your Gmail password."
        default:
            return "Any IMAP server over SSL."
        }
    }

    private var helpURL: URL? {
        switch provider {
        case "icloud": return URL(string: "https://account.apple.com/account/manage")
        case "gmail": return URL(string: "https://myaccount.google.com/apppasswords")
        default: return nil
        }
    }

    private func add() async {
        guard let api = app.api else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let out = try await api.addMailAccount(provider: provider, name: name.nonEmpty, username: username.trimmingCharacters(in: .whitespaces),
                                                   password: password, host: host.nonEmpty, port: Int(port))
            added(out)
            app.show("Connected — watching \(username)")
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
