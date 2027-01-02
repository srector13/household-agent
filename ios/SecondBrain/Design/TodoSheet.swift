import SecondBrainKit
import SwiftUI

// MARK: - The sheet

/// The one sheet for a to-do, on every tab. It opens at once from the row's own data; the steps, the
/// message it came from and its history load inside. Move is pushed inside it. A reminder that lives
/// only in Apple Reminders gets the short form: its title, Due, List and the pair, fitted to their height.
struct TodoSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let todo: TodoRef
    private let item: Item?
    private let breakDown: Bool
    private let onTick: ((TodoRef, Bool) -> Void)?

    private enum Page: Hashable {
        case move
        case aisle
    }

    @State private var path: [Page] = []
    @State private var editing = false
    @State private var edited = false
    @State private var fitted: CGFloat
    @State private var detent: PresentationDetent

    /// - Parameters:
    ///   - item: the whole item when the caller already holds it; otherwise it loads inside.
    ///   - breakDown: start Break It Down as the sheet opens.
    ///   - onTick: the page's own record of a tick. Called as the ring fills, and again with the
    ///     opposite value if the brain refuses.
    init(_ todo: TodoRef, item: Item? = nil, breakDown: Bool = false, onTick: ((TodoRef, Bool) -> Void)? = nil) {
        self.todo = todo
        self.item = item
        self.breakDown = breakDown
        self.onTick = onTick
        let guess: CGFloat = 320
        _fitted = State(initialValue: guess)
        _detent = State(initialValue: todo.isOwn ? .medium : .height(guess))
    }

    /// Half a screen would be mostly empty under two rows.
    private var short: Bool { !todo.isOwn }

    var body: some View {
        NavigationStack(path: $path) {
            TodoDetails(todo, item: item, breakDown: breakDown, move: .push({ path.append(.move) }),
                        openAisle: { path.append(.aisle) }, onTick: onTick, measured: measure,
                        grow: { detent = .large }, finished: { _ in dismiss() })
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    // No item at all without Edit: an empty one would still draw its glass.
                    if todo.isOwn, !todo.readOnly {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Edit") { editing = true }
                                .accessibilityIdentifier("detail-edit")
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } }
                }
                .navigationDestination(for: Page.self) { page in
                    switch page {
                    case .move:
                        MoveList([todo], close: { dismiss() }, onMoved: { dismiss() })
                    case .aisle:
                        AisleList(todo, close: { dismiss() }, onMoved: { dismiss() })
                    }
                }
        }
        .presentationDetents(detents, selection: $detent)
        .sheetGround()
        .onChange(of: path) { _, now in
            // The Move list needs more room than the short sheet has.
            guard short else { return }
            if now.isEmpty {
                if detent == .medium { detent = .height(fitted) }
            } else if detent == .height(fitted) {
                detent = .medium
            }
        }
        // The form closes first; only then does this sheet go, so the two never race.
        .sheet(isPresented: $editing, onDismiss: { if edited { dismiss() } }) {
            if let id = todo.itemId {
                ItemEditSheet(itemId: id, onSaved: { edited = true })
            }
        }
    }

    private var detents: Set<PresentationDetent> {
        short ? [.height(fitted), .medium, .large] : [.medium, .large]
    }

    private var measure: ((CGFloat) -> Void)? {
        guard short else { return nil }
        return { content in
            let height = min(max(content + SheetMetrics.foot + SheetMetrics.bar, 240), 560)
            guard abs(height - fitted) > 0.5 else { return }
            if detent == .height(fitted) { detent = .height(height) }
            fitted = height
        }
    }
}

// MARK: - The pane (iPad)

/// The same to-do beside Today on iPad, where there is a pane to spare instead of a sheet. Move is a
/// menu here: there is no stack to push it on.
struct TodoPanel: View {
    @Environment(AppModel.self) private var app

    private let todo: TodoRef
    private let onTick: ((TodoRef, Bool) -> Void)?
    private let close: () -> Void

    @State private var editing = false

    init(_ todo: TodoRef, onTick: ((TodoRef, Bool) -> Void)? = nil, close: @escaping () -> Void) {
        self.todo = todo
        self.onTick = onTick
        self.close = close
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: Space.m) {
                Text(verbatim: kicker)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: Space.s)
                if todo.isOwn, !todo.readOnly {
                    Button("Edit") { editing = true }
                        .buttonStyle(.textLink)
                        .accessibilityIdentifier("detail-edit")
                }
                GlassClose(action: close)
            }
            .padding(.leading, Space.l + Space.l)
            .padding(.trailing, Space.l)
            .padding(.top, Space.s)
            TodoDetails(todo, move: .menu, onTick: onTick, finished: { outcome in
                if outcome == .deleted { close() }
            })
            .id(todo.id)
        }
        .background(Tone.page)
        .sheet(isPresented: $editing) {
            if let id = todo.itemId { ItemEditSheet(itemId: id) }
        }
        // ⌘E from the menu bar.
        .onChange(of: app.inspectEdit) { _, on in
            guard on else { return }
            editing = todo.isOwn && !todo.readOnly
            app.inspectEdit = false
        }
    }

    private var kicker: String {
        switch todo.standing {
        case .promise: return "Promise"
        case .waiting: return "Waiting On"
        case .none: return "Reminder"
        }
    }
}

// MARK: - What both show

/// The header, the details, what can be done with it, where it came from, its steps, notes and
/// history, and Delete, over the pinned pair. The sheet and the iPad pane both show this.
struct TodoDetails: View {
    /// What just happened, so whoever hosts this can close or stay.
    enum Outcome {
        case ticked
        case moved
        case deleted
        /// It sent you somewhere else: Focus, the message, a person's page.
        case left
    }

    /// How Move opens.
    enum MoveStyle {
        /// Pushed inside a sheet.
        case push(() -> Void)
        /// A menu, where there is no stack to push on.
        case menu
    }

    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    private let todo: TodoRef
    private let breakDown: Bool
    private let moveStyle: MoveStyle
    private let openAisle: (() -> Void)?
    private let onTick: ((TodoRef, Bool) -> Void)?
    private let measured: ((CGFloat) -> Void)?
    private let grow: () -> Void
    private let finished: (Outcome) -> Void

    @State private var item: Item?
    @State private var done: Bool?
    @State private var breaking = false
    @State private var askedToBreakDown = false
    @State private var working = false
    @State private var newStep = ""
    @State private var choices: [MoveChoice] = []
    @State private var picking = false

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @ScaledMetric(relativeTo: .title3) private var titleLine: CGFloat = 25

    /// - Parameters:
    ///   - openAisle: opens the aisles of a grocery's list; without it "Move to Aisle" is not offered.
    ///   - measured: the height of the content above the pair, for a sheet that fits itself to it.
    ///   - grow: asks for more room, once Break It Down has added steps below.
    init(_ todo: TodoRef, item: Item? = nil, breakDown: Bool = false, move: MoveStyle,
         openAisle: (() -> Void)? = nil, onTick: ((TodoRef, Bool) -> Void)? = nil,
         measured: ((CGFloat) -> Void)? = nil, grow: @escaping () -> Void = {},
         finished: @escaping (Outcome) -> Void) {
        self.todo = todo
        self.breakDown = breakDown
        self.moveStyle = move
        self.openAisle = openAisle
        self.onTick = onTick
        self.measured = measured
        self.grow = grow
        self.finished = finished
        _item = State(initialValue: item)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                header
                if hasDetails { detailsCard }
                if showsActions { actionsCard }
                source
                stepsSection
                notesSection
                historySection
                if canChange, shown.isOwn { deleteCard }
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.s)
            .padding(.bottom, Space.l)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measured?($0) }
        }
        .scrollBounceBehavior(.basedOnSize)
        .sheetFoot {
            if !todo.readOnly, !shown.saved { pair }
        }
        .task(id: app.tick) { await load() }
        .task {
            // Once: coming back from Move makes this view appear again.
            guard breakDown, !askedToBreakDown else { return }
            askedToBreakDown = true
            await breakItDown()
        }
        .sheet(isPresented: $picking) {
            DatePickSheet([shown]) { finished(.moved) }
        }
    }

    // MARK: State

    /// The row's data, brought up to date by the whole item once it has loaded.
    private var shown: TodoRef {
        guard let item else { return todo }
        var out = todo
        out.title = item.title
        out.short = item.shortTitle
        out.done = item.isDone
        // The row's name comes with a photo and a page; the item's is only a name.
        if todo.person == nil { out.person = item.person }
        if item.due != todo.due || item.dueTime != todo.dueTime {
            out.due = item.due
            out.dueTime = item.dueTime
            out.late = TodoRef(item).late
        }
        if item.collection == nil, let list = item.list { out.list = list }
        if let origin = item.originEventId { out.originEventId = origin }
        if let url = item.url { out.url = url }
        return out
    }

    private var isDone: Bool { done ?? shown.done }

    /// Open, and something that can be acted on at all.
    private var canChange: Bool { !todo.readOnly && !isDone }

    private var steps: [String] { item?.steps ?? [] }

    private var stepsDone: Set<Int> { Set(item?.stepsDone ?? []) }

    private var slot: CGFloat { Size.scaled(Size.lead, by: scale) }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: Space.m) {
            if !todo.readOnly, !shown.saved {
                CheckRing(done: isDone, color: shown.ringColor(done: isDone), surface: Tone.ground, id: "sheet-ring") {
                    Task { await tick() }
                }
                // Centred on the title's first line.
                .frame(width: slot, height: titleLine)
            }
            VStack(alignment: .leading, spacing: Space.hair) {
                FitTitle(shown.title, sparkle: shown.fromMessage)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)
                MetaLine(shown.meta())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.xs)
    }

    // MARK: Details

    private var link: URL? { shown.url.flatMap { URL(string: $0) } }

    private var hasDetails: Bool {
        !shown.saved || shown.due != nil || !(shown.list ?? "").isEmpty || !(shown.person ?? "").isEmpty || link != nil
    }

    private var detailsCard: some View {
        ListCard {
            if !shown.saved || shown.due != nil {
                ValueRow("Due", value: shown.dueWords() ?? "No Date", id: "sheet-due")
            }
            if let list = shown.list, !list.isEmpty {
                ValueRow(shown.saved ? "Saved In" : "List", value: list, id: "sheet-list")
            }
            if let name = shown.person, !name.isEmpty {
                BrainRow(lead: .photo(name: name, photo: shown.personPhoto), title: name,
                         trailing: personTap == nil ? .none : .chevron, id: "sheet-person", action: personTap)
            }
            if let rule = item?.repeatRule {
                ValueRow("Repeats", value: rule.label)
            }
            if let link {
                BrainRow(lead: .glyph(symbol: "safari"), title: "Open Link", id: "sheet-link") { openURL(link) }
            }
        }
    }

    /// The person's page, when the row knows which page that is.
    private var personTap: (() -> Void)? {
        guard let key = shown.personKey else { return nil }
        return {
            finished(.left)
            EventWork.showPerson(key, app: app)
        }
    }

    // MARK: Actions

    private var offersAisle: Bool { shown.isGrocery && openAisle != nil }

    private var offersFocus: Bool { shown.isOwn && !shown.isGrocery }

    private var showsActions: Bool { canChange && !shown.saved && (offersFocus || offersAisle) }

    private var actionsCard: some View {
        ListCard {
            if offersFocus {
                BrainRow(lead: .glyph(symbol: "scope"), title: "Focus on This", id: "action-Focus on This") {
                    finished(.left)
                    TodoWork.focus(shown, app: app, afterSheet: true)
                }
                BrainRow(lead: .glyph(symbol: "wand.and.stars"), title: "Break It Down",
                         id: "action-Break It Down") {
                    Task { await breakItDown() }
                }
                .overlay(alignment: .trailing) {
                    if breaking { ProgressView().padding(.trailing, Space.l) }
                }
            }
            if offersAisle, let openAisle {
                BrainRow(lead: .glyph(symbol: "arrow.up.arrow.down"), title: "Move to Aisle",
                         trailing: .count(shown.aisle ?? "", chevron: true), id: "action-Move to Aisle",
                         action: openAisle)
            }
        }
    }

    // MARK: Where it came from

    @ViewBuilder private var source: some View {
        let origin = item?.origin
        if origin != nil || shown.originEventId != nil {
            section("Where It Came From") {
                ListCard {
                    if let origin {
                        Text(verbatim: "“" + origin.text + "”")
                            .font(.body)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, Space.l)
                            .padding(.vertical, Space.m)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let eventId = shown.originEventId {
                        BrainRow(lead: .glyph(symbol: "message"), title: "Show Message", trailing: .chevron,
                                 id: "sheet-message") {
                            finished(.left)
                            EventWork.showMessage(eventId, app: app)
                        }
                    }
                }
            }
        }
    }

    // MARK: Steps, notes, history

    @ViewBuilder private var stepsSection: some View {
        let canAdd = canChange && shown.isOwn && !shown.saved && !shown.isGrocery
        if let id = todo.itemId, canAdd || !steps.isEmpty {
            section("Steps") {
                if !steps.isEmpty {
                    ListCard {
                        ForEach(Array(steps.enumerated()), id: \.offset) { index, words in
                            let ticked = stepsDone.contains(index)
                            BrainRow(lead: .ring(done: ticked, color: .secondary, toggle: {
                                Task { await step { try await $0.steps(id, toggle: index) } }
                            }), title: words, struck: ticked)
                            .contextMenu {
                                Button(role: .destructive) {
                                    Task { await step { try await $0.steps(id, remove: index) } }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                if canAdd {
                    AddField(text: $newStep, prompt: "Add a Step", id: "step-add") {
                        let words = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !words.isEmpty else { return }
                        newStep = ""
                        Task { await step { try await $0.steps(id, add: words) } }
                    }
                }
            }
        }
    }

    @ViewBuilder private var notesSection: some View {
        if let notes = item?.myNotes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            section("Notes") {
                ListCard {
                    Text(verbatim: notes)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Space.l)
                        .padding(.vertical, Space.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder private var historySection: some View {
        if let log = item?.log, !log.isEmpty {
            section("History") {
                ListCard {
                    ForEach(Array(log.enumerated()), id: \.offset) { _, entry in
                        BrainRow(title: MetaPart.capitalised(entry.action), meta: Self.historyMeta(entry))
                    }
                }
            }
        }
    }

    private static func historyMeta(_ entry: Item.LogEntry) -> [MetaPart] {
        [BrainDate.ago(entry.at), entry.detail ?? ""]
            .filter { !$0.isEmpty }
            .map { MetaPart(MetaPart.capitalised($0)) }
    }

    /// A named group further down the sheet: 24 pt above its header, 8 pt under it.
    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeader(title, spaced: false)
            content()
        }
        .padding(.top, Space.m)
    }

    // MARK: Delete

    private var deleteCard: some View {
        ListCard {
            Button {
                Task { await delete() }
            } label: {
                HStack(alignment: .center, spacing: Space.m) {
                    Image(systemName: "trash")
                        .font(.body)
                        .frame(width: slot)
                        .accessibilityHidden(true)
                    Text(verbatim: "Delete").font(.body)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Tone.red)
                .padding(.horizontal, Space.l)
                .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sheet-delete")
        }
        .padding(.top, Space.m)
    }

    // MARK: The pair

    private var doneSide: SheetPair.Side {
        SheetPair.Side(isDone ? "Not Done" : "Mark Done", symbol: isDone ? nil : "checkmark", prominent: true,
                       id: "sheet-done") {
            Task { await tick() }
        }
    }

    @ViewBuilder private var pair: some View {
        switch moveStyle {
        case .push(let open):
            SheetPair(left: SheetPair.Side("Move", disabled: isDone, id: "sheet-move", action: open),
                      right: doneSide)
        case .menu:
            HStack(spacing: Space.m) {
                Menu {
                    ForEach(choices) { choice in
                        Button {
                            Task { await move(choice.target) }
                        } label: {
                            Label(choice.title, systemImage: choice.symbol)
                        }
                    }
                    if shown.due != nil {
                        Button {
                            Task { await move(.noDate) }
                        } label: {
                            Label(MoveChoice.noDate.title, systemImage: MoveChoice.noDate.symbol)
                        }
                    }
                    Divider()
                    Button {
                        picking = true
                    } label: {
                        Label("Pick a Date", systemImage: "calendar.badge.clock")
                    }
                } label: {
                    Text(verbatim: "Move")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, minHeight: Size.buttonLarge)
                        .background(Tone.fill, in: .capsule)
                }
                .disabled(isDone)
                .accessibilityIdentifier("sheet-move")
                Button {
                    Task { await tick() }
                } label: {
                    HStack(spacing: Space.xs) {
                        if !isDone { Image(systemName: "checkmark").accessibilityHidden(true) }
                        Text(verbatim: doneSide.title)
                    }
                }
                .buttonStyle(.largeCapsuleProminent)
                .accessibilityIdentifier("sheet-done")
            }
        }
    }

    // MARK: Work

    private func load() async {
        guard let api = app.api else { return }
        if case .menu = moveStyle {
            choices = await MoveChoices.load(for: [todo], api: api)
        }
        guard let id = todo.itemId, let fresh = try? await api.item(id) else { return }
        item = fresh
        done = nil
    }

    private func tick() async {
        guard !working else { return }
        working = true
        defer { working = false }
        let on = !isDone
        done = on
        onTick?(todo, on)
        guard await TodoWork.setDone(shown, on, app: app) else {
            done = nil
            onTick?(todo, !on)
            return
        }
        if on { finished(.ticked) }
    }

    private func move(_ target: MoveTarget) async {
        if await TodoWork.move([shown], to: target, app: app) { finished(.moved) }
    }

    private func delete() async {
        if await TodoWork.delete(shown, app: app) { finished(.deleted) }
    }

    /// Your model writes a tiny first step and a few more; the sheet grows to show them.
    private func breakItDown() async {
        guard let id = todo.itemId, let api = app.api, !breaking else { return }
        breaking = true
        defer { breaking = false }
        do {
            _ = try await api.breakdown(id)
            let fresh = try await api.item(id)
            withAnimation { item = fresh }
            grow()
            app.changed()
        } catch {
            app.show(error.localizedDescription, error: true)
        }
    }

    private func step(_ call: (BrainAPI) async throws -> Item) async {
        guard let api = app.api else { return }
        do {
            let fresh = try await call(api)
            withAnimation { item = fresh }
        } catch {
            app.show(error.localizedDescription, error: true)
        }
    }
}
