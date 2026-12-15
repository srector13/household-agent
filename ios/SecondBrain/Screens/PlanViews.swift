import SecondBrainKit
import SwiftUI

// Planning, simply: in the morning, give a few things a time on today's timeline; in the evening,
// decide what happens to what's left. Both open from a card on Today, the morning / evening
// notification, or More → Plan & Wrap Up.

enum PlanKind: String, Identifiable {
    case plan, wrapup
    var id: String { rawValue }

    /// Morning until 2 PM is planning time; after that it's wrap-up.
    static var now: PlanKind { Calendar.current.component(.hour, from: Date()) < 14 ? .plan : .wrapup }
}

// MARK: - Plan today: every loose to-do as a card

/// Swipe right: today, at the suggested free time. Swipe left: leave it as it is (it won't be offered
/// again today). On the card: Break it down, and pick a different day / time.
struct PlanTodaySheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var cards: [PlanSuggestion]?
    @State private var handled = 0
    @State private var planned: [(title: String, when: String)] = []
    @State private var steps: [String: [String]] = [:]
    @State private var breaking: String?
    @State private var picking: PlanSuggestion?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if let cards {
                    if cards.isEmpty {
                        summary
                    } else {
                        SwipeDeck(items: cards, handled: handled,
                                  hint: "Right: today at that time. Left: leave it.",
                                  yesLabel: "Today", yesSymbol: "sun.max", noLabel: "Leave it", noSymbol: "arrow.uturn.left",
                                  yesStamp: "TODAY", noStamp: "LEAVE", noTint: .gray, cardHeight: 380) { c in
                            PlanSuggestionCard(c: c, steps: steps[c.entry.itemId ?? ""], breaking: breaking == c.entry.itemId) {
                                Task { await breakDown(c) }
                            } pick: {
                                picking = c
                            } nudge: { action, days in
                                Task { await nudge(c, action, days) }
                            }
                        } row: { c in
                            HStack(spacing: 10) {
                                Image(systemName: c.entry.late ? "exclamationmark.circle" : "circle")
                                    .foregroundStyle(c.entry.late ? Color.red : Color.secondary)
                                Text(c.entry.title).font(.subheadline).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(c.suggestLabel.components(separatedBy: " · ").first ?? "")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        } decide: { c, today in
                            today ? await schedule(c, at: c.suggestDate) : leave(c)
                        }
                    }
                } else if let error {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error))
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Plan Today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { app.markPlanned(.plan); app.changed(); dismiss() }.bold()
                }
            }
            .sheet(item: $picking) { c in
                TimePickSheet(title: c.entry.title, initial: c.suggestDate) { date in
                    _ = await schedule(c, at: date)
                }
                .presentationDetents([.large])   // the calendar + time don't fit a half sheet
            }
        }
        .task { await load() }
    }

    /// The end: what went on today's timeline.
    private var summary: some View {
        VStack(spacing: 16) {
            Image(systemName: planned.isEmpty ? "checkmark.circle" : "sun.max.fill")
                .font(.system(size: 44)).foregroundStyle(planned.isEmpty ? Color.secondary : Color.orange)
            Text(planned.isEmpty ? "Nothing more to plan" : "Your day: \(planned.count) thing\(planned.count == 1 ? "" : "s")")
                .font(.title2.bold())
            if !planned.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(planned.enumerated()), id: \.offset) { _, p in
                        HStack {
                            Text(p.when).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.tint)
                                .frame(width: 84, alignment: .leading)
                            Text(p.title).lineLimit(1)
                        }
                    }
                }
                .padding()
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
            }
            Button("Done") { app.markPlanned(.plan); app.changed(); dismiss() }
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private static var skippedKey: String { "plan.left." + BrainDate.dayString(Date()) }

    private func load() async {
        guard let api = app.api else { return }
        do {
            let left = Set(UserDefaults.standard.stringArray(forKey: Self.skippedKey) ?? [])
            cards = try await api.plan().cards.filter { !left.contains($0.id) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// "Call Mom": snooze it or dismiss it (until the next keep-in-touch cycle), and it leaves the deck.
    private func nudge(_ c: PlanSuggestion, _ action: NudgeAction, _ days: Int?) async {
        guard let id = c.nudgeId else { return }
        let msg = action == .snooze ? "Snoozed until " + NudgeMenu.until(days ?? 1) : "Okay — it'll come back next cycle"
        if await app.run(msg, undo: { await app.run(nil) { try await $0.nudge(id, .clear) } }, {
            try await $0.nudge(id, action, days: days)
        }) {
            withAnimation { drop(c) }
        }
    }

    /// Left: no change, and not offered again today.
    private func leave(_ c: PlanSuggestion) -> Bool {
        var left = UserDefaults.standard.stringArray(forKey: Self.skippedKey) ?? []
        left.append(c.id)
        UserDefaults.standard.set(left, forKey: Self.skippedKey)
        drop(c)
        return true
    }

    /// Right (or a picked time): put it there. No time → today, anytime.
    private func schedule(_ c: PlanSuggestion, at date: Date?) async -> Bool {
        let day = BrainDate.dayString(date ?? Date())
        let time = date.map { String(BrainDate.timeString($0).prefix(5)) }
        let ok: Bool
        if let key = c.checkinKey {   // keep in touch: "Call Mom" becomes a reminder at that time
            ok = await app.run(nil) { _ = try await $0.checkin(key, due: day, dueTime: time) }
        } else if let id = c.entry.itemId {
            ok = await app.run(nil) { try await $0.reschedule(id, due: day, dueTime: time) }
        } else if let apple = c.entry.appleId {
            ok = await app.run(nil) { try await $0.appleMove(apple, due: day, dueTime: time) }
        } else {
            ok = false
        }
        guard ok else { return false }
        let when: String
        if let date {
            when = Calendar.current.isDateInToday(date) ? BrainDate.time(date) : BrainDate.niceDay(date)
        } else {
            when = "Anytime"
        }
        planned.append((c.entry.title, when))
        drop(c)
        return true
    }

    private func drop(_ c: PlanSuggestion) {
        cards?.removeAll { $0.id == c.id }
        handled += 1
    }

    private func breakDown(_ c: PlanSuggestion) async {
        guard let id = c.entry.itemId, let api = app.api else { return }
        breaking = id
        do {
            let b = try await api.breakdown(id)
            withAnimation { steps[id] = [b.firstStep] + b.steps.filter { $0 != b.firstStep } }
        } catch {
            app.show(error.localizedDescription, error: true)
        }
        breaking = nil
    }
}

/// One to-do to plan: why now, who it's for, the suggested time, and its steps once broken down.
private struct PlanSuggestionCard: View {
    let c: PlanSuggestion
    let steps: [String]?
    let breaking: Bool
    var breakDown: () -> Void
    var pick: () -> Void
    /// Keep-in-touch cards only: snooze / dismiss.
    var nudge: (NudgeAction, Int?) -> Void = { _, _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if let p = c.entry.person {
                    AvatarView(name: p.label, photo: p.photo, size: 26)
                }
                if let why = c.why {
                    Text(why.prefix(1).uppercased() + why.dropFirst())
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(c.entry.late ? Color.red : c.entry.category == "promise" ? Color.teal : Color.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            Text(c.entry.title).font(.title2.bold()).lineLimit(3)
            Label(c.suggestLabel, systemImage: "clock")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.accentColor.opacity(0.12), in: .capsule)
            if let steps, !steps.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(steps.prefix(5).enumerated()), id: \.offset) { i, s in
                        Label(s, systemImage: i == 0 ? "1.circle.fill" : "circle")
                            .font(i == 0 ? .subheadline.weight(.semibold) : .subheadline)
                            .foregroundStyle(i == 0 ? Color.primary : Color.secondary)
                            .lineLimit(2)
                    }
                }
            } else if let first = c.firstStep {
                Text("Start: " + first).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                if c.entry.itemId != nil {
                    Button(action: breakDown) {
                        Label(breaking ? "Breaking it down…" : (steps == nil ? "Break it down" : "Again"),
                              systemImage: "wand.and.stars")
                    }
                    .disabled(breaking)
                    .accessibilityIdentifier("plan-breakdown")
                }
                Button(action: pick) { Label("Day & time", systemImage: "calendar.badge.clock") }
                    .accessibilityIdentifier("plan-pick-time")
                if c.nudgeId != nil {
                    Menu {
                        NudgeMenu(dismissLabel: "Not This Time", act: nudge)
                    } label: {
                        Label("Not now", systemImage: "moon.zzz")
                    }
                    .accessibilityIdentifier("plan-nudge")
                }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
        }
        .padding(20)
    }
}

struct TimePickSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var done: (Date) async -> Void
    @State private var date: Date

    init(title: String, initial: Date? = nil, done: @escaping (Date) async -> Void) {
        self.title = title
        self.done = done
        _date = State(initialValue: initial ?? Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date())
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Time", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set") { Task { await done(date); dismiss() } }.bold()
                }
            }
        }
    }
}

// MARK: - Wrap up

/// What's still open from today (and anything overdue): Done, Tomorrow, Next week, No date, or Delete.
// MARK: - Wrap up: what's left from today, one card at a time

/// Swipe right: done. Swipe left: tomorrow. On the card: next week, no date, delete.
struct WrapUpSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var left: [TimelineEntry]?
    @State private var handled = 0
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if let left {
                    if left.isEmpty {
                        ContentUnavailableView {
                            Label("All wrapped up", systemImage: "moon.stars")
                        } description: {
                            Text(handled > 0 ? "Tomorrow starts clean." : "Nothing left over from today.")
                        } actions: {
                            Button("Done") { app.markPlanned(.wrapup); app.changed(); dismiss() }
                                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                        }
                    } else {
                        SwipeDeck(items: left, handled: handled,
                                  hint: "Right: done. Left: tomorrow.",
                                  yesLabel: "Done", yesSymbol: "checkmark", noLabel: "Tomorrow", noSymbol: "sunrise",
                                  yesStamp: "DONE", noStamp: "TOMORROW", noTint: .blue, cardHeight: 300) { e in
                            WrapCard(e: e) { what in Task { if await act(e, what) { drop(e) } } }
                        } row: { e in
                            HStack {
                                Text(e.title).font(.subheadline).lineLimit(1)
                                Spacer()
                                if e.late { Text("late").font(.caption).foregroundStyle(.red) }
                            }
                        } decide: { e, done in
                            let ok = await act(e, done ? .done : .tomorrow)
                            if ok { drop(e) }
                            return ok
                        }
                    }
                } else if let error {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error))
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Wrap Up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { app.markPlanned(.wrapup); app.changed(); dismiss() }.bold()
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard let api = app.api else { return }
        do {
            let t = try await api.timeline(day: nil)
            left = t.entries.filter { !$0.isEvent && !$0.done && ($0.carried || $0.late || $0.due == t.today) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func drop(_ e: TimelineEntry) {
        left?.removeAll { $0.id == e.id }
        handled += 1
    }

    enum What: String {
        case done = "Done", tomorrow = "Tomorrow", nextWeek = "Next week", noDate = "No date", delete = "Deleted"
    }

    private func act(_ e: TimelineEntry, _ what: What) async -> Bool {
        let cal = Calendar.current
        func day(_ n: Int) -> String { BrainDate.dayString(cal.date(byAdding: .day, value: n, to: Date()) ?? Date()) }
        let time = e.dueTime
        switch (what, e.itemId, e.appleId) {
        case (.done, let id?, _): return await app.run(nil) { try await $0.setDone(id, true) }
        case (.done, nil, let a?): return await app.run(nil) { try await $0.appleDone(a, done: true) }
        case (.tomorrow, let id?, _): return await app.run(nil) { try await $0.reschedule(id, due: day(1), dueTime: time ?? "09:00") }
        case (.tomorrow, nil, let a?): return await app.run(nil) { try await $0.appleMove(a, due: day(1), dueTime: time ?? "09:00") }
        case (.nextWeek, let id?, _): return await app.run(nil) { try await $0.reschedule(id, due: day(7), dueTime: time ?? "09:00") }
        case (.nextWeek, nil, let a?): return await app.run(nil) { try await $0.appleMove(a, due: day(7), dueTime: time ?? "09:00") }
        case (.noDate, let id?, _): return await app.run(nil) { try await $0.reschedule(id, due: nil) }
        case (.delete, let id?, _): return await app.run("Deleted") { try await $0.delete(id) }
        default: return false
        }
    }
}

private struct WrapCard: View {
    let e: TimelineEntry
    var other: (WrapUpSheet.What) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if let p = e.person { AvatarView(name: p.label, photo: p.photo, size: 26) }
                if let sub = subtitle {
                    Text(sub).font(.subheadline.weight(.semibold)).foregroundStyle(e.late ? Color.red : .secondary)
                }
                Spacer()
            }
            Text(e.title).font(.title2.bold()).lineLimit(3)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Button { other(.nextWeek) } label: { Label("Next week", systemImage: "calendar") }
                if e.itemId != nil {
                    Button { other(.noDate) } label: { Label("No date", systemImage: "tray") }
                    Button(role: .destructive) { other(.delete) } label: { Label("Delete", systemImage: "trash") }
                }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
        }
        .padding(20)
    }

    private var subtitle: String? {
        var parts: [String] = []
        if e.late, let d = BrainDate.day(e.due) { parts.append("Due " + BrainDate.niceDay(d)) }
        if let p = e.person?.label { parts.append(p) } else if let c = e.calendar { parts.append(c) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

struct PlanCard: View {
    @Environment(AppModel.self) private var app
    let kind: PlanKind
    let count: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: kind == .plan ? "sun.max.fill" : "moon.stars.fill")
                .font(.title3).foregroundStyle(kind == .plan ? Color.orange : Color.blue)
                .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(kind == .plan ? "Plan your day" : "Wrap up today").font(.subheadline.weight(.semibold))
                Text(kind == .plan ? "Give a few things a time · 1 minute"
                                   : "\(count) thing\(count == 1 ? "" : "s") left · decide where they go")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button { withAnimation { app.markPlanned(kind) } } label: {
                Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    .frame(width: 28, height: 28).background(Color(.tertiarySystemFill), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Not now")
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
        .contentShape(.rect)
        .onTapGesture { app.planSheet = kind }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { app.planSheet = kind }
        .accessibilityIdentifier("plan-card")
    }
}

// MARK: - More → Plan & Wrap Up

struct PlanHubView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        List {
            Section {
                Button { app.planSheet = .plan } label: {
                    Label { VStack(alignment: .leading, spacing: 2) {
                        Text("Plan today").foregroundStyle(.primary)
                        Text("Give a few to-dos a time on today's timeline").font(.footnote).foregroundStyle(.secondary)
                    } } icon: { IconTile(symbol: "sun.max.fill", color: .orange, size: 29) }
                }
                Button { app.planSheet = .wrapup } label: {
                    Label { VStack(alignment: .leading, spacing: 2) {
                        Text("Wrap up").foregroundStyle(.primary)
                        Text("Decide where today's leftovers go").font(.footnote).foregroundStyle(.secondary)
                    } } icon: { IconTile(symbol: "moon.stars.fill", color: .blue, size: 29) }
                }
            } footer: {
                Text("Today offers these as a card in the morning and evening. The times are in Settings → Daily Rhythm.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Plan & Wrap Up")
    }
}
