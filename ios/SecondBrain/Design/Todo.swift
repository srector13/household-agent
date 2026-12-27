import SecondBrainKit
import SwiftUI

// MARK: - Dates in words

/// A day in the words every row and sheet uses: Today, Tomorrow, Yesterday, the weekday within six
/// days, otherwise "Thu, Dec 24". A time follows a comma.
enum DayWords {
    static func day(_ date: Date, now: Date = Date()) -> String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: date)).day ?? 0
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        case -6...6: return weekday(date, short: false)
        default: return BrainDate.shortDay(date)
        }
    }

    /// "Tomorrow, 3:00 PM" from the brain's "YYYY-MM-DD" and "HH:MM"; nil with no day.
    static func due(_ day: String?, _ time: String?, now: Date = Date()) -> String? {
        guard let date = BrainDate.day(day) else { return nil }
        let words = self.day(date, now: now)
        guard let time, !time.isEmpty, let clock = BrainDate.clock(time) else { return words }
        return words + ", " + clock
    }

    /// "Monday", or "Mon".
    static func weekday(_ date: Date, short: Bool) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = short ? "EEE" : "EEEE"
        return f.string(from: date)
    }
}

// MARK: - A to-do, as its row knows it

/// Enough of a to-do to open its sheet at once, and to tick, move and delete it. Second Brain's own
/// have an `itemId`. One that lives only in Apple Reminders has an `appleId` and can only be ticked
/// and moved: the Mac agent cannot rename or delete it.
struct TodoRef: Identifiable, Hashable {
    var itemId: String?
    var appleId: String?
    var title: String
    /// The brain's short form of the title (21 characters at most).
    var short: String?
    var done: Bool
    /// Past its day, or past its time today.
    var late: Bool
    var standing: MetaPart.Standing
    /// A saved thing (a place to try, a gift idea): no ring, no date, no pair.
    var saved: Bool
    /// Still waiting for review, or cancelled: shown, but nothing can be done to it here.
    var readOnly: Bool
    /// "YYYY-MM-DD".
    var due: String?
    /// "HH:MM".
    var dueTime: String?
    var list: String?
    /// The list's colour ("#FF9500").
    var color: String?
    var person: String?
    /// The key of the person's page; nil when the row only knows a name.
    var personKey: String?
    var personPhoto: String?
    /// The message, mail or call it was made from.
    var originEventId: String?
    /// Second Brain made it from a message (the sparkle).
    var fromMessage: Bool
    var url: String?
    /// On a shopping list (`list`): where it is now, and the aisles it can go to.
    var aisle: String?
    var aisles: [String]

    init(itemId: String? = nil, appleId: String? = nil, title: String, short: String? = nil, done: Bool = false,
         late: Bool = false, standing: MetaPart.Standing = .none, saved: Bool = false, readOnly: Bool = false,
         due: String? = nil, dueTime: String? = nil, list: String? = nil, color: String? = nil,
         person: String? = nil, personKey: String? = nil, personPhoto: String? = nil,
         originEventId: String? = nil, fromMessage: Bool = false, url: String? = nil, aisle: String? = nil,
         aisles: [String] = []) {
        self.itemId = itemId
        self.appleId = appleId
        self.title = title
        self.short = short
        self.done = done
        self.late = late
        self.standing = standing
        self.saved = saved
        self.readOnly = readOnly
        self.due = due
        self.dueTime = dueTime
        self.list = list
        self.color = color
        self.person = person
        self.personKey = personKey
        self.personPhoto = personPhoto
        self.originEventId = originEventId
        self.fromMessage = fromMessage
        self.url = url
        self.aisle = aisle
        self.aisles = aisles
    }

    /// A to-do on Today's rail or on a person's page.
    init(_ entry: TimelineEntry) {
        self.init(itemId: entry.itemId, appleId: entry.appleId, title: entry.title, short: entry.shortTitle,
                  done: entry.done, late: entry.late, standing: Self.standing(of: entry.category), due: entry.due,
                  dueTime: entry.dueTime, list: entry.calendar, color: entry.color, person: entry.person?.label,
                  personKey: entry.person?.key, personPhoto: entry.person?.photo,
                  originEventId: entry.originEventId, fromMessage: entry.originEventId != nil)
    }

    /// A to-do on a list. Pass the list's `aisles` on a shopping list, so it can be moved between them.
    init(_ line: ListLine, aisles: [String] = []) {
        self.init(line.entry)
        if let list = line.list { self.list = list }
        fromMessage = line.fromLabel != nil
        url = line.url
        aisle = line.aisle
        self.aisles = aisles
    }

    /// Anything Second Brain made that is not an event, from the whole item.
    init(_ item: Item) {
        let open = item.isOpen && item.status != "proposed"
        var late = false
        if open, let day = BrainDate.day(item.due) {
            late = Calendar.current.startOfDay(for: day) < Calendar.current.startOfDay(for: Date())
        }
        self.init(itemId: item.appleId == nil ? item.id : nil, appleId: item.appleId, title: item.title,
                  short: item.shortTitle, done: item.isDone, late: late, standing: Self.standing(of: item.category),
                  saved: item.collection != nil, readOnly: !open && !item.isDone, due: item.due,
                  dueTime: item.dueTime, list: item.collection != nil ? item.collectionLabel : item.list,
                  person: item.person, originEventId: item.originEventId,
                  fromMessage: item.originEventId != nil, url: item.url)
    }

    var id: String {
        if let itemId { return "item:" + itemId }
        if let appleId { return "apple:" + appleId }
        return "todo:" + title
    }

    /// Second Brain's own: it can be edited, broken down, focused on and deleted.
    var isOwn: Bool { itemId != nil }

    var isGrocery: Bool { !aisles.isEmpty && list != nil }

    private static func standing(of category: String?) -> MetaPart.Standing {
        switch category {
        case "promise": return .promise
        case "waiting": return .waiting
        default: return .none
        }
    }

    /// "Overdue" means a day has passed. Late on its own day is "Earlier today": grey words, red ring.
    private func dueIsToday(_ now: Date) -> Bool {
        guard let day = BrainDate.day(due) else { return false }
        return Calendar.current.isDate(day, inSameDayAs: now)
    }

    /// When it is due, in words: "Tomorrow, 3:00 PM"; nil with no date.
    func dueWords(now: Date = Date()) -> String? {
        if late, !done, dueIsToday(now) { return "Earlier today" }
        return DayWords.due(due, dueTime, now: now)
    }

    /// The line under its title, in the one order: status · when · list · who.
    func meta(now: Date = Date()) -> [MetaPart] {
        MetaPart.parts(overdue: late && !done && due != nil && !dueIsToday(now), standing: standing,
                       when: dueWords(now: now), list: list, who: person, photo: personPhoto)
    }

    func ringColor(done: Bool) -> Color {
        CheckRing.color(late: late && !done, promise: standing == .promise, waiting: standing == .waiting,
                        saved: saved, list: Color(hex: color))
    }
}

// MARK: - An event, as its row knows it

/// Everything the event sheet shows is already on the row that opens it.
struct EventRef: Identifiable, Hashable {
    var id: String
    var title: String
    var start: Date?
    var end: Date?
    var allDay: Bool
    var location: String?
    var calendar: String?
    /// The calendar's colour ("#FF9500").
    var color: String?
    /// A heads-up for an outdoor event: "70% rain at 11 PM".
    var weather: String?
    /// "Also on Family": its twin on a shared calendar was left out.
    var alsoOn: String?
    /// The message it was made from.
    var originEventId: String?
    /// Second Brain's own event, which can be edited.
    var itemId: String?

    init(id: String, title: String, start: Date? = nil, end: Date? = nil, allDay: Bool = false,
         location: String? = nil, calendar: String? = nil, color: String? = nil, weather: String? = nil,
         alsoOn: String? = nil, originEventId: String? = nil, itemId: String? = nil) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.allDay = allDay
        self.location = location
        self.calendar = calendar
        self.color = color
        self.weather = weather
        self.alsoOn = alsoOn
        self.originEventId = originEventId
        self.itemId = itemId
    }

    /// An event or an all-day chip on Today.
    init(_ entry: TimelineEntry) {
        self.init(id: entry.id, title: entry.title, start: entry.startDate ?? entry.atDate, end: entry.endDate,
                  allDay: entry.allDay, location: entry.location, calendar: entry.calendar, color: entry.color,
                  weather: entry.weather, alsoOn: entry.alsoOnText, originEventId: entry.originEventId,
                  itemId: entry.itemId)
    }

    /// One of Second Brain's own events, from the whole item.
    init(_ item: Item) {
        self.init(id: "item:" + item.id, title: item.title, start: BrainDate.parse(item.start),
                  end: BrainDate.parse(item.end), allDay: item.allDay, location: item.location,
                  calendar: item.list, originEventId: item.originEventId, itemId: item.id)
    }

    /// An event under "Coming Up" on a person's page.
    init(_ coming: PersonDetail.ComingUp) {
        // An older brain sends no `all_day`; a bare day then means the whole day.
        let wholeDay = coming.allDay ?? ((coming.on?.count ?? 0) <= 10)
        self.init(id: coming.id, title: coming.title, start: BrainDate.parse(coming.on), allDay: wholeDay,
                  color: coming.color, itemId: coming.itemId)
    }

    var fromMessage: Bool { originEventId != nil }

    var tint: Color { Color(hex: color) ?? Color(uiColor: .systemGray) }

    /// "Today, 11:00 PM – 11:45 PM", "Today · All day".
    func when(now: Date = Date()) -> String {
        guard let start else { return allDay ? "All day" : "" }
        let day = DayWords.day(start, now: now)
        if allDay { return day + " · All day" }
        let from = BrainDate.time(start)
        guard let end, end > start else { return day + ", " + from }
        return day + ", " + from + " – " + BrainDate.time(end)
    }

    /// The place to look up in Maps; nil when the "place" is a call or a link.
    var mapQuery: String? {
        guard let place = location?.trimmingCharacters(in: .whitespacesAndNewlines), !place.isEmpty else { return nil }
        let lower = place.lowercased()
        if lower.contains("://") || lower.hasPrefix("www.") || lower.hasPrefix("tel:") { return nil }
        // A bare link ("zoom.us/j/123") has a dot and a slash and no spaces.
        if !lower.contains(" "), lower.contains("."), lower.contains("/") { return nil }
        let words = lower.split { !$0.isLetter }.map(String.init)
        if !words.isEmpty, words.allSatisfy({ Self.virtualWords.contains($0) }) { return nil }
        return place
    }

    /// "FaceTime", "Zoom", "Google Meet", "Phone call": somewhere no map can find.
    private static let virtualWords: Set<String> = [
        "facetime", "zoom", "teams", "meet", "webex", "phone", "skype", "google", "microsoft", "call", "video",
        "audio", "meeting", "online", "virtual",
    ]
}

// MARK: - What a page has open

/// The sheet a page has open over it. One per page: keep `@State private var sheet: BrainSheet?`,
/// add `.brainSheets($sheet)` once, and set it from a row.
enum BrainSheet: Identifiable, Hashable {
    /// The to-do sheet. `breakDown` starts Break It Down as it opens.
    case todo(TodoRef, breakDown: Bool = false)
    /// The Move list on its own: a swipe to Later, or "Move All" with a title such as "2 Overdue".
    case move([TodoRef], title: String? = nil)
    case event(EventRef)
    /// The Edit form of one of Second Brain's own.
    case edit(itemId: String)
    /// The aisles of a shopping list, for one grocery.
    case aisle(TodoRef)

    var id: String {
        switch self {
        case .todo(let todo, _): return "todo:" + todo.id
        case .move(let todos, _): return "move:" + todos.map(\.id).joined(separator: ",")
        case .event(let event): return "event:" + event.id
        case .edit(let itemId): return "edit:" + itemId
        case .aisle(let todo): return "aisle:" + todo.id
        }
    }
}

// MARK: - Ticking, moving, deleting

/// Where a to-do is moved to.
struct MoveTarget: Hashable {
    /// "YYYY-MM-DD"; nil removes the date.
    var due: String?
    /// "HH:MM"; nil for no time.
    var dueTime: String?
    /// The brain's preset this is ("later", "tonight", "tomorrow", "nextweek"). Second Brain's own
    /// to-dos are moved by it, so their history says which.
    var preset: String?

    init(due: String?, dueTime: String? = nil, preset: String? = nil) {
        self.due = due
        self.dueTime = dueTime
        self.preset = preset
    }

    static let noDate = MoveTarget(due: nil)

    /// What the toast says: "Moved to Tomorrow", "Moved to 5:30 PM", "Moved to Someday".
    func toast(now: Date = Date()) -> String {
        guard let day = BrainDate.day(due) else { return "Moved to Someday" }
        let words = DayWords.day(day, now: now)
        if words == "Today", let dueTime, let clock = BrainDate.clock(dueTime) { return "Moved to " + clock }
        return "Moved to " + words
    }
}

/// Ticking, moving and deleting a to-do of either kind, each with its toast and Undo. Rows, swipes,
/// menus and sheets all go through here, so they say and undo the same things.
@MainActor
enum TodoWork {
    /// - Parameter toast: false on a list page, where the ticked row stays put and is its own undo.
    @discardableResult
    static func setDone(_ todo: TodoRef, _ on: Bool, app: AppModel, toast: Bool = true) async -> Bool {
        guard let api = app.api else { return false }
        do {
            if let id = todo.itemId {
                let reply = try await api.setDone(id, on)
                // A repeating to-do stays open and comes back on its next date.
                if on, reply.status == "active", let next = BrainDate.day(reply.due) {
                    app.show("Next: " + BrainDate.shortDay(next), undo: { await restore([todo], app: app) })
                } else if on, toast {
                    app.show("Done", undo: { _ = await setDone(todo, false, app: app, toast: false) })
                }
            } else if let apple = todo.appleId {
                try await api.appleDone(apple, done: on)
                if on, toast {
                    app.show("Done", undo: { _ = await setDone(todo, false, app: app, toast: false) })
                }
            } else {
                return false
            }
            app.changed()
            return true
        } catch {
            app.show(error.localizedDescription, error: true)
            return false
        }
    }

    /// Moves each of `todos`; one toast, and its Undo puts every one back where it was.
    @discardableResult
    static func move(_ todos: [TodoRef], to target: MoveTarget, app: AppModel) async -> Bool {
        guard let api = app.api, !todos.isEmpty else { return false }
        var moved: [TodoRef] = []
        do {
            for todo in todos {
                if let id = todo.itemId {
                    if let key = target.preset {
                        try await api.snooze(id, key: key)
                    } else {
                        try await api.reschedule(id, due: target.due, dueTime: target.dueTime)
                    }
                } else if let apple = todo.appleId {
                    try await api.appleMove(apple, due: target.due, dueTime: target.dueTime)
                } else {
                    continue
                }
                moved.append(todo)
            }
        } catch {
            app.show(error.localizedDescription, error: true)
            if !moved.isEmpty { app.changed() }
            return false
        }
        guard !moved.isEmpty else { return false }
        let back = moved
        app.show(target.toast(), undo: { await restore(back, app: app) })
        app.changed()
        return true
    }

    /// Only Second Brain's own can be deleted.
    @discardableResult
    static func delete(_ todo: TodoRef, app: AppModel) async -> Bool {
        guard let id = todo.itemId else { return false }
        return await app.run("Deleted", undo: { await app.run { try await $0.restore(id) } }) {
            try await $0.delete(id)
        }
    }

    /// A grocery goes to another aisle, and to that aisle from then on.
    @discardableResult
    static func setAisle(_ todo: TodoRef, _ aisle: String, app: AppModel) async -> Bool {
        guard let list = todo.list else { return false }
        let title = todo.title
        var undo: (@MainActor () async -> Void)?
        if let before = todo.aisle, before != aisle {
            undo = { await app.run { _ = try await $0.setAisle(list, title: title, aisle: before) } }
        }
        return await app.run("Moved to " + aisle, undo: undo) {
            _ = try await $0.setAisle(list, title: title, aisle: aisle)
        }
    }

    /// Opens Focus on one of Second Brain's own. From a sheet, close the sheet first: Focus covers
    /// the whole screen and cannot come up while another sheet is going away.
    static func focus(_ todo: TodoRef, app: AppModel, afterSheet: Bool = false) {
        guard let id = todo.itemId else { return }
        guard afterSheet else { app.focusItem = id; return }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            app.focusItem = id
        }
    }

    /// Puts each back on the day and time it had, after an Undo.
    private static func restore(_ todos: [TodoRef], app: AppModel) async {
        await app.run {
            for todo in todos {
                if let id = todo.itemId {
                    try await $0.reschedule(id, due: todo.due, dueTime: todo.dueTime)
                } else if let apple = todo.appleId {
                    try await $0.appleMove(apple, due: todo.due, dueTime: todo.dueTime)
                }
            }
        }
    }
}

/// Where an event's rows lead.
@MainActor
enum EventWork {
    /// The message something was made from, pushed on the tab in front.
    static func showMessage(_ eventId: String, app: AppModel) {
        app.navigate(.event(eventId), in: app.tab)
    }

    /// A person's page: pushed on the tab in front on iPhone, shown on People on iPad.
    static func showPerson(_ key: String, app: AppModel) {
        if app.wide {
            app.tab = .people
            app.navigate(.person(key), in: .people)
        } else {
            app.navigate(.person(key), in: app.tab)
        }
    }

    /// The phone's Calendar app at the event's time. It opens the app, not the event: the phone in
    /// hand may not carry the same calendars.
    static func calendarURL(_ event: EventRef) -> URL? {
        let at = event.start ?? Date()
        return URL(string: "calshow:\(Int(at.timeIntervalSinceReferenceDate))")
    }

    static func mapsURL(_ query: String) -> URL? {
        var parts = URLComponents(string: "https://maps.apple.com/")
        parts?.queryItems = [URLQueryItem(name: "q", value: query)]
        return parts?.url
    }
}
