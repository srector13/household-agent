import SecondBrainKit
import SwiftUI

// The Lists tab: four smart tiles, your lists in the order you set, what you saved, and Completed.
// Search is a round button beside the title; its field opens under the title when asked for.

struct ListsView: View {
    @Environment(AppModel.self) private var app
    @State private var searching = false
    @State private var query = ""
    @State private var heroGone = false

    var body: some View {
        ListsLoader(saveAs: "lists.home", { api in try await api.listsHome() }) { state in
            ListsHomeBody(state: state, searching: $searching, query: $query, heroGone: $heroGone)
        }
        .navigationTitle("Lists")
        // The page says its own name at 48 pt; the bar takes it over once that has scrolled away.
        .toolbarTitleDisplayMode(.inline)
        .toolbar(removing: app.wide ? .title : nil)
        .toolbar {
            if !app.wide {
                ToolbarItem(placement: .principal) { HeroBarTitle(title: "Lists", shown: heroGone || searching) }
            }
            if !searching {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        searching = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Search")
                    .accessibilityIdentifier("lists-search")
                }
            }
        }
    }
}

// MARK: - The home

private struct ListsHomeBody: View {
    @Environment(AppModel.self) private var app

    let state: ListsLoadState<ListsHome>
    @Binding var searching: Bool
    @Binding var query: String
    @Binding var heroGone: Bool

    @State private var editing = false
    @State private var sheet: BrainSheet?
    @State private var saved: SavedCard?

    private static let top = "lists-top"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 0).id(Self.top)
                    if searching {
                        searchRows
                    } else {
                        hero
                    }
                    if !isSearching { home }
                }
                .padding(.horizontal, Space.l)
                .padding(.top, Space.s)
                .padding(.bottom, Space.l)
            }
            .ambientGround(.day)
            .heroGone($heroGone)
            .accessibilityIdentifier("lists-tiles")
            // The tab's icon, tapped again at the home: back to the top.
            .onChange(of: app.barTopTaps) { _, _ in
                withAnimation { proxy.scrollTo(Self.top, anchor: .top) }
            }
        }
        .brainSheets($sheet)
        .sheet(item: $saved) { card in
            ListsSavedSheet(card: card, label: card.collectionLabel ?? "Saved",
                            tracksStatus: (card.collection ?? "") != "about_person")
        }
        .sheet(isPresented: $editing) {
            if let home = state.value { ListsEditSheet(home: home) }
        }
        .onChange(of: state.value, initial: true) { _, home in
            if let home { ListsKnown.remember(home) }
        }
        .task(id: state.fresh && state.offlineSince == nil) { await sendQueued() }
        .onChange(of: app.findTaps) { _, _ in if app.tab == .lists { searching = true } }
        .picksFirst(firstPage, in: .lists)
    }

    /// iPad opens on the first shopping list, else on Today.
    private var firstPage: Route? {
        guard let home = state.value else { return nil }
        if let shop = home.mine.first(where: { $0.shopping && !$0.hidden }) { return .list("mine:" + shop.name) }
        return .list("smart:today")
    }

    /// Something is typed: the results take the home's place.
    private var isSearching: Bool {
        searching && !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// "6 due today" in small capitals, and the tab's name at 48 pt.
    private var hero: some View {
        let due = state.value?.smart.first { $0.key == "today" }?.count ?? 0
        return HeroHeader(label: due > 0 ? "\(due) due today" : nil, title: "Lists")
            .padding(.bottom, Space.l)
    }

    // MARK: Search

    @ViewBuilder private var searchRows: some View {
        SearchField(text: $query, prompt: "Search", id: "lists-search-field", onCancel: { searching = false })
            .padding(.bottom, Space.m)
        ListsLoader(saveAs: "lists.all", { api in try await api.listsAll() }) { all in
            if isSearching {
                ListsSearchResults(all: all, home: state.value, query: query, sheet: $sheet, saved: $saved)
            }
        }
    }

    // MARK: Home

    @ViewBuilder private var home: some View {
        if let home = state.value {
            if let since = state.offlineSince {
                OfflineRow(since: since, waiting: ListQueue.load().count, retry: state.reload)
            }
            ListsHomeContent(home: home, edit: { editing = true })
        } else if state.failed {
            StateBlock.unreachable(retry: state.reload)
                .frame(minHeight: 320)
        } else if let placeholder = Self.placeholder {
            // The first load ever: the real layout, as grey shapes.
            ListsHomeContent(home: placeholder, edit: {})
                .redacted(reason: .placeholder)
                .disabled(true)
                .accessibilityHidden(true)
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 320)
        }
    }

    /// Four tiles and three rows to stand in for the home before it has ever loaded.
    private static let placeholder: ListsHome? = {
        let json = """
        {"smart": [{"key": "today", "title": "Today", "count": 3}, {"key": "upcoming", "title": "Upcoming", "count": 3},
                   {"key": "waiting", "title": "Waiting On", "count": 3}, {"key": "someday", "title": "Someday", "count": 3}],
         "mine": [{"name": "Loading list", "count": 3, "from_messages": 0, "shopping": true, "hidden": false},
                  {"name": "Loading a list", "count": 3, "from_messages": 0, "shopping": false, "hidden": false},
                  {"name": "Loading", "count": 3, "from_messages": 0, "shopping": false, "hidden": false}],
         "saved": []}
        """
        return try? BrainAPI.decoder.decode(ListsHome.self, from: Data(json.utf8))
    }()

    /// Sends what was ticked and added with no signal, once the brain answers again.
    private func sendQueued() async {
        guard state.fresh, state.offlineSince == nil, let api = app.api else { return }
        let sent = await ListQueue.send(api)
        if sent > 0 { app.changed() }
    }
}

/// The home's content, in order: tiles, Your Lists, Saved, Completed.
private struct ListsHomeContent: View {
    @Environment(AppModel.self) private var app

    let home: ListsHome
    let edit: () -> Void

    var body: some View {
        ListsTiles(smart: home.smart)
        yourLists
        savedLists
        completed
    }

    private var shown: [ListsHome.MyList] { home.mine.filter { !$0.hidden } }

    private var collections: [ListsHome.SavedCollection] { home.saved.filter { $0.count > 0 } }

    // MARK: Your Lists

    @ViewBuilder private var yourLists: some View {
        if home.mine.isEmpty {
            // The Mac has not sent Reminders yet.
            SectionHeader("Your Lists")
            ListCard {
                Text("No Lists Yet")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Space.l)
                    .frame(maxWidth: .infinity, minHeight: Size.rowTall, alignment: .leading)
            }
        } else {
            SectionHeader("Your Lists", actionTitle: "Edit", actionID: "lists-edit", action: edit)
            if !shown.isEmpty {
                ListCard {
                    ForEach(shown) { list in
                        ListsHomeListRow(list: list)
                    }
                }
            }
        }
    }

    // MARK: Saved

    @ViewBuilder private var savedLists: some View {
        if !collections.isEmpty {
            SectionHeader("Saved")
            ListCard {
                ForEach(collections) { collection in
                    BrainRow(lead: .tile(symbol: ListStyle.symbol(collection.key), fill: .solid(Color.accentColor)),
                             title: collection.label, trailing: .count("\(collection.count)"),
                             selected: app.isOpen(.list("saved:" + collection.key), in: .lists),
                             id: "saved-" + collection.key) {
                        app.navigate(.list("saved:" + collection.key), in: .lists)
                    }
                }
            }
        }
    }

    // MARK: Completed

    private var completed: some View {
        ListCard {
            BrainRow(lead: .tile(symbol: "checkmark", fill: .solid(Color(uiColor: .systemGray))),
                     title: "Completed", trailing: completedTrailing,
                     selected: app.isOpen(.list("done"), in: .lists), id: "lists-completed") {
                app.navigate(.list("done"), in: .lists)
            }
        }
        .padding(.top, Space.m)
    }

    /// "5 today"; nothing at zero.
    private var completedTrailing: BrainRow.Trailing {
        let today = home.doneToday ?? 0
        return today > 0 ? BrainRow.Trailing.count("\(today) today") : BrainRow.Trailing.chevron
    }
}

/// One of your lists on the home: its tile in its own colour, its name, how many are open.
private struct ListsHomeListRow: View {
    @Environment(AppModel.self) private var app

    let list: ListsHome.MyList

    var body: some View {
        BrainRow(lead: .tile(symbol: list.shopping ? "cart.fill" : "list.bullet",
                             fill: .solid(Color(hex: list.color) ?? Color.blue)),
                 title: list.displayName, trailing: trailing,
                 selected: app.isOpen(.list("mine:" + list.name), in: .lists), id: "mylist-" + list.name) {
            app.navigate(.list("mine:" + list.name), in: .lists)
        }
        .contextMenu {
            Button {
                ListsKnown.focusAdd = list.name
                app.navigate(.list("mine:" + list.name), in: .lists)
            } label: {
                Label("Add Item", systemImage: "plus")
            }
            Toggle("Shopping List", isOn: Binding(get: { list.shopping }, set: { setShopping($0) }))
            Button {
                hide()
            } label: {
                Label("Hide List", systemImage: "eye.slash")
            }
        }
    }

    /// No count beside an empty list.
    private var trailing: BrainRow.Trailing {
        list.count > 0 ? BrainRow.Trailing.count("\(list.count)") : BrainRow.Trailing.chevron
    }

    private func setShopping(_ on: Bool) {
        let name = list.name
        Task { await app.run { _ = try await $0.setListShopping(name, on) } }
    }

    private func hide() {
        let name = list.name
        let app = self.app
        let undo: @MainActor () async -> Void = {
            _ = await app.run { _ = try await $0.setListHidden(name, false) }
        }
        Task {
            await app.run(list.displayName + " hidden", undo: undo) { _ = try await $0.setListHidden(name, true) }
        }
    }
}

// MARK: - Tiles

/// The smart lists: the first (Today) as the tab's one bright panel, the others three to a row under
/// it; one to a row at the largest text sizes. The tiles of a row take the tallest one's height.
private struct ListsTiles: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let smart: [ListsHome.SmartList]

    var body: some View {
        VStack(spacing: Space.s) {
            if let first = smart.first {
                ListsTile(list: first, focus: true)
            }
            if typeSize.isAccessibilitySize {
                stacked
            } else {
                // Three to a row only where every name fits whole; in a narrow column, one to a row.
                ViewThatFits(in: .horizontal) {
                    VStack(spacing: Space.s) {
                        ForEach(rows.indices, id: \.self) { index in
                            HStack(alignment: .top, spacing: Space.s) {
                                ForEach(rows[index]) { list in
                                    ListsTile(list: list, whole: true)
                                }
                                ForEach(0..<(3 - rows[index].count), id: \.self) { _ in
                                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                                }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    stacked
                }
            }
        }
    }

    private var stacked: some View {
        VStack(spacing: Space.s) {
            ForEach(smart.dropFirst()) { list in
                ListsTile(list: list, wide: true)
            }
        }
    }

    private var rows: [[ListsHome.SmartList]] {
        let rest = Array(smart.dropFirst())
        var out: [[ListsHome.SmartList]] = []
        var index = 0
        while index < rest.count {
            out.append(Array(rest[index..<min(index + 3, rest.count)]))
            index += 3
        }
        return out
    }
}

/// One smart list: its circle and count, then its name and (Today) how many are overdue or (Waiting
/// On) who you are waiting on.
private struct ListsTile: View {
    @Environment(AppModel.self) private var app

    let list: ListsHome.SmartList
    /// The wide tile at the top: the tab's one bright panel, with its count at 48 pt.
    var focus = false
    /// One to a row: the circle, the name and the count on one line.
    var wide = false
    /// Three to a row: the name is never broken, so the row only counts as fitting when it fits whole.
    var whole = false

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        Button {
            app.navigate(.list("smart:" + list.key), in: .lists)
        } label: {
            face
                .padding(Space.l)
                .frame(maxWidth: .infinity, minHeight: focus ? Size.focus : wide ? Size.rowDouble : 112, maxHeight: .infinity,
                       alignment: .topLeading)
                .background(app.isOpen(.list("smart:" + list.key), in: .lists) ? Tone.selection : Color.clear,
                            in: .rect(cornerRadius: Radius.card, style: .continuous))
                .cardSurface(focus: focus)
                .contentShape(.rect(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityIdentifier("tile-" + list.key)
    }

    @ViewBuilder private var face: some View {
        if wide {
            HStack(alignment: .center, spacing: Space.m) {
                circle
                name
                status
                Spacer(minLength: Space.s)
                count
            }
            .frame(maxHeight: .infinity, alignment: .center)
        } else if focus {
            HStack(alignment: .center, spacing: Space.m) {
                circle
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: ListsTile.title(list))
                        .font(Typo.headline)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    status
                }
                Spacer(minLength: Space.s)
                count
            }
            .frame(maxHeight: .infinity, alignment: .center)
        } else {
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(alignment: .top, spacing: Space.s) {
                    circle
                    Spacer(minLength: 0)
                    count
                }
                Spacer(minLength: 0)
                name
                status
            }
        }
    }

    private var circle: some View {
        let side = Size.scaled(focus ? Size.control : Size.tile, by: scale)
        return Image(systemName: symbol)
            .font(.system(size: side * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: side, height: side)
            .background(color, in: .circle)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var count: some View {
        if list.count > 0 {
            if focus {
                Text(verbatim: "\(list.count)").displayType().monospacedDigit().foregroundStyle(.primary).fixedSize()
            } else {
                Text(verbatim: "\(list.count)").titleType().monospacedDigit().foregroundStyle(.primary).fixedSize()
            }
        } else {
            // No bold "0".
            Image(systemName: "checkmark")
                .font(.title2)
                .foregroundStyle(.tertiary)
                .frame(minHeight: 34)
        }
    }

    private var name: some View {
        Text(verbatim: ListsTile.title(list))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: whole, vertical: true)
    }

    @ViewBuilder private var status: some View {
        if list.key == "today", overdue > 0 {
            Text(verbatim: "\(overdue) overdue")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Tone.red)
                .fixedSize()
        } else if list.key == "waiting", !faces.isEmpty {
            HStack(spacing: -6) {
                ForEach(faces, id: \.key) { person in
                    AvatarView(name: person.label, photo: person.photo, size: Size.scaled(Size.avatarS, by: scale))
                }
            }
        }
    }

    private var overdue: Int { list.overdue ?? 0 }

    /// Two faces at most.
    private var faces: [PersonRef] { Array((list.people ?? []).prefix(2)) }

    private var symbol: String {
        switch list.key {
        case "today": return "sun.max.fill"
        case "upcoming": return "calendar"
        case "waiting": return "hourglass"
        default: return "tray.fill"
        }
    }

    private var color: Color {
        switch list.key {
        case "today": return Color.accentColor
        case "upcoming": return Tone.slate
        case "waiting": return Tone.orange
        default: return Color(uiColor: .systemGray)
        }
    }

    /// "Today", "Upcoming", "Waiting On", "Someday", whatever case the brain sends.
    static func title(_ list: ListsHome.SmartList) -> String {
        switch list.key {
        case "today", "upcoming", "waiting", "someday": return SmartListPage.title(list.key)
        default: return list.title
        }
    }

    /// The name first: "Today, 6 to-dos, 2 overdue".
    private var spoken: String {
        var parts = [ListsTile.title(list), list.count == 1 ? "1 to-do" : "\(list.count) to-dos"]
        if list.key == "today", overdue > 0 { parts.append("\(overdue) overdue") }
        if list.key == "waiting", !faces.isEmpty { parts.append(faces.map(\.label).joined(separator: " and ")) }
        return parts.joined(separator: ", ")
    }
}

// MARK: - What a collection looks like

enum ListStyle {
    static func symbol(_ key: String) -> String {
        switch key {
        case "gift_ideas": return "gift.fill"
        case "about_person": return "person.text.rectangle.fill"
        case "places": return "mappin.and.ellipse"
        case "watch_read", "media": return "play.rectangle.fill"
        case "recipes": return "fork.knife"
        // The sparkle means one thing: Second Brain made this from a message.
        case "someday": return "lightbulb.fill"
        default: return "bookmark.fill"
        }
    }

    /// Every saved collection is accent blue: red, orange and teal each mean one thing now.
    static func color(_ key: String) -> Color {
        Color.accentColor
    }
}

// MARK: - Where a list's key leads

/// One list, by its key: "smart:today", "mine:Groceries", "saved:places", "done".
struct ListDetailView: View {
    let key: String

    var body: some View {
        if key.hasPrefix("smart:") {
            SmartListPage(key: String(key.dropFirst(6)))
        } else if key.hasPrefix("mine:") {
            MyListPage(name: String(key.dropFirst(5)))
        } else if key.hasPrefix("saved:") {
            SavedCardsPage(key: String(key.dropFirst(6)))
        } else if key.hasPrefix("col:") {
            // The iPad sidebar's saved shortcuts.
            SavedCardsPage(key: String(key.dropFirst(4)))
        } else if key == "done" {
            ListsCompletedPage()
        } else {
            // Keys from before the smart lists.
            SmartListPage(key: key == "waiting" ? "waiting" : "today")
        }
    }
}
