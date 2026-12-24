import SecondBrainKit
import SwiftUI

// MARK: - Colors

extension Color {
    /// "#34C759" → Color. Calendar colors come from the Mac.
    init?(hex: String?) {
        guard var s = hex?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt64(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    /// Dark slate for neutral tiles (no purple anywhere in this app).
    static let slate = Color(red: 0.20, green: 0.24, blue: 0.32)

    static func category(_ item: Item) -> Color {
        if item.kind == "event" { return .red }
        if item.collection != nil { return .orange }
        switch item.category {
        case "promise": return .teal
        case "waiting": return .blue
        default: return .green
        }
    }
}

enum Symbols {
    static func item(_ item: Item) -> String {
        if item.kind == "event" { return "calendar" }
        if item.collection == "gift_ideas" { return "gift" }
        if item.collection == "about_person" { return "person.text.rectangle" }
        if item.collection != nil { return "bookmark" }
        switch item.category {
        case "promise": return "handshake"
        case "waiting": return "hourglass"
        default: return "checklist"
        }
    }

    static func status(_ s: String) -> (String, Color) {
        switch s {
        case "done": return ("checkmark.circle.fill", .green)
        case "needs_review": return ("questionmark.circle.fill", .orange)
        case "failed": return ("exclamationmark.triangle.fill", .red)
        case "skipped", "rejected", "undone": return ("minus.circle", .secondary)
        default: return ("clock", .blue)
        }
    }
}

// MARK: - Avatar

/// A contact photo from the Mac (loaded with the server's password), or initials.
struct AvatarView: View {
    @Environment(AppModel.self) private var app
    var name: String?
    var photo: String?
    var size: CGFloat = 40
    var symbol: String?
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Circle().fill(LinearGradient(colors: [Color(white: 0.72), Color(white: 0.56)], startPoint: .top, endPoint: .bottom))
                if let symbol {
                    Image(systemName: symbol).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(.white)
                } else {
                    Text(Self.initials(name)).font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .task(id: photo) {
            guard let photo, let api = app.api else { image = nil; return }
            image = await ImageCache.shared.image(photo, api: api)
        }
        .accessibilityHidden(true)
    }

    static func initials(_ name: String?) -> String {
        let parts = (name ?? "?").split(separator: " ").prefix(2)
        let s = parts.compactMap { $0.first.map(String.init) }.joined()
        return s.isEmpty ? "?" : s.uppercased()
    }
}

actor ImageCache {
    static let shared = ImageCache()
    private var cache: [String: UIImage] = [:]

    func image(_ path: String, api: BrainAPI) async -> UIImage? {
        if let hit = cache[path] { return hit }
        guard let data = try? await api.imageData(path), let img = UIImage(data: data) else { return nil }
        cache[path] = img
        return img
    }
}

// MARK: - Toast

struct ToastView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let t = app.toast {
            HStack(spacing: 10) {
                Image(systemName: t.isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(t.isError ? .red : .green)
                Text(t.message).font(.subheadline.weight(.medium)).lineLimit(3)
                if let undo = t.undo {
                    Button("Undo") {
                        app.toast = nil
                        Task { await undo() }
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .transition(.move(edge: .top).combined(with: .opacity))
            .onTapGesture { withAnimation { app.toast = nil } }
            .id(t.id)
            .accessibilityIdentifier("toast")
        }
    }
}

// MARK: - Capture

/// Capture, as a sheet (from a person, a widget, the Action button) or as the page behind the tab bar's
/// docked + (`onClose` set: Cancel and Add go back to the tab you were on).
struct CaptureSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    var onClose: (() -> Void)?
    @State private var text = ""
    @State private var busy = false
    @State private var dictation = Dictation()
    @State private var simulated = false   // screenshot mode: show the listening look without a mic
    @FocusState private var focused: Bool

    private var listening: Bool { dictation.listening || simulated }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                TextField("Pick up the dry cleaning Friday, call Mom about Sunday…", text: $text, axis: .vertical)
                    .lineLimit(4...12)
                    .font(.body)
                    .focused($focused)
                    .padding(14)
                    .background(Color(uiColor: .tertiarySystemFill), in: .rect(cornerRadius: Radius.inner, style: .continuous))
                    .accessibilityIdentifier("capture-text")

                HStack {
                    Spacer()
                    MicButton(listening: listening, level: dictation.level) {
                        if listening { stopListening() } else { startListening() }
                    }
                    Spacer()
                }
                .padding(.top, 6)
                if listening {
                    Text("Listening…")
                        .font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
                if let e = dictation.error {
                    Label(e, systemImage: "mic.slash").font(.footnote).foregroundStyle(.orange)
                }
                Spacer()
            }
            .padding()
            .navigationTitle("Capture")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { close() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await send() }
                    } label: {
                        if busy { ProgressView() } else { Text("Add").bold() }
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy)
                    .accessibilityIdentifier("capture-add")
                }
            }
            .onAppear {
                if let seed = app.captureSeed {
                    app.captureSeed = nil
                    text = seed
                }
                if app.captureDictate {
                    app.captureDictate = false
                    startListening()
                } else {
                    focused = true
                }
            }
            .onDisappear { dictation.stop() }
            .onChange(of: dictation.transcript) { _, t in if dictation.listening { text = t } }
            .onChange(of: focused) { _, f in if f && listening { stopListening() } }
            .sensoryFeedback(.start, trigger: dictation.listening) { _, now in now }
        }
    }

    private func startListening() {
        focused = false
        if AppModel.screenshotMode {
            simulated = true
            text = "Pick up the dry cleaning Friday and call Mom about Sunday lunch"
            return
        }
        let current = text
        Task { await dictation.start(prefix: current) }
    }

    private func stopListening() {
        simulated = false
        dictation.stop()
    }

    private func send() async {
        stopListening()
        busy = true
        defer { busy = false }
        let t = text
        if await app.run("Got it", { try await $0.capture(t) }) {
            close()
        }
    }

    private func close() {
        stopListening()
        if let onClose {
            text = ""
            focused = false
            onClose()
        } else {
            dismiss()
        }
    }
}

/// A big glass mic that pulses with your voice while it listens.
private struct MicButton: View {
    var listening: Bool
    var level: Float
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if listening {
                    Circle().fill(Color.red.opacity(0.18))
                        .frame(width: 96 + CGFloat(level) * 40, height: 96 + CGFloat(level) * 40)
                        .animation(.easeOut(duration: 0.12), value: level)
                }
                Image(systemName: listening ? "waveform" : "mic.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .symbolEffect(.variableColor.iterative, isActive: listening)
                    .foregroundStyle(.white)
                    .frame(width: 84, height: 84)
                    .background(listening ? Color.red : Color.blue, in: .circle)
            }
            .frame(width: 140, height: 140)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(listening ? "Stop listening" : "Dictate")
        .accessibilityIdentifier("capture-mic")
    }
}

// MARK: - Loading

/// Loads `T`, shows a spinner the first time, an error with Retry, pull to refresh, and reloads when
/// something changes elsewhere in the app.
struct Loader<T, Content: View>: View {
    @Environment(AppModel.self) private var app
    var load: (BrainAPI) async throws -> T
    @ViewBuilder var content: (T) -> Content
    @State private var value: T?
    @State private var error: String?
    /// When what's on screen is the saved copy (the brain couldn't be reached).
    @State private var offlineSince: Date?

    /// Reloads when `key` changes too, keeping what's on screen until the new value arrives.
    var key: AnyHashable = 0
    private var saveCopy: ((T) -> Void)?
    private var savedCopy: (() -> (T, Date)?)?

    init(key: AnyHashable = 0, _ load: @escaping (BrainAPI) async throws -> T, @ViewBuilder content: @escaping (T) -> Content) {
        self.key = key
        self.load = load
        self.content = content
    }

    var body: some View {
        Group {
            if let value {
                content(value)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        if let since = offlineSince { OfflineBar(since: since) { Task { await reload() } } }
                    }
            } else if let error {
                ContentUnavailableView {
                    Label("Couldn't load", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(error)
                } actions: {
                    Button("Try Again") { Task { await reload() } }.buttonStyle(.borderedProminent)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: [AnyHashable(app.tick), key]) { await reload() }
        .refreshable { await reload() }
    }

    private func reload() async {
        guard let api = app.api else { return }
        do {
            let v = try await load(api)
            value = v
            error = nil
            offlineSince = nil
            saveCopy?(v)
        } catch is CancellationError {
        } catch {
            if (error as? URLError)?.code == .cancelled { return }
            if let saved = savedCopy?(), value == nil || offlineSince != nil {
                value = saved.0       // the last thing that loaded, marked offline
                offlineSince = saved.1
            } else if value == nil {
                self.error = error.localizedDescription
            }
        }
    }
}

extension Loader where T: Codable {
    /// Also keeps a copy on the phone, shown (marked offline) when the brain can't be reached.
    init(key: AnyHashable = 0, saveAs name: String, _ load: @escaping (BrainAPI) async throws -> T,
         @ViewBuilder content: @escaping (T) -> Content) {
        self.init(key: key, load, content: content)
        let file = OfflineStore.url(name)
        saveCopy = { v in OfflineStore.write(v, to: file) }
        savedCopy = { OfflineStore.read(T.self, from: file) }
    }
}

/// Last-loaded copies of Today, People and Lists, in the app's Caches folder.
enum OfflineStore {
    static func url(_ name: String) -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("offline")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = name.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "_" }
        return dir.appendingPathComponent(String(safe) + ".json")
    }

    static func write<T: Encodable>(_ v: T, to url: URL) {
        DispatchQueue.global(qos: .utility).async {
            if let d = try? JSONEncoder().encode(v) { try? d.write(to: url, options: .atomic) }
        }
    }

    static func read<T: Decodable>(_ type: T.Type, from url: URL) -> (T, Date)? {
        guard let d = try? Data(contentsOf: url), let v = try? BrainAPI.decoder.decode(T.self, from: d),
              let at = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        else { return nil }
        return (v, at)
    }
}

struct OfflineBar: View {
    let since: Date
    var retry: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.slash")
            Text("Offline · showing \(since.formatted(.relative(presentation: .named)))")
            Spacer()
            Button("Retry", action: retry).font(.footnote.weight(.semibold))
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.bar)
        .accessibilityElement(children: .combine)
    }
}


// MARK: - Shapes

/// One set of corner sizes, so every card, block and chip matches — and sits well beside the system's own
/// rounded sections and Liquid Glass bars.
enum Radius {
    /// Cards on a grouped background (the same roundness as an inset-grouped list section).
    static let card: CGFloat = 24
    /// Blocks inside a card or row: timeline events, text boxes.
    static let inner: CGFloat = 14
    /// Small tags, stamps and tiles.
    static let chip: CGFloat = 10
}

// MARK: - Small pieces

struct Pill: View {
    var text: String
    var color: Color = .secondary
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: .capsule)
    }
}

struct IconTile: View {
    var symbol: String
    var color: Color
    var size: CGFloat = 30
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: .rect(cornerRadius: size * 0.28))
    }
}

struct CheckCircle: View {
    var on: Bool
    var color: Color = .blue
    var body: some View {
        ZStack {
            Circle().strokeBorder(on ? color : Color.secondary.opacity(0.5), lineWidth: 2)
            if on {
                Circle().fill(color)
                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
            }
        }
        .frame(width: 24, height: 24)
        .animation(.spring(duration: 0.25), value: on)
    }
}

extension String {
    var nonEmpty: String? { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : self }
}

/// Snooze (tomorrow / 3 days / next week) and Dismiss for a nudge — People's Needs attention and the
/// "Call Mom" card in Plan my day. Use inside a Menu or a context menu.
struct NudgeMenu: View {
    var dismissLabel = "Dismiss"
    var act: (NudgeAction, Int?) -> Void

    var body: some View {
        Menu {
            Button("Tomorrow") { act(.snooze, 1) }
            Button("In 3 Days") { act(.snooze, 3) }
            Button("Next Week") { act(.snooze, 7) }
        } label: {
            Label("Snooze", systemImage: "moon.zzz")
        }
        Button(role: .destructive) { act(.dismiss, nil) } label: { Label(dismissLabel, systemImage: "xmark") }
    }

    /// "Thursday" / "tomorrow" for a toast.
    static func until(_ days: Int) -> String {
        if days == 1 { return "tomorrow" }
        let d = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
        return days < 7 ? d.formatted(.dateTime.weekday(.wide)) : d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}
