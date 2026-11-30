import SecondBrainKit
import SwiftUI
import UserNotifications

// MARK: - More

struct MoreView: View {
    @Environment(AppModel.self) private var app
    @AppStorage("appearance") private var appearance = "system"
    @State private var showSources = false

    var body: some View {
        List {
            Section { ProfileCard() }
            Section {
                link(.today, "Plan & Wrap Up", "sun.horizon.fill", .orange)
                link(.weekly, "Weekly Reset", "sparkles", .green)
                link(.activity(status: nil), "Activity", "list.bullet.rectangle", .cyan)
            }
            Section {
                link(.settings, "Settings", "gearshape.fill", .gray)
                Button { showSources = true } label: {
                    Label { Text("Calendars & Lists").foregroundStyle(.primary) } icon: { IconTile(symbol: "calendar", color: .red, size: 29) }
                }
                .accessibilityIdentifier("more-sources")
                NavigationLink { WidgetSetupView() } label: {
                    Label { Text("Widgets & Share") } icon: { IconTile(symbol: "square.and.arrow.up.fill", color: .blue, size: 29) }
                }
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
            }
            Section {
                link(.server, "Connection & Notifications", "antenna.radiowaves.left.and.right", .blue)
                link(.status, "Status", "server.rack", .gray)
                if let i = app.info {
                    LabeledContent("Brain", value: i.version)
                    LabeledContent("App", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")
                    if let u = i.publicUrl, let url = URL(string: u) {
                        Link(destination: url) { Label("Open the Web Dashboard", systemImage: "safari") }
                    }
                }
            } header: {
                Text("About")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("More")
        .sheet(isPresented: $showSources) { SourcesSheet() }
    }

    private func link(_ r: Route, _ title: String, _ symbol: String, _ color: Color) -> some View {
        NavigationLink(value: r) {
            Label { Text(title) } icon: { IconTile(symbol: symbol, color: color, size: 29) }
        }
    }
}

/// More → App Icon: four marks, each on black or white.
struct AppIconPage: View {
    var body: some View {
        List {
            Section {
                AppIconPicker()
            } footer: {
                Text("Four marks, each on black or white. The logo inside the app follows your choice. Tinted Home Screens get a version iOS colors for you.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("App Icon")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Today widget setup

/// The widget can't see the app's settings, so it gets the connection as a code you paste once.
struct WidgetSetupView: View {
    @Environment(AppModel.self) private var app
    @State private var copied = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Widgets & Share").font(.title3.bold())
                    Text("Three widgets: Today (what's next, the schedule and your to-dos), To-Dos (a checklist you can tick right from the widget) and Up Next (a countdown to your next event). Lock Screen sizes too. The same code connects the Share button: share a screenshot, link or PDF to Second Brain and it reads it and makes the reminders and events.")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            Section {
                Button {
                    if let cfg = app.config { UIPasteboard.general.string = WidgetConnection.code(for: cfg); copied = true }
                } label: {
                    Label(copied ? "Copied" : "Copy Connection Code", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .disabled(app.config == nil)
            } footer: {
                Text("The code holds your brain's address and password. Paste it only into a Second Brain widget or the Share sheet.")
            }
            Section("Share to Second Brain") {
                Label("In Photos, Safari, Mail or Files, tap Share → Second Brain.", systemImage: "1.circle")
                Label("The first time, tap Paste to connect (copy the code above first).", systemImage: "2.circle")
                Label("Trim the text if you like, add a note, and tap Send.", systemImage: "3.circle")
            }
            Section("How to Add a Widget") {
                Label("Touch and hold the Home Screen, tap Edit, then Add Widget.", systemImage: "1.circle")
                Label("Pick Second Brain → Today, To-Dos or Up Next, in any size.", systemImage: "2.circle")
                Label("Touch and hold the widget, tap Edit Widget, and paste the code. Do it once; your other Second Brain widgets pick it up.", systemImage: "3.circle")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Widgets & Share")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Whether notifications come straight from Apple, and if not, what's missing.
private struct PushStatusRow: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let brainReady = app.info?.apns ?? false
        let n = Notifier.shared
        if n.nativePush && brainReady {
            Label("Instant — through Apple push", systemImage: "bolt.fill").foregroundStyle(.green)
        } else if let problem = n.pushProblem {
            VStack(alignment: .leading, spacing: 4) {
                Label("Apple push isn't available", systemImage: "bolt.slash").foregroundStyle(.orange)
                Text(problem).font(.footnote).foregroundStyle(.secondary)
            }
        } else if !brainReady {
            VStack(alignment: .leading, spacing: 4) {
                Label("Apple push: the brain needs your APNs key", systemImage: "key").foregroundStyle(.orange)
                Text("Settings → Notifications: paste the .p8 key, its Key ID and your Team ID (or add them on the web dashboard).")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        } else {
            Label("Connecting to Apple push…", systemImage: "bolt").foregroundStyle(.secondary)
                .task { await n.sendToken() }
        }
    }
}

// MARK: - Status

struct StatusView: View {
    var body: some View {
        Loader({ try await $0.system() }) { s in StatusList(s: s) }
            .navigationTitle("Status")
    }
}

private struct StatusList: View {
    @Environment(AppModel.self) private var app
    let s: SystemStatus

    var body: some View {
        let h = s.health
        List {
            Section("Pipeline") {
                row("Mac agent", ok: h.agentOnline,
                    detail: h.agentOnline ? "online" + (h.agentVersion.map { " · v\($0)" } ?? "")
                        : (h.agent["last_seen_s_ago"]?.int.map { "last seen \(ago($0))" } ?? "not connected yet"))
                if h.agentVersion != nil {
                    row("Messages access", ok: h.agentFlag("fda_ok") ?? false, detail: (h.agentFlag("fda_ok") ?? false) ? "Full Disk Access" : "missing Full Disk Access")
                    row("Reminders", ok: h.agentFlag("reminders_ok") ?? false, detail: (h.agentFlag("reminders_ok") ?? false) ? "allowed" : "not allowed")
                    row("Calendar", ok: h.agentFlag("calendar_ok") ?? false, detail: (h.agentFlag("calendar_ok") ?? false) ? "allowed" : "not allowed")
                    if let c = h.agentFlag("contacts_ok") {
                        row("Contacts (photos)", ok: c, detail: c ? "allowed" : "not allowed — initials instead")
                    }
                    if let rk = h.agentFlag("reminderkit_ok") {
                        row("Sections & tags", ok: rk, detail: rk ? "available" : "names go in the title instead")
                    }
                }
                row("Model", ok: h.llm.reachable,
                    detail: "\(h.llm.model)" + (h.llm.latencyMs.map { " · \($0) ms" } ?? "") + (h.llm.lastError.map { " · \($0)" } ?? ""))
                if let mail = h.mail, mail["enabled"]?.bool == true {
                    row("Mail", ok: mail["state"]?.string == "ok" || mail["state"]?.string == "idle", detail: mail["state"]?.string ?? "")
                }
                LabeledContent("Queue", value: "\(h.queueDepth) waiting for the Mac")
                LabeledContent("Brain up", value: ago(h.brainUptimeS).replacingOccurrences(of: " ago", with: ""))
            }

            Section("Today") {
                LabeledContent("Messages", value: "\(s.today["messages"] ?? 0)")
                LabeledContent("Added", value: "\(s.today["created"] ?? 0)")
                LabeledContent("Waiting for review", value: "\(s.review)")
                LabeledContent("Failed (24 h)", value: "\(s.failed24h)")
                if let p50 = s.latency.p50 { LabeledContent("Model speed (median)", value: "\(p50) ms") }
            }

            Section("Last 24 hours") {
                FunnelView(funnel: s.funnel)
            }

            Section("14 days") {
                DailyChart(days: s.daily).frame(height: 120)
            }

            if !s.commands.isEmpty {
                Section("Waiting for the Mac") {
                    ForEach(s.commands) { c in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.title ?? c.op.replacingOccurrences(of: "_", with: " ")).font(.subheadline.weight(.medium))
                            Text("\(c.status) · \(c.sender ?? "") · \(BrainDate.ago(c.createdAt))").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if !s.alerts.isEmpty {
                Section("Alerts") {
                    ForEach(s.alerts) { a in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.message).font(.subheadline)
                            Text("\(a.kind) · \(BrainDate.ago(a.createdAt))").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section {
                Button { Task { await app.run("Backup saved") { _ = try await $0.post("/api/system/backup") } } } label: {
                    Label("Back up the database now", systemImage: "externaldrive")
                }
                Button { Task { await app.run("Test alert sent") { _ = try await $0.post("/api/system/test-alert") } } } label: {
                    Label("Send a test Discord alert", systemImage: "bell")
                }
                if let size = s.db.sizeBytes {
                    LabeledContent("Database", value: ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                }
            } footer: {
                Text("Brain \(s.version) · settings v\(s.settingsVersion)")
            }
        }
        .listStyle(.insetGrouped)
    }

    private func row(_ title: String, ok: Bool, detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill").foregroundStyle(ok ? .green : .orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }

    private func ago(_ s: Int) -> String {
        s < 90 ? "\(s) s ago" : s < 5400 ? "\(s / 60) min ago" : s < 172_800 ? "\(s / 3600) h ago" : "\(s / 86400) days ago"
    }
}

private struct FunnelView: View {
    let funnel: [String: Int]
    private let steps: [(String, String, Color)] = [
        ("received", "Received", .blue), ("to_llm", "Read by the model", .cyan), ("actionable", "Actionable", .teal),
        ("created", "Added", .green), ("review", "Review", .orange), ("failed", "Failed", .red),
    ]

    var body: some View {
        let top = max(funnel["received"] ?? 0, 1)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(steps, id: \.0) { step in
                let n = funnel[step.0] ?? 0
                HStack {
                    Text(step.1).font(.caption).frame(width: 120, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(step.2.gradient).frame(width: max(4, g.size.width * Double(n) / Double(top)))
                    }
                    .frame(height: 10)
                    Text("\(n)").font(.caption.monospacedDigit()).frame(width: 30, alignment: .trailing)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct DailyChart: View {
    let days: [SystemStatus.Day]

    var body: some View {
        let top = max(days.map(\.messages).max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(days) { d in
                VStack(spacing: 2) {
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 3).fill(Color.blue.opacity(0.25))
                            .frame(height: 90 * Double(d.messages) / Double(top))
                        RoundedRectangle(cornerRadius: 3).fill(Color.green)
                            .frame(height: 90 * Double(d.created) / Double(top))
                    }
                    .frame(height: 90, alignment: .bottom)
                    Text(String(d.date.suffix(2))).font(.system(size: 8)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityLabel("Messages and items added per day")
    }
}

// MARK: - Connect / Server

struct ConnectView: View {
    @Environment(AppModel.self) private var app
    @State private var address = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        LogoMark(size: 84)
                        Text("Connect to your brain").font(.title2.bold())
                        Text("The server that reads your messages and keeps your lists. Use its Tailscale address — the same one you open the web dashboard with.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                Section {
                    TextField("100.101.102.103:8080 or https://brain.tailnet.ts.net", text: $address)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("server-address")
                    SecureField("Dashboard password (if you set one)", text: $password)
                } footer: {
                    if let error { Text(error).foregroundStyle(.red) }
                }
                Section {
                    Button {
                        Task { await connect() }
                    } label: {
                        HStack { Spacer(); if busy { ProgressView() } else { Text("Connect").bold() }; Spacer() }
                    }
                    .disabled(address.isEmpty || busy)
                    .accessibilityIdentifier("connect")
                }
            }
            .navigationTitle("Second Brain")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func connect() async {
        busy = true
        defer { busy = false }
        error = await app.connect(address: address, password: password)
        if error == nil { _ = await Notifier.shared.requestPermission() }
    }
}

struct ServerView: View {
    @Environment(AppModel.self) private var app
    @State private var permission: UNAuthorizationStatus = .notDetermined
    @State private var confirmDisconnect = false
    @State private var polling = false

    var body: some View {
        List {
            Section("Server") {
                LabeledContent("Address", value: app.config?.baseURL.absoluteString ?? "—")
                LabeledContent("Password", value: app.config?.password == nil ? "none" : "saved")
                if let e = app.connectionError {
                    Label(e, systemImage: "wifi.exclamationmark").foregroundStyle(.red).font(.caption)
                } else if let i = app.info {
                    Label("Connected · brain \(i.version)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
                Button("Disconnect…", role: .destructive) { confirmDisconnect = true }
            }
            Section {
                switch permission {
                case .authorized, .provisional, .ephemeral:
                    Label("Notifications are on", systemImage: "bell.badge.fill").foregroundStyle(.green)
                    PushStatusRow()
                    Button("Send a test from the brain") {
                        Task { await app.run("Sent — it should arrive in a moment") { _ = try await $0.post("/api/push/test") } }
                    }
                    Button {
                        polling = true
                        Task {
                            let n = await Notifier.shared.poll()
                            polling = false
                            app.show(n == 0 ? "Nothing new" : "\(n) new")
                        }
                    } label: { Text(polling ? "Checking…" : "Check for new notifications now") }
                case .denied:
                    Label("Notifications are off for Second Brain", systemImage: "bell.slash").foregroundStyle(.orange)
                    Button("Open iOS Settings") {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }
                default:
                    Button("Turn on notifications") {
                        Task { _ = await Notifier.shared.requestPermission(); await refreshPermission() }
                    }
                }
                NavigationLink("What to be notified about", value: Route.settings)
            } header: {
                Text("Notifications")
            } footer: {
                Text("With Apple push, the brain's notifications arrive the moment something happens. Without it, the app checks when iOS gives it background time and only shows recent ones. Focus timers are set on the phone, so they're always on time.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Connection & Notifications")
        .task { await refreshPermission() }
        .confirmationDialog("Disconnect from this brain?", isPresented: $confirmDisconnect, titleVisibility: .visible) {
            Button("Disconnect", role: .destructive) { app.disconnect() }
        }
    }

    private func refreshPermission() async { permission = await Notifier.shared.status() }
}
