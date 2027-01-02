import SecondBrainKit
import SwiftUI

// What every Lists page is built from: loading with a saved copy, the page with its name as the first
// row, the rows of a card inside a system `List` (which the swipes need), and the one to-do row.

// MARK: - What the home already knows

/// What the Lists home last showed about each list and collection, so a page can draw its name, its
/// colour and its kind before its own data arrives.
@MainActor
enum ListsKnown {
    static var lists: [String: ListsHome.MyList] = [:]
    static var saved: [String: ListsHome.SavedCollection] = [:]
    /// A row to flash once when its list opens: search opens a grocery's list, not the grocery.
    static var flash: String?
    /// The list whose add field takes the cursor as it opens ("Add Item" on the home).
    static var focusAdd: String?

    static func remember(_ home: ListsHome) {
        var lists: [String: ListsHome.MyList] = [:]
        for list in home.mine { lists[list.name] = list }
        self.lists = lists
        var saved: [String: ListsHome.SavedCollection] = [:]
        for collection in home.saved { saved[collection.key] = collection }
        self.saved = saved
    }

    /// The flash meant for this page, taken so it happens once.
    static func takeFlash() -> String? {
        let id = flash
        flash = nil
        return id
    }
}

// MARK: - Loading

/// Where a page's data stands.
struct ListsLoadState<T> {
    /// The brain's answer, or the copy saved on the phone.
    var value: T?
    /// The brain has answered on this visit.
    var fresh: Bool
    /// Set while the copy on screen is the saved one because the brain cannot be reached.
    var offlineSince: Date?
    /// The brain cannot be reached and nothing is saved.
    var failed: Bool
    var reload: () -> Void
}

/// Loads a page's data and keeps a copy on the phone. The copy shows at once on the next visit and is
/// refreshed in place; with no signal it stays, marked offline. The page draws every state itself, so
/// its name and its add field never wait for the data.
struct ListsLoader<T: Codable, Content: View>: View {
    @Environment(AppModel.self) private var app

    private let key: AnyHashable
    private let file: URL
    private let load: (BrainAPI) async throws -> T
    private let content: (ListsLoadState<T>) -> Content

    @State private var value: T?
    @State private var fresh = false
    @State private var failed = false
    @State private var offlineSince: Date?

    init(key: AnyHashable = 0, saveAs name: String, _ load: @escaping (BrainAPI) async throws -> T,
         @ViewBuilder content: @escaping (ListsLoadState<T>) -> Content) {
        self.key = key
        self.file = OfflineStore.url(name)
        self.load = load
        self.content = content
    }

    var body: some View {
        content(ListsLoadState(value: value, fresh: fresh, offlineSince: offlineSince, failed: failed,
                               reload: { Task { await reload() } }))
            .task(id: [AnyHashable(app.tick), key]) { await reload() }
            .refreshable { await reload() }
    }

    private func reload() async {
        guard let api = app.api else { return }
        if value == nil, let saved = OfflineStore.read(T.self, from: file) {
            value = saved.0
        }
        do {
            let loaded = try await load(api)
            value = loaded
            fresh = true
            failed = false
            offlineSince = nil
            OfflineStore.write(loaded, to: file)
        } catch is CancellationError {
        } catch {
            // A reload that was replaced by a newer one says nothing about the connection.
            if Task.isCancelled { return }
            if let saved = OfflineStore.read(T.self, from: file) {
                if value == nil { value = saved.0 }
                offlineSince = saved.1
            } else if value == nil {
                failed = true
            }
        }
    }
}

// MARK: - The page

/// A pushed Lists page: a system `List` whose first row is the page's name, large and wrapping. Once
/// that row has scrolled away the bar shows the name inline, whole or not at all.
struct ListsPage<Rows: View>: View {
    private let title: String
    private let label: String?
    private let symbol: String?
    private let color: Color?
    private let rows: Rows

    @State private var scrolledPast = false
    @State private var titleHeight: CGFloat = 57

    /// - Parameters:
    ///   - label: the line in small capitals above the name ("5 to get · 2 in cart").
    ///   - symbol: the list's glyph, on a tile in its colour above the name.
    ///   - color: the list's colour: its tile and the light behind the page.
    ///   - rows: the `Section`s under the name.
    init(_ title: String, label: String? = nil, symbol: String? = nil, color: Color? = nil, @ViewBuilder rows: () -> Rows) {
        self.title = title
        self.label = label
        self.symbol = symbol
        self.color = color
        self.rows = rows()
    }

    var body: some View {
        List {
            Section {
                ListsPageTitle(title, label: label, symbol: symbol, color: color)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { titleHeight = $0 }
                    .listsBareRow()
            }
            rows
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Space.m)
        .contentMargins(.top, Space.s, for: .scrollContent)
        .ambientList(color.map { AmbientKind.tint($0) } ?? AmbientKind.day)
        .readableRows()
        .environment(\.defaultMinListRowHeight, 1)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                ListsInlineTitle(title: title, shown: scrolledPast)
            }
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > titleHeight + Space.s
        } action: { _, past in
            scrolledPast = past
        }
    }
}

/// The page's name as its first row: it wraps, where a navigation large title would be cut.
struct ListsPageTitle: View {
    private let title: String
    private let label: String?
    private let symbol: String?
    private let color: Color?

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    init(_ title: String, label: String? = nil, symbol: String? = nil, color: Color? = nil) {
        self.title = title
        self.label = label
        self.symbol = symbol
        self.color = color
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if let symbol {
                let side = Size.scaled(Size.control, by: scale)
                Image(systemName: symbol)
                    .font(.system(size: side * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: side, height: side)
                    .background(color ?? Color.accentColor, in: .rect(cornerRadius: Radius.chip + Space.xs, style: .continuous))
                    .accessibilityHidden(true)
            }
            HeroHeader(label: label, title: title)
        }
        .padding(.bottom, Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The name in the bar after the first row has scrolled away: the whole name, or nothing.
private struct ListsInlineTitle: View {
    let title: String
    let shown: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(verbatim: title)
                .font(.headline)
                .fixedSize()
            Color.clear.frame(width: 1, height: 1)
        }
        .opacity(shown ? 1 : 0)
        .animation(.easeInOut(duration: 0.15), value: shown)
        .accessibilityHidden(!shown)
    }
}

// MARK: - Rows of a List

/// The hairline above a row of a card.
enum ListsRule {
    /// No hairline: the first row of a card, or the row under a label.
    case bare
    /// From the text edge: between two rows of one group.
    case text
    /// From the card's padding: above a label.
    case label
}

extension View {
    /// A row of a card inside a system `List`: edge to edge on the card's surface, with our own
    /// hairline above it (the list's separators cannot start at two different edges).
    /// Pass nil for a row that sits in a `ListCard` instead (search results): nothing is added.
    func listsCardRow(_ rule: ListsRule? = .text) -> some View {
        modifier(ListsCardRow(rule: rule))
    }

    /// A row that is not part of a card: the page's name, the add field, a state block.
    func listsBareRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

private struct ListsCardRow: ViewModifier {
    let rule: ListsRule?

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    @ViewBuilder
    func body(content: Content) -> some View {
        if let rule {
            content
                .overlay(alignment: .top) { hairline(rule) }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Tone.surface)
                .listRowSeparator(.hidden)
        } else {
            content
        }
    }

    @ViewBuilder
    private func hairline(_ rule: ListsRule) -> some View {
        switch rule {
        case ListsRule.bare:
            EmptyView()
        case ListsRule.text:
            Hairline()
                .padding(.leading, Space.l + Size.scaled(Size.lead, by: scale) + Space.m)
                .padding(.trailing, Space.l)
        case ListsRule.label:
            Hairline().padding(.horizontal, Space.l)
        }
    }
}

// MARK: - Label row

/// A group's name inside a card, as `LabelRow`, with what Lists adds: a person's photo or a list's dot
/// in front, a button with an identifier, and a tap that opens the list it names.
struct ListsLabel: View {
    enum Lead {
        case none
        case photo(name: String, photo: String?)
        /// A list's own colour.
        case dot(Color)
    }

    private let title: String
    private let detail: String?
    private let lead: Lead
    private let titleColor: Color
    private let actionTitle: String?
    private let actionID: String?
    private let action: (() -> Void)?
    private let open: (() -> Void)?

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 10

    /// - Parameters:
    ///   - detail: a quieter second part ("Monday" + "Dec 28").
    ///   - titleColor: `Tone.red` for "Overdue", the only coloured label.
    ///   - actionTitle: a capsule button at the trailing edge ("Move All").
    ///   - open: what a tap on the label does (search: opens that list).
    init(_ title: String, detail: String? = nil, lead: Lead = .none, titleColor: Color = .primary,
         actionTitle: String? = nil, actionID: String? = nil, action: (() -> Void)? = nil,
         open: (() -> Void)? = nil) {
        self.title = title
        self.detail = detail
        self.lead = lead
        self.titleColor = titleColor
        self.actionTitle = actionTitle
        self.actionID = actionID
        self.action = action
        self.open = open
    }

    var body: some View {
        HStack(alignment: .center, spacing: Space.s) {
            name
            Spacer(minLength: 0)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.capsule)
                    .identifier(actionID)
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.xs)
        .frame(maxWidth: .infinity, minHeight: action == nil ? Size.labelRow : Size.row, alignment: .leading)
    }

    @ViewBuilder private var name: some View {
        if let open {
            words
                .contentShape(.rect)
                .onTapGesture(perform: open)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits([.isHeader, .isButton])
        } else {
            words
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var words: some View {
        HStack(alignment: .center, spacing: Space.s) {
            leadView
            FlowLayout(spacing: Space.s, lineSpacing: 0) {
                Text(verbatim: title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(titleColor)
                if let detail, !detail.isEmpty {
                    Text(verbatim: detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder private var leadView: some View {
        switch lead {
        case .none:
            EmptyView()
        case .photo(let name, let photo):
            AvatarView(name: name, photo: photo, size: Size.scaled(Size.avatarS, by: scale))
        case .dot(let color):
            Circle()
                .fill(color)
                .frame(width: dot, height: dot)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - The to-do row

/// A to-do on a list page: the shared row, with the parts of its meta line the page already says left
/// out, the shared swipes and menu, and the page's own record of a tick.
struct ListsTodoRow: View {
    let line: ListLine
    /// How the date is worded under the label this row sits under.
    var when: ListLineGroup.When = .full
    /// The list's name, where the page does not already say it.
    var listName: String?
    var showWho = true
    /// On a shopping list drawn flat: the aisle, in the meta line.
    var aisle: String?
    /// The aisles of its shopping list, so it can be moved between them.
    var aisles: [String] = []
    /// The ring is filled: ticked on this visit.
    var done = false
    /// Ticked and still among open rows.
    var struck = false
    /// A shopping list's own page: a tap anywhere on the row ticks it.
    var wholeRowTicks = false
    /// Found by search, or the row an add matched: lit once.
    var flash = false
    /// The hairline above it in a system `List`; nil when it sits in a `ListCard` (search results).
    var rule: ListsRule? = ListsRule.text
    /// True where the row leaves the screen when ticked (search results): "Done · Undo".
    var toast = false
    /// What a tap on the row does instead of opening the to-do's sheet.
    var open: ((ListLine) -> Void)?
    @Binding var sheet: BrainSheet?
    /// Records the tick and sends it.
    let tick: (ListLine, Bool) -> Void
    /// Records a tick that something else sends (a swipe, the menu).
    let record: (ListLine, Bool) -> Void

    var body: some View {
        let todo = self.todo
        BrainRow(lead: .ring(done: done, color: todo.ringColor(done: done), id: "line-done",
                             toggle: { tick(line, !done) }),
                 title: line.entry.title, short: line.entry.shortTitle, meta: meta(todo),
                 sparkle: line.fromLabel != nil, struck: struck, selected: flash,
                 id: "line-" + line.entry.title, action: { tapped(todo) })
            .accessibilityHint(wholeRowTicks ? "Double tap to tick" : "")
            .listsCardRow(rule)
            .todoActions(todo, sheet: $sheet, toast: toast, onTick: { _, on in record(line, on) })
    }

    private var todo: TodoRef {
        var todo = TodoRef(line, aisles: aisles)
        todo.done = done
        return todo
    }

    private func tapped(_ todo: TodoRef) {
        if wholeRowTicks {
            tick(line, !done)
        } else if let open {
            open(line)
        } else {
            sheet = BrainSheet.todo(todo)
        }
    }

    /// status · when · list (or aisle) · who, leaving out what the label above already says.
    private func meta(_ todo: TodoRef) -> [MetaPart] {
        let entry = line.entry
        var words: String?
        switch when {
        case .none:
            words = nil
        case .time:
            words = entry.dueTime.flatMap { BrainDate.clock($0) }
        case .date, .full:
            words = todo.dueWords()
        }
        // "Overdue" means a day has passed, and is left out under the Overdue label.
        let dayPassed = (ListGroups.daysAway(line) ?? 0) < 0
        let overdue = when == .full && entry.late && !done && dayPassed
        var parts = MetaPart.parts(overdue: overdue, standing: todo.standing, when: words, list: aisle ?? listName,
                                   who: entry.person?.label, photo: entry.person?.photo, showWho: showWho)
        if showWho, entry.person == nil, let from = line.fromLabel, !from.isEmpty {
            let symbol = from.lowercased().contains("mail") ? "envelope" : "message"
            parts.append(MetaPart.sender(from, symbol: symbol))
        }
        return parts
    }
}

// MARK: - Finished rows

/// A row of "Completed" or "In Cart": a filled ring and a plain, unstruck title. The ring, or a tap on
/// a shopping list's row, puts it back.
struct ListsFinishedRow: View {
    let item: ListFinishedItem
    var color: Color?
    var wholeRowRestores = false
    var rule: ListsRule = ListsRule.text
    let restore: (ListFinishedItem) -> Void

    var body: some View {
        BrainRow(lead: .ring(done: true, color: CheckRing.color(list: color), id: "line-done",
                             toggle: { restore(item) }),
                 title: item.title, short: item.short, id: "finished-" + item.title, action: rowAction)
            .listsCardRow(rule)
    }

    private var rowAction: (() -> Void)? {
        guard wholeRowRestores else { return nil }
        return { restore(item) }
    }
}

/// Something added with no signal: at the top of the card, with a small clock after its name until
/// the brain has it.
struct ListsQueuedAddRow: View {
    let title: String
    var color: Color?
    var rule: ListsRule = ListsRule.text

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let side = Size.scaled(Size.check, by: scale)
        HStack(alignment: .center, spacing: Space.m) {
            Circle()
                .strokeBorder(CheckRing.color(list: color), lineWidth: 2)
                .frame(width: side, height: side)
                .frame(width: Size.scaled(Size.lead, by: scale))
            name
                .font(.body)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title + ", waiting to be sent"))
        .listsCardRow(rule)
    }

    /// The clock is tied to the last word, so it never wraps onto a line of its own.
    private var name: Text {
        let words: Text = Text(verbatim: title)
        let mark: Text = Text(Image(systemName: "clock"))
            .font(.footnote)
            .foregroundStyle(Color.secondary)
        return Text("\(words)\u{00A0}\(mark)")
    }
}

/// A row of "Bought Earlier": a plus in the list's colour; a tap puts it on the list again.
struct ListsEarlierRow: View {
    let item: ListFinishedItem
    var color: Color?
    var rule: ListsRule = ListsRule.text
    let add: (ListFinishedItem) -> Void

    var body: some View {
        BrainRow(lead: .glyph(symbol: "plus.circle", color: CheckRing.color(list: color)), title: item.title,
                 id: "earlier-" + item.title, action: { add(item) })
            .accessibilityHint("Adds it to the list again")
            .listsCardRow(rule)
    }
}

// MARK: - States inside a page

/// Three rows in the real card's shape while a page loads for the first time.
struct ListsPlaceholderRows: View {
    var body: some View {
        ForEach(0..<3, id: \.self) { index in
            BrainRow(lead: .ring(done: false, color: .secondary, toggle: {}),
                     title: index == 1 ? "Loading a row" : "Loading this list's rows",
                     meta: [MetaPart(index == 2 ? "Loading" : "Loading more")])
                .redacted(reason: .placeholder)
                .accessibilityHidden(true)
                .listsCardRow(index == 0 ? ListsRule.bare : ListsRule.text)
        }
    }
}

/// A state block as a row of the page: centred in the room under what is already drawn.
struct ListsStateRow: View {
    let block: StateBlock

    var body: some View {
        block
            .frame(minHeight: 260)
            .listsBareRow()
    }
}

/// The offline row as the first row of a page's content.
struct ListsOfflineRow: View {
    let since: Date?
    var waiting = 0
    let retry: () -> Void

    var body: some View {
        OfflineRow(since: since, waiting: waiting, retry: retry)
            .listsBareRow()
    }
}
