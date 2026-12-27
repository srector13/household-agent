import SecondBrainKit
import SwiftUI

// Content follows Apple's own iOS 26 apps (Reminders, Mail, Contacts): plain grouped lists, a
// check circle, one line of metadata, details in a sheet. Liquid Glass stays in the navigation
// layer (tab bar, toolbars) — never on rows or cards.

// MARK: - Reminders-style item row

/// One item, like a row in Reminders: check circle (or a symbol for events / saved notes), the
/// title, and one line of metadata. Tap for details; swipe or long-press for actions.
struct ReminderRow: View {
    @Environment(AppModel.self) private var app
    let item: Item
    var showPerson = true
    var showCollection = true
    @State private var done: Bool?
    @State private var sheet: BrainSheet?

    var body: some View {
        acted(row(done ?? item.isDone))
            .brainSheets($sheet)
    }

    private func row(_ isDone: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            leading(isDone)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .foregroundStyle(isDone || item.isGone ? .secondary : .primary)
                    .strikethrough(item.isGone)
                if let step = item.firstStep, item.isOpen {
                    Text("Start: \(step)").font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
                if let meta = RowMeta.text(for: item, showPerson: showPerson, showCollection: showCollection) {
                    meta.font(.subheadline).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if item.url != nil {
                Image(systemName: "link").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .contentShape(.rect)
        .onTapGesture {
            if item.kind == "event" {
                sheet = BrainSheet.event(EventRef(item))
            } else {
                sheet = BrainSheet.todo(TodoRef(item))
            }
        }
    }

    /// An event has a menu of its own; everything else swipes and ticks like a to-do.
    @ViewBuilder
    private func acted<Row: View>(_ row: Row) -> some View {
        if item.kind == "event" {
            row.eventActions(EventRef(item), sheet: $sheet)
        } else {
            row.todoActions(TodoRef(item), sheet: $sheet)
        }
    }

    @ViewBuilder
    private func leading(_ isDone: Bool) -> some View {
        if item.isReminder && item.collection == nil && (item.isOpen || item.isDone) && item.status != "proposed" {
            Button {
                let on = !isDone
                done = on
                Task { if !(await TodoWork.setDone(TodoRef(item), on, app: app)) { done = nil } }
            } label: {
                Image(systemName: isDone ? "largecircle.fill.circle" : "circle")
                    .font(.title3)
                    .foregroundStyle(isDone ? Color.accentColor : Color.secondary.opacity(0.6))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(isDone ? "Mark Not Done" : "Mark Done")
        } else {
            Image(systemName: Symbols.item(item))
                .font(.body)
                .foregroundStyle(Color.category(item))
                .frame(width: 24)
        }
    }
}

/// The metadata line under a row: when (red if late) · where · who.
enum RowMeta {
    static func text(for item: Item, showPerson: Bool = true, showCollection: Bool = true, now: Date = Date()) -> Text? {
        var parts: [Text] = []
        if item.kind == "event", let s = BrainDate.parse(item.start) {
            parts.append(Text(item.allDay ? BrainDate.niceDay(s) : "\(BrainDate.niceDay(s)), \(BrainDate.time(s))"))
        } else if let d = BrainDate.day(item.due) {
            let late = item.isOpen && Calendar.current.startOfDay(for: d) < Calendar.current.startOfDay(for: now)
            let when = BrainDate.due(item.due, item.dueTime, now: now) ?? ""
            parts.append(Text(item.category == "waiting" ? "Expected \(when)" : when).foregroundStyle(late ? Color.red : Color.secondary))
        }
        switch item.category {
        case "promise": parts.append(Text("Promised \(item.person ?? "")"))
        case "waiting": parts.append(Text("Waiting on \(item.person ?? "")"))
        default:
            if let c = item.collectionLabel { if showCollection { parts.append(Text(c)) } }
            else if let l = item.list, item.kind == "event" || l != "Household" { parts.append(Text(l)) }
            if showPerson, let p = item.person { parts.append(Text(p)) }
        }
        guard !parts.isEmpty else { return nil }
        return parts.dropFirst().reduce(parts[0]) { $0 + Text("  ·  ").foregroundStyle(.tertiary) + $1 }
            .foregroundStyle(.secondary)
    }
}

// MARK: - Item details

/// The sheet for anything Second Brain made, when the caller holds the whole item: the event sheet
/// for an event, the to-do sheet for everything else.
struct ItemDetailSheet: View {
    let item: Item

    var body: some View {
        if item.kind == "event" {
            EventSheet(EventRef(item))
        } else {
            TodoSheet(TodoRef(item), item: item)
        }
    }
}

// MARK: - Steps

/// Small steps you can tick off, add or swipe away. Ticking them doesn't finish the item — you do.
struct StepsChecklist: View {
    @Environment(AppModel.self) private var app
    let item: Item
    @State private var steps: [String] = []
    @State private var done: Set<Int> = []
    @State private var newStep = ""
    @State private var loaded = false
    @State private var thinking = false
    @FocusState private var adding: Bool

    var body: some View {
        Section {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                Button { Task { await run { try await $0.steps(item.id, toggle: i) } } } label: {
                    HStack(spacing: 12) {
                        Image(systemName: done.contains(i) ? "checkmark.circle.fill" : "circle")
                            .font(.title3).foregroundStyle(done.contains(i) ? Color.accentColor : Color.secondary.opacity(0.6))
                        Text(s).strikethrough(done.contains(i)).foregroundStyle(done.contains(i) ? .secondary : .primary)
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .swipeActions {
                    Button("Delete", role: .destructive) { Task { await run { try await $0.steps(item.id, remove: i) } } }
                }
                .sensoryFeedback(.success, trigger: done.contains(i))
            }
            Button { Task { await magic() } } label: {
                HStack(spacing: 12) {
                    Image(systemName: "wand.and.stars").font(.title3).foregroundStyle(.tint)
                        .symbolEffect(.pulse, isActive: thinking)
                    Text(steps.isEmpty ? "Break It Down" : "Break It Down Again")
                        .foregroundStyle(.tint)
                    if thinking { ProgressView() }
                }
            }
            .disabled(thinking)
            .accessibilityIdentifier("break-it-down")
            HStack(spacing: 12) {
                Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(.tint)
                TextField("Add a Step", text: $newStep)
                    .focused($adding)
                    .submitLabel(.done)
                    .onSubmit { Task { await add() } }
            }
        } header: {
            Text(steps.isEmpty ? "Steps" : "Steps · \(done.count) of \(steps.count)")
        }
        .onAppear {
            guard !loaded else { return }
            steps = item.steps
            done = Set(item.stepsDone)
            loaded = true
        }
    }

    /// Your model writes a tiny first step and a few more (replaces the current steps).
    private func magic() async {
        guard let api = app.api else { return }
        thinking = true
        defer { thinking = false }
        do {
            _ = try await api.breakdown(item.id)
            let it = try await api.item(item.id)
            withAnimation {
                steps = it.steps
                done = Set(it.stepsDone)
            }
            app.changed()
        } catch {
            app.show(error.localizedDescription, error: true)
        }
    }

    private func add() async {
        guard let s = newStep.nonEmpty?.trimmingCharacters(in: .whitespaces) else { return }
        newStep = ""
        await run { try await $0.steps(item.id, add: s) }
        adding = true
    }

    private func run(_ call: @escaping (BrainAPI) async throws -> Item) async {
        guard let api = app.api else { return }
        do {
            let it = try await call(api)
            withAnimation {
                steps = it.steps
                done = Set(it.stepsDone)
            }
        } catch {
            app.show(error.localizedDescription, error: true)
        }
    }
}

// MARK: - Mail-style message row

struct MessageRow: View {
    let m: Message
    var showStatus = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            avatar
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.headline).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(BrainDate.ago(m.receivedAt)).font(.subheadline).foregroundStyle(.secondary)
                }
                Text((m.subject.map { "\($0) — " } ?? "") + m.text)
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                if !m.actions.isEmpty {
                    Label(m.actions.map(\.title).joined(separator: ", "),
                          systemImage: m.actions.contains { $0.type == "create_event" } ? "calendar" : "checklist")
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                if showStatus && m.status != "done" {
                    Label(m.statusLabel + (m.reason.map { " · \($0.replacingOccurrences(of: "_", with: " "))" } ?? ""),
                          systemImage: Symbols.status(m.status).0)
                        .font(.footnote).foregroundStyle(Symbols.status(m.status).1).lineLimit(2)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var title: String {
        if m.source == "capture" { return "Quick capture" }
        return (m.fromMe ? "You → " : "") + (m.sender ?? "?")
    }

    @ViewBuilder private var avatar: some View {
        switch m.source {
        case "mail": AvatarView(name: m.sender, size: 40, symbol: "envelope.fill")
        case "capture": AvatarView(name: "Me", size: 40, symbol: "plus.bubble.fill")
        default:
            if m.fromMe { AvatarView(name: "Me", size: 40, symbol: "arrowshape.turn.up.left.fill") }
            else { AvatarView(name: m.sender, photo: m.photo, size: 40) }
        }
    }
}

// MARK: - Section header with a trailing action

/// A title-case section header with an optional trailing control (like "Coming Up   See All").
struct HeaderRow<Trailing: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: String, detail: String? = nil, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.detail = detail
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
            if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
            Spacer()
            trailing().font(.subheadline.weight(.regular)).textCase(nil)
        }
        .textCase(nil)
    }
}

extension HeaderRow where Trailing == EmptyView {
    init(_ title: String, detail: String? = nil) {
        self.init(title, detail: detail) { EmptyView() }
    }
}
