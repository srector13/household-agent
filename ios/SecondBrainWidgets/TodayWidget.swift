import AppIntents
import SecondBrainKit
import SwiftUI
import WidgetKit

// MARK: - Connection

struct TodayWidgetConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Second Brain"
    static var description = IntentDescription("Your day from Second Brain.")

    @Parameter(title: "Connection code", description: "Copy it in Second Brain → More → Today Widget. Paste it once; your other Second Brain widgets pick it up.")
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
                              counts: .init(schedule: 2, todos: 4, overdue: 1, doneToday: 3))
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
        return WidgetKit.Timeline(entries: [entry], policy: .after(next))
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

/// Today: what's next, the rest of the schedule, and to-dos with no time.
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

private struct SectionTitle: View {
    let title: String
    let symbol: String
    var count: Int?

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
            Text(title.uppercased())
            if let count, count > 0 { Text("\(count)").foregroundStyle(.tertiary) }
            Spacer(minLength: 0)
        }
        .font(.caption2.weight(.bold)).foregroundStyle(.secondary)
        .widgetAccentable()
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
            Text("Copy the code in Second Brain → More → Today Widget, then edit this widget and paste it.")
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

    var body: some View {
        let c = Color(widgetHex: e.color) ?? (e.isEvent ? .green : .secondary)
        HStack(spacing: 8) {
            Text(e.widgetTime ?? "")
                .font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 38, alignment: .trailing)
            RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 4).frame(maxHeight: compact ? 18 : 30)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    Text(e.title(for: family)).font(.subheadline.weight(e.isEvent ? .semibold : .regular)).lineLimit(1)
                    if e.ours { Image(systemName: "sparkle").font(.system(size: 8, weight: .bold)).foregroundStyle(c) }
                }
                if !compact, let sub = e.widgetSubtitle {
                    Text(sub).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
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
            VStack(alignment: .leading, spacing: 0) {
                Text(e.title(for: family)).font(.subheadline).lineLimit(1)
                if showMeta, let m = e.todoMeta {
                    Text(m).font(.caption2).foregroundStyle(e.late ? Color.red : .secondary).lineLimit(1)
                }
            }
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
    @Environment(\.widgetFamily) private var family
    let e: TLEntry?
    let now: Date
    var large = false

    var body: some View {
        if let e {
            let c = Color(widgetHex: e.color) ?? .blue
            VStack(alignment: .leading, spacing: 3) {
                countdown(e).font(.caption.weight(.bold)).foregroundStyle(c).widgetAccentable()
                Text(e.title(for: family)).font(large ? .title3.weight(.bold) : .headline).lineLimit(2)
                if let sub = e.widgetSubtitle { Text(sub).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text("NOTHING ELSE").font(.caption.weight(.bold)).foregroundStyle(.green).widgetAccentable()
                Text("The rest of today is yours").font(.headline).lineLimit(2)
            }
        }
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
            default: large
            }
        }
    }

    private var data: WidgetData? { entry.data }
    private var todos: [TLEntry] { data?.todos ?? [] }
    private var schedule: [TLEntry] { data?.schedule ?? [] }

    // Lock Screen

    @ViewBuilder
    private var inline: some View {
        if let n = data?.next, let t = n.widgetTime {
            Text("\(t) \(n.lockTitle)")
        } else {
            Text("\(todos.count) to-do\(todos.count == 1 ? "" : "s") left")
        }
    }

    private var circular: some View {
        let done = data?.counts.doneToday ?? 0
        let total = done + todos.count + schedule.filter { !$0.isEvent }.count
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
                Text((n.widgetTime.map { $0 + " " } ?? "") + n.lockTitle).font(.headline).lineLimit(1).widgetAccentable()
            }
            ForEach(todos.prefix(data?.next == nil ? 3 : 2)) { e in
                Label(e.lockTitle, systemImage: "circle").font(.caption).lineLimit(1)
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
            NextCard(e: data?.next, now: entry.date)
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
                NextCard(e: data?.next, now: entry.date)
                Spacer(minLength: 0)
                if let later = schedule.first(where: { $0.id != data?.next?.id }) {
                    ScheduleRow(e: later, compact: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 7) {
                SectionTitle(title: "To-Dos", symbol: "checklist", count: todos.count)
                ReviewChip(count: data?.review ?? 0)
                if todos.isEmpty {
                    Text("Nothing waiting").font(.subheadline).foregroundStyle(.secondary)
                }
                ViewThatFits(in: .vertical) {
                    ForEach([3, 2, 1], id: \.self) { n in
                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(todos.prefix(n)) { e in TodoRow(e: e, connection: entry.connection, showMeta: false) }
                            MoreRow(count: todos.count - min(n, todos.count), url: "secondbrain:///items")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Large and tall: the most schedule and to-do rows that fit, then "+N more" — never cut off.
    private var large: some View {
        let tall = family.isTall
        let tries: [(Int, Int)] = tall
            ? [(10, 14), (8, 12), (7, 10), (6, 8), (5, 6), (4, 5), (3, 4), (2, 3)]
            : [(4, 5), (3, 5), (3, 4), (3, 3), (2, 3), (2, 2), (1, 2), (1, 1)]
        return ViewThatFits(in: .vertical) {
            ForEach(Array(tries.enumerated()), id: \.offset) { _, t in largeBody(schedule: t.0, todos: t.1) }
            largeBody(schedule: 1, todos: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func largeBody(schedule maxS: Int, todos maxT: Int) -> some View {
        let shownS = Array(schedule.prefix(maxS))
        let shownT = Array(todos.prefix(maxT))
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top) {
                DateHeader(date: entry.date)
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    ReviewChip(count: data?.review ?? 0)
                    if let d = data?.counts.doneToday, d > 0 { Chip(text: "\(d) done", symbol: "checkmark", color: .green) }
                    if let o = data?.counts.overdue, o > 0 { Chip(text: "\(o) overdue", symbol: "exclamationmark", color: .red) }
                }
            }
            if let all = data?.allDay, !all.isEmpty {
                HStack(spacing: 4) {
                    ForEach(all.prefix(2)) { e in
                        Chip(text: e.title, symbol: "calendar", color: Color(widgetHex: e.color) ?? .orange)
                    }
                }
            }
            SectionTitle(title: "Schedule", symbol: "calendar.day.timeline.left", count: schedule.count)
            if schedule.isEmpty {
                Text("Nothing else scheduled today").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(shownS) { e in ScheduleRow(e: e) }
            MoreRow(count: schedule.count - shownS.count)
            Divider().padding(.vertical, 2)
            SectionTitle(title: "To-Dos", symbol: "checklist", count: todos.count)
            if todos.isEmpty {
                Text("Nothing waiting").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(shownT) { e in TodoRow(e: e, connection: entry.connection) }
            MoreRow(count: todos.count - shownT.count, url: "secondbrain:///items")
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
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

    private var todos: [TLEntry] { entry.data?.todos ?? [] }

    /// Rows to try, most first; the first that fits wins (per column on medium).
    private var tries: [Int] {
        if family.isTall { return [22, 19, 16, 14, 12, 10, 8] }
        switch family {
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
                ForEach(todos.prefix(2)) { e in Label(e.lockTitle, systemImage: "circle").font(.caption).lineLimit(1) }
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
        let visible = family == .systemMedium ? perColumn * 2 : perColumn
        let shown = Array(todos.prefix(visible))
        return VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("To-Dos").font(.headline).foregroundStyle(.tint).widgetAccentable()
                Spacer()
                Text("\(todos.count)").font(.system(.title2, design: .rounded).weight(.bold))
            }
            if todos.isEmpty {
                Label("All clear", systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)
            } else if family == .systemMedium {
                HStack(alignment: .top, spacing: 12) {
                    column(Array(shown.prefix(perColumn)))
                    column(Array(shown.dropFirst(perColumn)))
                }
            } else {
                column(shown)
            }
            MoreRow(count: todos.count - shown.count, url: "secondbrain:///items")
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func column(_ rows: [TLEntry]) -> some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 7) {
            ForEach(rows) { e in TodoRow(e: e, connection: entry.connection, showMeta: family == .systemLarge || family.isTall) }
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
        var f: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]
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

extension SecondBrainKit.TimelineEntry {
    /// The Lock Screen's one-line title (the model's short version, or yours from Edit).
    var lockTitle: String { shortTitle ?? title }

    /// Short where space is tight (Lock Screen, small widget); the full title elsewhere.
    func title(for family: WidgetFamily) -> String {
        family.isAccessory || family == .systemSmall ? lockTitle : title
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
        if let s = startDate, let e = endDate, isEvent {
            parts.append("\(s.formatted(date: .omitted, time: .shortened))–\(e.formatted(date: .omitted, time: .shortened))")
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
