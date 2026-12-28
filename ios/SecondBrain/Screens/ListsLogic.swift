import Foundation
import SecondBrainKit

// What the Lists pages work out before they draw: how rows are grouped under labels, what was ticked
// on this visit, what search finds, and what is waiting to be sent. No views in this file.

// MARK: - Grouping

/// How a smart list or a to-do list is grouped. The choice is in the page's "…" menu and is remembered.
enum ListGrouping: String, CaseIterable, Identifiable {
    case day
    case person
    case list

    var id: String { rawValue }

    var title: String {
        switch self {
        case .day: return "Day"
        case .person: return "Person"
        case .list: return "List"
        }
    }

    /// Today and Upcoming start by day, Waiting On by person, Someday by list.
    static func start(forSmart key: String) -> ListGrouping {
        switch key {
        case "waiting": return .person
        case "someday": return .list
        default: return .day
        }
    }
}

/// The rows under one label of a list's card.
struct ListLineGroup: Identifiable {
    enum Kind: Equatable {
        case overdue
        case day
        case month
        case noDate
        case person
        case justYou
        case list
        /// An aisle of a shopping list.
        case aisle
        /// No label at all: a flat card.
        case plain
    }

    /// How a row under this label words its date.
    enum When: Equatable {
        /// Nothing: the label, or the lack of a date, already says it.
        case none
        /// The time only, under a day label.
        case time
        /// The day and the time, under "Overdue" and under a month.
        case date
        /// Everything, "Overdue" included: the label is a person or a list.
        case full
    }

    var id: String
    var kind: Kind
    var title: String
    /// The quieter second part of a day label: "Dec 28".
    var detail: String?
    var person: PersonRef?
    /// The list's colour, for the dot of a list label.
    var color: String?
    var when: When
    var lines: [ListLine]
}

enum ListGroups {
    static func groups(_ lines: [ListLine], by grouping: ListGrouping, now: Date = Date()) -> [ListLineGroup] {
        switch grouping {
        case .day: return byDay(lines, now: now)
        case .person: return byPerson(lines)
        case .list: return byList(lines)
        }
    }

    /// Whole days from today to the to-do's day; nil with no date.
    static func daysAway(_ line: ListLine, now: Date = Date()) -> Int? {
        guard let date = BrainDate.day(line.entry.due) else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: date)).day
    }

    /// Overdue, Today, Tomorrow, the next five weekdays, then months, then No Date: ten labels at most
    /// for a month of to-dos.
    static func byDay(_ lines: [ListLine], now: Date = Date()) -> [ListLineGroup] {
        let cal = Calendar.current
        var overdue: [ListLine] = []
        var near: [Int: [ListLine]] = [:]
        var nearDate: [Int: Date] = [:]
        var months: [Date: [ListLine]] = [:]
        var undated: [ListLine] = []
        for line in lines {
            guard let date = BrainDate.day(line.entry.due), let away = daysAway(line, now: now) else {
                undated.append(line)
                continue
            }
            if away < 0 {
                overdue.append(line)
            } else if away <= 6 {
                near[away, default: []].append(line)
                nearDate[away] = date
            } else {
                let first = cal.date(from: cal.dateComponents([.year, .month], from: date)) ?? date
                months[first, default: []].append(line)
            }
        }
        var out: [ListLineGroup] = []
        if !overdue.isEmpty {
            out.append(ListLineGroup(id: "overdue", kind: .overdue, title: "Overdue", detail: nil, person: nil,
                                     color: nil, when: .date, lines: overdue))
        }
        for away in near.keys.sorted() {
            guard let rows = near[away], let date = nearDate[away] else { continue }
            let title: String
            var detail: String?
            switch away {
            case 0:
                title = "Today"
            case 1:
                title = "Tomorrow"
                detail = BrainDate.shortDay(date, weekday: false)
            default:
                title = weekday(date)
                detail = BrainDate.shortDay(date, weekday: false)
            }
            out.append(ListLineGroup(id: "day-\(away)", kind: .day, title: title, detail: detail, person: nil,
                                     color: nil, when: .time, lines: rows))
        }
        for first in months.keys.sorted() {
            guard let rows = months[first] else { continue }
            out.append(ListLineGroup(id: "month-\(BrainDate.dayString(first))", kind: .month,
                                     title: month(first, now: now), detail: nil, person: nil, color: nil,
                                     when: .date, lines: rows))
        }
        if !undated.isEmpty {
            out.append(ListLineGroup(id: "nodate", kind: .noDate, title: "No Date", detail: nil, person: nil,
                                     color: nil, when: .none, lines: undated))
        }
        return out
    }

    /// One label per person, in the order they first appear; "Just You" last.
    static func byPerson(_ lines: [ListLine]) -> [ListLineGroup] {
        var order: [String] = []
        var byKey: [String: ListLineGroup] = [:]
        var mine: [ListLine] = []
        for line in lines {
            guard let person = line.entry.person else {
                mine.append(line)
                continue
            }
            let key = "person-" + person.key
            if byKey[key] == nil {
                order.append(key)
                byKey[key] = ListLineGroup(id: key, kind: .person, title: person.label, detail: nil, person: person,
                                           color: nil, when: .full, lines: [])
            }
            byKey[key]?.lines.append(line)
        }
        var out: [ListLineGroup] = order.compactMap { byKey[$0] }
        if !mine.isEmpty {
            out.append(ListLineGroup(id: "justyou", kind: .justYou, title: "Just You", detail: nil, person: nil,
                                     color: nil, when: .full, lines: mine))
        }
        return out
    }

    /// One label per list, in the order they first appear.
    static func byList(_ lines: [ListLine]) -> [ListLineGroup] {
        var order: [String] = []
        var byKey: [String: ListLineGroup] = [:]
        for line in lines {
            let name = listName(line)
            let key = "list-" + name
            if byKey[key] == nil {
                order.append(key)
                byKey[key] = ListLineGroup(id: key, kind: .list, title: name, detail: nil, person: nil,
                                           color: line.entry.color, when: .full, lines: [])
            }
            byKey[key]?.lines.append(line)
        }
        return order.compactMap { byKey[$0] }
    }

    /// A shopping list under its aisle labels, in store order. Aisles with nothing left are left out.
    static func aisles(_ sections: [ListDetail.Section], hiding hidden: Set<String>) -> [ListLineGroup] {
        var out: [ListLineGroup] = []
        for (index, section) in sections.enumerated() {
            let rows = section.entries.filter { !hidden.contains($0.id) }
            guard !rows.isEmpty else { continue }
            let title = section.title ?? "Other"
            out.append(ListLineGroup(id: "aisle-\(index)-" + title, kind: .aisle, title: title, detail: nil,
                                     person: nil, color: nil, when: .full, lines: rows))
        }
        return out
    }

    /// The same list as one flat group, still in store order.
    static func flat(_ sections: [ListDetail.Section], hiding hidden: Set<String>) -> ListLineGroup {
        let rows = sections.flatMap(\.entries).filter { !hidden.contains($0.id) }
        return ListLineGroup(id: "flat", kind: .plain, title: "", detail: nil, person: nil, color: nil,
                             when: .full, lines: rows)
    }

    /// The aisle each row of a list is in: its own, else its section's.
    static func aisleByLine(_ sections: [ListDetail.Section]) -> [String: String] {
        var out: [String: String] = [:]
        for section in sections {
            for line in section.entries {
                if let aisle = line.aisle ?? section.title { out[line.id] = aisle }
            }
        }
        return out
    }

    /// The list a to-do is on, as its label says it.
    static func listName(_ line: ListLine) -> String {
        if let list = line.list, !list.isEmpty { return list }
        if let calendar = line.entry.calendar, !calendar.isEmpty { return calendar }
        return "Reminders"
    }

    /// True when every row is on the same list, so no row needs to name it.
    static func oneList(_ lines: [ListLine]) -> Bool {
        Set(lines.map { listName($0) }).count <= 1
    }

    /// "Monday".
    static func weekday(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "EEEE"
        return f.string(from: date)
    }

    /// "January"; "February 2027" outside this year.
    static func month(_ date: Date, now: Date = Date()) -> String {
        let cal = Calendar.current
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = cal.isDate(date, equalTo: now, toGranularity: .year) ? "MMMM" : "MMMM yyyy"
        return f.string(from: date)
    }
}

// MARK: - What was ticked on this visit

/// A list page's own record of what was ticked while it was open, drawn over the brain's answer. A
/// ticked row stays where it is, struck through, until the page settles (two seconds after the last
/// touch); then every struck row moves into the finished group together.
struct ListTickRecord {
    /// Ticked and still in place: the row's id and when it was ticked.
    private(set) var struck: [String: Date] = [:]
    /// Moved into the finished group on this visit, newest first.
    private(set) var sunk: [String] = []
    /// When each of those was ticked.
    private(set) var sunkAt: [String: Date] = [:]
    /// The rows as they were when ticked, to draw them in the finished group.
    private(set) var lines: [String: ListLine] = [:]
    /// Put back from the finished group: hidden there until the brain's answer agrees.
    private(set) var restored: Set<String> = []

    /// Something is struck and waiting to move.
    var settling: Bool { !struck.isEmpty }

    func isStruck(_ id: String) -> Bool { struck[id] != nil }

    func isSunk(_ id: String) -> Bool { sunk.contains(id) }

    /// The rows of the finished group that came from this visit, newest first.
    var sunkLines: [ListLine] { sunk.compactMap { lines[$0] } }

    mutating func tick(_ line: ListLine, at now: Date = Date()) {
        restored.remove(line.id)
        guard !sunk.contains(line.id) else { return }
        struck[line.id] = now
        lines[line.id] = line
    }

    /// Un-ticks a row, wherever it is: still in place, or already in the finished group.
    mutating func untick(_ id: String) {
        if struck.removeValue(forKey: id) != nil {
            lines.removeValue(forKey: id)
            return
        }
        sunk.removeAll { $0 == id }
        sunkAt.removeValue(forKey: id)
        lines.removeValue(forKey: id)
        restored.insert(id)
    }

    /// Every struck row moves into the finished group. Returns true if anything moved.
    @discardableResult
    mutating func settle() -> Bool {
        guard !struck.isEmpty else { return false }
        let moved = struck.sorted { $0.value > $1.value }.map(\.key)
        for id in moved { sunkAt[id] = struck[id] }
        sunk = moved + sunk
        struck = [:]
        return true
    }

    /// The brain's answer wins. A row this visit moved to the finished group that the brain still lists
    /// as open (a repeating to-do, or one somebody un-ticked) goes back among the open rows; a restored
    /// row is forgotten once the brain no longer lists it as finished.
    mutating func reconcile(open: Set<String>, finished: Set<String>, now: Date = Date()) {
        let stale = sunk.filter { id in
            guard open.contains(id), let at = sunkAt[id] else { return false }
            return now.timeIntervalSince(at) > 3
        }
        for id in stale {
            sunk.removeAll { $0 == id }
            sunkAt.removeValue(forKey: id)
            lines.removeValue(forKey: id)
        }
        restored = restored.filter { finished.contains($0) }
    }
}

// MARK: - Finished rows

/// A row of a finished group ("Completed", "In Cart", "Bought Earlier").
struct ListFinishedItem: Identifiable, Hashable {
    /// "item:<id>" or "apple:<id>", the same as the open row it was.
    var id: String
    var itemId: String?
    var appleId: String?
    var title: String
    var short: String?
    /// Waiting to be sent: ticked with no signal.
    var queued: Bool = false

    init(_ checked: ListDetail.Checked) {
        if let itemId = checked.itemId {
            id = "item:" + itemId
        } else if let appleId = checked.appleId {
            id = "apple:" + appleId
        } else {
            id = "title:" + checked.title
        }
        itemId = checked.itemId
        appleId = checked.appleId
        title = checked.title
        short = nil
    }

    init(_ line: ListLine, queued: Bool = false) {
        id = line.id
        itemId = line.entry.itemId
        appleId = line.entry.appleId
        title = line.entry.title
        short = line.entry.shortTitle
        self.queued = queued
    }

    init(_ change: ListQueuedChange) {
        id = change.lineId ?? ("queued:" + change.id)
        itemId = change.itemId
        appleId = change.appleId
        title = change.title
        short = nil
        queued = true
    }
}

enum ListFinished {
    /// Ticked today by the brain's clock; from an older brain, by the phone's.
    static func isToday(_ checked: ListDetail.Checked, now: Date = Date()) -> Bool {
        if let today = checked.today { return today }
        guard let at = BrainDate.parse(checked.at) else { return true }
        return Calendar.current.isDate(at, inSameDayAs: now)
    }

    /// The rows of "Completed" or "In Cart": what this visit ticked, then what is waiting to be sent,
    /// then what the brain says was ticked (today only for a shopping list), with nothing listed twice.
    static func recent(checked: [ListDetail.Checked], record: ListTickRecord, queued: [ListQueuedChange],
                       todayOnly: Bool, now: Date = Date()) -> [ListFinishedItem] {
        var out: [ListFinishedItem] = []
        var seen = Set<String>()
        for line in record.sunkLines where seen.insert(line.id).inserted {
            out.append(ListFinishedItem(line))
        }
        for change in queued where change.kind == .done {
            let item = ListFinishedItem(change)
            if record.restored.contains(item.id) || record.isStruck(item.id) { continue }
            if seen.insert(item.id).inserted { out.append(item) }
        }
        for entry in checked {
            if todayOnly, !isToday(entry, now: now) { continue }
            let item = ListFinishedItem(entry)
            if record.restored.contains(item.id) || record.isStruck(item.id) { continue }
            if seen.insert(item.id).inserted { out.append(item) }
        }
        return out
    }

    /// "Bought Earlier": ticked before today, one row per name, leaving out what is on the list again.
    static func earlier(checked: [ListDetail.Checked], open: [ListLine], now: Date = Date()) -> [ListFinishedItem] {
        let onList = Set(open.map { $0.entry.title.lowercased() })
        var seen = Set<String>()
        var out: [ListFinishedItem] = []
        for entry in checked where !isToday(entry, now: now) {
            let key = entry.title.lowercased()
            if onList.contains(key) { continue }
            if seen.insert(key).inserted { out.append(ListFinishedItem(entry)) }
        }
        return out
    }
}

// MARK: - Adding

enum ListAdding {
    /// What one entry in the add field adds. Lines add one each; on a shopping list commas split too
    /// ("milk, eggs, bread"). On a to-do list a comma stays in its sentence.
    static func titles(_ text: String, shopping: Bool) -> [String] {
        var parts: [String] = text.components(separatedBy: .newlines)
        if shopping { parts = parts.flatMap { $0.components(separatedBy: ",") } }
        return parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// "Milk is already on the list", "Milk and Eggs are already on the list".
    static func already(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0] + " is already on the list"
        default:
            let head = names.dropLast().joined(separator: ", ")
            return head + " and " + names[names.count - 1] + " are already on the list"
        }
    }
}

// MARK: - Search, on the phone

/// One thing search found.
enum ListSearchHit: Identifiable {
    case todo(ListLine)
    case saved(SavedCard)
    case event(Item)
    case review(Item)

    var id: String {
        switch self {
        case .todo(let line): return "todo:" + line.id
        case .saved(let card): return "saved:" + card.itemId
        case .event(let item): return "event:" + item.id
        case .review(let item): return "review:" + item.id
        }
    }
}

/// The hits under one label of the results card.
struct ListSearchGroup: Identifiable {
    enum Kind: Equatable {
        /// One of your lists, by name.
        case list(String)
        /// A saved collection, by key.
        case saved(String)
        case calendar
        case review
    }

    var id: String
    var kind: Kind
    var title: String
    /// The list's colour, for the dot of its label.
    var color: String?
    var hits: [ListSearchHit]
}

enum ListSearch {
    static func words(_ query: String) -> [String] {
        query.lowercased().split(separator: " ").map(String.init)
    }

    /// Every word typed is somewhere in the title, person, list, note or link.
    static func matches(_ words: [String], in fields: [String?]) -> Bool {
        let hay = fields.compactMap { $0 }.joined(separator: " ").lowercased()
        return words.allSatisfy { hay.contains($0) }
    }

    /// Everything open that matches, under the list or collection it is on: your lists in the home's
    /// order, then the saved collections, then "Calendar" and "To Review".
    static func groups(_ all: ListsAll, home: ListsHome?, query: String) -> [ListSearchGroup] {
        let words = self.words(query)
        guard !words.isEmpty else { return [] }

        var listOrder: [String] = (home?.mine ?? []).map(\.name)
        var byList: [String: [ListSearchHit]] = [:]
        var listColor: [String: String] = [:]
        for line in all.entries {
            let entry = line.entry
            guard matches(words, in: [entry.title, entry.person?.label, line.list, entry.calendar, line.notes,
                                      line.url, line.fromLabel]) else { continue }
            let name = ListGroups.listName(line)
            if !listOrder.contains(name) { listOrder.append(name) }
            byList[name, default: []].append(.todo(line))
            if let color = entry.color { listColor[name] = color }
        }

        var savedOrder: [String] = (home?.saved ?? []).map(\.key)
        var bySaved: [String: [ListSearchHit]] = [:]
        var savedLabel: [String: String] = [:]
        for collection in home?.saved ?? [] { savedLabel[collection.key] = collection.label }
        for card in all.saved {
            guard matches(words, in: [card.title, card.who, card.person, card.collectionLabel, card.notes, card.url,
                                      card.quote, card.site]) else { continue }
            let key = card.collection ?? "saved"
            if !savedOrder.contains(key) { savedOrder.append(key) }
            bySaved[key, default: []].append(.saved(card))
            if savedLabel[key] == nil { savedLabel[key] = card.collectionLabel ?? "Saved" }
        }

        var out: [ListSearchGroup] = []
        for name in listOrder {
            guard let hits = byList[name], !hits.isEmpty else { continue }
            let known = home?.mine.first { $0.name == name }
            out.append(ListSearchGroup(id: "list:" + name, kind: .list(name), title: known?.displayName ?? name,
                                       color: known?.color ?? listColor[name], hits: hits))
        }
        for key in savedOrder {
            guard let hits = bySaved[key], !hits.isEmpty else { continue }
            out.append(ListSearchGroup(id: "saved:" + key, kind: .saved(key), title: savedLabel[key] ?? "Saved",
                                       color: nil, hits: hits))
        }
        let events = all.events.filter { matches(words, in: [$0.title, $0.person, $0.list, $0.location, $0.myNotes]) }
        if !events.isEmpty {
            out.append(ListSearchGroup(id: "calendar", kind: .calendar, title: "Calendar", color: nil,
                                       hits: events.map { ListSearchHit.event($0) }))
        }
        let review = all.review.filter { matches(words, in: [$0.title, $0.person, $0.list, $0.myNotes]) }
        if !review.isEmpty {
            out.append(ListSearchGroup(id: "review", kind: .review, title: "To Review", color: nil,
                                       hits: review.map { ListSearchHit.review($0) }))
        }
        return out
    }
}

// MARK: - Completed

/// The rows of the Completed page under one day or month label.
struct ListCompletedGroup: Identifiable {
    var id: String
    var title: String
    var detail: String?
    var items: [Item]
}

enum ListCompleted {
    /// Finished in Second Brain, newest first.
    static func finished(_ items: [Item]) -> [Item] {
        items.filter { $0.isDone && $0.isReminder }.sorted { when($0) > when($1) }
    }

    /// Deleted, in the app or in Reminders.
    static func removed(_ items: [Item]) -> [Item] {
        items.filter { $0.status == "cancelled" || $0.status == "deleted" }.sorted { when($0) > when($1) }
    }

    static func when(_ item: Item) -> Date {
        BrainDate.parse(item.completedAt) ?? BrainDate.parse(item.updatedAt) ?? BrainDate.parse(item.createdAt)
            ?? .distantPast
    }

    /// "Today", "Yesterday", the weekday within six days, then the month.
    static func groups(_ items: [Item], now: Date = Date()) -> [ListCompletedGroup] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        var order: [String] = []
        var byKey: [String: ListCompletedGroup] = [:]
        for item in finished(items) {
            let at = when(item)
            let away = cal.dateComponents([.day], from: cal.startOfDay(for: at), to: today).day ?? 0
            let key: String
            let title: String
            var detail: String?
            if at == .distantPast {
                key = "earlier"
                title = "Earlier"
            } else if away <= 0 {
                key = "day-0"
                title = "Today"
            } else if away == 1 {
                key = "day-1"
                title = "Yesterday"
            } else if away <= 6 {
                key = "day-\(away)"
                title = ListGroups.weekday(at)
                detail = BrainDate.shortDay(at, weekday: false)
            } else {
                let first = cal.date(from: cal.dateComponents([.year, .month], from: at)) ?? at
                key = "month-" + BrainDate.dayString(first)
                title = ListGroups.month(first, now: now)
            }
            if byKey[key] == nil {
                order.append(key)
                byKey[key] = ListCompletedGroup(id: key, title: title, detail: detail, items: [])
            }
            byKey[key]?.items.append(item)
        }
        return order.compactMap { byKey[$0] }
    }
}

// MARK: - Changes made with no signal

/// A tick, an un-tick or an add made on a list while the brain could not be reached.
struct ListQueuedChange: Codable, Hashable, Identifiable {
    enum Kind: String, Codable {
        case done
        case undone
        case add
    }

    var id: String
    var kind: Kind
    /// The list's name, as the brain knows it.
    var list: String
    var itemId: String?
    var appleId: String?
    /// The row's id on the list ("item:<id>" or "apple:<id>"); nil for an add.
    var lineId: String?
    var title: String
    var at: Date

    init(kind: Kind, list: String, itemId: String? = nil, appleId: String? = nil, lineId: String? = nil,
         title: String, at: Date = Date()) {
        self.id = UUID().uuidString
        self.kind = kind
        self.list = list
        self.itemId = itemId
        self.appleId = appleId
        self.lineId = lineId
        self.title = title
        self.at = at
    }
}

/// The changes waiting to be sent, kept in a file so they outlive the app. Sent in order as soon as
/// the brain answers again; the brain's answer wins, so a change it refuses is dropped.
@MainActor
enum ListQueue {
    private static var sending = false

    private static var file: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("lists", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("queue.json")
    }

    static func load() -> [ListQueuedChange] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([ListQueuedChange].self, from: data)) ?? []
    }

    private static func save(_ changes: [ListQueuedChange]) {
        guard let data = try? JSONEncoder().encode(changes) else { return }
        try? data.write(to: file, options: .atomic)
    }

    /// Adds a change and returns everything now waiting. A tick and its un-tick cancel each other.
    @discardableResult
    static func add(_ change: ListQueuedChange) -> [ListQueuedChange] {
        var all = load()
        if let lineId = change.lineId, change.kind != .add,
           let index = all.lastIndex(where: { $0.lineId == lineId && $0.kind != .add && $0.kind != change.kind }) {
            all.remove(at: index)
        } else {
            all.append(change)
        }
        save(all)
        return all
    }

    /// Takes one waiting add back out (it was removed before it was sent).
    @discardableResult
    static func remove(_ id: String) -> [ListQueuedChange] {
        var all = load()
        all.removeAll { $0.id == id }
        save(all)
        return all
    }

    /// Sends what is waiting, oldest first, and stops at the first one the brain cannot be reached
    /// for. Returns how many were sent.
    static func send(_ api: BrainAPI) async -> Int {
        guard !sending else { return 0 }
        var waiting = load()
        guard !waiting.isEmpty else { return 0 }
        sending = true
        defer { sending = false }
        var sent = 0
        while let change = waiting.first {
            do {
                try await apply(change, api: api)
            } catch BrainError.transport {
                break
            } catch {
                // Refused (already done, already gone, a duplicate): the brain's answer wins.
            }
            waiting.removeFirst()
            sent += 1
            // Keep whatever was queued while this one was on its way.
            let known = Set(waiting.map(\.id))
            let newer = load().filter { $0.id != change.id && !known.contains($0.id) }
            waiting += newer
            save(waiting)
        }
        return sent
    }

    private static func apply(_ change: ListQueuedChange, api: BrainAPI) async throws {
        switch change.kind {
        case .done, .undone:
            let on = change.kind == .done
            if let itemId = change.itemId {
                _ = try await api.setDone(itemId, on)
            } else if let appleId = change.appleId {
                try await api.appleDone(appleId, done: on)
            }
        case .add:
            // A duplicate found on sending merges quietly: no `force`.
            _ = try await api.addToList(change.list, title: change.title)
        }
    }
}
