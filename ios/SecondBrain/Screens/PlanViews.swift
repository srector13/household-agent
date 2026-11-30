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

// MARK: - Plan today

struct PlanTodaySheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var today: Today?
    @State private var placed: [String: String] = [:]   // item id → "3:00 PM" / "Not today"
    @State private var picking: Item?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Give a few things a time and they go on today's timeline. Skip the rest — they'll keep.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                }
                if let t = today {
                    let list = t.candidates.filter { $0.isReminder }
                    if list.isEmpty {
                        ContentUnavailableView("Nothing to plan", systemImage: "checkmark.circle",
                                               description: Text("No loose to-dos right now. Enjoy it."))
                    }
                    Section {
                        ForEach(list) { it in
                            PlanRow(item: it, placed: placed[it.id]) { slot in await place(it, slot) }
                                .accessibilityIdentifier("plan-\(it.title)")
                        }
                    } header: {
                        if !list.isEmpty { Text("Suggestions") }
                    }
                } else if let error {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error))
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Plan Today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { app.markPlanned(.plan); dismiss() }.bold()
                }
            }
            .sheet(item: $picking) { it in
                TimePickSheet(title: it.title) { date in await place(it, .at(date)) }
                    .presentationDetents([.medium])
            }
        }
        .task {
            guard let api = app.api else { return }
            do { today = try await api.today() } catch { self.error = error.localizedDescription }
        }
    }

    enum Slot {
        case now, hour(Int), at(Date), pick, notToday
    }

    private func place(_ it: Item, _ slot: Slot) async {
        let cal = Calendar.current
        let date: Date
        switch slot {
        case .pick:
            picking = it
            return
        case .notToday:
            placed[it.id] = "Not today"
            return
        case .now:
            let m = cal.component(.minute, from: Date())
            date = cal.date(byAdding: .minute, value: (15 - m % 15) % 15, to: Date()) ?? Date()
        case .hour(let h):
            date = cal.date(bySettingHour: h, minute: 0, second: 0, of: Date()) ?? Date()
        case .at(let d):
            date = d
        }
        let day = BrainDate.dayString(date)
        let time = String(BrainDate.timeString(date).prefix(5))
        let id = it.id
        if await app.run(nil, { try await $0.reschedule(id, due: day, dueTime: time) }) {
            withAnimation { placed[id] = BrainDate.time(date) }
        }
    }
}

private struct PlanRow: View {
    let item: Item
    let placed: String?
    var place: (PlanTodaySheet.Slot) async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.body.weight(.medium))
                    if let why = item.why ?? item.firstStep.map({ "Start: \($0)" }) {
                        Text(why.prefix(1).uppercased() + why.dropFirst()).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let placed {
                    Label(placed, systemImage: placed == "Not today" ? "moon.zzz" : "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(placed == "Not today" ? Color.secondary : Color.green)
                        .labelStyle(.titleAndIcon)
                }
            }
            if placed == nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip("Now") { await place(.now) }
                        ForEach(hours, id: \.self) { h in chip(label(h)) { await place(.hour(h)) } }
                        chip("Pick…") { await place(.pick) }
                        chip("Not today", quiet: true) { await place(.notToday) }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    /// The next few useful hours: noon, 3 PM, 7 PM — whichever are still ahead.
    private var hours: [Int] {
        let now = Calendar.current.component(.hour, from: Date())
        return [12, 15, 19].filter { $0 > now }
    }

    private func label(_ h: Int) -> String {
        let d = Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: Date()) ?? Date()
        return d.formatted(.dateTime.hour())
    }

    private func chip(_ title: String, quiet: Bool = false, _ action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Text(title).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(quiet ? Color(.tertiarySystemFill) : Color.accentColor.opacity(0.14), in: .capsule)
                .foregroundStyle(quiet ? Color.secondary : Color.accentColor)
        }
        .buttonStyle(.plain)
    }
}

private struct TimePickSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var done: (Date) async -> Void
    @State private var date = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()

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
struct WrapUpSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var left: [TimelineEntry]?
    @State private var handled: [String: String] = [:]
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                if let left {
                    if left.isEmpty {
                        ContentUnavailableView("All wrapped up", systemImage: "moon.stars",
                                               description: Text("Nothing left over from today."))
                    } else {
                        Section {
                            Text("Decide where each of these goes, so tomorrow starts clean.")
                                .font(.subheadline).foregroundStyle(.secondary)
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                        }
                        Section("Left from today · \(left.count - handled.count)") {
                            ForEach(left) { e in
                                WrapRow(e: e, handled: handled[e.id]) { what in await act(e, what) }
                            }
                        }
                    }
                } else if let error {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error))
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Wrap Up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { app.markPlanned(.wrapup); dismiss() }.bold()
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

    enum What: String {
        case done = "Done", tomorrow = "Tomorrow", nextWeek = "Next week", noDate = "No date", delete = "Deleted"
    }

    private func act(_ e: TimelineEntry, _ what: What) async {
        let cal = Calendar.current
        func day(_ n: Int) -> String { BrainDate.dayString(cal.date(byAdding: .day, value: n, to: Date()) ?? Date()) }
        let time = e.dueTime
        let ok: Bool
        switch (what, e.itemId, e.appleId) {
        case (.done, let id?, _): ok = await app.run(nil) { try await $0.setDone(id, true) }
        case (.done, nil, let a?): ok = await app.run(nil) { try await $0.appleDone(a, done: true) }
        case (.tomorrow, let id?, _): ok = await app.run(nil) { try await $0.reschedule(id, due: day(1), dueTime: time ?? "09:00") }
        case (.tomorrow, nil, let a?): ok = await app.run(nil) { try await $0.appleMove(a, due: day(1), dueTime: time ?? "09:00") }
        case (.nextWeek, let id?, _): ok = await app.run(nil) { try await $0.reschedule(id, due: day(7), dueTime: time ?? "09:00") }
        case (.nextWeek, nil, let a?): ok = await app.run(nil) { try await $0.appleMove(a, due: day(7), dueTime: time ?? "09:00") }
        case (.noDate, let id?, _): ok = await app.run(nil) { try await $0.reschedule(id, due: nil) }
        case (.delete, let id?, _): ok = await app.run(nil) { try await $0.delete(id) }
        default: ok = false
        }
        if ok { withAnimation { handled[e.id] = what.rawValue } }
    }
}

private struct WrapRow: View {
    let e: TimelineEntry
    let handled: String?
    var act: (WrapUpSheet.What) async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.title).font(.body.weight(.medium)).strikethrough(handled == "Done" || handled == "Deleted")
                    if let sub = subtitle { Text(sub).font(.subheadline).foregroundStyle(e.late ? Color.red : .secondary) }
                }
                Spacer()
                if let handled {
                    Text(handled).font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                }
            }
            if handled == nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip("Done", "checkmark", .green) { await act(.done) }
                        chip("Tomorrow", "sunrise", .accentColor) { await act(.tomorrow) }
                        chip("Next week", "calendar", .accentColor) { await act(.nextWeek) }
                        if e.itemId != nil {
                            chip("No date", "tray", .secondary) { await act(.noDate) }
                            chip("Delete", "trash", .red) { await act(.delete) }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var subtitle: String? {
        var parts: [String] = []
        if e.late, let d = BrainDate.day(e.due) { parts.append("Due " + BrainDate.niceDay(d)) }
        if let p = e.person?.label { parts.append(p) } else if let c = e.calendar { parts.append(c) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func chip(_ title: String, _ symbol: String, _ color: Color, _ action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Label(title, systemImage: symbol).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(color.opacity(0.14), in: .capsule)
                .foregroundStyle(color)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - The card on Today

/// "Plan your day" in the morning, "Wrap up" in the evening — once a day each, dismissible.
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
