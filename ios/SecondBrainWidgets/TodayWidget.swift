import AppIntents
import SecondBrainKit
import SwiftUI
import WidgetKit

// MARK: - Connection

struct TodayWidgetConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Second Brain"
    static var description = IntentDescription("Your day from Second Brain.")

    @Parameter(title: "Connection code", description: "Copy it in Second Brain → Settings → Widgets & Share. Paste it once; your other Second Brain widgets pick it up.")
    var connection: String?

    @Parameter(title: "Background", default: .automatic)
    var background: WidgetBackgroundChoice
}

/// Solid black or white, never gray. Automatic follows Light/Dark mode.
enum WidgetBackgroundChoice: String, AppEnum {
    case automatic, black, white

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Background"
    static var caseDisplayRepresentations: [WidgetBackgroundChoice: DisplayRepresentation] = [
        .automatic: "Automatic (black in Dark Mode)",
        .black: "Black",
        .white: "White",
    ]
}

/// The widgets can't read the app's settings (no App Group), so the first code you paste is kept in
/// the widget extension's own storage and every Second Brain widget uses it.
enum WidgetStore {
    private static let key = "connection"

    static func resolve(_ pasted: String?) -> String? {
        if let p = pasted?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty,
           WidgetConnection.config(from: p) != nil {
            UserDefaults.standard.set(p, forKey: key)
            return p
        }
        return UserDefaults.standard.string(forKey: key)
    }

    /// The last day that loaded, shown (marked offline) when the brain can't be reached.
    static func save(_ data: WidgetData) {
        let enc = JSONEncoder()
        if let d = try? enc.encode(data) { UserDefaults.standard.set(d, forKey: "last") }
    }

    static func last() -> WidgetData? {
        guard let d = UserDefaults.standard.data(forKey: "last"),
              let w = try? BrainAPI.decoder.decode(WidgetData.self, from: d) else { return nil }
        // Only today's: yesterday's schedule would be wrong.
        return w.date == BrainDate.dayString(Date()) ? w : nil
    }
}

/// Ticks a reminder off right from the widget (yours or Second Brain's).
struct TickIntent: AppIntent {
    static var title: LocalizedStringResource = "Mark done"
    static var isDiscoverable = false

    @Parameter(title: "Item") var itemId: String?
    @Parameter(title: "Apple reminder") var appleId: String?
    @Parameter(title: "Connection") var connection: String

    init() {}

    init(itemId: String?, appleId: String?, connection: String) {
        self.itemId = itemId
        self.appleId = appleId
        self.connection = connection
    }

    func perform() async throws -> some IntentResult {
        guard let cfg = WidgetConnection.config(from: connection) else { return .result() }
        let api = BrainAPI(config: cfg)
        if let itemId { _ = try await api.setDone(itemId, true) } else if let appleId { _ = try await api.appleDone(appleId, done: true) }
        return .result()
    }
}

// MARK: - Timeline

typealias TLEntry = SecondBrainKit.TimelineEntry

struct DayEntry: WidgetKit.TimelineEntry {
    var date: Date
    var data: WidgetData?
    var connection: String?
    var problem: Problem?
    var detail: String?
    var background: WidgetBackgroundChoice = .automatic

    enum Problem { case setup, offline }

    static let sample: DayEntry = {
        let cal = Calendar.current
        let now = Date()
        func at(_ h: Int, _ m: Int = 0) -> String {
            BrainDate.localISO(cal.date(bySettingHour: h, minute: m, second: 0, of: now) ?? now)
        }
        let soccer = TLEntry(id: "e1", kind: "event", title: "Soccer practice", at: at(15, 15), start: at(15, 15),
                           end: at(16, 15), ours: true, color: "#FF9500", calendar: "Family", location: "Riverside Park")
        let dinner = TLEntry(id: "e2", kind: "event", title: "Dinner with the Kims", at: at(18, 30), start: at(18, 30),
                           end: at(20), color: "#0A7AFF", calendar: "Personal")
        let todos = [
            TLEntry(id: "r1", kind: "reminder", title: "Return library books", late: true, color: "#FF9500", calendar: "Household"),
            TLEntry(id: "r2", kind: "reminder", title: "Send Sarah the photos", ours: true, category: "promise"),
            TLEntry(id: "r3", kind: "reminder", title: "Call the plumber", ours: true),
            TLEntry(id: "r4", kind: "reminder", title: "Order the birthday cake", ours: true),
        ]
        let data = WidgetData(now: BrainDate.localISO(now), date: BrainDate.dayString(now), next: soccer,
                              schedule: [soccer, dinner], todos: todos,
                              counts: .init(schedule: 2, todos: 4, overdue: 1, doneToday: 3, faded: 2),
                              weather: WidgetWeather(temp: 31, high: 38, low: 24, code: 0, summary: "Clear"))
        return DayEntry(date: now, data: data, connection: nil, problem: nil)
    }()
}

struct DayProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> DayEntry { .sample }

    func snapshot(for configuration: TodayWidgetConfig, in context: Context) async -> DayEntry {
        if context.isPreview {
            var e = DayEntry.sample
            e.background = configuration.background
            return e
        }
        return await load(configuration)
    }

    func timeline(for configuration: TodayWidgetConfig, in context: Context) async -> WidgetKit.Timeline<DayEntry> {
        let entry = await load(configuration)
        // Refresh in 15 minutes, or sooner when the next thing starts or ends.
        var next = Date().addingTimeInterval(15 * 60)
        for e in entry.data?.schedule ?? [] {
            for d in [e.startDate ?? e.atDate, e.endDate].compactMap({ $0 }) where d > Date() && d < next { next = d }
        }
        // The same data every 5 minutes until then, so countdowns ("in 42 min") stay right.
        var entries = [entry]
        var t = entry.date.addingTimeInterval(300)
        while t < next {
            var e = entry
            e.date = t
            entries.append(e)
            t = t.addingTimeInterval(300)
        }
        return WidgetKit.Timeline(entries: entries, policy: .after(next))
    }

    private func load(_ c: TodayWidgetConfig) async -> DayEntry {
        var e = await fetch(c)
        e.background = c.background
        return e
    }

    private func fetch(_ c: TodayWidgetConfig) async -> DayEntry {
        guard let code = WidgetStore.resolve(c.connection), let cfg = WidgetConnection.config(from: code) else {
            return DayEntry(date: Date(), data: nil, connection: nil, problem: .setup)
        }
        do {
            let data = try await BrainAPI(config: cfg).widget()
            WidgetStore.save(data)
            return DayEntry(date: Date(), data: data, connection: code, problem: nil)
        } catch {
            var why = error.localizedDescription
            if case BrainError.server(let status, _) = error, status == 404 {
                why = "Your brain is too old for widgets. Update it on the Mac."
            }
            return DayEntry(date: Date(), data: WidgetStore.last(), connection: code, problem: .offline, detail: why)
        }
    }
}

// MARK: - Widgets

/// Today: what's next, the day's events, and every reminder for today (timed ones with their time).
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PolarReality.SecondBrain.today", intent: TodayWidgetConfig.self,
                               provider: DayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .solidBackground(entry.background)
                .widgetURL(URL(string: "secondbrain:///"))
        }
        .configurationDisplayName("Today")
        .description("What's next, the rest of today, and your to-dos. Tick them off right here.")
        .supportedFamilies(WidgetFamily.home(tall: true) + [.accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

/// To-Dos: a checklist of everything without a time, overdue first.
struct TodosWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PolarReality.SecondBrain.todos", intent: TodayWidgetConfig.self,
                               provider: DayProvider()) { entry in
            TodosWidgetView(entry: entry)
                .solidBackground(entry.background)
                .widgetURL(URL(string: "secondbrain:///items"))
        }
        .configurationDisplayName("To-Dos")
        .description("Things to do with no set time, overdue first. Tick them off right here.")
        .supportedFamilies(WidgetFamily.home(tall: true) + [.accessoryRectangular])
    }
}

/// Up Next: one big card for the next event, with a countdown.
struct UpNextWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PolarReality.SecondBrain.next", intent: TodayWidgetConfig.self,
                               provider: DayProvider()) { entry in
            UpNextView(entry: entry)
                .solidBackground(entry.background)
                .widgetURL(URL(string: "secondbrain:///"))
        }
        .configurationDisplayName("Up Next")
        .description("Your next event or timed reminder, counting down.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

// MARK: - Shared pieces

extension View {
    /// Pure black or white behind the widget (no gray), with text colors to match.
    @ViewBuilder
    func solidBackground(_ choice: WidgetBackgroundChoice) -> some View {
        switch choice {
        case .black:
            environment(\.colorScheme, .dark).containerBackground(Color.black, for: .widget)
        case .white:
            environment(\.colorScheme, .light).containerBackground(Color.white, for: .widget)
        case .automatic:
            containerBackground(for: .widget) { AutomaticBackground() }
        }
    }
}

/// Black in Dark Mode, white in Light Mode.
private struct AutomaticBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View { scheme == .dark ? Color.black : Color.white }
}

private struct DateHeader: View {
    let date: Date
    var big = true

    var body: some View {
        VStack(alignment: .leading, spacing: -2) {
            Text(date.formatted(.dateTime.weekday(.wide)).uppercased())
                .font(.caption2.weight(.bold)).foregroundStyle(.red).widgetAccentable()
            Text(date.formatted(.dateTime.day()))
                .font(.system(size: big ? 34 : 24, weight: .semibold, design: .rounded))
        }
    }
}

/// "SCHEDULE 3 ············ 2 more ›" — what didn't fit is counted in the header, not on a line of its own.
private struct SectionTitle: View {
    let title: String
    let symbol: String
    var count: Int?
    var more = 0
    var url = "secondbrain:///"

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
            Text(title.uppercased())
            if let count, count > 0 { Text("\(count)").foregroundStyle(.tertiary) }
            Spacer(minLength: 0)
            if more > 0 {
                Link(destination: URL(string: url)!) {
                    Text("\(more) more ›").fontWeight(.semibold)
                }
            }
        }
        .font(.caption2.weight(.bold)).foregroundStyle(.secondary)
        .lineLimit(1)
        .widgetAccentable()
    }
}

/// One line: "SAT, DEC 5 ☀︎ 31°" and the day's chips (holiday, overdue, to review) when they fit.
private struct DayHeader: View {
    let date: Date
    let data: WidgetData?
    var offline = false

    var body: some View {
        HStack(spacing: 6) {
            Text(date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()).uppercased())
                .font(.caption.weight(.bold)).foregroundStyle(.red).widgetAccentable()
                .lineLimit(1).fixedSize()
            if let w = data?.weather, let t = w.temp {
                HStack(spacing: 2) {
                    Image(systemName: WeatherSymbol.name(w.code, rain: w.rainPct)).symbolRenderingMode(.multicolor)
                    Text("\(t)°")
                }
                .font(.caption.weight(.medium)).foregroundStyle(.secondary).fixedSize()
            }
            if offline { Image(systemName: "wifi.slash").font(.caption2).foregroundStyle(.secondary) }
            Spacer(minLength: 4)
            ViewThatFits(in: .horizontal) {
                chips(holiday: true, review: true)
                chips(holiday: true, review: true, tiny: true)
                chips(holiday: true, review: false)
                chips(holiday: true, review: false, tiny: true)
                chips(holiday: false, review: true)
                chips(holiday: false, review: false)
                Color.clear.frame(width: 0, height: 0)
            }
        }
    }

    private func chips(holiday: Bool, review: Bool, tiny: Bool = false) -> some View {
        HStack(spacing: 4) {
            if holiday, let h = data?.allDay.first {
                Chip(text: tiny ? (h.tinyTitle ?? h.shortTitle ?? Self.short(h.title)) : Self.short(h.title),
                     symbol: "calendar", color: Color(widgetHex: h.color) ?? .orange)
            }
            if let o = data?.counts.overdue, o > 0 { Chip(text: "\(o) overdue", symbol: "exclamationmark", color: .red) }
            if review { ReviewChip(count: data?.review ?? 0) }
        }
        .fixedSize()
    }

    /// "Hanukkah (1st day)" → "Hanukkah".
    static func short(_ title: String) -> String {
        let t = title.split(separator: "(").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? title
        return t.isEmpty ? title : t
    }
}

/// Couldn't reach the brain and nothing cached from today: say so instead of "all clear".
private struct OfflineView: View {
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "wifi.exclamationmark").font(.title2).foregroundStyle(.orange)
            Text("Can't reach your brain").font(.headline)
            Text(detail ?? "Check that the brain is running and your phone is on your network or tailnet.")
                .font(.caption).foregroundStyle(.secondary).lineLimit(4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct SetupView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "link.badge.plus").font(.title2).foregroundStyle(.tint)
            Text("Connect").font(.headline)
            Text("Copy the code in Second Brain → Settings → Widgets & Share, then edit this widget and paste it.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// A schedule line: time on the left, a bar in the calendar's color, the title.
private struct ScheduleRow: View {
    @Environment(\.widgetFamily) private var family
    let e: TLEntry
    var compact = false
    /// The first thing still ahead: "in 42 min" counted from this time.
    var countdownFrom: Date?

    var body: some View {
        let c = Color(widgetHex: e.color) ?? (e.isEvent ? .green : .secondary)
        HStack(spacing: 8) {
            Text(e.widgetTime ?? "")
                .font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 38, alignment: .trailing)
            RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 4).frame(maxHeight: compact ? 18 : 30)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    FitLine(forms: e.titleForms).font(.subheadline.weight(e.isEvent ? .semibold : .regular))
                    if e.ours { Image(systemName: "sparkle").font(.system(size: 8, weight: .bold)).foregroundStyle(c) }
                }
                if !compact, let w = e.weather {
                    Text(w).font(.caption2.weight(.semibold)).foregroundStyle(.orange).lineLimit(1)
                } else if !compact, let cd = countdown {
                    (Text(cd).fontWeight(.semibold).foregroundStyle(Color.blue)
                     + Text(e.widgetSubtitle.map { " · " + $0 } ?? "").foregroundStyle(Color.secondary))
                        .font(.caption2).lineLimit(1)
                } else if !compact, let sub = e.widgetSubtitle {
                    Text(sub).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

extension ScheduleRow {
    /// "in 42 min" / "in 1 hr 5 min" for the next thing, up to 3 hours ahead.
    var countdown: String? {
        guard let from = countdownFrom, let s = e.startDate ?? e.atDate, s > from else { return nil }
        let mins = Int((s.timeIntervalSince(from) / 60).rounded(.up))
        guard mins <= 180 else { return nil }
        if mins < 60 { return "in \(mins) min" }
        return mins % 60 == 0 ? "in \(mins / 60) hr" : "in \(mins / 60) hr \(mins % 60) min"
    }
}

/// A to-do line with a circle you can tick from the Home Screen.
private struct TodoRow: View {
    @Environment(\.widgetFamily) private var family
    let e: TLEntry
    let connection: String?
    var showMeta = true

    var body: some View {
        let ring = e.late ? Color.red : e.category == "promise" ? .teal : (Color(widgetHex: e.color) ?? Color.secondary)
        HStack(spacing: 8) {
            Group {
                if let connection {
                    Button(intent: TickIntent(itemId: e.itemId, appleId: e.appleId, connection: connection)) {
                        Image(systemName: "circle").font(.body.weight(.medium)).foregroundStyle(ring)
                    }
                    .buttonStyle(.plain)
                } else {
                    Image(systemName: "circle").font(.body.weight(.medium)).foregroundStyle(ring)
                }
            }
            .widgetAccentable()
            // One line: the red circle already says overdue; the person is a small tag at the end.
            // A reminder for later today starts with its time ("5:00 Pick up dry cleaning").
            FitLine(forms: e.titleForms, before: e.widgetTime.map { $0 + " " } ?? "",
                    tag: showMeta ? e.person.map { " · " + $0.label } : nil)
                .font(.subheadline)
            Spacer(minLength: 0)
        }
    }
}

/// "1 to review" — opens the review sheet.
private struct ReviewChip: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Link(destination: URL(string: "secondbrain:///review")!) {
                Chip(text: "\(count) to review", symbol: "questionmark.bubble", color: .orange)
            }
        }
    }
}

private struct Chip: View {
    let text: String
    let symbol: String
    var color: Color = .secondary

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption2.weight(.semibold)).foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(color.opacity(0.14), in: .capsule)
            .lineLimit(1)
    }
}

/// The next thing, big: title, countdown, where.
private struct NextCard: View {
    let e: TLEntry?
    let now: Date
    var large = false

    var body: some View {
        if let e {
            let c = Color(widgetHex: e.color) ?? .blue
            let sub = subtitle(e)
            VStack(alignment: .leading, spacing: 3) {
                countdown(e).font(.caption.weight(.bold)).foregroundStyle(c).widgetAccentable()
                // The longest title that fits whole in the space there is (wrapping onto more lines where
                // there's room), with the detail line under it while that still fits; the detail goes
                // before the title is shortened. Nothing is cut off with "…" unless even the tiny form
                // doesn't fit.
                ViewThatFits(in: .vertical) {
                    ForEach(Array(variants(e, hasSub: sub != nil).enumerated()), id: \.offset) { _, v in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(v.title).font(titleFont).fixedSize(horizontal: false, vertical: true)
                            if v.sub, let sub { FitLine(forms: sub).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    Text(e.titleForms.last ?? e.title).font(titleFont).lineLimit(1)
                }
            }
            .layoutPriority(1)
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text("NOTHING ELSE").font(.caption.weight(.bold)).foregroundStyle(.green).widgetAccentable()
                Text("The rest of today is yours").font(.headline).lineLimit(2)
            }
        }
    }

    private var titleFont: Font { large ? .title3.weight(.bold) : .headline }

    /// Happening now: the "NOW · until 2:40 PM" line above already says when it ends.
    private func isNow(_ e: TLEntry) -> Bool {
        guard let s = e.startDate ?? e.atDate, e.endDate != nil else { return false }
        return s <= now
    }

    /// Full title + detail, full title, short + detail, short, tiny + detail, tiny.
    private func variants(_ e: TLEntry, hasSub: Bool) -> [(title: String, sub: Bool)] {
        e.titleForms.flatMap { f -> [(title: String, sub: Bool)] in
            hasSub ? [(title: f, sub: true), (title: f, sub: false)] : [(title: f, sub: false)]
        }
    }

    /// The detail line's forms, longest first: "until 5 PM · Legacy Barber Shop, 123 Main St", then just
    /// the place's name ("Legacy Barber Shop"), then the place alone.
    private func subtitle(_ e: TLEntry) -> [String]? {
        var lead: [String] = []
        if !isNow(e), e.isEvent, e.startDate != nil, let end = e.endDate {
            lead.append("until \(end.formatted(date: .omitted, time: .shortened))")
        }
        var tail: [String] = []
        if let p = e.person?.label, !e.isEvent { tail.append(p) }
        let place = e.location ?? e.calendar
        let name = place.flatMap { $0.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } }
        var forms: [String] = []
        for p in [place, name].compactMap({ $0 }) where !p.isEmpty {
            let f = (lead + [p] + tail).joined(separator: " · ")
            if !forms.contains(f) { forms.append(f) }
        }
        if let name, !name.isEmpty, !lead.isEmpty || !tail.isEmpty, !forms.contains(name) { forms.append(name) }
        if forms.isEmpty, !(lead + tail).isEmpty { forms.append((lead + tail).joined(separator: " · ")) }
        return forms.isEmpty ? nil : forms
    }

    @ViewBuilder
    private func countdown(_ e: TLEntry) -> some View {
        if let s = e.startDate ?? e.atDate {
            if s <= now, let end = e.endDate {
                Text("NOW · until \(end.formatted(date: .omitted, time: .shortened))")
            } else if s.timeIntervalSince(now) < 3 * 3600 {
                Text("IN \(s, style: .relative)").monospacedDigit()
            } else {
                Text("AT \(s.formatted(date: .omitted, time: .shortened))")
            }
        } else {
            Text("UP NEXT")
        }
    }
}

// MARK: - Today

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry

    var body: some View {
        if entry.problem == .setup {
            if family.isAccessory { Text("Set up Second Brain").font(.caption) } else { SetupView() }
        } else if entry.problem == .offline && entry.data == nil {
            if family.isAccessory { Label("Offline", systemImage: "wifi.slash").font(.caption) } else { OfflineView(detail: entry.detail) }
        } else {
            switch family {
            case .accessoryInline: inline
            case .accessoryCircular: circular
            case .accessoryRectangular: rectangular
            case .systemSmall: small
            case .systemMedium: medium
            case .systemExtraLarge: extraLarge
            default: large
            }
        }
    }

    private var data: WidgetData? { entry.data }
    /// Every reminder for today, the ones with a time later today included (overdue first, then by time).
    private var todos: [TLEntry] { data?.todayTodos ?? [] }
    private var schedule: [TLEntry] { data?.schedule ?? [] }
    /// The schedule column holds events; reminders, timed or not, are in the to-do list.
    private var events: [TLEntry] { schedule.filter(\.isEvent) }
    /// The to-do list without the one the big "next" card already shows.
    private var listTodos: [TLEntry] { todos.filter { $0.id != data?.next?.id } }
    private var listTotal: Int { todoTotal - (todos.count - listTodos.count) }

    // Lock Screen

    @ViewBuilder
    private var inline: some View {
        if let n = data?.next, let t = n.widgetTime {
            FitLine(forms: n.titleForms, before: "\(t) ")
        } else {
            Text("\(todos.count) to-do\(todos.count == 1 ? "" : "s") left")
        }
    }

    private var circular: some View {
        let done = data?.counts.doneToday ?? 0
        let total = done + todos.count
        return Gauge(value: Double(done), in: 0...Double(max(total, 1))) {
            Image(systemName: "checkmark")
        } currentValueLabel: {
            Text("\(todos.count)")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let n = data?.next {
                FitLine(forms: n.titleForms, before: n.widgetTime.map { $0 + " " } ?? "").font(.headline).widgetAccentable()
            }
            ForEach(listTodos.prefix(data?.next == nil ? 3 : 2)) { e in
                Label { FitLine(forms: e.titleForms, before: e.widgetTime.map { $0 + " " } ?? "") } icon: {
                    Image(systemName: "circle")
                }.font(.caption)
            }
            if data?.next == nil && todos.isEmpty { Text("All clear").font(.headline) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // Home Screen

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                DateHeader(date: entry.date, big: false)
                Spacer()
                if entry.problem == .offline { Image(systemName: "wifi.slash").font(.caption2).foregroundStyle(.secondary) }
            }
            NextCard(e: data?.next, now: entry.date).layoutPriority(1)
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Chip(text: "\(todos.count)", symbol: "circle", color: .accentColor)
                if let o = data?.counts.overdue, o > 0 { Chip(text: "\(o)", symbol: "exclamationmark", color: .red) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                DateHeader(date: entry.date, big: false)
                NextCard(e: data?.next, now: entry.date).layoutPriority(1)
                Spacer(minLength: 0)
                if let later = events.first(where: { $0.id != data?.next?.id }) {
                    ScheduleRow(e: later, compact: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ViewThatFits(in: .vertical) {
                ForEach([4, 3, 2, 1, 0], id: \.self) { n in
                    VStack(alignment: .leading, spacing: 7) {
                        SectionTitle(title: "To-Dos", symbol: "checklist", count: listTotal,
                                     more: listTotal - min(n, listTodos.count), url: "secondbrain:///items")
                        ReviewChip(count: data?.review ?? 0)
                        if listTotal == 0 {
                            Text("Nothing waiting").font(.subheadline).foregroundStyle(.secondary)
                        }
                        ForEach(listTodos.prefix(n)) { e in TodoRow(e: e, connection: entry.connection, showMeta: false) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// iPad extra large: the next thing big, the schedule, and the to-dos side by side.
    private var extraLarge: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    DateHeader(date: entry.date)
                    Spacer()
                    if entry.problem == .offline { Image(systemName: "wifi.slash").font(.caption).foregroundStyle(.secondary) }
                }
                if let w = data?.weather, let t = w.temp {
                    HStack(spacing: 4) {
                        Image(systemName: WeatherSymbol.name(w.code, rain: w.rainPct)).symbolRenderingMode(.multicolor)
                        Text("\(t)°").fontWeight(.semibold)
                        if let h = w.high, let l = w.low { Text("H \(h)° L \(l)°").foregroundStyle(.secondary) }
                    }
                    .font(.caption)
                }
                NextCard(e: data?.next, now: entry.date, large: true)
                if let w = data?.next?.weather {
                    Label(w, systemImage: "cloud.rain.fill").font(.caption.weight(.semibold)).foregroundStyle(.orange)
                }
                Spacer(minLength: 0)
                if let all = data?.allDay, !all.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(all.prefix(2)) { e in
                            Chip(text: e.title, symbol: "calendar", color: Color(widgetHex: e.color) ?? .orange)
                        }
                    }
                }
                HStack(spacing: 4) {
                    ReviewChip(count: data?.review ?? 0)
                    if let d = data?.counts.doneToday, d > 0 { Chip(text: "\(d) done", symbol: "checkmark", color: .green) }
                    if let o = data?.counts.overdue, o > 0 { Chip(text: "\(o) overdue", symbol: "exclamationmark", color: .red) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            ViewThatFits(in: .vertical) {
                ForEach([8, 7, 6, 5, 4, 3, 2, 1, 0], id: \.self) { n in
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle(title: "Schedule", symbol: "calendar.day.timeline.left", count: events.count,
                                     more: events.count - min(n, events.count))
                        if events.isEmpty {
                            Text("Nothing else scheduled today").font(.subheadline).foregroundStyle(.secondary)
                        }
                        ForEach(events.prefix(n)) { e in ScheduleRow(e: e, countdownFrom: e.id == nextId ? entry.date : nil) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            ViewThatFits(in: .vertical) {
                ForEach([12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0], id: \.self) { n in
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle(title: "To-Dos", symbol: "checklist", count: listTotal,
                                     more: listTotal - min(n, listTodos.count), url: "secondbrain:///items")
                        if listTotal == 0 {
                            Text("Nothing waiting").font(.subheadline).foregroundStyle(.secondary)
                        }
                        ForEach(listTodos.prefix(n)) { e in TodoRow(e: e, connection: entry.connection) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Large and tall: one-line header, then as many events and to-dos as fit. What doesn't fit (and to-dos
    /// that faded) is counted as "N more ›" in the section header — never cut off, no extra lines.
    private var large: some View {
        let tries: [(Int, Int)] = family.isTall
            ? [(10, 18), (9, 16), (8, 14), (7, 12), (6, 10), (5, 8), (4, 6), (3, 4), (2, 3)]
            : [(5, 8), (4, 7), (4, 6), (3, 6), (3, 5), (3, 4), (2, 4), (2, 3), (2, 2), (1, 2), (1, 1)]
        return ViewThatFits(in: .vertical) {
            ForEach(Array(tries.enumerated()), id: \.offset) { _, t in largeBody(schedule: t.0, todos: t.1) }
            largeBody(schedule: 1, todos: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func largeBody(schedule maxS: Int, todos maxT: Int) -> some View {
        let shownS = Array(events.prefix(maxS))
        let shownT = Array(todos.prefix(maxT))
        return VStack(alignment: .leading, spacing: 8) {
            DayHeader(date: entry.date, data: data, offline: entry.problem == .offline)
                .padding(.bottom, 2)
            SectionTitle(title: "Schedule", symbol: "calendar.day.timeline.left", count: events.count,
                         more: events.count - shownS.count)
            if events.isEmpty {
                Text("Nothing else scheduled today").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(shownS) { e in ScheduleRow(e: e, countdownFrom: e.id == nextId ? entry.date : nil) }
            Divider().padding(.vertical, 2)
            SectionTitle(title: "To-Dos", symbol: "checklist", count: todoTotal,
                         more: todoTotal - shownT.count, url: "secondbrain:///items")
            if todoTotal == 0 {
                Text("Nothing waiting").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(shownT) { e in TodoRow(e: e, connection: entry.connection) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// Every open to-do, including the ones that faded off the widget.
    private var todoTotal: Int { data?.todayTodoTotal ?? todos.count }

    /// The first event still ahead: it gets the "in 42 min".
    private var nextId: String? {
        events.first { ($0.startDate ?? $0.atDate ?? .distantPast) > entry.date }?.id
    }
}

/// "+3 more" under a list that didn't fit; opens the app.
private struct MoreRow: View {
    let count: Int
    var url = "secondbrain:///"

    var body: some View {
        if count > 0 {
            Link(destination: URL(string: url)!) {
                Text("+\(count) more…").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - To-Dos

struct TodosWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry

    /// Every reminder for today, timed ones included.
    private var todos: [TLEntry] { entry.data?.todayTodos ?? [] }
    private var total: Int { entry.data?.todayTodoTotal ?? todos.count }

    /// Rows to try, most first; the first that fits wins (per column on medium).
    private var tries: [Int] {
        if family.isTall { return [22, 19, 16, 14, 12, 10, 8] }
        switch family {
        case .systemExtraLarge: return [8, 7, 6, 5, 4, 3]
        case .systemLarge: return [10, 9, 8, 7, 6, 5, 4]
        case .systemMedium: return [4, 3, 2]
        default: return [4, 3, 2, 1]
        }
    }

    var body: some View {
        if entry.problem == .setup {
            if family.isAccessory { Text("Set up Second Brain").font(.caption) } else { SetupView() }
        } else if entry.problem == .offline && entry.data == nil {
            if family.isAccessory { Label("Offline", systemImage: "wifi.slash").font(.caption) } else { OfflineView(detail: entry.detail) }
        } else if family == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(todos.count) to-do\(todos.count == 1 ? "" : "s")").font(.headline).widgetAccentable()
                ForEach(todos.prefix(2)) { e in
                    Label { FitLine(forms: e.titleForms) } icon: { Image(systemName: "circle") }.font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ViewThatFits(in: .vertical) {
                ForEach(tries, id: \.self) { n in content(rows: n) }
                content(rows: 1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func content(rows n: Int) -> some View {
        let perColumn = n
        let columns = family == .systemExtraLarge ? 3 : family == .systemMedium ? 2 : 1
        let visible = perColumn * columns
        let shown = Array(todos.prefix(visible))
        return VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("To-Dos").font(.headline).foregroundStyle(.tint).widgetAccentable()
                Spacer()
                if total - shown.count > 0, family != .systemSmall {
                    Link(destination: URL(string: "secondbrain:///items")!) {
                        Text("\(total - shown.count) more ›").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                }
                Text("\(total)").font(.system(.title2, design: .rounded).weight(.bold))
            }
            if todos.isEmpty && total == 0 {
                Label("All clear", systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)
            } else if todos.isEmpty {
                Text("Only older ones from other people — tap “more”.").font(.subheadline).foregroundStyle(.secondary)
            } else if columns > 1 {
                HStack(alignment: .top, spacing: columns == 3 ? 18 : 12) {
                    ForEach(0..<columns, id: \.self) { c in
                        column(Array(shown.dropFirst(c * perColumn).prefix(perColumn)))
                    }
                }
            } else {
                column(shown)
            }
            if family == .systemSmall, total - shown.count > 0 {
                Text("+\(total - shown.count) more").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func column(_ rows: [TLEntry]) -> some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 7) {
            ForEach(rows) { e in
                TodoRow(e: e, connection: entry.connection,
                        showMeta: family == .systemLarge || family == .systemExtraLarge || family.isTall)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Up Next

struct UpNextView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry

    var body: some View {
        if entry.problem == .setup {
            if family.isAccessory { Text("Set up Second Brain").font(.caption) } else { SetupView() }
        } else if entry.problem == .offline && entry.data == nil {
            if family.isAccessory { Label("Offline", systemImage: "wifi.slash").font(.caption) } else { OfflineView(detail: entry.detail) }
        } else if family == .accessoryRectangular {
            NextCard(e: entry.data?.next, now: entry.date)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            let later = (entry.data?.schedule ?? []).filter { $0.id != entry.data?.next?.id }
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(entry.date.formatted(.dateTime.weekday(.abbreviated).day()).uppercased())
                        .font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    NextCard(e: entry.data?.next, now: entry.date, large: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if family == .systemMedium {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle(title: "Later", symbol: "clock", count: nil)
                        if later.isEmpty { Text("Nothing else").font(.subheadline).foregroundStyle(.secondary) }
                        ForEach(later.prefix(3)) { e in ScheduleRow(e: e, compact: true) }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

// MARK: - Helpers

extension WidgetFamily {
    var isAccessory: Bool { [.accessoryInline, .accessoryCircular, .accessoryRectangular].contains(self) }

    /// Small, medium, large — plus iOS 27's tall extra-large iPhone widget (4×6) when built with Xcode 27.
    static func home(tall: Bool) -> [WidgetFamily] {
        // .systemExtraLarge is iPad-only: iPhone simply doesn't offer it.
        var f: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge]
        #if compiler(>=6.4)
        if tall, #available(iOS 27.0, *) { f.append(.systemExtraLargePortrait) }
        #endif
        return f
    }

    /// The tall iPhone size (iOS 27).
    var isTall: Bool {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { return self == .systemExtraLargePortrait }
        #endif
        return false
    }
}

/// One line that shows the longest form that fits: the full title, else the short (≤ 21), else the tiny
/// (≤ 12). Titles are only shortened when they'd otherwise be cut off, on every widget size.
/// `before` ("8:00 ") stays in front of every form; `tag` (" · Sarah") is dropped before the title shrinks.
struct FitLine: View {
    let forms: [String]
    var before = ""
    var tag: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Array(candidates.enumerated()), id: \.offset) { _, c in
                (Text(before + c.main) + Text(c.tag ?? "").foregroundStyle(Color.secondary)).lineLimit(1)
            }
        }
    }

    /// full · tag, full, short · tag, short, tiny — the last one truncates if even that doesn't fit.
    private var candidates: [(main: String, tag: String?)] {
        var out: [(main: String, tag: String?)] = []
        for (i, f) in forms.enumerated() {
            if let tag, !tag.isEmpty, i < forms.count - 1 { out.append((f, tag)) }
            out.append((f, nil))
        }
        return out.isEmpty ? [("", nil)] : out
    }
}

private extension SecondBrainKit.TimelineEntry {
    var widgetTime: String? {
        if let s = startDate, isEvent { return s.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()) }
        guard dueTime != nil, !carried, let a = atDate else { return nil }
        return a.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
    }

    var widgetSubtitle: String? {
        var parts: [String] = []
        // The start is already in the time column: say when it ends.
        if startDate != nil, let e = endDate, isEvent {
            parts.append("until \(e.formatted(date: .omitted, time: .shortened))")
        }
        if let l = location { parts.append(l) } else if let c = calendar { parts.append(c) }
        if let p = person?.label, !isEvent { parts.append(p) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var todoMeta: String? {
        var parts: [String] = []
        if late { parts.append("Overdue") }
        if category == "promise" { parts.append("You promised") } else if category == "waiting" { parts.append("Waiting on") }
        if let p = person?.label { parts.append(p) } else if let c = calendar { parts.append(c) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

extension Color {
    init?(widgetHex hex: String?) {
        guard var s = hex?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

// MARK: - Week (made for iPad; medium and large work on iPhone too)

struct WeekEntry: WidgetKit.TimelineEntry {
    var date: Date
    var data: WeekWidgetData?
    var problem: DayEntry.Problem?
    var detail: String?
    var background: WidgetBackgroundChoice = .automatic

    static let sample: WeekEntry = {
        let cal = Calendar.current
        let now = Date()
        func iso(_ d: Int, _ h: Int, _ m: Int = 0) -> String {
            let day = cal.date(byAdding: .day, value: d, to: now) ?? now
            return BrainDate.localISO(cal.date(bySettingHour: h, minute: m, second: 0, of: day) ?? day)
        }
        func ev(_ id: String, _ d: Int, _ h: Int, _ title: String, _ color: String) -> TLEntry {
            TLEntry(id: id, kind: "event", title: title, at: iso(d, h), start: iso(d, h), end: iso(d, h + 1), color: color)
        }
        let plan: [[TLEntry]] = [
            [ev("a", 0, 9, "Emma · dentist", "#34C759"), ev("b", 0, 12, "Lunch with Nick", "#34C759"),
             TLEntry(id: "c", kind: "reminder", title: "Call the plumber", ours: true)],
            [ev("d", 1, 18, "Book club", "#0A7AFF")],
            [ev("e", 2, 16, "Soccer practice", "#FF9500"), TLEntry(id: "f", kind: "reminder", title: "Pick up the cake", ours: true)],
            [],
            [ev("g", 4, 19, "Dinner with the Kims", "#0A7AFF")],
            [ev("h", 5, 10, "Clean the gutters", "#FF9500")],
            [],
        ]
        let codes = [3, 1, 0, 2, 61, 63, 3]
        let days = plan.enumerated().map { i, entries in
            let d = BrainDate.dayString(cal.date(byAdding: .day, value: i, to: now) ?? now)
            return WeekWidgetData.Day(date: d, entries: entries, count: entries.count,
                                      weather: WeatherDay(date: d, high: 48 + i * 2, low: 35 + i, rainPct: i == 4 || i == 5 ? 70 : 10,
                                                          code: codes[i]))
        }
        return WeekEntry(date: now, data: WeekWidgetData(now: BrainDate.localISO(now), date: BrainDate.dayString(now), days: days))
    }()
}

struct WeekProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WeekEntry { .sample }

    func snapshot(for configuration: TodayWidgetConfig, in context: Context) async -> WeekEntry {
        if context.isPreview {
            var e = WeekEntry.sample
            e.background = configuration.background
            return e
        }
        return await load(configuration)
    }

    func timeline(for configuration: TodayWidgetConfig, in context: Context) async -> WidgetKit.Timeline<WeekEntry> {
        let entry = await load(configuration)
        // The week changes slowly: every 30 minutes, and just after midnight.
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))
        let next = min(Date().addingTimeInterval(30 * 60), (midnight ?? Date()).addingTimeInterval(60))
        return WidgetKit.Timeline(entries: [entry], policy: .after(next))
    }

    private func load(_ c: TodayWidgetConfig) async -> WeekEntry {
        var e = await fetch(c)
        e.background = c.background
        return e
    }

    private func fetch(_ c: TodayWidgetConfig) async -> WeekEntry {
        guard let code = WidgetStore.resolve(c.connection), let cfg = WidgetConnection.config(from: code) else {
            return WeekEntry(date: Date(), problem: .setup)
        }
        do {
            let data = try await BrainAPI(config: cfg).widgetWeek()
            if let d = try? JSONEncoder().encode(data) { UserDefaults.standard.set(d, forKey: "week") }
            return WeekEntry(date: Date(), data: data)
        } catch {
            var why = error.localizedDescription
            if case BrainError.server(let status, _) = error, status == 404 {
                why = "Your brain is too old for the Week widget. Update it on the Mac."
            }
            var cached: WeekWidgetData?
            if let d = UserDefaults.standard.data(forKey: "week"),
               let w = try? BrainAPI.decoder.decode(WeekWidgetData.self, from: d), w.date == BrainDate.dayString(Date()) {
                cached = w
            }
            return WeekEntry(date: Date(), data: cached, problem: .offline, detail: why)
        }
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PolarReality.SecondBrain.week", intent: TodayWidgetConfig.self,
                               provider: WeekProvider()) { entry in
            WeekWidgetView(entry: entry)
                .solidBackground(entry.background)
                .widgetURL(URL(string: "secondbrain:///"))
        }
        .configurationDisplayName("Week")
        .description("The next seven days and their weather. Extra large on iPad shows every day side by side.")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct WeekWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WeekEntry

    private var days: [WeekWidgetData.Day] { entry.data?.days ?? [] }
    private var today: String { entry.data?.date ?? BrainDate.dayString(entry.date) }

    var body: some View {
        if entry.problem == .setup {
            SetupView()
        } else if entry.problem == .offline && entry.data == nil {
            OfflineView(detail: entry.detail)
        } else {
            switch family {
            case .systemExtraLarge: columns(7)
            case .systemMedium: columns(3)
            default: rows
            }
        }
    }

    /// Medium (3 days) and iPad extra large (7 days): a column per day.
    private func columns(_ n: Int) -> some View {
        HStack(alignment: .top, spacing: n == 7 ? 6 : 10) {
            ForEach(Array(days.prefix(n))) { d in
                Link(destination: URL(string: "secondbrain:///day/\(d.date)")!) {
                    WeekDayColumn(d: d, isToday: d.date == today, roomy: n == 7)
                }
                if d.id != days.prefix(n).last?.id { Divider() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Large: a row per day.
    private var rows: some View {
        ViewThatFits(in: .vertical) {
            ForEach([2, 1, 0], id: \.self) { per in
                VStack(alignment: .leading, spacing: 5) {
                    SectionTitle(title: "This Week", symbol: "calendar", count: nil)
                    ForEach(Array(days.prefix(7))) { d in
                        Link(destination: URL(string: "secondbrain:///day/\(d.date)")!) {
                            WeekDayRow(d: d, isToday: d.date == today, per: per)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private func weekdayLabel(_ day: String, short: Bool = true) -> String {
    guard let d = BrainDate.day(day) else { return "" }
    return d.formatted(.dateTime.weekday(short ? .abbreviated : .wide)).uppercased()
}

private func dayNumber(_ day: String) -> String {
    guard let d = BrainDate.day(day) else { return "" }
    return d.formatted(.dateTime.day())
}

private struct WeekWeather: View {
    let w: WeatherDay?

    var body: some View {
        if let w {
            HStack(spacing: 3) {
                Image(systemName: WeatherSymbol.name(w.code, rain: w.rainPct)).symbolRenderingMode(.multicolor)
                Text(w.high.map { "\($0)°" } ?? "").fontWeight(.semibold)
                if w.rainPct >= 40 {
                    Text("\(w.rainPct)%").foregroundStyle(.orange)
                } else if let lo = w.low {
                    Text("\(lo)°").foregroundStyle(.secondary)
                }
            }
            .font(.caption2)
            .lineLimit(1)
        }
    }
}

private struct WeekLine: View {
    let e: TLEntry
    var twoLines = true

    var body: some View {
        let c = Color(widgetHex: e.color) ?? (e.isEvent ? .green : .secondary)
        HStack(alignment: .top, spacing: 5) {
            RoundedRectangle(cornerRadius: 1.5).fill(c).frame(width: 3)
            VStack(alignment: .leading, spacing: 0) {
                if let t = e.widgetTime { Text(t).font(.caption2).monospacedDigit().foregroundStyle(.secondary) }
                Group {
                    if twoLines {
                        // narrow columns: the short form wraps to two lines better than the long one is cut
                        Text(e.title.count > 30 ? (e.shortTitle ?? e.title) : e.title).lineLimit(2)
                    } else {
                        FitLine(forms: e.titleForms)
                    }
                }
                .font(.caption.weight(e.isEvent ? .semibold : .regular))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct WeekDayColumn: View {
    let d: WeekWidgetData.Day
    let isToday: Bool
    var roomy = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(weekdayLabel(d.date)).font(.caption2.weight(.bold))
                    .foregroundStyle(isToday ? Color.red : .secondary)
                    .widgetAccentable()
                Text(dayNumber(d.date)).font(.system(.headline, design: .rounded))
            }
            WeekWeather(w: d.weather)
            let all = d.allDay + d.entries
            if all.isEmpty {
                Text("Free").font(.caption).foregroundStyle(.tertiary)
            }
            ViewThatFits(in: .vertical) {
                ForEach([7, 6, 5, 4, 3, 2, 1], id: \.self) { n in
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(all.prefix(n)) { e in WeekLine(e: e, twoLines: roomy) }
                        if all.count > n {
                            Text("+\(all.count - n) more").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        }
                    }
                }
                Text("\(all.count) things").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(4)
        .background(isToday ? Color.red.opacity(0.06) : .clear, in: .rect(cornerRadius: 10))
    }
}

private struct WeekDayRow: View {
    let d: WeekWidgetData.Day
    let isToday: Bool
    let per: Int

    var body: some View {
        let all = d.allDay + d.entries
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: -1) {
                Text(weekdayLabel(d.date)).font(.caption2.weight(.bold))
                    .foregroundStyle(isToday ? Color.red : .secondary).widgetAccentable()
                Text(dayNumber(d.date)).font(.system(.subheadline, design: .rounded).weight(.semibold))
            }
            .frame(width: 34, alignment: .leading)
            WeekWeather(w: d.weather).frame(width: 74, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                if all.isEmpty {
                    Text("Free").font(.caption).foregroundStyle(.tertiary)
                } else if per == 0 {
                    Text("\(all.count) thing\(all.count == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(all.prefix(per)) { e in
                        FitLine(forms: e.titleForms, before: e.widgetTime.map { $0 + " " } ?? "").font(.caption)
                    }
                    if all.count > per {
                        Text("+\(all.count - per) more").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}
