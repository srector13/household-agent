import SecondBrainKit
import SwiftUI

// MARK: - The choices

/// One row of the Move list.
struct MoveChoice: Identifiable, Hashable {
    let key: String
    let title: String
    let symbol: String
    /// Where it lands: "5:30 PM", "Sun, 7:30 AM", "Mon, Dec 28". Empty for No Date.
    let value: String
    let target: MoveTarget

    var id: String { key }

    /// Sends it to Someday.
    static let noDate = MoveChoice(key: "nodate", title: "No Date", symbol: "tray", value: "", target: .noDate)
}

/// The Move rows, from the brain's presets: one rule for every to-do, on every client.
enum MoveChoices {
    /// The presets the list shows, in its order. The brain also has "weekend"; it is not one of the rows.
    private static let rows: [(key: String, title: String, symbol: String)] = [
        ("later", "Later Today", "clock.arrow.circlepath"),
        ("tonight", "This Evening", "moon"),
        ("tomorrow", "Tomorrow", "sunrise"),
        ("nextweek", "Next Week", "calendar"),
    ]

    /// The rows before the brain has answered: the right shape, nothing to tap.
    static let placeholders: [MoveChoice] = rows.map {
        MoveChoice(key: $0.key, title: $0.title, symbol: $0.symbol, value: "", target: .noDate)
    }

    /// The presets on offer right now (Later Today and This Evening go as the day runs out).
    static func load(for todos: [TodoRef], api: BrainAPI) async -> [MoveChoice] {
        let options = await presets(for: todos, api: api)
        return rows.compactMap { row -> MoveChoice? in
            guard let option = options.first(where: { $0.key == row.key }) else { return nil }
            return MoveChoice(key: row.key, title: row.title, symbol: row.symbol, value: landing(option),
                              target: MoveTarget(due: option.due, dueTime: option.dueTime, preset: row.key))
        }
    }

    private static func presets(for todos: [TodoRef], api: BrainAPI) async -> [SnoozeOptions.Option] {
        // Tomorrow and Next Week keep a to-do's own time. Several at once land in the morning.
        let one = todos.count == 1 ? todos.first : nil
        var ownTime: String?
        if let one, one.itemId != nil, let time = one.dueTime { ownTime = String(time.prefix(5)) }
        if let got = try? await api.moveOptions(appleId: one?.appleId, dueTime: ownTime) {
            return got.options
        }
        // A brain from before 0.32 has no move-options, but its own to-dos have theirs.
        if let id = one?.itemId, let got = try? await api.snoozeOptions(id) {
            return got.options
        }
        return []
    }

    private static func landing(_ option: SnoozeOptions.Option) -> String {
        let clock = BrainDate.clock(option.dueTime) ?? ""
        guard let day = BrainDate.day(option.due) else { return clock }
        switch option.key {
        case "later", "tonight": return clock
        case "tomorrow": return DayWords.weekday(day, short: true) + ", " + clock
        default: return BrainDate.shortDay(day)
        }
    }
}

// MARK: - The list

/// The rows of Move: the brain's presets, No Date and Pick a Date. Pushed inside the to-do sheet, or
/// the whole of `MoveSheet`. It works for one to-do or several ("Move All"), of either kind.
struct MoveList: View {
    @Environment(AppModel.self) private var app

    private let todos: [TodoRef]
    private let title: String
    private let close: () -> Void
    private let onMoved: () -> Void

    @State private var presets: [MoveChoice]?
    @State private var working = false
    @State private var picking = false
    @State private var picked = false

    /// - Parameters:
    ///   - title: the bar's title; "Move" when nil, "2 Overdue" for Move All.
    ///   - close: closes the sheet this is in (a pushed page cannot do that itself).
    ///   - onMoved: after a move has been made and its toast is up.
    init(_ todos: [TodoRef], title: String? = nil, close: @escaping () -> Void, onMoved: @escaping () -> Void) {
        self.todos = todos
        self.title = title ?? "Move"
        self.close = close
        self.onMoved = onMoved
    }

    var body: some View {
        ScrollView {
            ListCard {
                ForEach(presets ?? MoveChoices.placeholders) { choice in
                    row(choice)
                        .redacted(reason: presets == nil ? .placeholder : [])
                }
                if todos.contains(where: { $0.due != nil }) {
                    row(.noDate)
                }
                BrainRow(lead: .glyph(symbol: "calendar.badge.clock"), title: "Pick a Date",
                         id: "action-Pick a Date") { picking = true }
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.s)
            .padding(.bottom, Space.l)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { close() } }
        }
        .task {
            guard presets == nil, let api = app.api else { return }
            presets = await MoveChoices.load(for: todos, api: api)
        }
        // The picker closes first; only then does the sheet under it go.
        .sheet(isPresented: $picking, onDismiss: { if picked { onMoved() } }) {
            DatePickSheet(todos) { picked = true }
        }
    }

    private func row(_ choice: MoveChoice) -> some View {
        BrainRow(lead: .glyph(symbol: choice.symbol), title: choice.title,
                 trailing: choice.value.isEmpty ? .none : .count(choice.value, chevron: false),
                 id: "action-" + choice.title) {
            Task { await pick(choice) }
        }
    }

    private func pick(_ choice: MoveChoice) async {
        // A placeholder row has nowhere to send it yet.
        guard !working, presets != nil || choice == .noDate else { return }
        working = true
        let ok = await TodoWork.move(todos, to: choice.target, app: app)
        working = false
        if ok { onMoved() }
    }
}

/// Move on its own, at half height: what a swipe to Later and "Move All" open.
struct MoveSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let todos: [TodoRef]
    private let title: String?

    init(_ todos: [TodoRef], title: String? = nil) {
        self.todos = todos
        self.title = title
    }

    var body: some View {
        NavigationStack {
            MoveList(todos, title: title, close: { dismiss() }, onMoved: { dismiss() })
        }
        .presentationDetents([.medium, .large])
        .sheetGround()
    }
}

// MARK: - Pick a Date

/// A day, and a time if you want one, for one to-do or several.
struct DatePickSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    private let todos: [TodoRef]
    private let onMoved: () -> Void

    @State private var date: Date
    @State private var withTime: Bool
    @State private var busy = false

    /// - Parameter onMoved: after the move has been made, as this sheet closes.
    init(_ todos: [TodoRef], onMoved: @escaping () -> Void = {}) {
        self.todos = todos
        self.onMoved = onMoved
        let start = Self.start(todos.count == 1 ? todos.first : nil)
        _date = State(initialValue: start.date)
        _withTime = State(initialValue: start.timed)
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Day", selection: $date, displayedComponents: .date)
                    .accessibilityIdentifier("pick-day")
                Toggle("Time", isOn: $withTime.animation())
                if withTime {
                    DatePicker("Time", selection: $date, displayedComponents: .hourAndMinute)
                }
            }
            .navigationTitle("Pick a Date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .bold()
                        .disabled(busy)
                        .accessibilityIdentifier("pick-save")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// Where the pickers start: the to-do's own day and time when it is still ahead, otherwise today.
    private static func start(_ todo: TodoRef?) -> (date: Date, timed: Bool) {
        let cal = Calendar.current
        let now = Date()
        let day = BrainDate.day(todo?.due).flatMap { cal.startOfDay(for: $0) >= cal.startOfDay(for: now) ? $0 : nil }
        var parts = cal.dateComponents([.year, .month, .day], from: day ?? now)
        let clock = todo?.dueTime?.split(separator: ":").compactMap { Int($0) } ?? []
        if clock.count >= 2 {
            parts.hour = clock[0]
            parts.minute = clock[1]
            return (cal.date(from: parts) ?? now, true)
        }
        parts.hour = 9
        return (cal.date(from: parts) ?? now, false)
    }

    private func save() async {
        busy = true
        let target = MoveTarget(due: BrainDate.dayString(date), dueTime: withTime ? BrainDate.timeString(date) : nil)
        let ok = await TodoWork.move(todos, to: target, app: app)
        busy = false
        guard ok else { return }
        onMoved()
        dismiss()
    }
}

// MARK: - Move to Aisle

/// A shopping list's aisles, with a tick on the one the grocery is in.
struct AisleList: View {
    @Environment(AppModel.self) private var app

    private let todo: TodoRef
    private let close: () -> Void
    private let onMoved: () -> Void

    @State private var working = false

    init(_ todo: TodoRef, close: @escaping () -> Void, onMoved: @escaping () -> Void) {
        self.todo = todo
        self.close = close
        self.onMoved = onMoved
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                FitTitle(todo.title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, Space.l)
                ListCard {
                    ForEach(todo.aisles, id: \.self) { aisle in
                        let current = aisle == todo.aisle
                        BrainRow(lead: .glyph(symbol: "checkmark", color: current ? Color.accentColor : Color.clear),
                                 title: aisle, id: "aisle-" + aisle) {
                            Task { await pick(aisle) }
                        }
                        .accessibilityValue(current ? "Current" : "")
                    }
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.s)
            .padding(.bottom, Space.l)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { close() } }
        }
    }

    private func pick(_ aisle: String) async {
        guard !working else { return }
        guard aisle != todo.aisle else { onMoved(); return }
        working = true
        let ok = await TodoWork.setAisle(todo, aisle, app: app)
        working = false
        if ok { onMoved() }
    }
}

/// Move to Aisle on its own, at half height: what a grocery's Aisle swipe opens.
struct AisleSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let todo: TodoRef

    init(_ todo: TodoRef) {
        self.todo = todo
    }

    var body: some View {
        NavigationStack {
            AisleList(todo, close: { dismiss() }, onMoved: { dismiss() })
        }
        .presentationDetents([.medium, .large])
        .sheetGround()
    }
}
