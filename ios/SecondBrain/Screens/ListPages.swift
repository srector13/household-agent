import SecondBrainKit
import SwiftUI

// MARK: - One to-do on a list

/// A to-do on a list: tick it off, who it's for, where it came from. Tap for details; shopping lists can
/// move it to another aisle (remembered from then on).
struct ListLineRow: View {
    @Environment(AppModel.self) private var app
    let line: ListLine
    var showList = false
    /// Off under a day heading ("Tomorrow"): the row shows only its time, not the date again.
    var showDate = true
    var aisles: [String] = []
    var listName: String?
    @State private var done = false
    @State private var detail: Item?

    var body: some View {
        let e = line.entry
        HStack(spacing: 12) {
            Button { Task { await tick() } } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(done ? Color.green : e.late ? Color.red : Color(hex: e.color) ?? .secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Done" : "Mark done")
            .accessibilityIdentifier("line-done")
            VStack(alignment: .leading, spacing: 2) {
                Text(e.title).strikethrough(done).foregroundStyle(done ? .secondary : .primary).lineLimit(2)
                if let s = sub { Text(s).font(.footnote).foregroundStyle(e.late ? Color.red : .secondary).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if let p = e.person { AvatarView(name: p.label, photo: p.photo, size: 24) }
            if e.ours { Image(systemName: "sparkles").font(.caption).foregroundStyle(.teal) }
        }
        .contentShape(.rect)
        .onTapGesture { Task { await open() } }
        .swipeActions(edge: .leading) {
            Button { Task { await tick() } } label: { Label("Done", systemImage: "checkmark") }.tint(.green)
        }
        .contextMenu {
            Button("Done", systemImage: "checkmark") { Task { await tick() } }
            if !aisles.isEmpty, let listName {
                Menu("Move to Aisle", systemImage: "arrow.left.arrow.right") {
                    ForEach(aisles, id: \.self) { a in
                        Button(a) {
                            Task { await app.run("Moved to \(a) — it goes there from now on") {
                                _ = try await $0.setAisle(listName, title: e.title, aisle: a)
                            } }
                        }
                        .disabled(a == line.aisle)
                    }
                }
            }
        }
        .sheet(item: $detail) { it in ItemDetailSheet(item: it) }
    }

    /// "Tomorrow, 3:00 PM · Household · from Sarah · Tue"
    private var sub: String? {
        let e = line.entry
        var parts: [String] = []
        if showDate {
            if let d = BrainDate.due(e.due, e.dueTime) { parts.append(d) }
        } else if let t = e.dueTime, let d = BrainDate.parse("\(e.due ?? "")T\(t)") {
            parts.append(d.formatted(date: .omitted, time: .shortened))
        }
        if showList, let l = line.list { parts.append(l) }
        // The avatar on the right already says who it came from.
        if e.person == nil, let f = line.fromText { parts.append(f) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func tick() async {
        withAnimation { done = true }
        if !(await app.setDone(line.entry, true)) { withAnimation { done = false } }
    }

    private func open() async {
        guard let id = line.entry.itemId, let api = app.api else { return }
        detail = try? await api.item(id)
    }
}

// MARK: - Smart lists (Today, Upcoming, Waiting On, Someday)

/// One smart list across Second Brain's to-dos and your own reminders, by day, by person or by list.
struct SmartListPage: View {
    let key: String
    @State private var mode: Mode?

    enum Mode: String, CaseIterable, Identifiable {
        case day = "By Day", person = "By Person", list = "By List"
        var id: String { rawValue }
    }

    var body: some View {
        Loader(key: key, { [key] api in try await api.smartList(key) }) { page in
            let m = mode ?? (key == "someday" ? .list : .day)
            List {
                Section {
                    Picker("Group", selection: Binding(get: { m }, set: { mode = $0 })) {
                        ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                if page.entries.isEmpty {
                    ContentUnavailableView("All clear", systemImage: "checklist",
                                           description: Text("Nothing here right now."))
                }
                ForEach(groups(page.entries, m), id: \.title) { g in
                    Section {
                        ForEach(g.lines) { l in ListLineRow(line: l, showList: m != .list, showDate: m != .day) }
                    } header: {
                        HStack(spacing: 8) {
                            if let p = g.person { AvatarView(name: p.label, photo: p.photo, size: 20) }
                            HeaderRow(g.title, detail: "\(g.lines.count)")
                        }
                        .foregroundStyle(g.title == "Overdue" ? Color.red : Color.primary)
                    }
                    .headerProminence(.increased)
                }
            }
            .listStyle(.insetGrouped)
        }
        .navigationTitle(["today": "Today", "upcoming": "Upcoming", "waiting": "Waiting On", "someday": "Someday"][key] ?? key.capitalized)
    }

    struct LineGroup {
        var title: String
        var person: PersonRef?
        var lines: [ListLine]
    }

    private func groups(_ lines: [ListLine], _ m: Mode) -> [LineGroup] {
        var order: [String] = []
        var by: [String: LineGroup] = [:]
        func add(_ k: String, _ l: ListLine, person: PersonRef? = nil) {
            if by[k] == nil { order.append(k); by[k] = LineGroup(title: k, person: person, lines: []) }
            by[k]!.lines.append(l)
        }
        for l in lines {
            switch m {
            case .day:
                if l.entry.late { add("Overdue", l) }
                else if let d = BrainDate.day(l.entry.due) { add(BrainDate.niceDay(d), l) }
                else { add("No Date", l) }
            case .person:
                if let p = l.entry.person { add(p.label, l, person: p) } else { add("Just You", l) }
            case .list:
                add(l.list ?? "Reminders", l)
            }
        }
        var out = order.compactMap { by[$0] }
        if m == .day, let i = out.firstIndex(where: { $0.title == "Overdue" }) { out.insert(out.remove(at: i), at: 0) }
        if m == .person, let i = out.firstIndex(where: { $0.title == "Just You" }) { out.append(out.remove(at: i)) }
        return out
    }
}

// MARK: - One of your Reminders lists

/// Groceries, Household …: add (no duplicates), aisles for shopping lists, tick off, re-add what you just bought.
struct MyListPage: View {
    @Environment(AppModel.self) private var app
    let name: String
    @State private var draft = ""
    @State private var adding = false
    @State private var merged: (title: String, existing: String)?
    @State private var showChecked = false
    @FocusState private var focused: Bool

    var body: some View {
        Loader(key: name, { [name] api in try await api.myList(name) }) { d in
            List {
                Section {
                    HStack(spacing: 10) {
                        Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(Color(hex: d.color) ?? .accentColor)
                        TextField(d.shopping ? "Add an item…" : "Add a to-do…", text: $draft)
                            .focused($focused)
                            .submitLabel(.done)
                            .onSubmit { Task { await add(draft, to: d.name) } }
                            .accessibilityIdentifier("list-add-field")
                        if adding { ProgressView() }
                    }
                    let again = recent(d)
                    if !again.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(again, id: \.self) { t in
                                    Button("+ " + t) { Task { await add(t, to: d.name) } }
                                        .font(.subheadline)
                                        .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
                                }
                            }
                        }
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                    }
                }
                if d.sections.isEmpty {
                    ContentUnavailableView("Nothing on \(d.name)", systemImage: d.shopping ? "cart" : "checklist",
                                           description: Text(d.shopping ? "Add things above, or text them — “we're out of milk” lands here."
                                                                        : "Add a to-do above."))
                }
                ForEach(d.sections) { sec in
                    Section {
                        ForEach(sec.entries) { l in
                            ListLineRow(line: l, aisles: d.aisles, listName: d.name)
                        }
                    } header: {
                        if let t = sec.title { HeaderRow(t, detail: "\(sec.entries.count)") }
                    }
                    .headerProminence(.increased)
                }
                if !d.checked.isEmpty {
                    Section {
                        DisclosureGroup(isExpanded: $showChecked) {
                            ForEach(d.checked) { c in
                                HStack {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                    Text(c.title).foregroundStyle(.secondary)
                                    Spacer()
                                    Button("Add Again") { Task { await add(c.title, to: d.name, force: true) } }
                                        .font(.subheadline).buttonStyle(.borderless)
                                }
                            }
                        } label: {
                            Text("\(d.checked.count) checked · tap to re-add").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(d.name)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(d.hidden ? "Show on Lists" : "Hide from Lists", systemImage: d.hidden ? "eye" : "eye.slash") {
                            Task { await app.run(d.hidden ? "Showing \(d.name)" : "\(d.name) hidden") { _ = try await $0.setListHidden(d.name, !d.hidden) } }
                        }
                    } label: { Image(systemName: "ellipsis") }
                }
            }
        }
        .navigationTitle(name)
        .alert("Already on the list", isPresented: Binding(get: { merged != nil }, set: { if !$0 { merged = nil } })) {
            Button("Add Anyway") {
                if let m = merged { Task { await add(m.title, to: name, force: true) } }
            }
            Button("OK", role: .cancel) {}
        } message: {
            if let m = merged { Text("“\(m.existing)” is already on \(name).") }
        }
    }

    /// What you ticked off lately and haven't added back: one tap to put it on again.
    private func recent(_ d: ListDetail) -> [String] {
        let open = Set(d.sections.flatMap(\.entries).map { $0.entry.title.lowercased() })
        var seen = Set<String>()
        return d.checked.map(\.title).filter { !open.contains($0.lowercased()) && seen.insert($0.lowercased()).inserted }.prefix(6).map { $0 }
    }

    private func add(_ title: String, to list: String, force: Bool = false) async {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !adding, let api = app.api else { return }
        adding = true
        defer { adding = false }
        do {
            let r = try await api.addToList(list, title: t, force: force)
            if r.merged {
                merged = (t, r.existing?.entry.title ?? t)
            } else {
                if t == draft.trimmingCharacters(in: .whitespacesAndNewlines) { draft = "" }
                app.show(r.aisle.map { "Added to \($0)" } ?? "Added to \(list)")
                app.changed()
                focused = true
            }
        } catch {
            app.show(error.localizedDescription, error: true)
        }
    }
}

// MARK: - Saved things as cards

/// Places to try, shows to watch, recipes …: a picture and title from the link, who recommended it and what they
/// said, and Want / Done / Loved.
struct SavedCardsPage: View {
    @Environment(AppModel.self) private var app
    let key: String
    @State private var filter = "all"

    private let columns = [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 14)]

    var body: some View {
        Loader(key: key, { [key] api in try await api.savedCards(key) }) { d in
            let cards = filter == "all" ? d.cards : d.cards.filter { $0.status == filter }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Show", selection: $filter) {
                        Text("All").tag("all")
                        Text("Want").tag("want")
                        Text("Done").tag("done")
                        Text("Loved").tag("loved")
                    }
                    .pickerStyle(.segmented)
                    Text(summary(d.cards)).font(.subheadline).foregroundStyle(.secondary)
                    if cards.isEmpty {
                        ContentUnavailableView("Nothing here", systemImage: ListStyle.symbol(key))
                    }
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(cards) { c in SavedCardView(c: c, symbol: ListStyle.symbol(key), tint: ListStyle.color(key)) }
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(d.label)
        }
    }

    private func summary(_ cards: [SavedCard]) -> String {
        let done = cards.filter { $0.status != "want" }.count
        return "\(cards.count) saved" + (done > 0 ? " · \(done) done" : "") + " · newest first"
    }
}

private struct SavedCardView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    let c: SavedCard
    let symbol: String
    let tint: Color
    @State private var status: String?
    @State private var detail: Item?

    var body: some View {
        let st = status ?? c.status
        VStack(alignment: .leading, spacing: 0) {
            LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay { Image(systemName: symbol).font(.system(size: 34)).foregroundStyle(.white.opacity(0.7)) }
                .overlay {
                    if let img = c.image, let u = URL(string: img) {
                        AsyncImage(url: u) { phase in
                            if let i = phase.image { i.resizable().scaledToFill() } else { Color.clear }
                        }
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if let site = c.site {
                        Text(site).font(.caption.weight(.semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.black.opacity(0.45), in: .capsule)
                            .padding(10)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 140)
                .clipped()
            VStack(alignment: .leading, spacing: 8) {
                Text(c.title).font(.headline).lineLimit(2)
                if let who = c.who {
                    HStack(alignment: .top, spacing: 8) {
                        AvatarView(name: who, size: 20)
                        Text("Recommended by \(who)" + (c.quote.map { " · “\($0)”" } ?? ""))
                            .font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    }
                } else if let q = c.quote {
                    Text("“\(q)”").font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
                HStack(spacing: 6) {
                    ForEach(["want", "done", "loved"], id: \.self) { s in
                        Button { Task { await set(s) } } label: {
                            Label(s.capitalized, systemImage: s == "want" ? "bookmark" : s == "done" ? "checkmark" : "heart")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
                        .tint(st == s ? (s == "loved" ? Color.pink : Color.accentColor) : Color.gray)
                        .accessibilityIdentifier("saved-status-\(s)")
                    }
                }
            }
            .padding(14)
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect(cornerRadius: 18))
        .onTapGesture {
            if let u = c.url.flatMap({ URL(string: $0) }) { openURL(u) } else { Task { await open() } }
        }
        .contextMenu {
            if let u = c.url.flatMap({ URL(string: $0) }) {
                Button("Open Link", systemImage: "safari") { openURL(u) }
            }
            Button("Details", systemImage: "info.circle") { Task { await open() } }
        }
        .sheet(item: $detail) { it in ItemDetailSheet(item: it) }
    }

    private func set(_ s: String) async {
        let before = status ?? c.status
        status = s
        guard let api = app.api else { return }
        do { _ = try await api.setSavedStatus(c.itemId, s) } catch {
            status = before
            app.show(error.localizedDescription, error: true)
        }
    }

    private func open() async {
        guard let api = app.api else { return }
        detail = try? await api.item(c.itemId)
    }
}
