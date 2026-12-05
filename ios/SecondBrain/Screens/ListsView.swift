import SecondBrainKit
import SwiftUI

struct ListsView: View {
    @State private var query = ""

    var body: some View {
        Loader(saveAs: "lists.v2", { api -> ListsOverview in
            async let home = api.listsHome()
            async let todos = api.items(tab: "todos")
            async let cols = api.items(tab: "collections")
            return ListsOverview(home: try await home, todos: try await todos, collections: try await cols)
        }) { o in
            ListTiles(o: o, query: query)
        }
        .navigationTitle("Lists")
        .searchable(text: $query, prompt: "Search to-dos and saved things")
    }
}

private struct ListsOverview: Codable {
    var home: ListsHome
    var todos: ItemsPage
    var collections: ItemsPage
}

/// Every list in one place: smart lists across everything, your own Reminders lists (Groceries, Household …),
/// and what you saved from your messages.
private struct ListTiles: View {
    @Environment(AppModel.self) private var app
    let o: ListsOverview
    var query = ""
    @State private var showHidden = false
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        let mine = o.home.mine.filter { !$0.hidden }
        let hidden = o.home.mine.filter(\.hidden)
        let saved = o.home.saved.filter { $0.count > 0 }
        List {
            if let q = query.nonEmpty {
                let hits = matches(q)
                Section {
                    if hits.isEmpty {
                        Text("Nothing matches “\(q)”. Try Ask on Today for questions.").foregroundStyle(.secondary)
                    }
                    ForEach(hits) { it in ReminderRow(item: it) }
                } header: {
                    HeaderRow("Results", detail: "\(hits.count)")
                }
                .headerProminence(.increased)
            } else {
                Section {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(o.home.smart) { s in
                            Tile(key: "smart:" + s.key, id: s.key, title: s.title, count: s.count, symbol: s.symbol, color: color(smart: s.key))
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                if !o.home.mine.isEmpty {
                    Section {
                        ForEach(mine) { l in MyListRow(l: l) }
                        if !hidden.isEmpty {
                            DisclosureGroup(isExpanded: $showHidden) {
                                ForEach(hidden) { l in MyListRow(l: l) }
                            } label: {
                                Text("\(hidden.count) hidden").foregroundStyle(.secondary)
                            }
                        }
                    } header: {
                        HeaderRow("Your Lists", detail: "from Reminders")
                    }
                    .headerProminence(.increased)
                }
                if !saved.isEmpty {
                    Section {
                        ForEach(saved) { c in
                            Button { app.navigate(.list("saved:" + c.key), in: .lists) } label: {
                                HStack(spacing: 12) {
                                    IconTile(symbol: ListStyle.symbol(c.key), color: ListStyle.color(c.key), size: 32)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(c.label)
                                        Text(c.preview.joined(separator: ", ")).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    Text("\(c.count)").foregroundStyle(.secondary).monospacedDigit()
                                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                                }
                                .contentShape(.rect)
                            }
                            .tint(.primary)
                            .accessibilityIdentifier("saved-\(c.key)")
                        }
                    } header: {
                        HeaderRow("Saved From Your Messages")
                    }
                    .headerProminence(.increased)
                }
                Section {
                    Button { app.navigate(.list("done"), in: .lists) } label: {
                        HStack(spacing: 12) {
                            IconTile(symbol: "checkmark", color: .green, size: 32)
                            Text("Done")
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .contentShape(.rect)
                    }
                    .tint(.primary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .accessibilityIdentifier("lists-tiles")
    }

    private func color(smart key: String) -> Color {
        switch key {
        case "today": .blue
        case "upcoming": .red
        case "waiting": .orange
        default: .slate
        }
    }

    /// Everything open or saved whose title, person, list or notes mention every word typed.
    private func matches(_ q: String) -> [Item] {
        let words = q.lowercased().split(separator: " ").map(String.init)
        let all = o.todos.items + o.collections.groups.flatMap { $0.people.flatMap(\.items) }
        var seen = Set<String>()
        return all.filter { it in
            guard seen.insert(it.id).inserted else { return false }
            let hay = [it.title, it.person, it.collectionLabel, it.list, it.myNotes, it.url].compactMap { $0 }
                .joined(separator: " ").lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
    }
}

/// Groceries · 9 · "Shopping · by aisle · 2 from texts"
private struct MyListRow: View {
    @Environment(AppModel.self) private var app
    let l: ListsHome.MyList

    var body: some View {
        Button { app.navigate(.list("mine:" + l.name), in: .lists) } label: {
            HStack(spacing: 12) {
                IconTile(symbol: l.shopping ? "cart.fill" : "list.bullet", color: Color(hex: l.color) ?? .blue, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l.name).foregroundStyle(l.hidden ? .secondary : .primary)
                    if let s = sub { Text(s).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer()
                Text("\(l.count)").foregroundStyle(.secondary).monospacedDigit()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .tint(.primary)
        .accessibilityIdentifier("mylist-\(l.name)")
        .contextMenu {
            Button(l.hidden ? "Show on Lists" : "Hide List", systemImage: l.hidden ? "eye" : "eye.slash") {
                Task { await app.run(l.hidden ? "\(l.name) is back" : "\(l.name) hidden") { _ = try await $0.setListHidden(l.name, !l.hidden) } }
            }
        }
    }

    private var sub: String? {
        var parts: [String] = []
        if l.shopping { parts.append("By aisle") }
        if l.fromMessages > 0 { parts.append("\(l.fromMessages) from your messages") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

enum ListStyle {
    static func symbol(_ key: String) -> String {
        switch key {
        case "gift_ideas": return "gift.fill"
        case "about_person": return "person.text.rectangle.fill"
        case "places": return "mappin.and.ellipse"
        case "watch_read", "media": return "play.rectangle.fill"
        case "recipes": return "fork.knife"
        case "someday": return "sparkles"
        default: return "bookmark.fill"
        }
    }

    static func color(_ key: String) -> Color {
        switch key {
        case "gift_ideas": return .orange
        case "about_person": return .teal
        case "places": return .red
        case "recipes": return .green
        case "someday": return .yellow
        default: return .blue
        }
    }
}

private struct Tile: View {
    @Environment(AppModel.self) private var app
    let key: String
    var id: String = ""
    let title: String
    let count: Int?
    let symbol: String
    let color: Color

    var body: some View {
        Button { app.navigate(.list(key), in: .lists) } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(.white)
                        .frame(width: 32, height: 32).background(color, in: .circle)
                    Spacer()
                    if let count { Text("\(count)").font(.title.bold()).monospacedDigit().foregroundStyle(.primary) }
                }
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tile-\(id.isEmpty ? key : id)")
    }
}

/// One list: Scheduled / All / Waiting On / Done, or a saved collection.
struct ListDetailView: View {
    let key: String

    var body: some View {
        if key.hasPrefix("smart:") {
            SmartListPage(key: String(key.dropFirst(6)))
        } else if key.hasPrefix("mine:") {
            MyListPage(name: String(key.dropFirst(5)))
        } else if key.hasPrefix("saved:") {
            SavedCardsPage(key: String(key.dropFirst(6)))
        } else {
            Loader({ [key] api in try await api.items(tab: Self.tab(key)) }) { page in
                ItemsList(page: filtered(page), tab: Self.tab(key), mode: key)
            }
            .navigationTitle(title)
        }
    }

    static func tab(_ key: String) -> String {
        key == "done" ? "history" : key.hasPrefix("col:") ? "collections" : "todos"
    }

    private var title: String {
        switch key {
        case "scheduled": return "Scheduled"
        case "all": return "All To-Dos"
        case "waiting": return "Waiting On"
        case "done": return "Done"
        default: return String(key.dropFirst(4)).replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    private func filtered(_ p: ItemsPage) -> ItemsPage {
        var p = p
        switch key {
        case "scheduled": p.items = p.items.filter { $0.due != nil || $0.start != nil || $0.status == "proposed" }
        case "waiting": p.items = p.items.filter { $0.category == "waiting" }
        default:
            if key.hasPrefix("col:") { p.groups = p.groups.filter { "col:" + $0.key == key } }
        }
        return p
    }
}

private struct ItemsList: View {
    let page: ItemsPage
    let tab: String
    var mode = ""

    var body: some View {
        List {
            switch tab {
            case "collections":
                if page.groups.isEmpty {
                    ContentUnavailableView("No saved notes yet", systemImage: "gift",
                                           description: Text("Gift ideas, places to try and shows to watch from your messages land here — and in their own Reminders lists."))
                }
                ForEach(page.groups) { g in
                    ForEach(g.people) { p in
                        Section {
                            ForEach(p.items) { it in ReminderRow(item: it, showPerson: false, showCollection: false) }
                        } header: {
                            HeaderRow(g.label ?? g.key, detail: p.person)
                        }
                        .headerProminence(.increased)
                    }
                }
            case "history":
                if page.items.isEmpty {
                    ContentUnavailableView("Nothing finished yet", systemImage: "checkmark.circle")
                }
                Section {
                    ForEach(page.items) { it in ReminderRow(item: it) }
                }
            default:
                if page.items.isEmpty {
                    ContentUnavailableView("All clear", systemImage: "checklist",
                                           description: Text("To-dos and events from your messages show up here."))
                }
                ForEach(buckets) { b in
                    Section {
                        ForEach(b.items) { it in ReminderRow(item: it) }
                    } header: {
                        HeaderRow(b.title, detail: "\(b.items.count)")
                            .foregroundStyle(b.title == "Overdue" ? Color.red : Color.primary)
                    }
                    .headerProminence(.increased)
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    struct Bucket: Identifiable {
        let title: String
        var items: [Item]
        var id: String { title }
    }

    /// Like Reminders' Scheduled list: Overdue, Today, Tomorrow, Upcoming, No Date.
    private var buckets: [Bucket] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var b: [String: [Item]] = [:]
        for it in page.items {
            let d: Date?
            if it.kind == "event" { d = BrainDate.parse(it.start).map { cal.startOfDay(for: $0) } }
            else { d = BrainDate.day(it.due) }
            let key: String
            if it.status == "proposed" { key = "Waiting for Review" }
            else if let d {
                let days = cal.dateComponents([.day], from: today, to: d).day ?? 0
                key = days < 0 ? "Overdue" : days == 0 ? "Today" : days == 1 ? "Tomorrow" : "Upcoming"
            } else {
                key = "No Date"
            }
            b[key, default: []].append(it)
        }
        func when(_ it: Item) -> Date {
            BrainDate.parse(it.start) ?? BrainDate.parse(it.due.map { $0 + "T" + (it.dueTime ?? "23:59") }) ?? .distantFuture
        }
        return ["Overdue", "Today", "Tomorrow", "Upcoming", "No Date", "Waiting for Review"].compactMap { k in
            b[k].map { Bucket(title: k, items: $0.sorted { when($0) < when($1) }) }
        }
    }
}
