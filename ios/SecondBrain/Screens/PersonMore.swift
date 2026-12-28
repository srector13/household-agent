import SecondBrainKit
import SwiftUI

// The rest of a person's page: Gift Ideas and the Gifts sheet, History, Edit Details and Add a Date.

// MARK: - Gift Ideas

/// Ideas with rings (tap: given), what they like, what you gave, and Add Idea.
struct PersonGiftSection: View {
    let d: PersonDetail
    let ticks: PersonTicks
    @Binding var sheet: BrainSheet?
    let addIdea: () -> Void
    let editLikes: () -> Void

    var body: some View {
        if !d.person.group, isUseful {
            Section {
                PersonGiftRows(d: d, ticks: ticks, sheet: $sheet, addIdea: addIdea, editLikes: editLikes)
            } header: {
                SectionHeader("Gift Ideas", count: d.gifts.isEmpty ? nil : d.gifts.count, spaced: false).peopleHeaderRow()
            }
        }
    }

    /// An idea, a like, something given, or a date within 30 days.
    private var isUseful: Bool {
        if !d.gifts.isEmpty || !(d.profile?.giftLikes ?? []).isEmpty || !(d.giftsGiven ?? []).isEmpty { return true }
        return PersonGiftRows.dates(d).contains { ($0.days ?? Int.max) <= 30 }
    }
}

/// The rows of the Gift Ideas card, on the page and in the Gifts sheet alike.
struct PersonGiftRows: View {
    let d: PersonDetail
    let ticks: PersonTicks
    @Binding var sheet: BrainSheet?
    let addIdea: () -> Void
    let editLikes: () -> Void

    @State private var givenOpen = false

    static func dates(_ d: PersonDetail) -> [PersonDate] {
        (d.dates ?? []).filter { ($0.days ?? -1) >= 0 }.sorted { ($0.days ?? 0) < ($1.days ?? 0) }
    }

    private var likes: [String] { (d.profile?.giftLikes ?? []).filter { !$0.isEmpty } }

    private var given: [PersonDetail.GiftGiven] { d.giftsGiven ?? [] }

    var body: some View {
        ForEach(d.gifts) { gift in
            PersonTodoRow(todo: PersonTodo.ref(gift, person: d.person), ticks: ticks, sheet: $sheet,
                          meta: said(gift), id: "person-gift")
        }
        if !likes.isEmpty { likesRow }
        if !given.isEmpty {
            FinishedGroupRow("Given", count: given.count, isOpen: givenOpen, id: "person-given") {
                withAnimation { givenOpen.toggle() }
            }
            .peoplePlainRule()
            .brainListRow()
            if givenOpen {
                ForEach(given) { gift in givenRow(gift) }
            }
        }
        PeopleAddRow("Add Idea", id: "person-add-idea", action: addIdea)
    }

    /// "Sarah said · Today".
    private func said(_ gift: Item) -> [MetaPart] {
        var parts: [MetaPart] = []
        if let origin = gift.origin, !origin.fromMe, let sender = origin.sender?.nonEmpty {
            parts.append(MetaPart(sender + " said"))
        }
        if let at = BrainDate.parse(gift.createdAt) { parts.append(MetaPart(DayWords.day(at))) }
        return parts
    }

    private var likesRow: some View {
        Button(action: editLikes) {
            VStack(alignment: .leading, spacing: Space.hair) {
                Text(verbatim: "Likes")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(verbatim: likes.map { MetaPart.capitalised($0) }.joined(separator: " · "))
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("person-likes")
        .peoplePlainRule()
        .brainListRow()
    }

    /// "Scarf" / "Given · Tuesday". It opens where it can be put back.
    private func givenRow(_ gift: PersonDetail.GiftGiven) -> some View {
        var meta = [MetaPart("Given")]
        if let at = BrainDate.parse(gift.at) { meta.append(MetaPart(DayWords.day(at))) }
        let todo = TodoRef(itemId: gift.itemId, title: gift.title, done: true, saved: true)
        return BrainRow(lead: .tile(symbol: "gift", fill: .neutral), title: gift.title, meta: meta, id: "person-given-row",
                        action: { sheet = BrainSheet.todo(todo) })
            .brainListRow()
    }
}

// MARK: - Gifts sheet

/// "Gifts for Sarah": the date, the Gift Ideas card, and Ask's own gift question.
struct PeopleGiftsSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let key: String
    let label: String
    let photo: String?
    /// What the page behind already loaded; the sheet loads its own otherwise.
    var detail: PersonDetail? = nil

    @State private var loaded: PersonDetail?
    @State private var failed = false
    @State private var ticks = PersonTicks()
    @State private var sheet: BrainSheet?
    @State private var editingLikes = false
    @State private var asking = false

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Gifts for " + label)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .close) { dismiss() }.accessibilityLabel("Close")
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .sheetGround()
        .task(id: app.tick) { await load() }
        .sheet(isPresented: $asking) {
            AskView(initial: "What would \(label) like as a gift?", about: (key: key, label: label, photo: photo))
        }
        .sheet(isPresented: $editingLikes) {
            if let d = loaded ?? detail { PersonEditDetailsSheet(detail: d, focus: .likes) }
        }
    }

    @ViewBuilder private var content: some View {
        if let d = loaded ?? detail {
            List {
                let dates = PersonGiftRows.dates(d)
                if !dates.isEmpty {
                    Section {
                        ForEach(dates) { date in dateRow(date) }
                    }
                }
                Section {
                    PersonGiftRows(d: d, ticks: ticks, sheet: $sheet, addIdea: addIdea, editLikes: { editingLikes = true })
                }
                Section {
                    BrainRow(lead: .glyph(symbol: "sparkle.magnifyingglass"), title: "What would \(label) like as a gift?",
                             id: "gifts-ask", action: { asking = true })
                        .brainListRow()
                }
            }
            .peopleListStyle()
            .brainSheets($sheet, onTick: { todo, on in ticks.record(todo, on) })
        } else if failed {
            StateBlock.unreachable(retry: { Task { await load() } })
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func dateRow(_ date: PersonDate) -> some View {
        let name = MetaPart.capitalised(date.label)
        var meta: [MetaPart] = []
        if let day = PeopleWords.day(date.on ?? date.date) { meta.append(MetaPart(day)) }
        if let days = date.days { meta.append(MetaPart(PeopleWords.untilPart(days))) }
        return BrainRow(lead: .tile(symbol: PersonTodo.dateSymbol(name), fill: .solid(Tone.pink)), title: name, meta: meta)
            .brainListRow()
    }

    private func load() async {
        guard let api = app.api else { return }
        do {
            loaded = try await api.person(key)
            failed = false
            ticks.settle()
        } catch {
            if loaded == nil, detail == nil, !Task.isCancelled { failed = true }
        }
    }

    /// Capture is a sheet of its own, so this one goes first.
    private func addIdea() {
        dismiss()
        let app = self.app
        let seed = "Gift idea for \(label): "
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            app.startCapture(dictate: false, seed: seed)
        }
    }
}

// MARK: - History

/// One row of History: a text with what it made, or something that did not come from a text shown here.
struct PersonHistoryEntry: Identifiable, Hashable {
    let id: String
    let moment: PersonDetail.Moment
    /// The titles this text turned into.
    var made: [String] = []
    var at: Date?

    /// Newest first: each text once, with what it made on its own line; the rest as rows of their own.
    static func merge(_ moments: [PersonDetail.Moment]) -> [PersonHistoryEntry] {
        var texts: Set<String> = []
        for m in moments where m.isText {
            if let id = m.eventId { texts.insert(id) }
        }
        var made: [String: [String]] = [:]
        var seen: Set<String> = []
        var out: [PersonHistoryEntry] = []
        for m in moments {
            if !m.isText, m.kind != "done", let id = m.eventId, texts.contains(id) {
                if !(made[id] ?? []).contains(m.title) { made[id, default: []].append(m.title) }
                continue
            }
            let id = m.isText ? "text:" + (m.eventId ?? m.id) : m.kind + ":" + (m.itemId ?? m.id)
            guard seen.insert(id).inserted else { continue }
            out.append(PersonHistoryEntry(id: id, moment: m, at: BrainDate.parse(m.at)))
        }
        return out.map { entry in
            var copy = entry
            if entry.moment.isText, let id = entry.moment.eventId { copy.made = made[id] ?? [] }
            return copy
        }
        .sorted { ($0.at ?? .distantPast) > ($1.at ?? .distantPast) }
    }
}

extension PersonDetail.Moment {
    /// Something one of you wrote.
    var isText: Bool { kind == "message" || kind == "sent" }
}

/// Texts, what was added, events and what got done, by day, ten rows at a time.
struct PersonHistory: View {
    @Environment(AppModel.self) private var app

    let key: String
    let moments: [PersonDetail.Moment]
    /// The brain has more than `moments`.
    let more: Bool
    /// From a brain too old to send `moments`.
    let messages: [PersonDetail.ChatMessage]
    @Binding var sheet: BrainSheet?

    @State private var older: [PersonDetail.Moment] = []
    @State private var olderMore: Bool?
    @State private var limit = 10
    @State private var loading = false

    private struct Day: Identifiable {
        let id: String
        let title: String
        var entries: [PersonHistoryEntry]
    }

    private var all: [PersonHistoryEntry] {
        if moments.isEmpty {
            return messages.map { m in
                let moment = PersonDetail.Moment(kind: m.fromMe ? "sent" : "message", title: m.text, at: m.at,
                                                 eventId: m.eventId, status: m.status)
                return PersonHistoryEntry(id: "text:" + m.eventId, moment: moment, at: BrainDate.parse(m.at))
            }
            .sorted { ($0.at ?? .distantPast) > ($1.at ?? .distantPast) }
        }
        return PersonHistoryEntry.merge(moments + older)
    }

    private var brainHasMore: Bool { olderMore ?? more }

    var body: some View {
        let all = self.all
        if !all.isEmpty {
            let shown = Array(all.prefix(limit))
            let days = Self.days(shown)
            Section {
                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    PeopleLabelRow(day.title, first: index == 0)
                    ForEach(day.entries) { entry in row(entry) }
                }
                if all.count > limit || (brainHasMore && !moments.isEmpty) {
                    FoldRow("Show Earlier", id: "person-history-more", action: showEarlier)
                        .brainListRow()
                        .disabled(loading)
                }
            } header: {
                SectionHeader("History", spaced: false).peopleHeaderRow()
            }
        }
    }

    private static func days(_ entries: [PersonHistoryEntry]) -> [Day] {
        var out: [Day] = []
        for entry in entries {
            let title = entry.at.map { DayWords.day($0) } ?? "Earlier"
            if let last = out.last, last.title == title {
                out[out.count - 1].entries.append(entry)
            } else {
                out.append(Day(id: "\(out.count)-" + title, title: title, entries: [entry]))
            }
        }
        return out
    }

    // MARK: Rows

    private func row(_ entry: PersonHistoryEntry) -> some View {
        let m = entry.moment
        return BrainRow(lead: lead(m), title: title(m), meta: meta(entry), trailing: trailing(m), id: "person-moment",
                        action: open(m))
            .brainListRow()
    }

    private func lead(_ m: PersonDetail.Moment) -> BrainRow.Lead {
        switch m.kind {
        case "message": return .tile(symbol: "bubble.left", fill: .neutral)
        case "sent": return .tile(symbol: "bubble.right", fill: .neutral)
        case "event": return .tile(symbol: "calendar", fill: .neutral)
        case "done": return .tile(symbol: "checkmark", fill: .neutral)
        default: return .tile(symbol: m.fromSomeone ? "sparkle" : "plus", fill: .neutral)
        }
    }

    private func title(_ m: PersonDetail.Moment) -> String {
        m.isText ? "“" + (m.preview?.nonEmpty ?? m.title) + "”" : m.title
    }

    private func meta(_ entry: PersonHistoryEntry) -> [MetaPart] {
        let m = entry.moment
        let time = entry.at.map { BrainDate.time($0) }
        var parts: [MetaPart] = []
        switch m.kind {
        case "message", "sent":
            if let time { parts.append(MetaPart(time)) }
            if m.status == "needs_review" {
                parts.append(MetaPart("To Review"))
            } else if entry.made.count == 1 {
                parts.append(MetaPart("Added " + entry.made[0], sparkle: true))
            } else if entry.made.count > 1 {
                parts.append(MetaPart("Added \(entry.made.count) things", sparkle: true))
            }
        case "event":
            parts.append(MetaPart("Event"))
            if let start = BrainDate.parse(m.start) {
                let day = DayWords.day(start)
                parts.append(MetaPart(m.allDay == true ? day : day + ", " + BrainDate.time(start)))
            }
        case "done":
            parts.append(MetaPart("Done"))
            if let time { parts.append(MetaPart(time)) }
        default:
            if let from = m.sentBy?.nonEmpty {
                parts.append(MetaPart("From " + from))
            } else {
                parts.append(MetaPart(m.source == nil || m.source == "manual" ? "You added" : "Added"))
            }
            if let time { parts.append(MetaPart(time)) }
        }
        return parts
    }

    /// Texts open their page; the rest open a sheet, which has no chevron.
    private func trailing(_ m: PersonDetail.Moment) -> BrainRow.Trailing {
        opensPage(m) ? .chevron : .none
    }

    private func opensPage(_ m: PersonDetail.Moment) -> Bool {
        guard m.eventId != nil else { return false }
        return m.isText || (m.kind == "added" && m.fromSomeone)
    }

    private func open(_ m: PersonDetail.Moment) -> (() -> Void)? {
        if opensPage(m), let eventId = m.eventId {
            return { EventWork.showMessage(eventId, app: app) }
        }
        guard let itemId = m.itemId else { return nil }
        if m.kind == "event" {
            let event = EventRef(id: "item:" + itemId, title: m.title, start: BrainDate.parse(m.start),
                                 allDay: m.allDay ?? false, originEventId: m.eventId, itemId: itemId)
            return { sheet = BrainSheet.event(event) }
        }
        let todo = TodoRef(itemId: itemId, title: m.title, done: m.kind == "done", originEventId: m.eventId)
        return { sheet = BrainSheet.todo(todo) }
    }

    // MARK: Earlier

    private func showEarlier() {
        let wanted = limit + 20
        if all.count >= wanted || !brainHasMore || moments.isEmpty {
            withAnimation { limit = wanted }
            return
        }
        guard !loading, let api = app.api, let before = (older.last ?? moments.last)?.at else { return }
        loading = true
        Task {
            defer { loading = false }
            do {
                let page = try await api.personTimeline(key, before: before, limit: 40)
                withAnimation {
                    older += page.timeline
                    olderMore = page.more && !page.timeline.isEmpty
                    limit = wanted
                }
            } catch {
                app.show(error.localizedDescription, error: true)
            }
        }
    }
}

private extension PersonDetail.Moment {
    /// It came out of somebody's text, call or mail.
    var fromSomeone: Bool { sentBy?.nonEmpty != nil || (source != nil && source != "manual") }
}

// MARK: - Edit Details

/// Where Edit Details opens.
enum PersonEditField: String, Identifiable {
    case top
    case relationship
    case alsoCalled
    case likes
    case facts
    case dates

    var id: String { rawValue }
}

/// One form for everything you can set about a person. What you write here is kept as you wrote it.
struct PersonEditDetailsSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let detail: PersonDetail
    let focus: PersonEditField

    @State private var relationship = ""
    @State private var alsoCalled = ""
    @State private var likes = ""
    @State private var facts = ""
    @State private var dates: [String] = []
    @State private var addingDate = false
    @State private var busy = false
    @State private var ready = false
    @FocusState private var focused: PersonEditField?

    private var profile: PersonProfile? { detail.profile }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                form
                    .task {
                        fill()
                        guard focus != .top else { return }
                        // The form has to be on screen before it can scroll or take the cursor.
                        try? await Task.sleep(for: .milliseconds(400))
                        withAnimation { proxy.scrollTo(focus, anchor: .top) }
                        if focus != .dates { focused = focus }
                    }
            }
            .navigationTitle("Edit Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.disabled(busy)
                }
            }
        }
        .sheet(isPresented: $addingDate) {
            PersonAddDateSheet(label: detail.person.label) { line in
                dates.append(line)
                return true
            }
            .presentationDetents([.medium])
        }
    }

    private var form: some View {
        Form {
            Section("Relationship") {
                TextField("Relationship", text: $relationship, prompt: Text(verbatim: "Brother-in-law"))
                    .focused($focused, equals: .relationship)
                    .accessibilityIdentifier("edit-relationship")
            }
            .id(PersonEditField.relationship)
            Section("Also Called") {
                lines("Also Called", $alsoCalled, .alsoCalled)
            }
            .id(PersonEditField.alsoCalled)
            Section("Likes") {
                lines("Likes", $likes, .likes)
            }
            .id(PersonEditField.likes)
            Section("Things to Remember") {
                lines("Things to Remember", $facts, .facts)
            }
            .id(PersonEditField.facts)
            Section("Dates") {
                ForEach(contactDates) { date in
                    LabeledContent {
                        Text(verbatim: "From Contacts")
                    } label: {
                        dateWords(date.label, PeopleWords.day(date.on ?? date.date) ?? date.date)
                    }
                }
                ForEach(dates, id: \.self) { line in
                    let parts = Self.split(line)
                    HStack(spacing: Space.s) {
                        dateWords(parts.label, PeopleWords.day(parts.date) ?? parts.date)
                        Spacer(minLength: Space.s)
                        Button {
                            withAnimation { dates.removeAll { $0 == line } }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(Tone.red)
                                .hitArea(width: 22, height: 22)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Text(verbatim: "Remove " + parts.label))
                    }
                }
                Button("Add a Date", systemImage: "plus") { addingDate = true }
            }
            .id(PersonEditField.dates)
        }
    }

    /// One per line.
    private func lines(_ name: String, _ text: Binding<String>, _ field: PersonEditField) -> some View {
        TextField(name, text: text, prompt: Text(verbatim: "One per line"), axis: .vertical)
            .lineLimit(1...12)
            .focused($focused, equals: field)
            .accessibilityIdentifier("edit-" + field.rawValue)
    }

    private func dateWords(_ label: String, _ day: String) -> some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            Text(verbatim: MetaPart.capitalised(label))
            Text(verbatim: day).font(.subheadline).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var contactDates: [PersonDate] { (detail.dates ?? []).filter { $0.source == "contacts" } }

    /// "Anniversary: 06-14".
    private static func split(_ line: String) -> (label: String, date: String) {
        guard let colon = line.lastIndex(of: ":") else { return (line, "") }
        return (String(line[..<colon]), line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces))
    }

    // MARK: Saving

    private func fill() {
        guard !ready else { return }
        ready = true
        relationship = profile?.relationship ?? ""
        alsoCalled = (profile?.alsoCalled ?? []).joined(separator: "\n")
        likes = (profile?.giftLikes ?? []).joined(separator: "\n")
        facts = (profile?.facts ?? []).joined(separator: "\n")
        dates = profile?.dates ?? []
    }

    private static func entries(_ text: String) -> [String] {
        text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func save() async {
        // Only what changed is sent: a field you did not touch stays the brain's to learn.
        var fields: [String: JSONValue] = [:]
        let rel = relationship.trimmingCharacters(in: .whitespaces)
        if rel != (profile?.relationship ?? "") { fields["relationship"] = rel.isEmpty ? .null : .string(rel) }
        let lists: [(String, [String], [String])] = [
            ("also_called", Self.entries(alsoCalled), profile?.alsoCalled ?? []),
            ("gift_likes", Self.entries(likes), profile?.giftLikes ?? []),
            ("facts", Self.entries(facts), profile?.facts ?? []),
            ("dates", dates, profile?.dates ?? []),
        ]
        for (name, now, before) in lists where now != before {
            fields[name] = .array(now.map(JSONValue.string))
        }
        guard !fields.isEmpty else { dismiss(); return }
        busy = true
        let key = detail.person.key
        let ok = await app.run("Saved") { _ = try await $0.setProfile(key, fields) }
        busy = false
        if ok { dismiss() }
    }
}

// MARK: - Add a Date

/// What, when, and whether it comes round every year. `save` gets "Anniversary: 06-14".
struct PersonAddDateSheet: View {
    @Environment(\.dismiss) private var dismiss

    let label: String
    let save: (String) async -> Bool

    @State private var name = "Anniversary"
    @State private var date = Date()
    @State private var yearly = true
    @State private var busy = false

    init(label: String, save: @escaping (String) async -> Bool) {
        self.label = label
        self.save = save
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("What", text: $name).textInputAutocapitalization(.words)
                DatePicker("When", selection: $date, displayedComponents: .date)
                Toggle("Every Year", isOn: $yearly)
            }
            .navigationTitle("Date for " + label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { Task { await add() } }
                        .disabled(busy || trimmed.isEmpty)
                }
            }
        }
    }

    private var trimmed: String {
        name.replacingOccurrences(of: ":", with: "").trimmingCharacters(in: .whitespaces)
    }

    private func add() async {
        busy = true
        let day = BrainDate.dayString(date)
        if await save(trimmed + ": " + (yearly ? String(day.dropFirst(5)) : day)) { dismiss() }
        busy = false
    }
}
