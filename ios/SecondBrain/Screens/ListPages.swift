import Observation
import SecondBrainKit
import SwiftUI
import UIKit

// The pages a list opens: a smart list (Today, Upcoming, Waiting On, Someday) and one of your own
// lists, which is either a to-do list or a shopping list. Each is one card with slim labels inside it.

// MARK: - Ticks made on this visit

/// A page's record of what was ticked while it was open, and the two seconds it waits after the last
/// touch before every struck row moves into the finished group together.
@MainActor
@Observable
final class ListsTicks {
    private(set) var record = ListTickRecord()
    /// Goes up each time struck rows move, so the page can open its finished group.
    private(set) var settled = 0
    /// A finger is scrolling the list: nothing moves under it.
    @ObservationIgnored private var touching = false
    @ObservationIgnored private var timer: Task<Void, Never>?

    /// The list is being scrolled, or has come to rest: the two seconds start again from there.
    func setTouching(_ on: Bool) {
        guard touching != on else { return }
        touching = on
        restart()
    }

    func tick(_ line: ListLine, _ on: Bool) {
        if on {
            record.tick(line)
        } else {
            record.untick(line.id)
        }
        restart()
    }

    /// Un-ticks a row of the finished group.
    func untick(_ id: String) {
        record.untick(id)
        restart()
    }

    /// Every struck row moves now: the page is left, the finished group is opened, something is added.
    func settleNow() {
        timer?.cancel()
        timer = nil
        guard record.settling else { return }
        // Reduce Motion: no rows sliding past each other.
        if UIAccessibility.isReduceMotionEnabled {
            record.settle()
            settled += 1
        } else {
            withAnimation(.snappy) {
                record.settle()
                settled += 1
            }
        }
    }

    func reconcile(open: Set<String>, finished: Set<String>) {
        guard !record.settling else { return }
        record.reconcile(open: open, finished: finished)
    }

    private func restart() {
        timer?.cancel()
        timer = nil
        guard record.settling, !touching else { return }
        // With VoiceOver or Switch Control on, focus must never move by itself: struck rows stay until
        // the page is left or the finished group is opened.
        if UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning { return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.settleNow()
        }
    }
}

// MARK: - The rows under one label

/// One label of a card and the to-dos under it.
struct ListsGroupRows: View {
    let group: ListLineGroup
    /// The first rows of the card: no hairline above.
    let first: Bool
    /// Name the list in each row's meta (a smart list holding several lists).
    var showList = false
    /// On a shopping list drawn flat: each row's aisle, by row id.
    var aisleByLine: [String: String] = [:]
    var aisles: [String] = []
    var wholeRowTicks = false
    let ticks: ListsTicks
    var flash: String?
    @Binding var sheet: BrainSheet?
    let tick: (ListLine, Bool) -> Void
    let record: (ListLine, Bool) -> Void
    var moveAll: (([ListLine]) -> Void)?

    var body: some View {
        if group.kind != .plain {
            label.listsCardRow(first ? ListsRule.bare : ListsRule.label)
        }
        ForEach(Array(group.lines.enumerated()), id: \.element.id) { index, line in
            row(line, index: index)
        }
    }

    private func row(_ line: ListLine, index: Int) -> some View {
        let struck = ticks.record.isStruck(line.id)
        let ruleAbove: ListsRule = index == 0 && (group.kind != .plain || first) ? ListsRule.bare : ListsRule.text
        return ListsTodoRow(line: line, when: group.when,
                            listName: showList && group.kind != .list ? ListGroups.listName(line) : nil,
                            showWho: group.kind != .person, aisle: aisleByLine[line.id], aisles: aisles,
                            done: struck, struck: struck, wholeRowTicks: wholeRowTicks, flash: flash == line.id,
                            rule: ruleAbove, sheet: $sheet, tick: tick, record: record)
    }

    @ViewBuilder private var label: some View {
        switch group.kind {
        case .overdue:
            ListsLabel(group.title, titleColor: Tone.red, actionTitle: moveAll == nil ? nil : "Move All",
                       actionID: "move-all", action: moveAllAction)
        case .person:
            ListsLabel(group.title, lead: .photo(name: group.title, photo: group.person?.photo))
        case .list:
            ListsLabel(group.title, lead: .dot(Color(hex: group.color) ?? Color(uiColor: .systemGray)))
        case .day, .month, .noDate, .justYou, .aisle, .plain:
            ListsLabel(group.title, detail: group.detail)
        }
    }

    private var moveAllAction: (() -> Void)? {
        guard let moveAll else { return nil }
        let lines = group.lines
        return { moveAll(lines) }
    }
}

/// A finished group of a card: its row, and under it (when open) what it holds.
struct ListsFinishedGroup: View {
    let title: String
    let items: [ListFinishedItem]
    let isOpen: Bool
    /// The first row of the card: no hairline above.
    var first = false
    var color: Color?
    var wholeRowRestores = false
    let toggle: () -> Void
    let restore: (ListFinishedItem) -> Void

    var body: some View {
        FinishedGroupRow(title, count: items.count, isOpen: isOpen, id: "finished-group", action: toggle)
            .listsCardRow(first ? ListsRule.bare : ListsRule.label)
        if isOpen {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                ListsFinishedRow(item: item, color: color, wholeRowRestores: wholeRowRestores,
                                 rule: index == 0 ? ListsRule.bare : ListsRule.text, restore: restore)
            }
        }
    }
}

// MARK: - Smart lists (Today, Upcoming, Waiting On, Someday)

/// One smart list across Second Brain's to-dos and your own reminders, grouped by day, by person or
/// by list. The grouping is in the "…" menu and is remembered for each list.
struct SmartListPage: View {
    private let key: String
    @AppStorage private var groupingRaw: String

    init(key: String) {
        self.key = key
        _groupingRaw = AppStorage(wrappedValue: "", "lists.group.smart." + key)
    }

    var body: some View {
        ListsLoader(key: key, saveAs: "lists.smart." + key, { [key] api in try await api.smartList(key).entries }) { state in
            SmartListBody(key: key, state: state, grouping: grouping, setGrouping: { groupingRaw = $0.rawValue })
        }
        .id(key)
    }

    private var grouping: ListGrouping {
        ListGrouping(rawValue: groupingRaw) ?? ListGrouping.start(forSmart: key)
    }

    static func title(_ key: String) -> String {
        switch key {
        case "today": return "Today"
        case "upcoming": return "Upcoming"
        case "waiting": return "Waiting On"
        case "someday": return "Someday"
        default: return key.capitalized
        }
    }
}

private struct SmartListBody: View {
    @Environment(AppModel.self) private var app

    let key: String
    let state: ListsLoadState<[ListLine]>
    let grouping: ListGrouping
    let setGrouping: (ListGrouping) -> Void

    @State private var ticks = ListsTicks()
    @State private var frozen: [ListLine]?
    @State private var sheet: BrainSheet?
    @State private var finishedOpen = false

    var body: some View {
        ListsPage(SmartListPage.title(key)) {
            if let since = state.offlineSince {
                Section { ListsOfflineRow(since: since, retry: state.reload) }
            }
            content
        }
        .toolbar {
            if !open.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { menu }
            }
        }
        .brainSheets($sheet, onTick: { todo, on in recordSheetTick(todo, on) })
        .onScrollPhaseChange { _, phase in ticks.setTouching(phase != .idle) }
        .onChange(of: ticks.settled) { _, _ in
            frozen = nil
            finishedOpen = true
        }
        .onChange(of: state.value) { _, now in reconcile(now) }
        .onDisappear { ticks.settleNow() }
    }

    // MARK: Data

    /// What is drawn: held still while a ticked row waits to move.
    private var lines: [ListLine]? {
        if ticks.record.settling, let frozen { return frozen }
        return state.value
    }

    private var open: [ListLine] {
        (lines ?? []).filter { !ticks.record.isSunk($0.id) }
    }

    private var finished: [ListFinishedItem] {
        ticks.record.sunkLines.map { ListFinishedItem($0) }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        if lines != nil {
            if open.isEmpty {
                Section {
                    ListsStateRow(block: StateBlock(symbol: "checkmark.circle", title: "All Clear"))
                }
            }
            if !open.isEmpty || !finished.isEmpty {
                Section { card }
            }
        } else if state.failed {
            Section { ListsStateRow(block: StateBlock.unreachable(retry: state.reload)) }
        } else {
            Section { ListsPlaceholderRows() }
        }
    }

    @ViewBuilder private var card: some View {
        let groups = ListGroups.groups(open, by: grouping)
        let severalLists = !ListGroups.oneList(open)
        ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
            ListsGroupRows(group: group, first: index == 0, showList: severalLists, ticks: ticks, sheet: $sheet,
                           tick: tick, record: record, moveAll: moveAll)
        }
        if !finished.isEmpty {
            ListsFinishedGroup(title: "Completed", items: finished, isOpen: finishedOpen, first: open.isEmpty,
                               toggle: toggleFinished, restore: restore)
        }
    }

    private var menu: some View {
        Menu {
            Picker("Group By", selection: Binding(get: { grouping }, set: { setGrouping($0) })) {
                ForEach(ListGrouping.allCases) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("More")
        .accessibilityIdentifier("list-menu")
    }

    // MARK: Actions

    private func tick(_ line: ListLine, _ on: Bool) {
        record(line, on)
        Task {
            let ok = await TodoWork.setDone(TodoRef(line), on, app: app, toast: false)
            if !ok { record(line, !on) }
        }
    }

    private func record(_ line: ListLine, _ on: Bool) {
        if on, !ticks.record.settling { frozen = state.value }
        ticks.tick(line, on)
    }

    private func recordSheetTick(_ todo: TodoRef, _ on: Bool) {
        guard let line = (lines ?? []).first(where: { $0.id == todo.id }) else { return }
        record(line, on)
    }

    private func restore(_ item: ListFinishedItem) {
        ticks.untick(item.id)
        Task {
            await app.run { api in
                if let id = item.itemId {
                    _ = try await api.setDone(id, false)
                } else if let apple = item.appleId {
                    try await api.appleDone(apple, done: false)
                }
            }
        }
    }

    private func toggleFinished() {
        ticks.settleNow()
        withAnimation { finishedOpen.toggle() }
    }

    private func moveAll(_ overdue: [ListLine]) {
        let todos = overdue.map { TodoRef($0) }
        sheet = BrainSheet.move(todos, title: "\(todos.count) Overdue")
    }

    private func reconcile(_ now: [ListLine]?) {
        guard let now else { return }
        ticks.reconcile(open: Set(now.map(\.id)), finished: [])
    }
}

// MARK: - One of your lists

/// Groceries, Household …: a to-do list grouped by day or by person, or a shopping list in store
/// order. Add at the top; what is ticked sinks into "Completed" or "In Cart" at the foot.
struct MyListPage: View {
    private let name: String
    @AppStorage private var groupingRaw: String

    init(name: String) {
        self.name = name
        _groupingRaw = AppStorage(wrappedValue: "", "lists.group.mine." + name)
    }

    var body: some View {
        ListsLoader(key: name, saveAs: "lists.mine." + name, { [name] api in try await api.myList(name) }) { state in
            MyListBody(name: name, state: state, grouping: grouping, focusAdd: ListsKnown.focusAdd == name,
                       setGrouping: { groupingRaw = $0.rawValue })
        }
        .id(name)
    }

    /// A list of your own is grouped by day or by person; it is one list, so never by list.
    private var grouping: ListGrouping {
        ListGrouping(rawValue: groupingRaw) == .person ? .person : .day
    }
}

/// What the add field found already on the list.
private struct ListsDuplicate: Equatable {
    /// The rows that matched, by their own names ("2% milk" matches "Milk").
    var names: [String]
    /// What was typed, for "Add Anyway".
    var typed: [String]
}

private struct MyListBody: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let name: String
    let state: ListsLoadState<ListDetail>
    let grouping: ListGrouping
    /// Opened by "Add Item": the add field takes the cursor.
    let focusAdd: Bool
    let setGrouping: (ListGrouping) -> Void

    @State private var ticks = ListsTicks()
    @State private var frozen: ListDetail?
    @State private var sheet: BrainSheet?
    @State private var draft = ""
    @State private var adding = false
    @State private var duplicate: ListsDuplicate?
    /// What the field held when the line about a duplicate appeared.
    @State private var duplicateDraft = ""
    /// A shopping list's layout, chosen once when the page opens: aisle labels from eight items up.
    @State private var labelled: Bool?
    @State private var recentOpen = false
    @State private var earlierOpen = false
    @State private var queued: [ListQueuedChange] = []
    @State private var flash: String?

    var body: some View {
        ListsPage(title, label: heroLabel, symbol: shopping ? "cart.fill" : "list.bullet", color: color ?? Color.blue) {
            if let since = state.offlineSince {
                Section { ListsOfflineRow(since: since, waiting: queued.count, retry: state.reload) }
            }
            if detail != nil || !state.failed {
                Section { addRows }
            }
            content
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { menu }
        }
        .brainSheets($sheet, onTick: { todo, on in recordSheetTick(todo, on) })
        .onScrollPhaseChange { _, phase in ticks.setTouching(phase != .idle) }
        .onChange(of: ticks.settled) { _, _ in
            frozen = nil
            recentOpen = true
        }
        .onChange(of: state.value) { _, now in reconcile(now) }
        .onChange(of: draft) { _, now in
            // The line about a duplicate stays until the next keystroke.
            if duplicate != nil, !now.isEmpty, now != duplicateDraft { duplicate = nil }
        }
        .onChange(of: shopping) { _, on in
            labelled = wouldLabel
            UIApplication.shared.isIdleTimerDisabled = on
        }
        .task(id: state.fresh && state.offlineSince == nil) { await sendQueued() }
        .onAppear {
            // A shopping list keeps the screen awake while it is in front.
            if shopping { UIApplication.shared.isIdleTimerDisabled = true }
            if ListsKnown.focusAdd == name { ListsKnown.focusAdd = nil }
            light(ListsKnown.takeFlash())
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            ticks.settleNow()
        }
    }

    // MARK: Data

    private var known: ListsHome.MyList? { ListsKnown.lists[name] }

    /// What is drawn: held still while a ticked row waits to move.
    private var detail: ListDetail? {
        if ticks.record.settling, let frozen { return frozen }
        return state.value
    }

    private var title: String { detail?.displayName ?? known?.displayName ?? name }

    /// "5 to get · 2 in cart" on a shopping list, "12 open" on any other; nothing while it is empty.
    private var heroLabel: String? {
        guard detail != nil else { return nil }
        let left = open.count
        if shopping {
            var parts: [String] = []
            if left > 0 { parts.append("\(left) to get") }
            if !recent.isEmpty { parts.append("\(recent.count) in cart") }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
        return left > 0 ? "\(left) open" : nil
    }

    private var color: Color? { Color(hex: detail?.color ?? known?.color) }

    private var shopping: Bool { detail?.shopping ?? known?.shopping ?? false }

    private var hidden: Bool { detail?.hidden ?? known?.hidden ?? false }

    private var offline: Bool { state.offlineSince != nil }

    private var mine: [ListQueuedChange] { queued.filter { $0.list == name } }

    private var queuedAdds: [ListQueuedChange] { mine.filter { $0.kind == .add } }

    /// Rows that are not drawn among the open ones: moved to the finished group on this visit, or
    /// ticked with no signal on an earlier one.
    private var gone: Set<String> {
        var out = Set(ticks.record.sunk)
        for change in mine where change.kind == .done {
            if let lineId = change.lineId, !ticks.record.isStruck(lineId) { out.insert(lineId) }
        }
        return out
    }

    private var sections: [ListDetail.Section] { detail?.sections ?? [] }

    private var open: [ListLine] {
        let gone = self.gone
        return sections.flatMap(\.entries).filter { !gone.contains($0.id) }
    }

    private var recent: [ListFinishedItem] {
        ListFinished.recent(checked: detail?.checked ?? [], record: ticks.record, queued: mine, todayOnly: shopping)
    }

    private var earlier: [ListFinishedItem] {
        guard shopping else { return [] }
        return ListFinished.earlier(checked: detail?.checked ?? [], open: open)
    }

    /// Eight or more things to buy or in the cart: aisle labels. Fewer: one flat card.
    private var wouldLabel: Bool {
        let inCart = (state.value?.checked ?? []).filter { ListFinished.isToday($0) }.count
        let toBuy = (state.value?.sections ?? []).reduce(0) { $0 + $1.entries.count }
        return toBuy + inCart >= 8
    }

    private var isLabelled: Bool { labelled ?? wouldLabel }

    // MARK: Add field

    private var prompt: String {
        typeSize.isAccessibilitySize ? "Add" : "Add to " + title
    }

    @ViewBuilder private var addRows: some View {
        AddField(text: $draft, prompt: prompt, tint: color ?? Color.accentColor, id: "list-add-field",
                 autofocus: focusAdd, focusTaps: app.addTo == name ? app.addTaps : 0, onSubmit: submit)
            .listsBareRow()
        if let duplicate {
            ListsDuplicateLine(text: ListAdding.already(duplicate.names), stacked: typeSize.isAccessibilitySize) {
                let typed = duplicate.typed
                Task { await add(typed, force: true) }
            }
            .listsBareRow()
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        if detail != nil {
            let nothingOpen = open.isEmpty && queuedAdds.isEmpty
            if nothingOpen {
                Section { ListsStateRow(block: emptyBlock) }
            }
            if !nothingOpen || !recent.isEmpty || !earlier.isEmpty {
                Section { card }
            }
        } else if state.failed {
            Section { ListsStateRow(block: StateBlock.unreachable(retry: state.reload)) }
        } else {
            Section { ListsPlaceholderRows() }
        }
    }

    private var emptyBlock: StateBlock {
        shopping ? StateBlock(symbol: "cart", title: "Nothing to Get")
            : StateBlock(symbol: "checkmark.circle", title: "All Clear")
    }

    @ViewBuilder private var card: some View {
        let adds = queuedAdds
        let hasOpen = !open.isEmpty
        ForEach(Array(adds.enumerated()), id: \.element.id) { index, change in
            ListsQueuedAddRow(title: change.title, color: color, rule: index == 0 ? ListsRule.bare : ListsRule.text)
        }
        if shopping {
            shoppingRows(firstInCard: adds.isEmpty)
        } else {
            todoRows(firstInCard: adds.isEmpty)
        }
        if !recent.isEmpty {
            ListsFinishedGroup(title: shopping ? "In Cart" : "Completed", items: recent, isOpen: recentOpen,
                               first: !hasOpen && adds.isEmpty, color: color, wholeRowRestores: shopping,
                               toggle: toggleRecent, restore: restore)
        }
        if !earlier.isEmpty {
            earlierRows(firstInCard: !hasOpen && adds.isEmpty && recent.isEmpty)
        }
    }

    /// A to-do list: grouped by day or by person; the list is never named on its own page.
    @ViewBuilder
    private func todoRows(firstInCard: Bool) -> some View {
        let groups = ListGroups.groups(open, by: grouping)
        ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
            ListsGroupRows(group: group, first: firstInCard && index == 0, ticks: ticks, flash: flash,
                           sheet: $sheet, tick: tick, record: record, moveAll: moveAll)
        }
    }

    /// A shopping list, in store order: flat with the aisle under each name, or under aisle labels.
    @ViewBuilder
    private func shoppingRows(firstInCard: Bool) -> some View {
        let aisles = detail?.aisles ?? []
        if isLabelled {
            let groups = ListGroups.aisles(sections, hiding: gone)
            ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                ListsGroupRows(group: group, first: firstInCard && index == 0, aisles: aisles, wholeRowTicks: true,
                               ticks: ticks, flash: flash, sheet: $sheet, tick: tick, record: record)
            }
        } else {
            ListsGroupRows(group: ListGroups.flat(sections, hiding: gone), first: firstInCard,
                           aisleByLine: ListGroups.aisleByLine(sections), aisles: aisles, wholeRowTicks: true,
                           ticks: ticks, flash: flash, sheet: $sheet, tick: tick, record: record)
        }
    }

    /// "Bought Earlier": yesterday and the day before; a tap puts one on the list again.
    @ViewBuilder
    private func earlierRows(firstInCard: Bool) -> some View {
        FinishedGroupRow("Bought Earlier", count: earlier.count, isOpen: earlierOpen, id: "bought-earlier") {
            withAnimation { earlierOpen.toggle() }
        }
        .listsCardRow(firstInCard ? ListsRule.bare : ListsRule.label)
        if earlierOpen {
            ForEach(Array(earlier.enumerated()), id: \.element.id) { index, item in
                ListsEarlierRow(item: item, color: color, rule: index == 0 ? ListsRule.bare : ListsRule.text) { again in
                    Task { await add([again.title], force: true) }
                }
            }
        }
    }

    // MARK: Menu

    private var menu: some View {
        Menu {
            if !shopping {
                Picker("Group By", selection: Binding(get: { grouping }, set: { setGrouping($0) })) {
                    Text(ListGrouping.day.title).tag(ListGrouping.day)
                    Text(ListGrouping.person.title).tag(ListGrouping.person)
                }
                .pickerStyle(.inline)
            }
            Section {
                Toggle("Shopping List", isOn: Binding(get: { shopping }, set: { setShopping($0) }))
            }
            Section {
                Button(hidden ? "Show List" : "Hide List", systemImage: hidden ? "eye" : "eye.slash") {
                    setHidden(!hidden)
                }
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("More")
        .accessibilityIdentifier("list-menu")
    }

    private func setShopping(_ on: Bool) {
        Task { await app.run { _ = try await $0.setListShopping(name, on) } }
    }

    private func setHidden(_ hide: Bool) {
        let name = self.name
        let app = self.app
        var said: String?
        var undo: (@MainActor () async -> Void)?
        if hide {
            said = title + " hidden"
            undo = { _ = await app.run { _ = try await $0.setListHidden(name, false) } }
        }
        Task {
            let ok = await app.run(said, undo: undo) { _ = try await $0.setListHidden(name, hide) }
            if ok, hide { dismiss() }
        }
    }

    // MARK: Ticking

    private func tick(_ line: ListLine, _ on: Bool) {
        record(line, on)
        if offline {
            queued = ListQueue.add(ListQueuedChange(kind: on ? .done : .undone, list: name, itemId: line.entry.itemId,
                                                    appleId: line.entry.appleId, lineId: line.id,
                                                    title: line.entry.title))
            return
        }
        Task {
            let ok = await TodoWork.setDone(TodoRef(line), on, app: app, toast: false)
            if !ok { record(line, !on) }
        }
    }

    private func record(_ line: ListLine, _ on: Bool) {
        if on, !ticks.record.settling { frozen = state.value }
        ticks.tick(line, on)
    }

    private func recordSheetTick(_ todo: TodoRef, _ on: Bool) {
        guard let line = sections.flatMap(\.entries).first(where: { $0.id == todo.id }) else { return }
        record(line, on)
    }

    private func restore(_ item: ListFinishedItem) {
        ticks.untick(item.id)
        if offline {
            queued = ListQueue.add(ListQueuedChange(kind: .undone, list: name, itemId: item.itemId,
                                                    appleId: item.appleId, lineId: item.id, title: item.title))
            return
        }
        Task {
            await app.run { api in
                if let id = item.itemId {
                    _ = try await api.setDone(id, false)
                } else if let apple = item.appleId {
                    try await api.appleDone(apple, done: false)
                }
            }
        }
    }

    private func toggleRecent() {
        ticks.settleNow()
        withAnimation { recentOpen.toggle() }
    }

    private func moveAll(_ overdue: [ListLine]) {
        let todos = overdue.map { TodoRef($0) }
        sheet = BrainSheet.move(todos, title: "\(todos.count) Overdue")
    }

    private func reconcile(_ now: ListDetail?) {
        guard let now else { return }
        if labelled == nil { labelled = wouldLabel }
        let openNow = Set(now.sections.flatMap(\.entries).map(\.id))
        let finishedNow = Set(now.checked.map { ListFinishedItem($0).id })
        ticks.reconcile(open: openNow, finished: finishedNow)
    }

    // MARK: Adding

    private func submit() {
        let titles = ListAdding.titles(draft, shopping: shopping)
        Task { await add(titles, force: false) }
    }

    private func add(_ titles: [String], force: Bool) async {
        guard !titles.isEmpty, !adding else { return }
        // Adding is a touch too: what was ticked moves now, so the new row shows at once.
        ticks.settleNow()
        if offline {
            for title in titles {
                queued = ListQueue.add(ListQueuedChange(kind: .add, list: name, title: title))
            }
            draft = ""
            duplicate = nil
            app.show("Added")
            return
        }
        guard let api = app.api else { return }
        adding = true
        defer { adding = false }
        var added: [ListAddReply] = []
        var matched: [String] = []
        var typed: [String] = []
        var matchedRow: String?
        for title in titles {
            do {
                let reply = try await api.addToList(name, title: title, force: force)
                if reply.merged {
                    matched.append(reply.existing?.entry.title ?? title)
                    typed.append(title)
                    matchedRow = reply.existing?.id
                } else {
                    added.append(reply)
                }
            } catch {
                app.show(error.localizedDescription, error: true)
                break
            }
        }
        if added.count == 1 {
            app.show(added[0].aisle.map { "Added to " + $0 } ?? "Added")
        } else if added.count > 1 {
            app.show("Added \(added.count)")
        }
        if !added.isEmpty { app.changed() }
        if matched.isEmpty {
            duplicate = nil
            draft = ""
        } else {
            // What was typed stays in the field when nothing was added; the line names what it matched.
            if !added.isEmpty || force { draft = "" }
            duplicateDraft = draft
            duplicate = ListsDuplicate(names: matched, typed: typed)
            light(matchedRow)
        }
    }

    /// Lights a row once: the one an add matched, or the one search opened this list for.
    private func light(_ id: String?) {
        guard let id else { return }
        flash = id
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if flash == id { withAnimation { flash = nil } }
        }
    }

    // MARK: No signal

    /// Sends what was ticked and added with no signal, once the brain answers again.
    private func sendQueued() async {
        queued = ListQueue.load()
        guard state.fresh, state.offlineSince == nil, !queued.isEmpty, let api = app.api else { return }
        let sent = await ListQueue.send(api)
        queued = ListQueue.load()
        if sent > 0 { app.changed() }
    }
}

/// "Milk is already on the list" and "Add Anyway", directly under the add field.
private struct ListsDuplicateLine: View {
    let text: String
    let stacked: Bool
    let addAnyway: () -> Void

    var body: some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: Space.s) {
                    words
                    button
                }
            } else {
                HStack(alignment: .center, spacing: Space.s) {
                    words
                    button
                }
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.top, Space.s)
    }

    private var words: some View {
        Text(verbatim: text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var button: some View {
        Button("Add Anyway", action: addAnyway)
            .buttonStyle(.capsule)
            .accessibilityIdentifier("list-add-anyway")
    }
}
