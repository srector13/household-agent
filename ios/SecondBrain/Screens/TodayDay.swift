import Foundation
import SecondBrainKit
import UIKit

// What Today's rail shows, worked out from the brain's answer: which rows, in which order, with which
// word or time in the gutter. No views here.

// MARK: - Rows

/// What sits in the gutter in front of a row.
enum TodayGutter: Hashable {
    case none
    /// "4:00 PM".
    case time(String)
    /// "All day", "Anytime".
    case word(String)
    /// "Due now", on the first of the due rows.
    case dueNow(count: Int)

    var text: String? {
        switch self {
        case .none: return nil
        case .time(let text): return text
        case .word(let text): return text
        case .dueNow: return "Due now"
        }
    }

    /// How VoiceOver reads it.
    var spoken: String {
        switch self {
        case .none: return ""
        case .time(let text): return text
        case .word(let text): return text
        case .dueNow(let count): return "Due now, \(count) \(count == 1 ? "to-do" : "to-dos")"
        }
    }

    var isTime: Bool {
        if case .time = self { return true }
        return false
    }

    var isHeading: Bool {
        if case .dueNow = self { return true }
        return false
    }
}

/// The two places rows wait behind a fold row.
enum TodayFold: String, Hashable {
    /// What is behind you, from six.
    case earlier
    /// The older and later "Due now" rows of a long list.
    case due
}

/// One row of the rail.
enum TodayRow: Hashable {
    /// The day's all-day events, as chips.
    case allDay
    case fold(TodayFold, title: String, spoken: String, open: Bool)
    /// Already behind you: an ended event or a ticked to-do, on one line.
    case behind(TimelineEntry, TodayGutter)
    case now
    case todo(TimelineEntry, TodayGutter)
    case event(TimelineEntry, TodayGutter)
    /// "The rest of today is yours", "Nothing Planned".
    case quiet(String)
}

/// A row and what the spine does beside it.
struct TodayRailRow: Identifiable, Hashable {
    var row: TodayRow
    /// The spine runs from the row above into this row's mark.
    var spineAbove: Bool
    /// The spine runs on from this row's mark to the row below.
    var spineBelow: Bool

    var id: String {
        switch row {
        case .allDay: return "all-day"
        case .fold(let fold, _, _, _): return "fold-" + fold.rawValue
        case .behind(let entry, _): return "entry-" + entry.id
        case .now: return "now"
        case .todo(let entry, _): return "entry-" + entry.id
        case .event(let entry, _): return "entry-" + entry.id
        case .quiet: return "quiet"
        }
    }

    /// Whether the row has something on the line (a ring, a capsule, the now dot, a fold's chevron).
    var hasMark: Bool {
        switch row {
        case .allDay, .quiet: return false
        case .fold, .behind, .now, .todo, .event: return true
        }
    }
}

// MARK: - The day

/// Builds the rows of one day.
enum TodayDay {
    struct Input {
        var entries: [TimelineEntry]
        var hasAllDay: Bool
        var isToday: Bool
        var now: Date
        /// Folds the person has opened today.
        var open: Set<TodayFold>
    }

    static func rows(_ input: Input) -> [TodayRailRow] {
        var rows: [TodayRow] = []
        if input.hasAllDay { rows.append(.allDay) }
        if input.isToday {
            rows += todayRows(input)
        } else {
            rows += otherDayRows(input)
        }
        return withSpine(rows)
    }

    // MARK: Today

    /// Before the now line: what is behind you on one line each, and anything in progress at full size.
    /// After it: the due rows under "Due now", then the rest of the day.
    private static func todayRows(_ input: Input) -> [TodayRow] {
        let entries = input.entries
        // The now line sits before the first entry at or after now that is not an ended event.
        let split = entries.firstIndex { entry in
            (entry.atDate ?? Date.distantFuture) >= input.now && !entry.isPastEvent
        } ?? entries.count
        let before = Array(entries[..<split])
        let after = Array(entries[split...])

        var rows: [TodayRow] = []
        rows += behindRows(before, open: input.open.contains(.earlier))
        rows.append(.now)

        let due = after.filter { $0.carried && !$0.isEvent }
        let ahead = after.filter { !($0.carried && !$0.isEvent) }
        rows += dueRows(due, open: input.open.contains(.due))

        var lastLabel: String?
        for entry in ahead {
            let label = timeText(entry)
            let gutter: TodayGutter = (label != nil && label != lastLabel) ? .time(label ?? "") : .none
            lastLabel = label
            rows.append(entry.isEvent ? .event(entry, gutter) : .todo(entry, gutter))
        }

        let inProgress = before.contains { $0.isEvent && !$0.past }
        if after.isEmpty && !inProgress {
            rows.append(.quiet("The rest of today is yours"))
        }
        return rows
    }

    /// An ended event, or a to-do the brain has as ticked: one line.
    private static func isBehind(_ entry: TimelineEntry) -> Bool {
        entry.isEvent ? entry.past : entry.done
    }

    private static func behindRows(_ before: [TimelineEntry], open: Bool) -> [TodayRow] {
        let behind = before.indices.filter { isBehind(before[$0]) }
        // From six, the most recent three show and the rest wait behind "Show Earlier".
        let folds = behind.count >= 6
        let hiddenCount = folds ? behind.count - 3 : 0
        let hidden = Set(folds && !open ? Array(behind.prefix(hiddenCount)) : [])

        var rows: [TodayRow] = []
        if folds {
            rows.append(.fold(.earlier, title: open ? "Show Less" : "Show Earlier",
                              spoken: open ? "Show less" : "Show earlier, \(hiddenCount) more", open: open))
        }
        var lastLabel: String?
        for (index, entry) in before.enumerated() where !hidden.contains(index) {
            let label = timeText(entry)
            let gutter: TodayGutter = (label != nil && label != lastLabel) ? .time(label ?? "") : .none
            lastLabel = label
            if isBehind(entry) {
                rows.append(.behind(entry, gutter))
            } else if entry.isEvent {
                rows.append(.event(entry, gutter))
            } else {
                rows.append(.todo(entry, gutter))
            }
        }
        return rows
    }

    /// The rows the brain marks `carried`, in its order. The ones it marks `faded` (overdue for days and
    /// tied to someone else) wait behind a fold, and so does everything after the eighth when more than
    /// ten remain. The fold is drawn only when it hides three or more.
    private static func dueRows(_ due: [TimelineEntry], open: Bool) -> [TodayRow] {
        guard !due.isEmpty else { return [] }
        var hidden = Set(due.filter { $0.faded }.map { $0.id })
        let keepers = due.filter { !$0.faded }
        if keepers.count > 10 {
            for entry in keepers.dropFirst(8) { hidden.insert(entry.id) }
        }
        let folds = hidden.count >= 3
        let shown = (folds && !open) ? due.filter { !hidden.contains($0.id) } : due

        var rows: [TodayRow] = []
        for (index, entry) in shown.enumerated() {
            rows.append(.todo(entry, index == 0 ? .dueNow(count: due.count) : .none))
        }
        if folds {
            rows.append(.fold(.due, title: open ? "Show Less" : "Show All \(due.count)",
                              spoken: open ? "Show less" : "Show \(hidden.count) more due now", open: open))
        }
        return rows
    }

    // MARK: Another day

    /// No now line and no one-line rows: every event at full size, and the to-dos with no time last,
    /// where the brain puts them, under "Anytime".
    private static func otherDayRows(_ input: Input) -> [TodayRow] {
        if input.entries.isEmpty {
            return input.hasAllDay ? [] : [.quiet("Nothing Planned")]
        }
        var rows: [TodayRow] = []
        var lastLabel: String?
        var lastWasAnytime = false
        for entry in input.entries {
            if !entry.isEvent && entry.dueTime == nil {
                rows.append(.todo(entry, lastWasAnytime ? .none : .word("Anytime")))
                lastWasAnytime = true
                lastLabel = nil
                continue
            }
            let label = timeText(entry)
            let gutter: TodayGutter = (label != nil && label != lastLabel) ? .time(label ?? "") : .none
            lastLabel = label
            lastWasAnytime = false
            rows.append(entry.isEvent ? .event(entry, gutter) : .todo(entry, gutter))
        }
        return rows
    }

    // MARK: Pieces

    /// "4:00 PM": an event's start, a to-do's time, or when a ticked to-do was ticked.
    static func timeText(_ entry: TimelineEntry) -> String? {
        if entry.isEvent { return (entry.startDate ?? entry.atDate).map { BrainDate.time($0) } }
        if entry.done { return entry.atDate.map { BrainDate.time($0) } }
        guard entry.dueTime != nil else { return nil }
        return entry.atDate.map { BrainDate.time($0) }
    }

    /// The spine runs from the first mark on the line to the last one.
    private static func withSpine(_ rows: [TodayRow]) -> [TodayRailRow] {
        var out = rows.map { TodayRailRow(row: $0, spineAbove: false, spineBelow: false) }
        let marked = out.indices.filter { out[$0].hasMark }
        guard let first = marked.first, let last = marked.last, first < last else { return out }
        for index in first...last {
            out[index].spineAbove = index > first
            out[index].spineBelow = index < last
        }
        return out
    }
}

// MARK: - Words

enum TodayWords {
    /// The line under a to-do on the rail, in the one order: status · when · list · who. The rail leaves
    /// out what its place already says: a to-do on time has no date, and one from a person has no list.
    static func meta(_ entry: TimelineEntry, done: Bool, now: Date) -> [MetaPart] {
        var overdue = false
        var when: String?
        if entry.late, !done, let due = BrainDate.day(entry.due) {
            let cal = Calendar.current
            if cal.isDate(due, inSameDayAs: now) {
                // Late on its own day: grey words, and the ring is red.
                when = "Earlier today"
            } else if due < cal.startOfDay(for: now) {
                overdue = true
                when = DayWords.day(due, now: now)
            }
        }
        let standing: MetaPart.Standing
        switch entry.category {
        case "promise": standing = .promise
        case "waiting": standing = .waiting
        default: standing = .none
        }
        let person = entry.person
        let list: String? = person == nil ? entry.calendar : nil
        return MetaPart.parts(overdue: overdue, standing: standing, when: when, list: list,
                              who: person?.label, photo: person?.photo)
    }

    /// "until 5:00 PM" and the place; the calendar's name when there is no place. The start is in the
    /// gutter, so it is not said twice.
    static func eventDetail(_ entry: TimelineEntry) -> [String] {
        var parts: [String] = []
        if let start = entry.startDate, let end = entry.endDate, end > start {
            parts.append("until " + BrainDate.time(end))
        }
        if let place = entry.location?.trimmingCharacters(in: .whitespacesAndNewlines), !place.isEmpty {
            parts.append(place)
        } else if let calendar = entry.calendar, !calendar.isEmpty {
            parts.append(calendar)
        }
        return parts
    }

    /// "Piano lesson, 4:00 PM to 5:00 PM, Ms. Lee’s".
    static func eventSpoken(_ entry: TimelineEntry) -> String {
        var parts: [String] = [entry.originEventId != nil ? entry.title + ", from a message" : entry.title]
        if let start = entry.startDate {
            if let end = entry.endDate, end > start {
                parts.append(BrainDate.time(start) + " to " + BrainDate.time(end))
            } else {
                parts.append(BrainDate.time(start))
            }
        }
        if let place = entry.location?.trimmingCharacters(in: .whitespacesAndNewlines), !place.isEmpty {
            parts.append(place)
        } else if let calendar = entry.calendar, !calendar.isEmpty {
            parts.append(calendar)
        }
        if let also = entry.alsoOnText { parts.append(also) }
        if let weather = entry.weather, !entry.past { parts.append(weather) }
        return parts.joined(separator: ", ")
    }

    /// How tall an event's card is at least: 60 pt up to an hour, 8 pt more for each further half
    /// hour, 100 pt at most. Its text can always make it taller.
    static func eventHeight(_ entry: TimelineEntry) -> CGFloat {
        guard let start = entry.startDate, let end = entry.endDate, end > start else { return 60 }
        let minutes = end.timeIntervalSince(start) / 60
        let extraHalfHours = max(0, ((minutes - 60) / 30).rounded(.up))
        return min(60 + 8 * CGFloat(extraHalfHours), 100)
    }

    /// The glyph for an event's weather heads-up, a sentence from the brain ("70% rain at 11 PM").
    static func weatherSymbol(_ words: String) -> String {
        let lower = words.lowercased()
        if lower.contains("snow") { return "cloud.snow" }
        if lower.contains("rain") || lower.contains("storm") || lower.contains("shower") { return "cloud.rain" }
        return "thermometer.medium"
    }

    /// The page's title on another day: the longest of "Tomorrow" / "Wed, Dec 30" / "Dec 30" that
    /// fits beside the three round buttons. Never the year, and never left for the system to cut.
    static func title(day: String?, now: Date, pageWidth: CGFloat) -> String {
        guard let day, let date = BrainDate.day(day) else { return "Today" }
        let titles = BrainDate.dayTitles(date, now: now)
        guard pageWidth > 0 else { return titles.first ?? "Today" }
        // Page margin, title, 8 pt, three 44 pt circles 12 pt apart, page margin.
        let room = pageWidth - Space.l - Space.s - (3 * Size.hit + 2 * Space.m) - Space.l
        for title in titles where titleWidth(title) <= room { return title }
        return titles.last ?? "Today"
    }

    private static func titleWidth(_ text: String) -> CGFloat {
        let font = UIFont.systemFont(ofSize: 34, weight: .bold)
        let size = (text as NSString).size(withAttributes: [NSAttributedString.Key.font: font])
        return size.width.rounded(.up)
    }

    /// The seven days of the week that holds `day`, for the strip while that day loads: no dots yet.
    /// The week starts on the weekday the last known week started on.
    static func week(containing day: String, like known: [WeekDay]) -> [WeekDay] {
        let cal = Calendar.current
        guard let date = BrainDate.day(day) else { return [] }
        var firstWeekday = cal.firstWeekday
        if let start = known.first?.day { firstWeekday = cal.component(.weekday, from: start) }
        let weekday = cal.component(.weekday, from: date)
        let back = (weekday - firstWeekday + 7) % 7
        guard let start = cal.date(byAdding: .day, value: -back, to: date) else { return [] }
        var out: [WeekDay] = []
        for offset in 0..<7 {
            if let next = cal.date(byAdding: .day, value: offset, to: start) {
                out.append(WeekDay(date: BrainDate.dayString(next), count: 0))
            }
        }
        return out
    }
}

// MARK: - Folds, remembered until midnight

/// A fold that was opened stays open for the rest of the day.
enum TodayFolds {
    private static func key(_ fold: TodayFold) -> String { "today.fold." + fold.rawValue }

    static func open(on day: String) -> Set<TodayFold> {
        var out: Set<TodayFold> = []
        for fold in [TodayFold.earlier, TodayFold.due] where UserDefaults.standard.string(forKey: key(fold)) == day {
            out.insert(fold)
        }
        return out
    }

    static func set(_ fold: TodayFold, open: Bool, on day: String) {
        if open {
            UserDefaults.standard.set(day, forKey: key(fold))
        } else {
            UserDefaults.standard.removeObject(forKey: key(fold))
        }
    }
}

// MARK: - Ticks held on the page

/// The page's own record of what was ticked on this visit. While it holds a snapshot the page draws
/// that snapshot with these ticks over it, so a ticked row stays where it is and no reload (yours or
/// your spouse's) moves anything; when it lets go, the brain's newer answer takes its place in one step.
struct TodayHold: Equatable {
    /// The day the snapshot is of ("today" or "YYYY-MM-DD").
    var key: String?
    var snapshot: Timeline?
    /// Done or not, by `TodoRef.id`.
    var done: [String: Bool] = [:]

    var isHolding: Bool { snapshot != nil || !done.isEmpty }

    func isDone(_ entry: TimelineEntry) -> Bool {
        guard !done.isEmpty else { return entry.done }
        return done[TodoRef(entry).id] ?? entry.done
    }
}
