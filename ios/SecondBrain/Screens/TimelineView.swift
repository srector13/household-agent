import SecondBrainKit
import SwiftUI

// MARK: - Today: one timeline of calendar events and reminders

/// The Today tab. Events are colored blocks (nothing to tick off); reminders are circles on the
/// line. Past events fade, and anything still open is carried to the red "now" line.
struct TimelineHome: View {
    @Environment(AppModel.self) private var app
    @State private var showSources = false

    /// Days already loaded (by "YYYY-MM-DD" or "today"), so swiping between weeks is instant.
    @State private var cache: [String: Timeline] = [:]
    @State private var loadedTick = -1
    @State private var error: String?
    @State private var offlineSince: Date?

    /// The day shown lives in the app model, so the iPad menu bar (⌘[ ⌘] ⌘T) can move it.
    private var day: String? { app.timelineDay }
    private var dayBinding: Binding<String?> { Binding(get: { app.timelineDay }, set: { app.timelineDay = $0 }) }

    private var key: String { day ?? "today" }

    var body: some View {
        Group {
            if let t = cache[key] {
                // The inset only when offline: wrapping the scroll view in it all the time made the title
                // collapse fight the scroll position at the top (a fast bounce when scrolling back up).
                if let since = offlineSince {
                    TimelineScroll(t: t, day: dayBinding)
                        .safeAreaInset(edge: .top, spacing: 0) { OfflineBar(since: since) { Task { await load(key) } } }
                } else {
                    TimelineScroll(t: t, day: dayBinding)
                }
            } else if let error {
                ContentUnavailableView {
                    Label("Couldn't load", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(error)
                } actions: {
                    Button("Try Again") { Task { await load(key) } }.buttonStyle(.borderedProminent)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: [AnyHashable(app.tick), key]) {
            if loadedTick != app.tick {   // something changed: other days are stale now
                cache = cache.filter { $0.key == key }
                loadedTick = app.tick
            }
            await load(key)
            await prefetch()
        }
        .refreshable { await load(key) }
        .navigationTitle(title)
        // A big title that stays in the bar: no large-title collapse to oscillate at the top of the list.
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if day != nil {
                    Button("Today") { withAnimation { app.timelineDay = nil } }
                        .accessibilityIdentifier("back-to-today")
                }
                Button { showSources = true } label: { Image(systemName: "calendar") }
                    .accessibilityLabel("Choose calendars and lists")
                    .accessibilityIdentifier("sources-button")
            }
            ToolbarItem(placement: .topBarLeading) {
                // The logo is your brain: tap it to ask it something.
                Button { app.showAsk = true } label: { LogoMark(size: 26) }
                    .accessibilityLabel("Ask your brain")
                    .accessibilityIdentifier("ask-button")
            }
        }
        .sheet(isPresented: $showSources) {
            SourcesSheet()
                .presentationDetents([.large])
        }
        // iPad: tap a reminder and its details open on the right, without leaving the day.
        .inspector(isPresented: Binding(get: { app.wide && (app.inspect != nil || app.learnedInline) },
                                        set: { if !$0 { app.inspect = nil; app.learnedInline = false } })) {
            Group {
                if app.learnedInline {
                    LearnedInspector()
                } else if let e = app.inspect {
                    EntryInspector(e: e)
                }
            }
            .inspectorColumnWidth(min: 340, ideal: 390, max: 460)
        }
    }

    private var title: String {
        guard let day, let d = BrainDate.day(day) else { return "Today" }
        return BrainDate.niceDay(d)
    }

    private func load(_ k: String) async {
        guard let api = app.api else { return }
        let file = OfflineStore.url("timeline-\(k)")
        do {
            let t = try await api.timeline(day: k == "today" ? nil : k)
            cache[k] = t
            if k == key { error = nil; offlineSince = nil }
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
            } else if cache[k] == nil {
                self.error = error.localizedDescription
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
}

private struct TimelineScroll: View {
    @Environment(AppModel.self) private var app
    let t: Timeline
    @Binding var day: String?
    @State private var width: CGFloat = 0

    private var isToday: Bool { t.date == t.today }
    private var now: Date { BrainDate.parse(t.now) ?? Date() }
    /// iPad (or any wide window) with the inspector closed: the cards and to-dos get their own column.
    private var twoColumns: Bool { width >= 760 && app.inspect == nil && !app.learnedInline }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(subtitle)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)

                WeekStrip(week: t.week, selected: t.date, today: t.today) { picked in
                    withAnimation(.snappy) { day = picked == t.today ? nil : picked }
                } shift: { days in
                    // Land on the first day of that week (or today, if it's this week).
                    guard let first = t.week.first?.day,
                          let moved = Calendar.current.date(byAdding: .day, value: days, to: first) else { return }
                    let start = BrainDate.dayString(moved)
                    let week = (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: moved) }
                        .map(BrainDate.dayString)
                    withAnimation(.snappy) { day = week.contains(t.today) || start == t.today ? nil : start }
                }
                .padding(.horizontal, 12)

                if twoColumns {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 0) {
                            allDay
                            rows(t.entries.filter { !anytime($0) })
                                .padding(.top, 12)
                        }
                        .frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 10) {
                            cards
                            SideColumn(anytime: t.entries.filter(anytime), isToday: isToday)
                        }
                        .frame(width: min(360, width * 0.36))
                        .padding(.top, 14)
                        .padding(.trailing, 20)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) { cards }
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                    allDay
                    rows(t.entries)
                        .padding(.top, 12)
                        .padding(.trailing, 16)
                }

                Color.clear.frame(height: 110)   // room to scroll the last thing above the floating +
            }
            .frame(maxWidth: twoColumns ? .infinity : 760)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Color(.systemGroupedBackground))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityIdentifier("timeline")
    }

    /// Untimed things for today; in two columns they sit in their own "Anytime" card.
    private func anytime(_ e: TimelineEntry) -> Bool {
        !e.isEvent && !e.late && !e.carried && e.dueTime == nil && e.allDay && e.due == t.date
    }

    @ViewBuilder
    private var cards: some View {
        if let b = t.banner, isToday {
            ReviewBannerCard(banner: b) { app.openReview() }
                .padding(.top, 10)
        }
        ForEach(t.weatherSuggestions) { w in
            WeatherSuggestionCard(s: w)
        }
        if isToday, let n = app.learnedToShow {
            LearnedCard(count: n)
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
        if isToday, let card = planCard {
            PlanCard(kind: card.0, count: card.1)
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    @ViewBuilder
    private var allDay: some View {
        if !t.allDay.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(t.allDay) { e in AllDayChip(e: e) }
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 14)
        }
    }

    @ViewBuilder
    private func rows(_ entries: [TimelineEntry]) -> some View {
        let split = isToday ? (entries.firstIndex { ($0.atDate ?? .distantFuture) >= now && !$0.isPastEvent } ?? entries.count) : -1
        if entries.isEmpty {
            VStack(spacing: 6) {
                if isToday { NowLine(now: now) }
                Text(isToday ? "Nothing else today. Enjoy the quiet." : "Nothing planned.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { i, e in
                    if i == split { NowLine(now: now) }
                    TimelineRow(e: e, day: t.date, now: now, showTime: showTime(entries, at: i))
                }
                if split == entries.count { NowLine(now: now) }
            }
            .background(alignment: .leading) {
                // the line everything hangs on
                Rectangle().fill(Color(.separator)).frame(width: 2).padding(.leading, 77).padding(.vertical, 10)
            }
        }
    }

    /// Only the first item at a given time shows the time label; carried items show none.
    private func showTime(_ entries: [TimelineEntry], at i: Int) -> Bool {
        let e = entries[i]
        if e.carried { return false }
        guard i > 0 else { return true }
        let p = entries[i - 1]
        return p.carried || p.timeLabel != e.timeLabel
    }

    /// Morning (5 AM–2 PM): "Plan your day". Evening (from 5 PM) when something's left: "Wrap up today".
    private var planCard: (PlanKind, Int)? {
        let hour = Calendar.current.component(.hour, from: now)
        if (5..<14).contains(hour), !app.planned(.plan) { return (.plan, 0) }
        if hour >= 17, !app.planned(.wrapup) {
            let left = t.entries.filter { !$0.isEvent && !$0.done && ($0.carried || $0.late || $0.due == t.today) }.count
            if left > 0 { return (.wrapup, left) }
        }
        return nil
    }

    private var subtitle: String {
        let d = BrainDate.day(t.date) ?? now
        var s = BrainDate.longDay(d)
        if isToday && t.addedToday > 0 { s += " · \(t.addedToday) added for you" }
        return s
    }
}

// MARK: Week strip

/// Seven days; tap one, or swipe sideways for the previous or next week.
struct WeekStrip: View {
    let week: [WeekDay]
    let selected: String
    let today: String
    var pick: (String) -> Void
    var shift: (Int) -> Void = { _ in }
    @State private var drag: CGFloat = 0

    var body: some View {
        HStack(spacing: 2) {
            ForEach(week) { w in
                let d = BrainDate.day(w.date) ?? Date()
                let on = w.date == selected
                Button { pick(w.date) } label: {
                    VStack(spacing: 4) {
                        Text(d.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(on ? Color(.systemBackground).opacity(0.8) : .secondary)
                        Text(d.formatted(.dateTime.day()))
                            .font(.body.weight(on || w.date == today ? .bold : .medium))
                            .foregroundStyle(on ? Color(.systemBackground) : w.date == today ? Color.red : .primary)
                        Circle()
                            .fill(w.count > 0 ? (on ? Color(.systemBackground) : Color.secondary.opacity(0.5)) : .clear)
                            .frame(width: 5, height: 5)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(on ? Color.primary : .clear, in: .rect(cornerRadius: 14))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(BrainDate.longDay(d) + (w.count > 0 ? ", \(w.count) things" : ""))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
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

// MARK: Review banner + sheet

struct ReviewBannerCard: View {
    let banner: ReviewBanner
    var open: () -> Void

    var body: some View {
        let e = banner.entry
        Button(action: open) {
            HStack(spacing: 12) {
                AvatarView(name: e.event.sender, photo: e.event.photo, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(headline).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                    Text("\(e.event.sender ?? "Someone"): “\(e.event.text)”")
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                if banner.count > 1 {
                    Text("\(banner.count)").font(.footnote.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2).background(.orange, in: .capsule)
                }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.orange.opacity(0.8), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("review-banner")
    }

    private var headline: String {
        if let p = banner.entry.proposals.first {
            return p.isGiftIdea ? "Gift idea for \(p.person ?? "someone")?" : "Add “\(p.title)”?"
        }
        return "Check a message"
    }
}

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
                        ContentUnavailableView("All Caught Up", systemImage: "checkmark.circle",
                                               description: Text("Anything your brain isn't sure about waits here for a yes or no."))
                    } else {
                        SwipeDeck(items: entries, handled: handled,
                                  hint: "Swipe right to add, left to skip.",
                                  yesLabel: "Add", yesSymbol: "plus", noLabel: "Skip", noSymbol: "xmark",
                                  yesStamp: "ADD", noStamp: "SKIP", cardHeight: 360) { e in
                            ReviewCard(e: e, people: people, edits: $edits) { editing = e }
                        } row: { e in
                            HStack(spacing: 10) {
                                AvatarView(name: e.event.sender, photo: e.event.photo, size: 26)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(e.proposals.first.map { edits[$0.id]?.title?.nonEmpty ?? $0.title } ?? e.event.text)
                                        .font(.subheadline).lineLimit(1)
                                    Text(e.event.text).font(.caption).foregroundStyle(.secondary).lineLimit(1)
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
                        Text(BrainDate.niceDay(t) + ", " + BrainDate.time(t)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Edit", systemImage: "pencil", action: edit)
                    .labelStyle(.titleAndIcon).font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
                    .accessibilityIdentifier("review-edit")
            }
            Text("“\(e.event.text)”")
                .font(.callout).foregroundStyle(.secondary).lineLimit(3)
            if !e.proposals.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(e.proposals.prefix(3)) { p in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: p.op == "create_event" ? "calendar" : p.isGiftIdea ? "gift.fill" : p.isSaved ? "bookmark.fill" : "circle")
                                .foregroundStyle(p.op == "create_event" ? Color.green : p.isSaved ? Color.orange : Color.secondary)
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(edits[p.id]?.title?.nonEmpty ?? p.title).font(.title3.weight(.semibold)).lineLimit(2)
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
                Label(why, systemImage: "questionmark.circle").font(.caption).foregroundStyle(.secondary).lineLimit(3)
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
        if !rest.isEmpty { parts.append("Asking because " + rest.joined(separator: "; ").lowercasedFirst + ".") }
        if gift { parts.append("Gift ideas always ask who they're for — tap Edit to change it.") }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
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
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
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
                    .font(.title3)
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
                            Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold))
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

// MARK: Rows

private struct NowLine: View {
    let now: Date

    var body: some View {
        HStack(spacing: 0) {
            Text(shortTime(now))
                .font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(.white)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(Color.red, in: .rect(cornerRadius: 8))
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 58, alignment: .trailing)
                .padding(.leading, 2)
            Circle().fill(Color.red).frame(width: 12, height: 12)
                .overlay(Circle().stroke(Color.red.opacity(0.2), lineWidth: 4))
                .frame(width: 36)
            Rectangle().fill(Color.red).frame(height: 2)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Now, \(BrainDate.time(now))")
    }
}

private struct AllDayChip: View {
    let e: TimelineEntry

    var body: some View {
        let c = Color(hex: e.color) ?? .orange
        HStack(spacing: 6) {
            Circle().fill(c).frame(width: 7, height: 7)
            Text("All day · " + e.title).lineLimit(1)
            if e.ours { Sparkle(color: c) }
        }
        .font(.footnote.weight(.medium))
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(c.opacity(0.16), in: .rect(cornerRadius: 10))
        .opacity(e.past ? 0.5 : 1)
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

private struct TimelineRow: View {
    @Environment(AppModel.self) private var app
    let e: TimelineEntry
    let day: String
    let now: Date
    let showTime: Bool

    var body: some View {
        if e.isEvent {
            EventBlock(e: e, showTime: showTime)
        } else {
            ReminderLine(e: e, day: day, now: now, showTime: showTime)
        }
    }
}

private struct TimeLabel: View {
    let text: String?

    var body: some View {
        Text(text ?? "")
            .font(.caption.weight(.medium)).monospacedDigit().foregroundStyle(.secondary)
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(width: 54, alignment: .trailing)
            .padding(.trailing, 6)
    }
}

private struct EventBlock: View {
    @Environment(AppModel.self) private var app
    let e: TimelineEntry
    let showTime: Bool
    @State private var editing = false

    var body: some View {
        let c = Color(hex: e.color) ?? .green
        HStack(alignment: .top, spacing: 0) {
            TimeLabel(text: showTime ? e.timeLabel : nil).padding(.top, 4)
            Capsule().fill(c).frame(width: 26).frame(maxHeight: .infinity).frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(e.title).font(.body.weight(.semibold)).lineLimit(2)
                    if e.ours { Sparkle(color: c) }
                }
                Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                if let also = e.alsoOnText {   // its twin on the family calendar is left out
                    Label(also, systemImage: "calendar.badge.checkmark")
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                if let w = e.weather, !e.past {
                    Label(w, systemImage: w.lowercased().contains("rain") ? "cloud.rain.fill" : "thermometer.medium")
                        .font(.footnote.weight(.semibold)).foregroundStyle(.orange)
                        .accessibilityLabel("Weather: \(w)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(c.opacity(0.16), in: .rect(cornerRadius: 14))
            .padding(.leading, 6)
        }
        .frame(minHeight: height)
        .padding(.vertical, 4)
        .opacity(e.past ? 0.45 : 1)
        .contentShape(.rect)
        .onTapGesture { if let ev = e.originEventId { app.paths[.home, default: []].append(.event(ev)) } }
        .accessibilityElement(children: .combine)
        .accessibilityHint(e.originEventId == nil ? "" : "Shows the message it came from")
        .contextMenu {
            if e.itemId != nil {
                Button("Edit…", systemImage: "pencil") { editing = true }
            }
            if let ev = e.originEventId {
                Button("Show Message", systemImage: "message") { app.paths[.home, default: []].append(.event(ev)) }
            }
        }
        .sheet(isPresented: $editing) { if let id = e.itemId { ItemEditSheet(itemId: id) } }
    }

    /// Longer events get taller blocks, within reason.
    private var height: CGFloat {
        guard let s = e.startDate, let en = e.endDate else { return 60 }
        return min(max(CGFloat(en.timeIntervalSince(s) / 60) * 0.9, 60), 140)
    }

    private var detail: String {
        var parts: [String] = []
        if let s = e.startDate {
            parts.append(e.endDate.map { "\(BrainDate.time(s))–\(BrainDate.time($0))" } ?? BrainDate.time(s))
        }
        if let l = e.location { parts.append(l) } else if let c = e.calendar { parts.append(c) }
        return parts.joined(separator: " · ")
    }
}

/// A reminder on the line: tick it off (yours or Second Brain's); tap it to edit, move or snooze.
private struct ReminderLine: View {
    @Environment(AppModel.self) private var app
    let e: TimelineEntry
    let day: String
    let now: Date
    let showTime: Bool

    @State private var done: Bool?
    @State private var showActions = false
    @State private var editing = false
    @State private var detail: Item?
    @State private var pickingTime = false
    @State private var breaking = false

    var body: some View {
        let isDone = done ?? e.done
        let ring = ringColor
        HStack(alignment: .center, spacing: 0) {
            TimeLabel(text: showTime && !e.carried ? e.timeLabel : nil)
            Button { Task { await toggle(!isDone) } } label: {
                ZStack {
                    Circle().fill(isDone ? ring : Color(.systemGroupedBackground))
                    Circle().strokeBorder(ring, lineWidth: 2)
                    if isDone { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white) }
                }
                .frame(width: 24, height: 24)
                .frame(width: 36, height: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDone ? "Mark not done" : "Mark done")
            .accessibilityIdentifier("tick-\(e.title)")

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(e.title).font(.body.weight(isDone ? .regular : .medium)).lineLimit(2)
                        .strikethrough(isDone).foregroundStyle(isDone ? .secondary : .primary)
                    if e.ours { Sparkle() }
                }
                meta
            }
            .padding(.leading, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .onTapGesture(perform: tapped)

        }
        .frame(minHeight: 54)
        .background(rowBackground, in: .rect(cornerRadius: 14))
        // No long-press-to-drag any more: it fought the page's scrolling. Move it from the tap menu instead.
        .sensoryFeedback(.success, trigger: done == true)
        .sheet(isPresented: $showActions) {
            ReminderActionsSheet(e: e, run: { action in
                showActions = false
                Task { try? await Task.sleep(for: .milliseconds(350)); await perform(action) }
            })
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $detail) { it in ItemDetailSheet(item: it) }
        .sheet(isPresented: $pickingTime) {
            TimePickSheet(title: e.title) { date in await move(to: date) }
                .presentationDetents([.large])   // the calendar + time don't fit a half sheet
        }
        .sheet(isPresented: $editing) { if let id = e.itemId { ItemEditSheet(itemId: id) } }
        .accessibilityAction(named: "Move later by an hour") { Task { await move(by: 60) } }
        .accessibilityAction(named: "Move earlier by an hour") { Task { await move(by: -60) } }
    }

    /// Tinted while it's open in the iPad inspector.
    private func tapped() {
        if app.wide { withAnimation(.snappy) { app.learnedInline = false; app.inspect = e } } else { showActions = true }
    }

    private var rowBackground: Color {
        app.inspect?.id == e.id ? Color.accentColor.opacity(0.12) : .clear
    }

    @ViewBuilder
    private var meta: some View {
        HStack(spacing: 5) {
            if let p = e.person {
                AvatarView(name: p.label, photo: p.photo, size: 18)
                    .onTapGesture { app.paths[.home, default: []].append(.person(p.key)) }
                    .accessibilityHidden(false)
                    .accessibilityLabel(p.label)
            }
            Text(metaText).font(.subheadline).foregroundStyle(metaColor).lineLimit(1)
        }
    }

    private var ringColor: Color {
        if e.category == "promise" { return .teal }
        if e.late { return .red }
        return Color(hex: e.color) ?? Color.secondary.opacity(0.7)
    }

    private var metaColor: Color {
        if e.late && !(done ?? e.done) { return .red }
        if e.category == "promise" { return .teal }
        return .secondary
    }

    private var metaText: String {
        var parts: [String] = []
        if e.late, let d = BrainDate.day(e.due) {
            parts.append(Calendar.current.isDate(d, inSameDayAs: now) ? "Earlier today" : "Overdue · " + BrainDate.niceDay(d))
        }
        if e.category == "promise" { parts.append("You promised") }
        else if e.category == "waiting" { parts.append("Waiting on") }
        if let p = e.person { parts.append(p.label) }
        // Untimed things on the line say so; the time a message arrived isn't shown (it read like a due time).
        if !e.late && !e.carried && e.dueTime == nil && e.allDay { parts.append("Anytime") }
        if parts.isEmpty || (e.person == nil && !e.ours), let c = e.calendar { parts.append(c) }
        return parts.joined(separator: " · ")
    }

    private func perform(_ action: ReminderAction) async {
        let cal = Calendar.current
        switch action {
        case .showMessage:
            if let ev = e.originEventId { app.paths[.home, default: []].append(.event(ev)) }
        case .edit:
            editing = true
        case .focus:
            if let id = e.itemId { app.focusItem = id }
        case .breakDown:
            guard let id = e.itemId, let api = app.api else { return }
            breaking = true
            app.show("Breaking it down…")
            do {
                _ = try await api.breakdown(id)
                detail = try await api.item(id)   // shows the new steps
                app.changed()
            } catch {
                app.show(error.localizedDescription, error: true)
            }
            breaking = false
        case .laterToday:
            await move(by: 120)
        case .tonight:
            let d = cal.date(bySettingHour: 19, minute: 0, second: 0, of: max(base, now)) ?? now
            await move(to: d < now ? now.addingTimeInterval(3600) : d)
        case .tomorrow:
            await moveTomorrow()
        case .nextWeek:
            let d = cal.date(byAdding: .day, value: 7, to: cal.startOfDay(for: now)) ?? now
            await move(to: cal.date(bySettingHour: 9, minute: 0, second: 0, of: d) ?? d)
        case .pick:
            pickingTime = true
        case .delete:
            if let id = e.itemId { await app.run("Deleted") { try await $0.delete(id) } }
        }
    }

    // MARK: moving

    /// Where it starts from: its time on this day, or now (rounded) for carried and untimed things.
    private var base: Date {
        if !e.carried, let a = e.atDate { return a }
        let cal = Calendar.current
        let m = cal.component(.minute, from: now)
        return cal.date(byAdding: .minute, value: (15 - m % 15) % 15, to: now)?.addingTimeInterval(
            -Double(cal.component(.second, from: now))) ?? now
    }

    private func target(_ minutes: Int) -> Date { base.addingTimeInterval(Double(minutes) * 60) }

    private func move(by minutes: Int) async { await move(to: target(minutes)) }

    private func moveTomorrow() async {
        let cal = Calendar.current
        let t = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: base)) ?? base
        let hm = cal.dateComponents([.hour, .minute], from: e.carried ? now : base)
        await move(to: cal.date(bySettingHour: hm.hour ?? 9, minute: hm.minute ?? 0, second: 0, of: t) ?? t)
    }

    private func move(to date: Date) async {
        let dueDay = BrainDate.dayString(date)
        let dueTime = String(BrainDate.timeString(date).prefix(5))
        let label = "Moved to \(BrainDate.niceDay(date)), \(BrainDate.time(date))"
        if let id = e.itemId {
            await app.run(label) { try await $0.reschedule(id, due: dueDay, dueTime: dueTime) }
        } else if let apple = e.appleId {
            await app.run(label) { try await $0.appleMove(apple, due: dueDay, dueTime: dueTime) }
        }
    }

    // MARK: tick

    private func toggle(_ on: Bool) async {
        done = on
        let ok: Bool
        if let id = e.itemId {
            ok = await app.run(on ? "Nice — one down" : nil) { try await $0.setDone(id, on) }
        } else if let apple = e.appleId {
            ok = await app.run(on ? "Done" : nil) { try await $0.appleDone(apple, done: on) }
        } else {
            ok = false
        }
        if !ok { done = nil }
    }
}

// MARK: - What you can do with a reminder (tap it on the timeline)

enum ReminderAction {
    case showMessage, edit, focus, breakDown, laterToday, tonight, tomorrow, nextWeek, pick, delete
}

private struct ReminderActionsSheet: View {
    let e: TimelineEntry
    var run: (ReminderAction) -> Void

    var body: some View {
        NavigationStack {
            List {
                if e.itemId != nil || e.originEventId != nil {
                    Section {
                        if e.itemId != nil {
                            row("Focus on This", "scope", .focus)
                            row("Break It Down", "wand.and.stars", .breakDown,
                                note: "Your model splits it into a tiny first step and a few more")
                        }
                        if e.originEventId != nil { row("Show Message", "message", .showMessage) }
                    }
                }
                Section("Move") {
                    row("Later Today", "clock.arrow.circlepath", .laterToday, note: "Two hours from now")
                    if Calendar.current.component(.hour, from: Date()) < 18 { row("This Evening", "moon", .tonight) }
                    row("Tomorrow", "sunrise", .tomorrow)
                    row("Next Week", "calendar", .nextWeek)
                    row("Pick a Date & Time…", "calendar.badge.clock", .pick)
                }
                if e.itemId != nil {
                    Section {
                        row("Edit…", "pencil", .edit)
                        if e.ours {
                            Button(role: .destructive) { run(.delete) } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(e.title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func row(_ title: String, _ symbol: String, _ action: ReminderAction, note: String? = nil) -> some View {
        Button { run(action) } label: {
            Label {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).foregroundStyle(.primary)
                    if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
                }
            } icon: { Image(systemName: symbol) }
        }
        .accessibilityIdentifier("action-\(title)")
    }
}

// MARK: - Calendars & lists picker

struct SourcesSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var sources: Sources?
    @State private var error: String?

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
                        } footer: {
                            Text("When something on a shared calendar is the same event Second Brain put on yours, Today shows yours only, marked “Also on Family”.")
                        }
                    }
                    Section {
                        ForEach(s.lists) { l in SourceRow(entry: l) { await set("list", l, $0) } }
                    } header: {
                        Text("Reminder Lists")
                    } footer: {
                        Text("Turned-on lists put their dated reminders on Today, and you can tick them off there. Second Brain's own lists are always shown.")
                    }
                } else if let error {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error))
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Show on Today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss(); app.changed() }.accessibilityIdentifier("sources-done")
                }
            }
        }
        .task {
            guard let api = app.api else { return }
            do { sources = try await api.sources() } catch { self.error = error.localizedDescription }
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

    /// "9:00", "1:00 PM"-style label for the time column (nil for untimed reminders).
    var timeLabel: String? {
        if isEvent { return startDate.map(shortTime) }
        guard dueTime != nil, let a = atDate else { return nil }
        return shortTime(a)
    }
}

/// "7:30" for the time column and the now line: "7:30 PM" is too wide for them, and the day
/// reads top to bottom anyway.
func shortTime(_ d: Date) -> String {
    d.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
}

extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
