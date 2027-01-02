import SecondBrainKit
import SwiftUI

// MARK: - Today: one timeline of calendar events and reminders

/// The Today tab: the week strip, the cards that need an answer, then the day running down one line
/// with the red "now" marker. Events are blocks (nothing to tick off); to-dos are rings on the line.
/// What is behind you is one quiet line each, and anything still open sits under the now line.
///
/// ```
///  Today                                 ( ◔ )  ( ▦ )     title row
///   SUN    MON    TUE    WED    THU    FRI    SAT         week strip
///   20     21     22     23     24     25    (26)
/// ╭ (S)  Call the plumber about the sink     (2)  › ╮     cards: review, weather,
/// ╰      Sarah: “maybe get the plumber to look …”   ╯     plan or wrap up, learned
///  All day    (● Emma’s picture day)                      the rail (`TodayRail`)
/// 11:32 AM ▮   Coffee with Jen
///  (2:46)━━●━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
///  Due now ◯   Return library books
/// ```
struct TimelineHome: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showSources = false
    @State private var pickingDate = false
    /// The to-do, Move, event or Edit sheet open over the day.
    @State private var sheet: BrainSheet?

    /// Days already loaded (by "YYYY-MM-DD" or "today"), so swiping between weeks is instant.
    @State private var cache: [String: Timeline] = [:]
    @State private var loadedTick = -1
    /// The brain could not be reached and nothing is saved for this day.
    @State private var failed = false
    @State private var offlineSince: Date?
    /// The last week and "today" the brain sent, for the strip while another day loads.
    @State private var lastWeek: [WeekDay] = []
    @State private var knownToday: String?
    /// Loads in flight, and ticks the brain has not answered yet.
    @State private var loading = 0
    @State private var pending = 0
    @State private var width: CGFloat = 0
    @State private var heroGone = false

    /// Ticks made on this visit, and the day as it was when the first was made (see `TodayHold`).
    @State private var hold = TodayHold()
    @State private var release: Task<Void, Never>?
    /// Bumped when held rows are let go with Reduce Motion on, so the day cross-fades in place.
    @State private var settled = 0

    /// The day shown lives in the app model, so the iPad menu bar (⌘[ ⌘] ⌘T) can move it.
    private var day: String? { app.timelineDay }
    private var dayBinding: Binding<String?> { Binding(get: { app.timelineDay }, set: { app.timelineDay = $0 }) }

    private var key: String { day ?? "today" }

    /// What the page draws: the held snapshot while a tick is fresh, otherwise the brain's latest answer.
    private var shown: Timeline? {
        if hold.key == key, let snapshot = hold.snapshot { return snapshot }
        return cache[key]
    }

    private var todayString: String { shown?.today ?? knownToday ?? BrainDate.dayString(Date()) }
    private var selectedDay: String { shown?.date ?? day ?? todayString }

    /// The strip never waits for a day to load: the week the brain last sent if the day is in it,
    /// otherwise the seven local dates around the day, without dots.
    private var stripWeek: [WeekDay] {
        if let shown { return shown.week }
        let selected = selectedDay
        if lastWeek.contains(where: { $0.date == selected }) { return lastWeek }
        return TodayWords.week(containing: selected, like: lastWeek)
    }

    var body: some View {
        TodayPage(t: shown, failed: failed && shown == nil, week: stripWeek, selected: selectedDay,
                  today: todayString, offlineSince: shown == nil ? nil : offlineSince, hold: hold,
                  settled: settled, day: dayBinding, sheet: $sheet, width: $width, heroGone: $heroGone,
                  retry: { Task { await load(key) } },
                  tick: { todo, on in tick(todo, on) },
                  record: { todo, on in record(todo, on) })
            .task(id: [AnyHashable(app.tick), key]) {
                if loadedTick != app.tick {   // something changed: other days are stale now
                    cache = cache.filter { $0.key == key }
                    loadedTick = app.tick
                }
                await load(key)
                await prefetch()
            }
            .refreshable {
                letGo(animated: false)
                await load(key)
            }
            .navigationTitle(title)
            // The page says its own name at 48 pt; the bar takes it over once that has scrolled away.
            .toolbarTitleDisplayMode(.inline)
            // iPad: the sidebar or the tabs along the top already say where you are, and the tabs sit
            // where a title would; the bar carries none.
            .toolbar(removing: app.wide ? .title : nil)
            .toolbar {
                if !app.wide {
                    ToolbarItem(placement: .principal) {
                        HeroBarTitle(title: title, caption: shown.flatMap { TodayNext.of($0, now: $0.nowDate ?? Date())?.caption },
                                     shown: heroGone)
                    }
                }
                bar
            }
            .sheet(isPresented: $showSources) {
                SourcesSheet()
                    .presentationDetents([.large])
            }
            .sheet(isPresented: $pickingDate) {
                TodayDatePickSheet(shown: BrainDate.day(selectedDay) ?? Date()) { picked in show(picked) }
            }
            .brainSheets($sheet, onTick: { todo, on in record(todo, on) })
            // iPad: tap a reminder and its details open on the right, without leaving the day.
            .inspector(isPresented: Binding(get: { app.wide && (app.inspect != nil || app.learnedInline) },
                                            set: { if !$0 { app.inspect = nil; app.learnedInline = false } })) {
                Group {
                    if app.learnedInline {
                        LearnedInspector()
                    } else if let e = app.inspect {
                        TodoPanel(TodoRef(e), onTick: { todo, on in record(todo, on) },
                                  close: { withAnimation(.snappy) { app.inspect = nil } })
                    }
                }
                // The side column's place exactly, so the day beside it never moves.
                .inspectorColumnWidth(TodayPage.inspector)
            }
            .onChange(of: app.pickDateTaps) { _, _ in pickingDate = true }
            // Leaving the day or the page lets held rows go where the brain has them.
            .onChange(of: key) { _, _ in letGo(animated: false) }
            .onDisappear { letGo(animated: false) }
    }

    // MARK: Title row

    /// "Today"; on another day "Tomorrow", "Yesterday", "Wed, Dec 30" or "Dec 30", whichever fits
    /// beside the buttons.
    private var title: String {
        TodayWords.title(day: day, now: shown?.nowDate ?? Date(), pageWidth: width)
    }

    /// Ask and Calendar, each on its own glass circle; on another day a third, back to today.
    @ToolbarContentBuilder private var bar: some ToolbarContent {
        if day != nil {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation { app.timelineDay = nil }
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .accessibilityLabel("Today")
                .accessibilityIdentifier("back-to-today")
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        // iPad: the cards make way for the panel, so what waits for review is here meanwhile.
        if app.wide, app.inspect != nil || app.learnedInline, let waiting = app.info?.reviewCount, waiting > 0 {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    app.openReview()
                } label: {
                    HStack(spacing: Space.xs) {
                        Image(systemName: "tray")
                        CountBadge(waiting, kind: .orange)
                    }
                }
                .accessibilityLabel("To Review, \(waiting)")
                .accessibilityIdentifier("today-review")
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        ToolbarItem(placement: .topBarTrailing) {
            // The logo is your brain: tap it to ask it something.
            Button {
                app.showAsk = true
            } label: {
                LogoMark(size: 26)
            }
            .accessibilityLabel("Ask your brain")
            .accessibilityIdentifier("ask-button")
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button {
                    pickingDate = true
                } label: {
                    Label("Pick a Date", systemImage: "calendar")
                }
                .accessibilityIdentifier("pick-date-button")
                Button {
                    showSources = true
                } label: {
                    Label("Show on Today", systemImage: "line.3.horizontal.decrease")
                }
                .accessibilityIdentifier("sources-button")
            } label: {
                Image(systemName: "calendar")
            }
            .accessibilityLabel("Calendar")
            .accessibilityIdentifier("calendar-button")
        }
    }

    /// A day picked in the Pick a Date sheet.
    private func show(_ date: Date) {
        let picked = BrainDate.dayString(date)
        withAnimation(.snappy) { app.timelineDay = picked == todayString ? nil : picked }
    }

    // MARK: Loading

    private func load(_ k: String) async {
        guard let api = app.api else { return }
        let file = OfflineStore.url("timeline-\(k)")
        loading += 1
        defer { loading -= 1 }
        do {
            let t = try await api.timeline(day: k == "today" ? nil : k)
            cache[k] = t
            if k == key {
                failed = false
                offlineSince = nil
                lastWeek = t.week
                knownToday = t.today
            }
            // keep the inspector showing the fresh copy (done, moved, retitled…)
            if let cur = app.inspect, let fresh = t.entries.first(where: { $0.id == cur.id }) { app.inspect = fresh }
            OfflineStore.write(t, to: file)
        } catch is CancellationError {
        } catch {
            if (error as? URLError)?.code == .cancelled { return }
            guard k == key else { return }
            if let saved = OfflineStore.read(Timeline.self, from: file) {
                cache[k] = saved.0
                offlineSince = saved.1
                failed = false
            } else if cache[k] == nil {
                failed = true
            }
        }
    }

    /// The weeks on either side, so the next swipe doesn't wait.
    private func prefetch() async {
        guard let t = cache[key], let first = t.week.first?.day else { return }
        let cal = Calendar.current
        for offset in [7, -7] {
            guard let d = cal.date(byAdding: .day, value: offset, to: first) else { continue }
            let k = BrainDate.dayString(d)
            let target = k == t.today ? "today" : k
            if cache[target] == nil { await load(target) }
        }
    }

    // MARK: Ticking

    /// A ring was tapped. It fills at once and the row stays where it is; the brain is told, and a
    /// toast says "Done" with Undo.
    private func tick(_ todo: TodoRef, _ on: Bool) {
        record(todo, on)
        pending += 1
        Task {
            let ok = await TodoWork.setDone(todo, on, app: app)
            pending -= 1
            if !ok { record(todo, !on) }
        }
    }

    /// The page's own record of a tick, from a ring, a swipe, a menu or the sheet. From the first one
    /// the day is drawn from a snapshot, so no reload moves a row under a finger.
    private func record(_ todo: TodoRef, _ on: Bool) {
        if hold.key != key || hold.snapshot == nil {
            hold = TodayHold(key: key, snapshot: cache[key], done: [:])
        }
        hold.done[todo.id] = on
        scheduleRelease()
    }

    /// Two seconds after the last tick, ticked rows go to where the brain has them, in one step.
    private func scheduleRelease() {
        release?.cancel()
        // With VoiceOver or Switch Control on, rows stay put until the page is left or refreshed.
        if voiceOver || switchControl { return }
        release = Task {
            try? await Task.sleep(for: .seconds(2))
            // Wait for the brain's answer to the tick, so the row moves once, to where it now belongs.
            var waits = 0
            while !Task.isCancelled && waits < 25 && (pending > 0 || loading > 0 || loadedTick != app.tick) {
                try? await Task.sleep(for: .milliseconds(200))
                waits += 1
            }
            if !Task.isCancelled { letGo(animated: true) }
        }
    }

    private func letGo(animated: Bool) {
        release?.cancel()
        release = nil
        guard hold.isHolding else { return }
        guard animated else {
            hold = TodayHold()
            return
        }
        // Reduce Motion: a cross-fade in place instead of a move.
        let animation: Animation = reduceMotion ? .easeInOut(duration: 0.25) : .snappy(duration: 0.35)
        withAnimation(animation) {
            hold = TodayHold()
            if reduceMotion { settled += 1 }
        }
    }
}

// MARK: - The page

/// Everything under the title row, in one scroll view: the offline row, the week strip, the cards and
/// the rail. The strip is drawn at once, whatever the day below it is doing.
private struct TodayPage: View {
    @Environment(AppModel.self) private var app

    /// The day to draw; nil while it loads, or when it cannot be loaded.
    let t: Timeline?
    let failed: Bool
    let week: [WeekDay]
    let selected: String
    let today: String
    let offlineSince: Date?
    let hold: TodayHold
    let settled: Int
    @Binding var day: String?
    @Binding var sheet: BrainSheet?
    @Binding var width: CGFloat
    @Binding var heroGone: Bool
    var retry: () -> Void
    var tick: (TodoRef, Bool) -> Void
    var record: (TodoRef, Bool) -> Void

    private static let top = "today-top"

    /// The side column, and the panel that takes its place: the column and a 24 pt margin on each side.
    static let side: CGFloat = 340
    static let inspector: CGFloat = side + Space.xl * 2

    /// The page's width while no panel is open, so opening the panel changes nothing about the day.
    @State private var full: CGFloat = 0
    @State private var portrait = false

    private var inspecting: Bool { app.wide && (app.inspect != nil || app.learnedInline) }

    /// iPad (or any wide window): the day in its own column, the cards or the panel beside it.
    private var roomy: Bool { app.wide && full >= 760 }

    /// The day's column with the rail's own 16 pt margins; the rest is 24 pt margins and gutter.
    private var dayColumn: CGFloat { min(full - Self.side - Space.xl * 3, Self.widest) + Space.l * 2 }
    private static let widest: CGFloat = 600

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    // Measured inside the page: the panel covers the scroll view without narrowing it.
                    Color.clear
                        .frame(height: 0)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { now in
                            width = now
                            if !inspecting || full == 0 { full = now }
                        }
                    page
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.top, Space.s, for: .scrollContent)
            .ambientGround(light)
            .heroGone($heroGone)
            .onGeometryChange(for: Bool.self) { $0.size.height > $0.size.width } action: { tall in
                if !inspecting { portrait = tall }
            }
            .swipeRail()
            .accessibilityIdentifier("timeline")
            // The Today icon in the bar, tapped again: back to the top, and back to today.
            .onChange(of: app.barTopTaps) { _, _ in
                guard app.tab == .home else { return }
                withAnimation(.snappy) {
                    proxy.scrollTo(Self.top, anchor: .top)
                    day = nil
                }
            }
        }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: 0)
                .id(Self.top)
            if let offlineSince {
                // The first row of the scroll content; it scrolls away with the page.
                OfflineRow(since: offlineSince, retry: retry)
                    .padding(.horizontal, Space.l)
                    .padding(.bottom, Space.m)
            }
            if roomy {
                columns
            } else {
                hero
                if let t {
                    TodayNextPanel(t: t, sheet: $sheet)
                        .padding(.horizontal, Space.l)
                        .padding(.top, Space.l)
                }
                strip
                    .padding(.top, Space.l)
                content
            }
        }
        .frame(maxWidth: roomy ? .infinity : 760, alignment: roomy ? .leading : .center)
        .frame(maxWidth: .infinity, alignment: roomy ? .leading : .center)
    }

    /// The date, the day's name at 48 pt, and today's weather in one line.
    private var hero: some View {
        TodayHero(title: TodayWords.title(day: day, now: t?.nowDate ?? Date(), pageWidth: width), selected: selected,
                  weather: t?.weather)
            .padding(.horizontal, Space.l)
    }

    /// Today's light follows the hour and the weather; another day has the day's own plain light.
    private var light: AmbientKind {
        guard let t, t.date == t.today else { return day == nil ? .time() : .neutral }
        return .time(t.nowDate ?? Date(), wet: AmbientKind.isWet(t.weather))
    }

    private var strip: some View {
        WeekStrip(week: week, selected: selected, today: today) { picked in
            withAnimation(.snappy) { day = picked == today ? nil : picked }
        } shift: { days in
            shiftWeek(days)
        }
        .padding(.horizontal, Space.l)
    }

    /// Land on the first day of that week (or today, if it's this week).
    private func shiftWeek(_ days: Int) {
        let cal = Calendar.current
        guard let first = week.first?.day, let moved = cal.date(byAdding: .day, value: days, to: first) else { return }
        let start = BrainDate.dayString(moved)
        var dates: [String] = []
        for offset in 0..<7 {
            if let next = cal.date(byAdding: .day, value: offset, to: moved) { dates.append(BrainDate.dayString(next)) }
        }
        withAnimation(.snappy) { day = dates.contains(today) ? nil : start }
    }

    @ViewBuilder private var content: some View {
        if let t {
            single(t)
        } else if failed {
            // The header and the strip stay; the one state block sits under them.
            StateBlock.unreachable(retry: retry)
                .frame(minHeight: 320)
        } else {
            TodayRailPlaceholder()
                .padding(.top, Space.m)
        }
    }

    /// iPhone, and a narrow window on iPad: the cards as one stack, then the rail 16 pt under them.
    private func single(_ t: Timeline) -> some View {
        let now = t.nowDate ?? Date()
        return VStack(alignment: .leading, spacing: 0) {
            TodayCardStack(t: t, now: now, top: Space.s, side: Space.l, stacks: true)
            rail(t, entries: t.entries, now: now)
                .padding(.top, Space.m)
        }
    }

    /// iPad at full width: the day on the left, which never moves; on the right the cards and the week's
    /// weather, or nothing while the panel is open there.
    private var columns: some View {
        HStack(alignment: .top, spacing: Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                hero
                strip
                    .padding(.top, Space.l)
                if let t {
                    rail(t, entries: t.entries, now: t.nowDate ?? Date())
                        .padding(.top, Space.m)
                } else {
                    content
                }
            }
            // Beside the panel the day takes the room it is given: a fixed width that did not fit would push
            // the whole page under the sidebar.
            .frame(width: inspecting ? nil : max(dayColumn, 0), alignment: .leading)
            .frame(maxWidth: inspecting ? Self.widest + Space.l * 2 : nil, alignment: .leading)
            if !inspecting, let t {
                VStack(alignment: .leading, spacing: Space.m) {
                    TodayNextPanel(t: t, sheet: $sheet)
                    TodayCardStack(t: t, now: t.nowDate ?? Date())
                    SideColumn()
                }
                .frame(width: Self.side)
            }
            if !inspecting { Spacer(minLength: 0) }
        }
        .padding(.leading, Space.s)
    }

    private func rail(_ t: Timeline, entries: [TimelineEntry], now: Date) -> some View {
        TodayRail(entries: entries, allDay: t.allDay, day: t.date, today: t.today, now: now, hold: hold,
                  sheet: $sheet, tick: tick, record: record)
            .id(settled)
            .transition(.opacity)
    }
}

// MARK: Week strip

/// Seven days; tap one, or swipe sideways for the previous or next week. The selected day is a filled
/// disc; today, when another day is selected, has a red number.
struct WeekStrip: View {
    let week: [WeekDay]
    let selected: String
    let today: String
    var pick: (String) -> Void
    var shift: (Int) -> Void = { _ in }
    @State private var drag: CGFloat = 0

    @ScaledMetric(relativeTo: .body) private var disc: CGFloat = 34

    var body: some View {
        HStack(spacing: 0) {
            ForEach(week) { w in
                WeekStripDay(day: w, isSelected: w.date == selected, isToday: w.date == today,
                             disc: min(disc, 46)) {
                    pick(w.date)
                }
            }
        }
        // Seven columns have to fit: the numbers stop growing at the first accessibility size, and each
        // day's Large Content Viewer text is its full date.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .offset(x: drag)
        .opacity(1 - min(abs(drag) / 400, 0.4))
        .contentShape(.rect)
        .simultaneousGesture(
            DragGesture(minimumDistance: 15)
                .onChanged { v in
                    guard abs(v.translation.width) > abs(v.translation.height) else { return }
                    drag = v.translation.width * 0.6
                }
                .onEnded { v in
                    let w = v.translation.width, h = v.translation.height
                    let flick = v.predictedEndTranslation.width
                    if abs(w) > abs(h) && (abs(w) > 50 || abs(flick) > 140) {
                        let dir = (abs(w) > 50 ? w : flick) < 0 ? 1 : -1
                        withAnimation(.snappy(duration: 0.18)) { drag = CGFloat(-dir) * 120 }
                        Task {
                            try? await Task.sleep(for: .milliseconds(120))
                            shift(dir * 7)
                            drag = CGFloat(dir) * 120
                            withAnimation(.snappy) { drag = 0 }
                        }
                    } else {
                        withAnimation(.snappy) { drag = 0 }
                    }
                }
        )
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityAction(named: "Previous week") { shift(-7) }
        .accessibilityAction(named: "Next week") { shift(7) }
    }
}

/// One column of the strip: the weekday, the number in its disc slot, and a dot when the day has
/// something on it. The whole column is the button.
private struct WeekStripDay: View {
    let day: WeekDay
    let isSelected: Bool
    let isToday: Bool
    let disc: CGFloat
    let action: () -> Void

    private var date: Date { BrainDate.day(day.date) ?? Date() }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                weekday
                number
                    .frame(width: disc, height: disc)
                    .background {
                        if isSelected { Circle().fill(Color.primary) }
                    }
                    .padding(.top, 3)
                Circle()
                    .fill(day.count > 0 ? Color.secondary : Color.clear)
                    .frame(width: 4, height: 4)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(verbatim: BrainDate.longDay(date))
        }
    }

    /// "MON", or "M" where three letters do not fit: a word that does not fit never breaks mid-word.
    private var weekday: some View {
        let name = DayWords.weekday(date, short: true).uppercased()
        return ViewThatFits(in: .horizontal) {
            Text(verbatim: name).fixedSize()
            Text(verbatim: String(name.prefix(1))).fixedSize()
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
    }

    private var number: some View {
        let strong = isSelected || isToday
        var ink: Color = .primary
        if isSelected {
            ink = Color(uiColor: .systemBackground)
        } else if isToday {
            ink = Tone.red
        }
        return Text(verbatim: String(Calendar.current.component(.day, from: date)))
            .font(.body.weight(strong ? .semibold : .medium))
            .monospacedDigit()
            .foregroundStyle(ink)
            .lineLimit(1)
            .fixedSize()
    }

    /// "Saturday, December 26, 2 things".
    private var spoken: String {
        var out = BrainDate.longDay(date)
        if day.count > 0 { out += ", \(day.count) \(day.count == 1 ? "thing" : "things")" }
        return out
    }
}

// MARK: Review sheet

/// The rare "is this right?" question, as a sheet over Today: their words, what it would add, Add or Skip.
/// Gift ideas always land here, with a "For" picker so they go to the right person.
struct ReviewSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    /// iPad: the review queue is a page in the sidebar, not a sheet (no close button, reloads on changes).
    var inTab = false
    @State private var entries: [ReviewEntry]?
    @State private var people: [String] = []
    @State private var handled = 0
    @State private var edits: [String: ProposalEdit] = [:]
    @State private var editing: ReviewEntry?

    var body: some View {
        NavigationStack {
            Group {
                if let entries {
                    if entries.isEmpty {
                        ContentUnavailableView("All Caught Up", systemImage: "checkmark.circle")
                    } else {
                        SwipeDeck(items: entries, handled: handled,
                                  hint: "Swipe right to add, left to skip",
                                  yesLabel: "Add", yesSymbol: "plus", noLabel: "Skip", noSymbol: "xmark",
                                  yesStamp: "ADD", noStamp: "SKIP", cardHeight: 360) { e in
                            ReviewCard(e: e, people: people, edits: $edits) { editing = e }
                        } row: { e in
                            HStack(spacing: 10) {
                                AvatarView(name: e.event.sender, photo: e.event.photo, size: 26)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(e.proposals.first.map { edits[$0.id]?.title?.nonEmpty ?? $0.title } ?? e.event.text)
                                        .font(.subheadline).lineLimit(1)
                                    Text(e.event.text).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        } decide: { e, add in
                            await act(add ? "approve" : "reject", e)
                        }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle("To Review")
            .toolbar {
                if !inTab {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .close) { dismiss() }
                    }
                }
            }
            .sheet(item: $editing) { e in
                ReviewEditSheet(e: e, people: people, edits: $edits)
                    .presentationDetents([.medium, .large])
            }
        }
        .task(id: inTab ? app.tick : 0) { await load() }
    }

    private func load() async {
        guard let api = app.api else { return }
        async let list = try? api.review()
        async let ppl = try? api.people()
        entries = await list ?? []
        people = (await ppl ?? []).filter { !$0.group }.map(\.label)
    }

    private func act(_ action: String, _ e: ReviewEntry) async -> Bool {
        let mine = edits.filter { id, edit in e.proposals.contains { $0.id == id } && !edit.isEmpty }
        let ok: Bool
        if action == "approve" && !mine.isEmpty {
            ok = await app.run("Added") { _ = try await $0.approve(e.event.id, edits: mine) }
        } else {
            ok = await app.run(action == "approve" ? "Added" : "Skipped") { try await $0.eventAction(action, e.event.id) }
        }
        guard ok else { return false }
        entries?.removeAll { $0.id == e.id }
        handled += 1
        if entries?.isEmpty == true && !inTab {
            Task { try? await Task.sleep(for: .milliseconds(700)); dismiss() }
        }
        return true
    }
}

/// One message waiting for a yes or no: who said it, what it would add, and why it's asking.
private struct ReviewCard: View {
    let e: ReviewEntry
    let people: [String]
    @Binding var edits: [String: ProposalEdit]
    var edit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                AvatarView(name: e.event.sender, photo: e.event.photo, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(e.event.sender ?? "Message").font(.subheadline.weight(.semibold))
                    if let t = BrainDate.parse(e.event.receivedAt) {
                        Text(BrainDate.niceDay(t) + ", " + BrainDate.time(t)).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Edit", systemImage: "pencil", action: edit)
                    .labelStyle(.titleAndIcon).font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
                    .accessibilityIdentifier("review-edit")
            }
            Text("“\(e.event.text)”")
                .font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
            if !e.proposals.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(e.proposals.prefix(3)) { p in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: p.op == "create_event" ? "calendar" : p.isGiftIdea ? "gift.fill" : p.isSaved ? "bookmark.fill" : "circle")
                                .foregroundStyle(p.op == "create_event" ? Color.green : p.isSaved ? Color.orange : Color.secondary)
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(edits[p.id]?.title?.nonEmpty ?? p.title).font(.title2.weight(.semibold)).lineLimit(2)
                                if let d = describe(p) { Text(d).font(.subheadline).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    if e.proposals.count > 3 {
                        Text("+ \(e.proposals.count - 3) more — tap Edit").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
            if let why = reasons {
                Label(why, systemImage: "questionmark.circle").font(.footnote).foregroundStyle(.secondary).lineLimit(3)
            }
        }
        .padding(20)
    }

    private func describe(_ p: Proposal) -> String? {
        var parts: [String] = []
        if let s = BrainDate.parse(p.start) {
            parts.append(p.allDay ? BrainDate.niceDay(s) : "\(BrainDate.niceDay(s)), \(BrainDate.time(s))")
        } else if let d = BrainDate.due(p.due, p.dueTime) {
            parts.append(d)
        }
        if p.isSaved { parts.append("for " + (edits[p.id]?.person?.nonEmpty ?? p.person ?? "someone")) }
        if let c = p.collection { parts.append(c) } else if let l = p.list { parts.append(l) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Why it's asking, in a sentence. Gift ideas ask on purpose, so say that instead of the raw reason.
    private var reasons: String? {
        let gift = e.reasons.contains { $0.contains("check who this gift is for") }
        let rest = e.reasons.filter { !$0.contains("check who this gift is for") }
        var parts: [String] = []
        if !rest.isEmpty { parts.append(rest.joined(separator: "; ").capitalizedFirst) }
        if gift { parts.append("Check who it's for") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Edit before adding: fix a title, or change who a saved thing is for.
private struct ReviewEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    let e: ReviewEntry
    let people: [String]
    @Binding var edits: [String: ProposalEdit]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(e.proposals.enumerated()), id: \.element.id) { i, p in
                        if i > 0 { Divider().padding(.leading, 52) }
                        ProposalCard(p: p, people: people, edit: Binding(
                            get: { edits[p.id] ?? ProposalEdit() },
                            set: { edits[p.id] = $0 }))
                    }
                }
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: Radius.card, style: .continuous))
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Before Adding")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.bold() }
            }
        }
    }
}

/// One proposed item: tap the pencil to fix the title; saved items (gift ideas …) get a "For" picker.
private struct ProposalCard: View {
    let p: Proposal
    let people: [String]
    @Binding var edit: ProposalEdit
    @State private var editingTitle = false
    @State private var draft = ""
    @State private var askName = false
    @State private var newName = ""
    @FocusState private var titleFocused: Bool

    private var who: String { edit.person?.nonEmpty ?? p.person ?? "Someone" }
    private var changedWho: Bool { edit.person?.nonEmpty != nil && edit.person != p.person }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: p.op == "create_event" ? "calendar" : p.isGiftIdea ? "gift" : p.isSaved ? "bookmark" : "circle")
                    .font(.title2)
                    .foregroundStyle(p.op == "create_event" ? Color.green : p.isSaved ? Color.orange : Color.secondary)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    if editingTitle {
                        TextField("Title", text: $draft)
                            .font(.body.weight(.medium))
                            .focused($titleFocused)
                            .submitLabel(.done)
                            .onSubmit(commitTitle)
                    } else {
                        Text(edit.title?.nonEmpty ?? p.title).font(.body.weight(.medium))
                    }
                    if let d = describe { Text(d).font(.subheadline).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
                Button {
                    if editingTitle { commitTitle() } else {
                        draft = edit.title?.nonEmpty ?? p.title
                        editingTitle = true
                        titleFocused = true
                    }
                } label: {
                    Image(systemName: editingTitle ? "checkmark.circle.fill" : "pencil")
                        .font(.body.weight(.medium)).foregroundStyle(.tint)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(editingTitle ? "Done editing" : "Edit title")
            }
            .padding(.horizontal, 14).padding(.vertical, 12)

            if p.isSaved {
                Divider().padding(.leading, 52)
                HStack {
                    Text("For").foregroundStyle(.secondary)
                    Spacer()
                    Menu {
                        ForEach(choices, id: \.self) { name in
                            Button { edit.person = name } label: {
                                if name == who { Label(name, systemImage: "checkmark") } else { Text(name) }
                            }
                        }
                        Divider()
                        Button("Someone Else…", systemImage: "person.badge.plus") { newName = ""; askName = true }
                    } label: {
                        HStack(spacing: 6) {
                            AvatarView(name: who, size: 22)
                            Text(who).fontWeight(changedWho ? .semibold : .regular)
                            Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold))
                        }
                        .foregroundStyle(changedWho ? Color.accentColor : .primary)
                    }
                    .accessibilityLabel("For \(who)")
                    .accessibilityIdentifier("proposal-person")
                }
                .padding(.leading, 52).padding(.trailing, 14).padding(.vertical, 10)
            }
        }
        .alert("Who's it for?", isPresented: $askName) {
            TextField("Name", text: $newName).textInputAutocapitalization(.words)
            Button("Use") { if let n = newName.nonEmpty { edit.person = n.trimmingCharacters(in: .whitespaces) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They'll show up in People with this gift idea.")
        }
    }

    /// The people you have, plus whoever it's for now and "Me".
    private var choices: [String] {
        var out: [String] = []
        for n in [p.person].compactMap({ $0 }) + people + ["Me"] where !out.contains(n) { out.append(n) }
        if let e = edit.person?.nonEmpty, !out.contains(e) { out.insert(e, at: 0) }
        return out
    }

    private func commitTitle() {
        let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        edit.title = t.isEmpty || t == p.title ? nil : t
        editingTitle = false
    }

    private var describe: String? {
        var parts: [String] = []
        if let s = BrainDate.parse(p.start) {
            parts.append(p.allDay ? BrainDate.niceDay(s) : "\(BrainDate.niceDay(s)), \(BrainDate.time(s))")
        } else if let d = BrainDate.due(p.due, p.dueTime) {
            parts.append(d)
        }
        if let c = p.collection { parts.append(c) } else if let l = p.list { parts.append(l) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Marks what Second Brain added for you.
struct Sparkle: View {
    var color: Color = .accentColor

    var body: some View {
        Image(systemName: "sparkle").font(.caption2.weight(.bold)).foregroundStyle(color)
            .accessibilityLabel("Added by Second Brain")
    }
}

// MARK: - Calendars & lists picker

struct SourcesSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var sources: Sources?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                if let s = sources {
                    Section {
                        ForEach(s.calendars) { c in SourceRow(entry: c) { await set("calendar", c, $0) } }
                    } header: {
                        Text("Calendars")
                    }
                    if let hide = s.hideDuplicates {
                        Section {
                            Toggle("Hide Duplicates", isOn: Binding(get: { hide }, set: { on in
                                Task { await setHide(on) }
                            }))
                            .accessibilityIdentifier("hide-duplicates")
                        }
                    }
                    Section {
                        ForEach(s.lists) { l in SourceRow(entry: l) { await set("list", l, $0) } }
                    } header: {
                        Text("Reminder Lists")
                    }
                } else if failed {
                    StateBlock.unreachable { Task { await load() } }
                        .frame(minHeight: 240)
                        .listRowBackground(Color.clear)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Show on Today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // It saves as you go, so it closes with the ✕, not a "Done".
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss(); app.changed() }
                        .accessibilityIdentifier("sources-done")
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard let api = app.api else { return }
        do {
            sources = try await api.sources()
            failed = false
        } catch {
            failed = true
        }
    }

    private func setHide(_ on: Bool) async {
        guard let api = app.api else { return }
        do { sources = try await api.setHideDuplicates(on) }
        catch { app.show(error.localizedDescription, error: true) }
    }

    private func set(_ kind: String, _ entry: SourceEntry, _ shown: Bool) async {
        guard let api = app.api else { return }
        do { sources = try await api.setSource(kind: kind, name: entry.name, shown: shown) }
        catch { app.show(error.localizedDescription, error: true) }
    }
}

private struct SourceRow: View {
    let entry: SourceEntry
    var toggle: (Bool) async -> Void
    @State private var shown: Bool?

    var body: some View {
        let on = shown ?? entry.shown
        let c = Color(hex: entry.color) ?? .gray
        Button {
            guard !entry.ours else { return }
            shown = !on
            Task { await toggle(!on); shown = nil }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(on ? c : .clear)
                    Circle().strokeBorder(c, lineWidth: 2)
                    if on { Image(systemName: "checkmark").font(.caption2.weight(.heavy)).foregroundStyle(.white) }
                }
                .frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.name).foregroundStyle(.primary)
                    if entry.ours {
                        Text("Always shown").font(.footnote).foregroundStyle(.secondary)
                    } else if let a = entry.account {
                        Text(a).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if entry.ours { Sparkle() }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.name)
        .accessibilityValue(on ? "Shown" : "Hidden")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - helpers

extension TimelineEntry {
    var isPastEvent: Bool { isEvent && past }
}

/// "2:46" for the pill on the now line, the one time with no AM or PM: it is now. Every other time
/// on Today says which (`BrainDate.time`).
func shortTime(_ d: Date) -> String {
    d.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
}

extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
