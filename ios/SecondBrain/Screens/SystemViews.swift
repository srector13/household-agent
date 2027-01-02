import SecondBrainKit
import SwiftUI
import UserNotifications

// MARK: - More

/// Settings → App Icon: four marks, each on black or white.
struct AppIconPage: View {
    var body: some View {
        List {
            Section {
                AppIconPicker()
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
                Button {
                    if let cfg = app.config { UIPasteboard.general.string = WidgetConnection.code(for: cfg); copied = true }
                } label: {
                    Label(copied ? "Copied" : "Copy Connection Code", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .disabled(app.config == nil)
            } footer: {
                Text("Paste it once into a Second Brain widget (Edit Widget) and into the Share sheet.")
            }
            WidgetFadeSection()
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Widgets & Share")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// How long other people's overdue to-dos stay on the widget before they fade into "N more".
private struct WidgetFadeSection: View {
    @Environment(AppModel.self) private var app
    @State private var store: SettingsStore?

    private static let choices = [0, 1, 2, 3, 5, 7, 14]

    var body: some View {
        Section {
            if let store {
                Picker("Hide Others' Overdue After", selection: Binding(
                    get: { store.int("rules.fade_others_days") },
                    set: { store.set("rules.fade_others_days", .number(Double($0))) })) {
                    ForEach(Self.choices, id: \.self) { d in
                        Text(d == 0 ? "Never" : d == 1 ? "1 Day" : "\(d) Days").tag(d)
                    }
                }
                .accessibilityIdentifier("fade-others-days")
            } else {
                HStack { Text("Hide Others' Overdue After"); Spacer(); ProgressView() }
            }
        } header: {
            Text("Widgets")
        } footer: {
            Text("They stay on Today. Your own to-dos never hide.")
        }
        .task {
            if store == nil, let s = try? await app.api?.settings() { store = SettingsStore(s, app: app) }
        }
    }
}

/// Whether notifications come straight from Apple, and if not, what's missing.
private struct PushStatusRow: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let brainReady = app.info?.apns ?? false
        let n = Notifier.shared
        if n.nativePush && brainReady {
            Label("Apple Push Is On", systemImage: "bolt.fill").foregroundStyle(.green)
        } else if let problem = n.pushProblem {
            VStack(alignment: .leading, spacing: 4) {
                Label("Apple Push Isn't Available", systemImage: "bolt.slash").foregroundStyle(.orange)
                Text(problem).font(.footnote).foregroundStyle(.secondary)
            }
        } else if !brainReady {
            VStack(alignment: .leading, spacing: 4) {
                Label("The Brain Needs Your APNs Key", systemImage: "key").foregroundStyle(.orange)
                Text("Settings → Advanced → Apple Push")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        } else {
            Label("Connecting to Apple Push…", systemImage: "bolt").foregroundStyle(.secondary)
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
                LabeledContent("Uptime", value: ago(h.brainUptimeS).replacingOccurrences(of: " ago", with: ""))
            }

            Section("Today") {
                LabeledContent("Messages", value: "\(s.today["messages"] ?? 0)")
                LabeledContent("Added", value: "\(s.today["created"] ?? 0)")
                LabeledContent("To Review", value: "\(s.review)")
                LabeledContent("Failed (24 h)", value: "\(s.failed24h)")
                if let p50 = s.latency.p50 { LabeledContent("Model Speed", value: "\(p50) ms") }
            }

            Section("Last 24 Hours") {
                FunnelView(funnel: s.funnel)
            }

            Section("14 Days") {
                DailyChart(days: s.daily).frame(height: 120)
            }

            if !s.commands.isEmpty {
                Section("Waiting for the Mac") {
                    ForEach(s.commands) { c in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.title ?? c.op.replacingOccurrences(of: "_", with: " ")).font(.subheadline.weight(.medium))
                            Text("\(c.status) · \(c.sender ?? "") · \(BrainDate.ago(c.createdAt))").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if !s.alerts.isEmpty {
                Section("Alerts") {
                    ForEach(s.alerts) { a in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.message).font(.subheadline)
                            Text("\(a.kind) · \(BrainDate.ago(a.createdAt))").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section {
                Button { Task { await app.run("Backup saved") { _ = try await $0.post("/api/system/backup") } } } label: {
                    Label("Back Up Now", systemImage: "externaldrive")
                }
                Button { Task { await app.run("Test alert sent") { _ = try await $0.post("/api/system/test-alert") } } } label: {
                    Label("Send Test Alert", systemImage: "bell")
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
                Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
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
                    Text(step.1).font(.footnote).frame(width: 120, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(step.2.gradient).frame(width: max(4, g.size.width * Double(n) / Double(top)))
                    }
                    .frame(height: 10)
                    Text("\(n)").font(.footnote.monospacedDigit()).frame(width: 30, alignment: .trailing)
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
                        Text("Connect to Your Brain").font(.title2.bold())
                        Text("Enter its Tailscale address.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                Section {
                    TextField("100.101.102.103:8080 or https://brain.tailnet.ts.net", text: $address)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("server-address")
                    SecureField("Password (Optional)", text: $password)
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
                Section {
                    // Reinstalled with a different certificate? The Keychain backup can't follow, but the code can:
                    // copy it on another device (Settings → Widgets & Share) or from Windows, then paste here.
                    PasteButton(payloadType: String.self) { strings in
                        guard let code = strings.first, let cfg = WidgetConnection.config(from: code) else {
                            error = "That isn't a Second Brain connection code."
                            return
                        }
                        address = cfg.baseURL.absoluteString
                        password = cfg.password ?? ""
                        Task { await connect() }
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                } footer: {
                    Text("Or paste a connection code from another device.")
                        .frame(maxWidth: .infinity).multilineTextAlignment(.center)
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
                LabeledContent("Password", value: app.config?.password == nil ? "None" : "Saved")
                if let e = app.connectionError {
                    Label(e, systemImage: "wifi.exclamationmark").foregroundStyle(.red).font(.footnote)
                } else if let i = app.info {
                    Label("Connected · brain \(i.version)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
                Button("Disconnect…", role: .destructive) { confirmDisconnect = true }
            }
            Section {
                switch permission {
                case .authorized, .provisional, .ephemeral:
                    Label("Notifications Are On", systemImage: "bell.badge.fill").foregroundStyle(.green)
                    PushStatusRow()
                    Button("Send a Test") {
                        Task { await app.run("Sent — it should arrive in a moment") { _ = try await $0.post("/api/push/test") } }
                    }
                    Button {
                        polling = true
                        Task {
                            let n = await Notifier.shared.poll()
                            polling = false
                            app.show(n == 0 ? "Nothing new" : "\(n) new")
                        }
                    } label: { Text(polling ? "Checking…" : "Check Now") }
                case .denied:
                    Label("Notifications Are Off", systemImage: "bell.slash").foregroundStyle(.orange)
                    Button("Open iOS Settings") {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }
                default:
                    Button("Turn On Notifications") {
                        Task { _ = await Notifier.shared.requestPermission(); await refreshPermission() }
                    }
                }
            } header: {
                Text("Notifications")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Connection")
        .task { await refreshPermission() }
        .confirmationDialog("Disconnect from this brain?", isPresented: $confirmDisconnect, titleVisibility: .visible) {
            Button("Disconnect", role: .destructive) { app.disconnect() }
        }
    }

    private func refreshPermission() async { permission = await Notifier.shared.status() }
}
