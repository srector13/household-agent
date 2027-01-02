import SecondBrainKit
import SwiftUI

// The top of Today: the date, the day's name, the weather in one line, and what is next.

/// What the bright panel says.
enum TodayNext: Equatable {
    /// An event that has started and not ended.
    case now(TimelineEntry)
    /// The next event or timed to-do today.
    case next(TimelineEntry)
    /// Another day: the first thing on it with a time.
    case first(TimelineEntry)
    /// Today, with nothing timed left.
    case free(done: Int)

    static func of(_ t: Timeline, now: Date) -> TodayNext? {
        let timed = t.entries.filter { entry in
            if entry.isEvent { return !entry.allDay }
            return !entry.done && entry.dueTime != nil && !entry.carried
        }
        guard t.date == t.today else { return timed.first.map { .first($0) } }
        if let on = timed.first(where: { $0.isEvent && !$0.past && (start(of: $0) ?? .distantFuture) <= now }) {
            return .now(on)
        }
        if let next = timed.first(where: { (start(of: $0) ?? .distantPast) > now }) { return .next(next) }
        return .free(done: t.entries.filter { !$0.isEvent && $0.done }.count)
    }

    static func start(of entry: TimelineEntry) -> Date? {
        entry.isEvent ? (entry.startDate ?? entry.atDate) : entry.atDate
    }

    var entry: TimelineEntry? {
        switch self {
        case .now(let entry), .next(let entry), .first(let entry): return entry
        case .free: return nil
        }
    }

    /// "Next · in 1 h 14 min", "Now · until 5:00 PM", "First · 3:30 PM", "Nothing else today".
    func label(now: Date) -> String {
        switch self {
        case .now(let entry):
            if let end = entry.endDate { return "Now · until " + BrainDate.time(end) }
            return "Now"
        case .next(let entry):
            guard let start = Self.start(of: entry) else { return "Next" }
            return "Next · " + Self.away(start.timeIntervalSince(now))
        case .first(let entry):
            guard let start = Self.start(of: entry) else { return "First" }
            return "First · " + BrainDate.time(start)
        case .free:
            return "Nothing else today"
        }
    }

    var title: String {
        switch self {
        case .now(let entry), .next(let entry), .first(let entry): return entry.title
        case .free: return "The rest of today is yours"
        }
    }

    /// "4:00 – 5:00 PM · Ms. Lee’s"; a to-do's time and list; "6 done" when the day is clear.
    var detail: String? {
        switch self {
        case .free(let done):
            return done > 0 ? "\(done) done" : nil
        case .now(let entry), .next(let entry), .first(let entry):
            var parts: [String] = []
            if entry.isEvent {
                if let start = entry.startDate ?? entry.atDate { parts.append(Self.range(start, entry.endDate)) }
                if let place = entry.location?.trimmingCharacters(in: .whitespacesAndNewlines), !place.isEmpty {
                    parts.append(place)
                } else if let calendar = entry.calendar, !calendar.isEmpty {
                    parts.append(calendar)
                }
            } else {
                if let at = entry.atDate { parts.append(BrainDate.time(at)) }
                if let list = entry.calendar, !list.isEmpty { parts.append(list) }
            }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
    }

    /// What the bar says once the hero has scrolled away: "Next: Piano lesson, 4:00 PM".
    var caption: String? {
        guard let entry, let start = Self.start(of: entry) else { return nil }
        let word: String
        switch self {
        case .now: word = "Now"
        case .next: word = "Next"
        case .first: word = "First"
        case .free: return nil
        }
        return word + ": " + (entry.shortTitle ?? entry.title) + ", " + BrainDate.time(start)
    }

    /// "in 14 min", "in 1 h 14 min", "in 2 h", "now".
    static func away(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded(.up))
        if minutes <= 0 { return "now" }
        if minutes < 60 { return "in \(minutes) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "in \(hours) h" : "in \(hours) h \(rest) min"
    }

    /// "4:00 – 5:00 PM", "11:30 AM – 12:30 PM", "4:00 PM".
    static func range(_ start: Date, _ end: Date?) -> String {
        let from = BrainDate.time(start)
        guard let end, end > start else { return from }
        let to = BrainDate.time(end)
        if from.suffix(2) == to.suffix(2) { return String(from.dropLast(3)) + " – " + to }
        return from + " – " + to
    }
}

/// The date in small capitals, the day's name at 48 pt, and today's weather in one line.
struct TodayHero: View {
    let title: String
    /// The day shown, "2026-12-27".
    let selected: String
    let weather: WidgetWeather?

    var body: some View {
        HeroHeader(label: BrainDate.longDay(BrainDate.day(selected) ?? Date()), title: title) {
            if let weather, let line = Self.line(weather) {
                let symbol = WeatherSymbol.name(weather.code, rain: weather.rainPct)
                let palette = WeatherSymbol.palette(symbol)
                HStack(alignment: .center, spacing: Space.s) {
                    Image(systemName: symbol)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(palette.0, palette.1)
                        .font(Typo.body)
                        .accessibilityHidden(true)
                    Text(verbatim: line)
                        .font(Typo.body)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("hero-weather")
            }
        }
    }

    /// "61° · Mostly clear".
    static func line(_ weather: WidgetWeather) -> String? {
        var parts: [String] = []
        if let temp = weather.temp ?? weather.high { parts.append("\(temp)°") }
        let summary = weather.summary.trimmingCharacters(in: .whitespaces)
        if !summary.isEmpty { parts.append(summary) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Today's one bright panel: what is on now, what is next, or that the rest of the day is yours.
struct TodayNextPanel: View {
    let t: Timeline
    @Binding var sheet: BrainSheet?

    var body: some View {
        // The words count down by themselves, between two answers from the brain.
        SwiftUI.TimelineView(.periodic(from: Date(), by: 30)) { context in
            let now = max(context.date, t.nowDate ?? context.date)
            if let next = TodayNext.of(t, now: now) {
                panel(next, now: now)
            }
        }
    }

    private func panel(_ next: TodayNext, now: Date) -> some View {
        FocusPanel(label: next.label(now: now), title: next.title, detail: next.detail, bar: bar(next),
                   sparkle: next.entry?.originEventId != nil, id: "today-next", action: open(next)) {
            if next.entry != nil { Chevron() }
        }
    }

    private func bar(_ next: TodayNext) -> Color {
        guard let entry = next.entry else { return Tone.green }
        return Color(hex: entry.color) ?? Color.accentColor
    }

    private func open(_ next: TodayNext) -> (() -> Void)? {
        guard let entry = next.entry else { return nil }
        return {
            if entry.isEvent {
                sheet = .event(EventRef(entry))
            } else {
                sheet = .todo(TodoRef(entry))
            }
        }
    }
}
