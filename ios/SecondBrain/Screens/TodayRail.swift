import SecondBrainKit
import SwiftUI

// Today's rail: the day running down one line. Times and gutter words end at the gutter's edge, every
// ring, capsule and the now dot is centred on the line, and every title starts on one edge.
//
//   x: 10        62  68  80  92  98  110                                    386
//      |  4:00 PM |    █████    | ╭ Piano lesson                          ╮ |
//      |          |    █████    | ╰ until 5:00 PM · Ms. Lee’s             ╯ |
//      |  5:00 PM |    ( ○ )    |   Pay the water bill ✦                    |
//      gutter      lead slot      title edge

// MARK: - Measures

/// The rail's guides, grown with the text size. Worked out once and handed to every row.
struct TodayRailMetrics: Equatable {
    /// From the page's edge to the lead slot: 72 pt at the default size.
    var gutter: CGFloat
    /// The slot rings and capsules sit in: 32 pt, narrower than a card row's so titles keep their room.
    var slot: CGFloat
    /// The height of a title's line (`.body`).
    var titleLine: CGFloat
    /// The height of one line of chips.
    var chipLine: CGFloat
    /// The height of the line a time takes when it sits above its row.
    var labelLine: CGFloat
    /// From `.accessibility1`: no gutter; a time or gutter word is a line above its row.
    var restacks: Bool

    /// The line everything hangs on.
    var lineX: CGFloat { gutter + slot / 2 }
    /// Where every title and meta line starts.
    var textEdge: CGFloat { gutter + slot + Self.gap }
    /// From the slot to the words.
    static let gap: CGFloat = Space.s
    /// The slot at the default text size.
    static let slotBase: CGFloat = 32
}

// MARK: - The rail

/// The rows of one day. It draws what `TodayDay` works out; ticking and opening go back to the page.
struct TodayRail: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    let entries: [TimelineEntry]
    let allDay: [TimelineEntry]
    /// "YYYY-MM-DD", the day shown and today.
    let day: String
    let today: String
    let now: Date
    let hold: TodayHold
    @Binding var sheet: BrainSheet?
    /// A ring was tapped: the page records it and tells the brain.
    var tick: (TodoRef, Bool) -> Void
    /// A tick made by a swipe, a menu or the sheet, which tell the brain themselves.
    var record: (TodoRef, Bool) -> Void

    @State private var openFolds: Set<TodayFold> = []

    @ScaledMetric(relativeTo: .footnote) private var gutterText: CGFloat = 62
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @ScaledMetric(relativeTo: .body) private var titleLine: CGFloat = 22
    @ScaledMetric(relativeTo: .footnote) private var chipLine: CGFloat = 26
    @ScaledMetric(relativeTo: .footnote) private var labelLine: CGFloat = 18

    private var isToday: Bool { day == today }

    private var metrics: TodayRailMetrics {
        let restacks = typeSize.isAccessibilitySize
        return TodayRailMetrics(gutter: restacks ? 7 : 10 + gutterText,
                                slot: Size.scaled(TodayRailMetrics.slotBase, by: scale),
                                titleLine: titleLine, chipLine: chipLine, labelLine: labelLine,
                                restacks: restacks)
    }

    private var rows: [TodayRailRow] {
        TodayDay.rows(TodayDay.Input(entries: entries, hasAllDay: !allDay.isEmpty, isToday: isToday, now: now,
                                     open: openFolds))
    }

    var body: some View {
        let metrics = self.metrics
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { item in
                row(item, metrics: metrics)
                    .background(alignment: .topLeading) { spine(item, metrics: metrics) }
            }
        }
        .onAppear { openFolds = TodayFolds.open(on: today) }
        .onChange(of: today) { _, new in openFolds = TodayFolds.open(on: new) }
    }

    // MARK: Rows

    @ViewBuilder
    private func row(_ item: TodayRailRow, metrics: TodayRailMetrics) -> some View {
        switch item.row {
        case .allDay:
            TodayAllDayRow(entries: allDay, metrics: metrics, sheet: $sheet)
        case .fold(let fold, let title, let spoken, let open):
            TodayFoldLine(title: title, spoken: spoken, isOpen: open, id: "fold-" + fold.rawValue, metrics: metrics) {
                toggle(fold)
            }
        case .behind(let entry, let gutter):
            behind(entry, gutter: gutter, metrics: metrics)
        case .now:
            TodayNowRow(now: now, metrics: metrics)
        case .todo(let entry, let gutter):
            todo(entry, gutter: gutter, metrics: metrics)
        case .event(let entry, let gutter):
            TodayEventRow(e: entry, gutter: gutter, metrics: metrics) { sheet = .event(EventRef(entry)) }
                .eventActions(EventRef(entry), sheet: $sheet)
        case .quiet(let text):
            QuietLine(text)
                .padding(.leading, metrics.textEdge)
                .padding(.trailing, Space.l)
                .padding(.top, Space.l)
                .frame(minHeight: Size.labelRow, alignment: .top)
        }
    }

    private func todo(_ entry: TimelineEntry, gutter: TodayGutter, metrics: TodayRailMetrics) -> some View {
        let done = hold.isDone(entry)
        var ref = TodoRef(entry)
        ref.done = done
        // Struck through only while a ticked row still sits among open ones.
        let struck = done && day >= today
        let selected = app.wide && app.inspect?.id == entry.id
        return TodayTodoRow(e: entry, todo: ref, gutter: gutter, metrics: metrics, struck: struck,
                            selected: selected, now: now, toggle: { tick(ref, !done) }, open: { open(entry, ref) })
            .todoActions(ref, sheet: $sheet, onTick: record)
            .accessibilityAction(named: "Move to tomorrow") { move(entry, ref, days: 1) }
            .accessibilityAction(named: "Move later by an hour") { move(entry, ref, minutes: 60) }
            .accessibilityAction(named: "Move earlier by an hour") { move(entry, ref, minutes: -60) }
    }

    @ViewBuilder
    private func behind(_ entry: TimelineEntry, gutter: TodayGutter, metrics: TodayRailMetrics) -> some View {
        if entry.isEvent {
            TodayBehindRow(e: entry, gutter: gutter, metrics: metrics, done: false, ring: .secondary,
                           toggle: {}, open: { sheet = .event(EventRef(entry)) })
                .eventActions(EventRef(entry), sheet: $sheet)
        } else {
            behindTodo(entry, gutter: gutter, metrics: metrics)
        }
    }

    private func behindTodo(_ entry: TimelineEntry, gutter: TodayGutter, metrics: TodayRailMetrics) -> some View {
        let done = hold.isDone(entry)
        var ref = TodoRef(entry)
        ref.done = done
        return TodayBehindRow(e: entry, gutter: gutter, metrics: metrics, done: done, ring: ref.ringColor(done: done),
                              toggle: { tick(ref, !done) }, open: { open(entry, ref) })
            .todoActions(ref, sheet: $sheet, onTick: record)
    }

    /// The line behind the marks, from the first mark of the day to the last.
    private func spine(_ item: TodayRailRow, metrics: TodayRailMetrics) -> some View {
        var markY: CGFloat?
        if case .todo(_, let gutter) = item.row {
            // A ring is level with its title's first line, not with the middle of its row.
            var y = 10 + metrics.titleLine / 2
            if metrics.restacks, gutter.text != nil { y += metrics.labelLine + Space.xs }
            markY = y
        }
        let color = contrast == .increased ? Color(uiColor: .opaqueSeparator) : Tone.hairline
        return TodaySpine(above: item.spineAbove, below: item.spineBelow, markY: markY, x: metrics.lineX, color: color)
    }

    // MARK: Doing

    /// iPhone: the to-do sheet. iPad: the panel beside the day.
    private func open(_ entry: TimelineEntry, _ ref: TodoRef) {
        if app.wide {
            withAnimation(.snappy) {
                app.learnedInline = false
                app.inspect = entry
            }
        } else {
            sheet = .todo(ref)
        }
    }

    private func toggle(_ fold: TodayFold) {
        let opening = !openFolds.contains(fold)
        withAnimation(.snappy) {
            if opening { openFolds.insert(fold) } else { openFolds.remove(fold) }
        }
        TodayFolds.set(fold, open: opening, on: today)
    }

    /// VoiceOver's "Move to tomorrow": the brain's own preset for Second Brain's to-dos.
    private func move(_ entry: TimelineEntry, _ ref: TodoRef, days: Int) {
        let cal = Calendar.current
        guard let target = cal.date(byAdding: .day, value: days, to: cal.startOfDay(for: now)) else { return }
        let to = MoveTarget(due: BrainDate.dayString(target), dueTime: entry.dueTime, preset: "tomorrow")
        Task { await TodoWork.move([ref], to: to, app: app) }
    }

    /// VoiceOver's "Move later by an hour" and "Move earlier by an hour": from its own time, or from the
    /// next quarter hour when it has none or is already due.
    private func move(_ entry: TimelineEntry, _ ref: TodoRef, minutes: Int) {
        let cal = Calendar.current
        var base = now
        if !entry.carried, entry.dueTime != nil, let at = entry.atDate {
            base = at
        } else {
            let minute = cal.component(.minute, from: now)
            let second = cal.component(.second, from: now)
            base = now.addingTimeInterval(Double((15 - minute % 15) % 15) * 60 - Double(second))
        }
        let target = base.addingTimeInterval(Double(minutes) * 60)
        let to = MoveTarget(due: BrainDate.dayString(target), dueTime: BrainDate.timeString(target))
        Task { await TodoWork.move([ref], to: to, app: app) }
    }
}

// MARK: - The spine

/// One row's piece of the line: down to its mark, and on from it.
struct TodaySpine: View {
    let above: Bool
    let below: Bool
    /// The mark's centre from the row's top; nil for the middle of the row.
    let markY: CGFloat?
    let x: CGFloat
    let color: Color

    var body: some View {
        VStack(spacing: 0) {
            if let markY {
                segment(above).frame(height: markY)
            } else {
                segment(above)
            }
            segment(below)
        }
        .frame(width: 2)
        .padding(.leading, max(x - 1, 0))
        .accessibilityHidden(true)
    }

    private func segment(_ on: Bool) -> some View {
        Rectangle().fill(on ? color : Color.clear)
    }
}

// MARK: - A row with its gutter

/// A time or a word in the gutter, then the row. At the largest text sizes the gutter goes and the
/// time is a line of its own above the row.
struct TodayRailLine<Content: View>: View {
    private let gutter: TodayGutter
    private let primary: Bool
    private let metrics: TodayRailMetrics
    private let labelTop: CGFloat
    private let labelHeight: CGFloat?
    private let content: Content

    /// - Parameters:
    ///   - primary: a time still ahead of now. Times behind you and gutter words are secondary.
    ///   - labelTop: how far down the row the label's line starts.
    ///   - labelHeight: the height of the line the label is level with; nil centres it on the row.
    init(gutter: TodayGutter, primary: Bool, metrics: TodayRailMetrics, labelTop: CGFloat = 0,
         labelHeight: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.gutter = gutter
        self.primary = primary
        self.metrics = metrics
        self.labelTop = labelTop
        self.labelHeight = labelHeight
        self.content = content()
    }

    var body: some View {
        if metrics.restacks {
            VStack(alignment: .leading, spacing: 0) {
                if let text = gutter.text {
                    Text(verbatim: text)
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(gutter.isTime ? Color.primary : Color.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: metrics.labelLine, alignment: .leading)
                        .padding(.leading, metrics.textEdge)
                        .padding(.trailing, Space.l)
                        .padding(.top, Space.xs)
                        .accessibilityLabel(Text(verbatim: gutter.spoken))
                        .accessibilityAddTraits(gutter.isHeading ? .isHeader : [])
                }
                content.padding(.leading, metrics.gutter)
            }
        } else {
            let alignment: VerticalAlignment = labelHeight == nil ? .center : .top
            HStack(alignment: alignment, spacing: 0) {
                label
                content
            }
        }
    }

    @ViewBuilder private var label: some View {
        if let text = gutter.text {
            // One line that is never cut: wider than the gutter, it runs on into the page margin.
            Text(verbatim: text)
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(primary && gutter.isTime ? Color.primary : Color.secondary)
                .lineLimit(1)
                .fixedSize()
                .frame(height: labelHeight)
                .padding(.top, labelTop)
                .frame(width: metrics.gutter, alignment: .trailing)
                .accessibilityLabel(Text(verbatim: gutter.spoken))
                .accessibilityAddTraits(gutter.isHeading ? .isHeader : [])
        } else {
            Color.clear
                .frame(width: metrics.gutter, height: 1)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - All day

/// "All day" once in the gutter, then the day's all-day events as chips that flow onto further lines.
struct TodayAllDayRow: View {
    let entries: [TimelineEntry]
    let metrics: TodayRailMetrics
    @Binding var sheet: BrainSheet?

    var body: some View {
        TodayRailLine(gutter: .word("All day"), primary: false, metrics: metrics, labelTop: 1,
                      labelHeight: metrics.chipLine) {
            FlowLayout(spacing: Space.s, lineSpacing: Space.s) {
                ForEach(entries) { entry in
                    chip(entry)
                }
            }
            .padding(.leading, metrics.slot + TodayRailMetrics.gap)
            .padding(.trailing, Space.l)
            .padding(.vertical, 1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func chip(_ entry: TimelineEntry) -> some View {
        let color = Color(hex: entry.color) ?? Color(uiColor: .systemGray)
        return Button {
            sheet = .event(EventRef(entry))
        } label: {
            // Past: the dot and wash at half strength; the title stays primary.
            Chip(entry.title, short: entry.shortTitle, color: entry.past ? color.opacity(0.5) : color,
                 sparkle: entry.originEventId != nil)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("allday-" + entry.title)
        .eventActions(EventRef(entry), sheet: $sheet)
    }
}

// MARK: - Behind you

/// What is already behind you, on one line: an ended event (a small quiet capsule on the line) or a
/// ticked to-do (its filled ring, which un-ticks it).
struct TodayBehindRow: View {
    let e: TimelineEntry
    let gutter: TodayGutter
    let metrics: TodayRailMetrics
    let done: Bool
    let ring: Color
    let toggle: () -> Void
    let open: () -> Void

    var body: some View {
        TodayRailLine(gutter: gutter, primary: false, metrics: metrics) {
            HStack(alignment: .center, spacing: TodayRailMetrics.gap) {
                mark.frame(width: metrics.slot)
                Button(action: open) {
                    FitTitle(e.title, short: e.shortTitle)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .padding(.vertical, Space.xs)
                        .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier((e.isEvent ? "event-" : "row-") + e.title)
            }
            .padding(.trailing, Space.l)
        }
    }

    @ViewBuilder private var mark: some View {
        if e.isEvent {
            let tint = Color(hex: e.color) ?? Color(uiColor: .systemGray)
            // The calendar's colour mixed into the page, opaque, so the line does not show through.
            Capsule()
                .fill(Tone.ground)
                .overlay { Capsule().fill(tint.opacity(0.45)) }
                .frame(width: 8, height: 24)
                .accessibilityHidden(true)
        } else {
            CheckRing(done: done, color: ring, surface: Tone.ground, id: "tick-" + e.title, action: toggle)
        }
    }
}

// MARK: - Now

/// The red now line: the time on a pill, a dot on the line, and a rule to the page's edge.
struct TodayNowRow: View {
    let now: Date
    let metrics: TodayRailMetrics

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            if metrics.restacks {
                // No gutter: the pill says AM or PM and starts the rule.
                pill(BrainDate.time(now)).padding(.leading, Space.l)
                dot.padding(.horizontal, Space.xs)
            } else {
                pill(shortTime(now)).frame(width: metrics.gutter, alignment: .trailing)
                dot.frame(width: metrics.slot)
            }
            Rectangle()
                .fill(Tone.red)
                .frame(height: 2)
        }
        .frame(minHeight: 32)
        .padding(.trailing, Space.l)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Now, " + BrainDate.time(now)))
        .accessibilityIdentifier("now-line")
    }

    private func pill(_ time: String) -> some View {
        Text(verbatim: time)
            .font(.footnote.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(Tone.onRed)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Tone.red, in: .capsule)
    }

    private var dot: some View {
        ZStack {
            // The page colour under the halo, so the line stops at it.
            Circle().fill(Tone.ground).frame(width: 20, height: 20)
            Circle().fill(Tone.red.opacity(0.2)).frame(width: 20, height: 20)
            Circle().fill(Tone.red).frame(width: 12, height: 12)
        }
    }
}

// MARK: - To-do

/// A to-do on the line: the shared row with a gutter in front and no card. The ring ticks; the rest
/// of the row opens the to-do.
struct TodayTodoRow: View {
    let e: TimelineEntry
    /// The to-do as its sheet, swipes and menu know it, with the page's own tick on it.
    let todo: TodoRef
    let gutter: TodayGutter
    let metrics: TodayRailMetrics
    let struck: Bool
    let selected: Bool
    let now: Date
    let toggle: () -> Void
    let open: () -> Void

    var body: some View {
        // The gutter's time or word is level with the title's first line (10 pt down, as the row pads).
        TodayRailLine(gutter: gutter, primary: true, metrics: metrics, labelTop: 10, labelHeight: metrics.titleLine) {
            BrainRow(lead: .ring(done: todo.done, color: todo.ringColor(done: todo.done), id: "tick-" + e.title,
                                 toggle: toggle),
                     title: e.title, short: e.shortTitle, meta: TodayWords.meta(e, done: todo.done, now: now),
                     sparkle: e.originEventId != nil, struck: struck, selected: selected, surface: Tone.ground,
                     inset: 0, leadSlot: TodayRailMetrics.slotBase, leadGap: TodayRailMetrics.gap, id: "row-" + e.title,
                     action: open)
        }
    }
}

// MARK: - Event

/// An event on the line: a capsule in the calendar's colour exactly as tall as its card, and the card
/// on the calendar's wash. Text on the wash is primary.
struct TodayEventRow: View {
    let e: TimelineEntry
    let gutter: TodayGutter
    let metrics: TodayRailMetrics
    let open: () -> Void

    @ScaledMetric(relativeTo: .body) private var capsuleWidth: CGFloat = 24

    private var tint: Color { Color(hex: e.color) ?? Color(uiColor: .systemGray) }

    var body: some View {
        // 3 pt of clear space and 8 pt of padding above the title, which the time is level with.
        TodayRailLine(gutter: gutter, primary: true, metrics: metrics, labelTop: 3 + Space.s,
                      labelHeight: metrics.titleLine) {
            Button(action: open) {
                card
                    .padding(.leading, metrics.slot)
                    .background(alignment: .leading) {
                        Capsule()
                            .fill(tint)
                            .frame(width: min(capsuleWidth, metrics.slot))
                            .frame(width: metrics.slot)
                    }
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: TodayWords.eventSpoken(e)))
            .accessibilityIdentifier("event-" + e.title)
            .padding(.vertical, Space.xs)
            .padding(.trailing, Space.l)
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            FitTitle(e.title, short: e.shortTitle, sparkle: e.originEventId != nil)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
            TodayDetailLine(parts: TodayWords.eventDetail(e))
            if let also = e.alsoOnText {
                TodayNote(symbol: "calendar.badge.checkmark", text: also, medium: false)
            }
            if let weather = e.weather, !e.past {
                TodayNote(symbol: TodayWords.weatherSymbol(weather), text: weather, medium: true)
            }
        }
        .padding(.horizontal, TodayRailMetrics.gap)
        .padding(.vertical, Space.s)
        .frame(maxWidth: .infinity, minHeight: TodayWords.eventHeight(e), alignment: .leading)
        .background(Tone.wash(tint), in: .rect(cornerRadius: Radius.inner, style: .continuous))
    }
}

/// "until 5:00 PM · Ms. Lee’s": on one line while it fits, otherwise one part to a line. No part is
/// dropped and no word is cut.
struct TodayDetailLine: View {
    let parts: [String]

    var body: some View {
        if !parts.isEmpty {
            ViewThatFits(in: .horizontal) {
                Text(verbatim: parts.joined(separator: " · "))
                    .fixedSize()
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                        Text(verbatim: part)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .font(.subheadline)
            .foregroundStyle(.primary)
        }
    }
}

/// A small line inside an event's card: "Also on Family", "70% rain at 11 PM". The glyph is quiet and
/// the words are primary.
struct TodayNote: View {
    let symbol: String
    let text: String
    let medium: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(medium ? Font.footnote.weight(.medium) : Font.footnote)
    }
}

// MARK: - Fold

/// "Show Earlier", "Show All 22", "Show Less" on the line: the chevron on the line, the words on
/// the title edge.
struct TodayFoldLine: View {
    let title: String
    let spoken: String
    let isOpen: Bool
    let id: String
    let metrics: TodayRailMetrics
    let action: () -> Void

    var body: some View {
        FoldRow(title, isOpen: isOpen, inset: 0, id: id, action: action)
            .accessibilityLabel(Text(verbatim: spoken))
            // The page colour behind the chevron, so the line does not run through it.
            .background(alignment: .leading) {
                Circle()
                    .fill(Tone.page)
                    .frame(width: 24, height: 24)
                    .frame(width: metrics.slot)
            }
            .padding(.leading, metrics.gutter)
    }
}

// MARK: - Loading

/// Three rows in the shape of the day, while a day loads. The strip above stays as it is.
struct TodayRailPlaceholder: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .footnote) private var gutterText: CGFloat = 62
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @ScaledMetric(relativeTo: .body) private var titleLine: CGFloat = 22

    private static let shapes: [(String, String)] = [
        ("A to-do of this length", "A line under it"),
        ("A shorter one", "Under it"),
        ("One more to-do, a longer one", "A line under this"),
    ]

    var body: some View {
        let restacks = typeSize.isAccessibilitySize
        let gutter: CGFloat = restacks ? 7 : 10 + gutterText
        let slot = Size.scaled(TodayRailMetrics.slotBase, by: scale)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(Self.shapes.enumerated()), id: \.offset) { index, shape in
                BrainRow(lead: .ring(done: false, color: .secondary, toggle: {}), title: shape.0,
                         meta: [MetaPart(shape.1)], surface: Tone.ground, inset: 0,
                         leadSlot: TodayRailMetrics.slotBase, leadGap: TodayRailMetrics.gap)
                    .padding(.leading, gutter)
                    .background(alignment: .topLeading) {
                        TodaySpine(above: index > 0, below: index < Self.shapes.count - 1, markY: 10 + titleLine / 2,
                                   x: gutter + slot / 2, color: Tone.hairline)
                    }
            }
        }
        .redacted(reason: .placeholder)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
