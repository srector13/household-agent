import SecondBrainKit
import SwiftUI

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
        Loader({ try await $0.settings() }) { s in SettingsRoot(store: SettingsStore(s, app: app)) }
            .navigationTitle("Settings")
    }
}

private struct SettingsRoot: View {
    @Environment(AppModel.self) private var app
    @AppStorage("appearance") private var appearance = "system"
    @State var store: SettingsStore
    @State private var showSources = false

    var body: some View {
        List {
            Section { ProfileCard() }

            // What's waiting for a yes or no — the same swipe cards as on Today.
            Section {
                waiting("To Review", "tray.fill", .orange, app.info?.reviewCount ?? 0, id: "settings-review") { app.openReview() }
                waiting("What I Learned", "brain.head.profile", .teal, app.info?.learned?.count ?? 0, id: "settings-learned") {
                    app.openLearned()
                }
            } header: {
                Text("Waiting for You")
            }

            Section {
                page("Plan & Wrap Up", "sun.horizon.fill", .orange) { PlanPage(store: store) }
                page("Weekly Reset", "sparkles", .green) { WeeklyPage(store: store) }
                page("Nightly Learning", "brain.head.profile", .teal) { NightlyLearningPage(store: store) }
            } header: {
                Text("Routines")
            }

            Section {
                page("Messages", "message.fill", .green) { PeoplePage(store: store) }
                page("Mail", "envelope.fill", .blue) { MailPage(store: store) }
                page("Screenshots", "camera.viewfinder", .orange) { ScreenshotsPage(store: store) }
                page("Missed Calls", "phone.arrow.down.left.fill", .green) { CallsPage(store: store) }
                NavigationLink { RemovedPeoplePage() } label: {
                    Label { Text("Removed People") } icon: { IconTile(symbol: "person.crop.circle.badge.minus", color: .gray, size: 29) }
                }
                .accessibilityIdentifier("removed-people")
            } header: {
                Text("What It Reads")
            }

            Section {
                page("Reminders & Calendar", "checklist", .red) { RulesPage(store: store) }
                page("Collections", "gift.fill", .orange) { CollectionsPage(store: store) }
                page("Weather", "cloud.sun.fill", .blue) { WeatherPage(store: store) }
                Button { showSources = true } label: {
                    Label { Text("Shown on Today").foregroundStyle(.primary) } icon: { IconTile(symbol: "calendar.day.timeline.left", color: .blue, size: 29) }
                }
                .accessibilityIdentifier("more-sources")
            } header: {
                Text("What It Makes")
            }

            Section {
                page("Notifications", "bell.badge.fill", .red) { NotificationsPage(store: store) }
                NavigationLink(value: Route.server) {
                    Label { Text("Connection") } icon: { IconTile(symbol: "antenna.radiowaves.left.and.right", color: .blue, size: 29) }
                }
                page("App Updates", "arrow.down.app.fill", .green) { AppUpdatesPage(store: store) }
            } header: {
                Text("Notifications & Connection")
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
                NavigationLink { AppIconPage() } label: {
                    Label { Text("App Icon") } icon: { LogoMark(size: 29) }
                }
                NavigationLink { WidgetSetupView() } label: {
                    Label { Text("Widgets & Share") } icon: { IconTile(symbol: "square.and.arrow.up.fill", color: .blue, size: 29) }
                }
            } header: {
                Text("Look & Feel")
            }

            Section {
                page("Model", "sparkles", .teal) { ModelPage(store: store) }
                page("Assistants & Glasses", "eyeglasses", .blue) { ConnectorPage(store: store) }
                page("Alerts", "exclamationmark.bubble.fill", .gray) { AlertsPage(store: store) }
                NavigationLink(value: Route.activity(status: nil)) {
                    Label { Text("Activity") } icon: { IconTile(symbol: "list.bullet.rectangle", color: .cyan, size: 29) }
                }
                NavigationLink(value: Route.status) {
                    Label { Text("Status") } icon: { IconTile(symbol: "server.rack", color: .gray, size: 29) }
                }
            } header: {
                Text("Advanced")
            } footer: {
                Text(versions)
            }
        }
        .listStyle(.insetGrouped)
        .sheet(isPresented: $showSources) { SourcesSheet() }
    }

    private var versions: String {
        let appV = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        return "Second Brain \(appV)" + (app.info.map { " · brain \($0.version)" } ?? "")
            + "\nChanges apply right away. Settings from the config file show “from file” until you change them here."
    }

    private func waiting(_ title: String, _ symbol: String, _ color: Color, _ n: Int, id: String,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                HStack {
                    Text(title).foregroundStyle(.primary)
                    Spacer()
                    if n > 0 {
                        Text("\(n)").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(color, in: .capsule)
                    } else {
                        Text("None").foregroundStyle(.secondary)
                    }
                }
            } icon: { IconTile(symbol: symbol, color: color, size: 29) }
        }
        .tint(.primary)   // a row, not a blue link
        .accessibilityIdentifier(id)
    }

    private func page<V: View>(_ title: String, _ symbol: String, _ color: Color, @ViewBuilder _ dest: @escaping () -> V) -> some View {
        NavigationLink {
            dest().navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        } label: {
            Label { Text(title) } icon: { IconTile(symbol: symbol, color: color, size: 29) }
        }
    }
}

// MARK: - Field editors

struct ToggleField: View {
    let store: SettingsStore
    let path: String
    let label: String
    var help: String?

    var body: some View {
        Toggle(isOn: Binding(get: { store.bool(path) }, set: { store.set(path, .bool($0)) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                if let help { Text(help).font(.caption).foregroundStyle(.secondary) }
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
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            TextField(placeholder, text: $text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused)
                .onSubmit(commit)
                .onChange(of: focused) { _, f in if !f { commit() } }
            if let help { Text(help).font(.caption2).foregroundStyle(.secondary) }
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
            if let help { Text(help).font(.caption).foregroundStyle(.secondary) }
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
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if !store[path].isNull {
                    Button("Clear", role: .destructive) { store.set(path, .null) }.font(.caption).buttonStyle(.borderless)
                }
            }
            SecureField(store[path].isNull ? "not set" : "•••••••• saved — type to replace", text: $text)
                .onSubmit {
                    guard !text.isEmpty else { return }
                    store.set(path, .string(text))
                    text = ""
                }
            if let help { Text(help).font(.caption2).foregroundStyle(.secondary) }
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
                                    if e["is_me"]?.bool == true { Pill(text: "this is me", color: .blue) }
                                    if e["enabled"]?.bool == false { Pill(text: "paused") }
                                }
                                Text(e["handle"]?.string ?? (e["chat_id"]?.string != nil ? "Group chat" : "")).font(.caption).foregroundStyle(.secondary)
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
                    Label("Add a person or group chat", systemImage: "plus")
                }
            } header: {
                Text("Watched")
            } footer: {
                Text("Only these conversations are read. Add your own number and mark it “This is me” to text yourself notes.")
            }
            Section {
                ToggleField(store: store, path: "watch.imessage.allow_self_notes", label: "Read my own messages in watched chats",
                            help: "Lets “I'll send it tonight” become a promise you track.")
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
                    TextField("Name (e.g. Sarah)", text: text("label"))
                    TextField("Phone or email", text: text("handle"))
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                } footer: {
                    Text("For a group chat, leave the phone empty and paste its chat id (shown on the Status page of the web dashboard).")
                }
                Section {
                    TextField("Group chat id (optional)", text: text("chat_id"))
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section {
                    Toggle("Watching", isOn: flag("enabled"))
                    Toggle("This is me (notes to self)", isOn: flag("is_me"))
                }
            }
            .navigationTitle(entry["label"]?.string ?? "New person")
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

    var body: some View {
        Form {
            Section {
                ToggleField(store: store, path: "push.enabled", label: "Notifications")
            } footer: {
                Text("These decide what the brain notifies about — in this app and the web app. Turn notifications on for this phone under More → Server & notifications.")
            }
            Section("What to tell me about") {
                ToggleField(store: store, path: "push.new_items", label: "Something was added", help: "“Added to Reminders: Call the plumber · Tue”")
                ToggleField(store: store, path: "push.daily", label: "Today's three & the evening recap")
                ToggleField(store: store, path: "push.review", label: "Something needs a yes or no")
                ToggleField(store: store, path: "push.followups", label: "Follow-ups that are due")
                ToggleField(store: store, path: "push.weekly", label: "Weekly reset nudge")
                ToggleField(store: store, path: "push.system", label: "Problems (Mac offline, model down)", help: "Ignores quiet hours.")
            }
            Section {
                Toggle("Quiet hours", isOn: Binding(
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
                Text("Held until morning, except problems and focus timers you started.")
            }
            Section {
                ToggleField(store: store, path: "push.discord_too", label: "Also send to Discord")
            }
            Section {
                TextFieldRow(store: store, path: "push.apns_key_id", label: "Key ID")
                TextFieldRow(store: store, path: "push.apns_team_id", label: "Team ID")
                SecretField(store: store, path: "push.apns_key", label: "APNs key (.p8)",
                            help: "Paste the whole .p8 file. It's easier from the web dashboard on your Mac.")
            } header: {
                Text("Apple Push")
            } footer: {
                Text("For instant notifications from this app: in your Apple Developer account make a key with Apple Push Notifications service (APNs) on, and give the App ID you sign Second Brain with the Push Notifications capability.")
            }
        }
    }
}

private struct PlanPage: View {
    @Environment(AppModel.self) private var app
    let store: SettingsStore

    var body: some View {
        Form {
            Section {
                Button { app.planSheet = .plan } label: { Label("Plan Today", systemImage: "sun.max") }
                Button { app.planSheet = .wrapup } label: { Label("Wrap Up Today", systemImage: "moon.stars") }
            }
            Section {
                ToggleField(store: store, path: "daily.enabled", label: "Morning and evening nudges")
                TimeField(store: store, path: "daily.morning_time", label: "Plan your day at")
                TimeField(store: store, path: "daily.evening_time", label: "Wrap up at")
            } footer: {
                Text("A notification at each time, and a card on Today: in the morning, give a few things a time; in the evening, decide where the leftovers go.")
            }
            Section {
                ToggleField(store: store, path: "daily.discord", label: "Also send these to Discord")
            }
        }
    }
}

private struct WeeklyPage: View {
    let store: SettingsStore
    private let days = [("mon", "Monday"), ("tue", "Tuesday"), ("wed", "Wednesday"), ("thu", "Thursday"),
                        ("fri", "Friday"), ("sat", "Saturday"), ("sun", "Sunday")]

    var body: some View {
        Form {
            Section {
                NavigationLink(value: Route.weekly) { Label("Start the Weekly Reset", systemImage: "sparkles") }
            }
            Section {
                Picker("Day", selection: Binding(get: { store.string("daily.weekly_day") },
                                                 set: { store.set("daily.weekly_day", .string($0)) })) {
                    ForEach(days, id: \.0) { d in Text(d.1).tag(d.0) }
                }
                TimeField(store: store, path: "daily.weekly_time", label: "Time")
            } footer: {
                Text("A 2-minute swipe through anything that's gone stale: keep, schedule, done, or drop.")
            }
        }
    }
}

private struct RulesPage: View {
    let store: SettingsStore

    var body: some View {
        Form {
            Section("Reminders") {
                TextFieldRow(store: store, path: "rules.reminder_list", label: "Everything goes to this list")
                ToggleField(store: store, path: "rules.no_time_due_now", label: "No time given? Due right now",
                            help: "“Pack a bag for the kids” is due now, not later today.")
                TimeField(store: store, path: "rules.default_alert_time", label: "Later days with no time, remind me at")
                ToggleField(store: store, path: "rules.create_missing_lists", label: "Create lists that don't exist")
                ToggleField(store: store, path: "rules.person_tags", label: "File under the person (sections & tags)")
                ToggleField(store: store, path: "rules.person_in_title", label: "Also put the name in the title")
                ToggleField(store: store, path: "rules.breakdown", label: "Add a first step to big tasks")
            }
            Section("Promises & follow-ups") {
                ToggleField(store: store, path: "rules.track_promises", label: "Track promises I make")
                ToggleField(store: store, path: "rules.self_updates", label: "My replies can update or finish items")
                TextFieldRow(store: store, path: "rules.waiting_list", label: "Waiting-on list")
                NumberField(store: store, path: "rules.waiting_default_days", label: "Follow up after (days)")
                NumberField(store: store, path: "rules.open_item_days", label: "Items stay linkable (days)",
                            help: "How long a later message can still change an item.")
            }
            Section("Calendar") {
                TextFieldRow(store: store, path: "rules.calendars.default", label: "Calendar")
                NumberField(store: store, path: "rules.calendars.default_duration_min", label: "Default length (min)")
                NumberField(store: store, path: "rules.calendars.alert_minutes_before", label: "Alert before (min)")
            }
            Section {
                NumberField(store: store, path: "rules.review_threshold", label: "Ask me below confidence", decimal: true,
                            help: "0–1. Lower = fewer questions, more mistakes.")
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
                                Text((c["list"]?.string ?? "") + (c["group_by_person"]?.bool == true ? " · by person" : ""))
                                    .font(.caption).foregroundStyle(.secondary)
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
                    Label("Add a collection", systemImage: "plus")
                }
            } footer: {
                Text("Things worth keeping that aren't to-dos: gift ideas, places to try, shows to watch. Each has its own Reminders list.")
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
                        TextField("Key (e.g. books)", text: text("key")).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    TextField("Name", text: text("label"))
                    TextField("Reminders list", text: text("list"))
                }
                Section {
                    TextField("What belongs here (the model reads this)", text: text("description"), axis: .vertical).lineLimit(3...8)
                } footer: {
                    Text("Be specific: “Restaurants, shops or trips someone suggests trying.”")
                }
                Section {
                    Toggle("One column per person", isOn: Binding(get: { c["group_by_person"]?.bool ?? false }, set: { c["group_by_person"] = .bool($0) }))
                    Toggle("On", isOn: Binding(get: { c["enabled"]?.bool ?? true }, set: { c["enabled"] = .bool($0) }))
                }
            }
            .navigationTitle(isNew ? "New collection" : (c["label"]?.string ?? "Collection"))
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
                    VStack(alignment: .leading, spacing: 4) {
                        status(info)
                        Text("Thinking: Low, Medium and High let the model reason before it answers — slower, and more careful with tricky messages. Off is fastest. A thinking model gets extra room (at least 2k, 4k or 8k tokens) so its answer isn't cut off.")
                    }
                }
            } else if loading {
                Section { HStack(spacing: 10) { ProgressView(); Text("Asking your model server…").foregroundStyle(.secondary) } }
            } else if unsupported {
                Section {
                    Text("Update the brain to 0.27 to pick the model from a list and set how hard it thinks.")
                        .font(.callout).foregroundStyle(.secondary)
                    ToggleField(store: store, path: "llm.disable_thinking", label: "Skip “thinking” (faster)")
                }
            }
            Section {
                TextFieldRow(store: store, path: "llm.base_url", label: "Server (OpenAI-compatible)", keyboard: .URL)
                TextFieldRow(store: store, path: "llm.model", label: info == nil ? "Model" : "Model name (if it isn't listed)")
                SecretField(store: store, path: "llm.api_key", label: "API key", help: "Usually empty for your own server.")
            } header: { Text("Server") }
            Section {
                NumberField(store: store, path: "llm.temperature", label: "Temperature", decimal: true)
                NumberField(store: store, path: "llm.timeout_s", label: "Timeout (seconds)", decimal: true)
                NumberField(store: store, path: "llm.max_tokens", label: "Max tokens")
            } header: { Text("Advanced") }
        }
        .disabled(saving)
        .task(id: store.string("llm.base_url") + store.string("llm.model")) { await load() }
        .refreshable { await load() }
    }

    @ViewBuilder
    private func status(_ i: ModelSettings) -> some View {
        if !i.reachable {
            Label("Can't reach the server — \(i.error ?? "no answer"). Showing what's saved.", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        } else if i.modelFound == false {
            Label("“\(i.model)” isn't one the server serves. Pick one above.", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        } else {
            Label("Connected · \(i.latencyMs.map { "\($0) ms · " } ?? "")\(i.models.count) model\(i.models.count == 1 ? "" : "s") available",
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
                Section { Text("Update the brain to 0.30 to use Second Brain from Muse, Claude and other assistants.") }
            } else {
                Section {
                    ToggleField(store: store, path: "connector.enabled", label: "Let Assistants Use Second Brain")
                        .accessibilityIdentifier("connector-enabled")
                } footer: {
                    Text("Muse on your Meta glasses, Claude, or any assistant that takes a custom MCP connector can read your day, add reminders and ask about what's saved. What you ask goes through that assistant's servers.")
                }
                if store.bool("connector.enabled") {
                    address
                    Section {
                        Label("Read your day and to-dos", systemImage: "checkmark").foregroundStyle(.secondary)
                        ToggleField(store: store, path: "connector.allow_changes", label: "Make Changes",
                                    help: "Add reminders and notes, add to lists, tick off to-dos.")
                        ToggleField(store: store, path: "connector.allow_ask", label: "Ask & People",
                                    help: "Answer questions from what's saved, and look people up.")
                    } header: {
                        Text("What It Can Do")
                    }
                    if let s = status {
                        Section {
                            Text(s.funnelCommand).font(.caption.monospaced()).textSelection(.enabled)
                            copyButton("Copy Command", s.funnelCommand)
                        } header: {
                            Text("Reaching It From the Internet")
                        } footer: {
                            Text("Muse connects from Meta's cloud. Run this once on the brain's computer: Tailscale Funnel makes only the connector public, on port 8443. The dashboard stays on your tailnet.")
                        }
                        Section {
                            if let at = s.lastUsedAt.flatMap(BrainDate.parse) {
                                LabeledContent("Last Used", value: at.formatted(.relative(presentation: .named)))
                                LabeledContent("Requests", value: "\(s.calls)")
                            } else {
                                Text("Not used yet.").foregroundStyle(.secondary)
                            }
                            Button("New Private Address", role: .destructive) { confirmRotate = true }
                        } footer: {
                            Text("A new address stops the old one working; add the connector again in your assistant.")
                        }
                    }
                }
            }
        }
        .task(id: "\(store.bool("connector.enabled"))\(store.bool("connector.allow_changes"))\(store.bool("connector.allow_ask"))") {
            await load()
        }
        .refreshable { await load() }
        .confirmationDialog("Make a new private address?", isPresented: $confirmRotate, titleVisibility: .visible) {
            Button("New Address", role: .destructive) { rotate() }
        } message: {
            Text("Assistants using the old one lose access until you add the new one.")
        }
    }

    @ViewBuilder
    private var address: some View {
        Section {
            if let url = status?.url {
                Text(url).font(.caption.monospaced()).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                copyButton("Copy Address", url)
                    .accessibilityIdentifier("connector-copy")
            } else if status?.needsHttps == true {
                Text("Set the brain's Dashboard URL (Settings → Alerts) to its https:// Tailscale name first.")
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        } header: {
            Text("Private Address")
        } footer: {
            Text("In Muse: Settings → Connectors → Add custom connector, and paste it. In Claude: Settings → Connectors → Add custom connector. Anyone with this address can use what's switched on below — keep it to yourself.")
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
                } footer: {
                    Text("Signed for your devices by the release pipeline, so the widgets, Share and push notifications all work. iOS asks you to confirm, then installs it over this app. The first time, delete any copy you signed with Feather.")
                }
            }
            if !unsupported {
                Section {
                    SecretField(store: store, path: "app_updates.passphrase", label: "Passphrase",
                                help: "The same as the IOS_DIST_PASSPHRASE secret on GitHub; it unlocks the signed app.")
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
            Text("Update the brain to 0.28 to install the app straight from it.")
        } else if let b = build {
            switch b.problem {
            case "not_set_up":
                Text("Not set up yet: enter the passphrase below — the one you saved as IOS_DIST_PASSPHRASE on GitHub.")
            case "not_https":
                Text("iOS only installs apps from a secure address. Set the brain's Dashboard URL (Settings → Alerts) to its https:// Tailscale name.")
            case "no_signed_build":
                Text("The newest release has no signed build yet. Add the signing secrets on GitHub and run Build release.")
            case "error":
                Label(b.error ?? "Couldn't get the build.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            default:
                if let e = b.error {
                    Label(e + " Showing the last build that worked.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                } else if b.isNewer(than: running) {
                    Label("An update is ready to install.", systemImage: "arrow.down.circle.fill").foregroundStyle(.green)
                } else {
                    Label("You're up to date.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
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
                NumberField(store: store, path: "alerts.heartbeat_timeout_s", label: "Mac offline after (seconds)")
            }
            Section("App") {
                TextFieldRow(store: store, path: "dashboard.app_name", label: "Name")
                TextFieldRow(store: store, path: "dashboard.public_url", label: "Dashboard URL",
                             help: "Used in alert links, e.g. https://brain.your-tailnet.ts.net", keyboard: .URL)
                TextFieldRow(store: store, path: "timezone", label: "Time zone", placeholder: "America/Chicago")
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
                ToggleField(store: store, path: "watch.mail.enabled", label: "Read mail")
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
            } footer: {
                Text("Each account is watched as mail arrives; nothing is marked read. Swipe to remove one.")
            }
            Section {
                ToggleField(store: store, path: "watch.mail.read_all", label: "Read mail from everyone",
                            help: "Except the Never read list and junk. Off = only the Always read list.")
                ToggleField(store: store, path: "watch.mail.skip_marketing", label: "Skip sales, newsletters & spam",
                            help: "Mailing lists, promotions, Gmail's Promotions and Social tabs, and auto-replies.")
            } header: {
                Text("Who")
            } footer: {
                Text("Read-only: mail is never marked read, moved, deleted or sent. Skipped emails are checked by their headers only — the message itself isn't opened.")
            }
            ListField(store: store, path: "watch.mail.block_senders", label: "Never read", placeholder: "linkedin.com or *@shop.com")
            ListField(store: store, path: "watch.mail.allow_senders", label: "Always read", placeholder: "*@school.example.org")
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
                } footer: {
                    Text("Swipe right to always read a sender, left to never read them.")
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
                    TextField("Name (optional)", text: $name, prompt: Text(provider == "gmail" ? "Family Gmail" : provider == "icloud" ? "iCloud" : "Work"))
                    TextField("Email address", text: $username, prompt: Text(provider == "gmail" ? "family@gmail.com" : "you@me.com"))
                        .keyboardType(.emailAddress).textContentType(.username)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("App-specific password", text: $password)
                        .textContentType(.password)
                    if provider == "other" {
                        TextField("IMAP server", text: $host, prompt: Text("imap.example.com"))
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
            return "Use your @icloud.com or @me.com address. Make an app-specific password at account.apple.com → Sign-In and Security → App-Specific Passwords."
        case "gmail":
            return "Gmail needs 2-Step Verification on, then an app password from myaccount.google.com/apppasswords (16 letters). Your normal Gmail password won't work."
        default:
            return "Any mail server with IMAP over SSL. Use an app-specific password if your provider has them."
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
