import SecondBrainKit
import SwiftUI

// MARK: - iPad: a reminder's details beside the timeline

/// The panel on the right of Today (iPad). Everything the iPhone's tap-sheet does, plus the details,
/// steps and the message it came from — without leaving the day.
struct EntryInspector: View {
    @Environment(AppModel.self) private var app
    let e: TimelineEntry

    @State private var item: Item?
    @State private var editing = false
    @State private var picking = false
    @State private var confirmDelete = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(kind).font(.footnote.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
                        Spacer()
                        Button { withAnimation(.snappy) { app.inspect = nil } } label: {
                            Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close")
                    }
                    HStack(alignment: .top, spacing: 12) {
                        Button { Task { await app.setDone(e, !e.done) } } label: {
                            Image(systemName: e.done ? "checkmark.circle.fill" : "circle")
                                .font(.title2).foregroundStyle(e.done ? Color.accentColor : Color.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(e.done ? "Mark not done" : "Mark done")
                        Text(item?.title ?? e.title).font(.title2.bold())
                            .strikethrough(e.done)
                    }
                    if let short = item?.shortTitle ?? e.shortTitle, !short.isEmpty {
                        Text("Lock Screen: “\(short)”")
                            .font(.footnote).foregroundStyle(.secondary)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Color(.tertiarySystemFill), in: .capsule)
                    }
                    if let also = e.alsoOnText {
                        Label(also + " — that copy is hidden", systemImage: "calendar.badge.checkmark")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                if let p = e.person {
                    Button { app.tab = .people; app.navigate(.person(p.key), in: .people) } label: {
                        LabeledContent(item?.category == "waiting" ? "Waiting on" : "Person") {
                            HStack(spacing: 6) {
                                AvatarView(name: p.label, photo: p.photo, size: 22)
                                Text(p.label)
                            }
                        }
                    }
                    .tint(.primary)
                }
                LabeledContent("Due", value: due)
                if let item, item.repeatRule != nil {
                    LabeledContent("Repeat", value: RepeatChoice.find(RepeatChoice.key(for: item.repeatRule)).label)
                }
                if let l = item?.list ?? e.calendar { LabeledContent("List", value: l) }
            }

            if let item, item.isReminder, item.isOpen, item.collection == nil {
                StepsChecklist(item: item)
            }

            if let notes = item?.myNotes, !notes.isEmpty {
                Section("Notes") { Text(notes) }
            }

            if let o = item?.origin {
                Section("Where It Came From") {
                    Text("“\(o.text)”").italic()
                    if let ev = item?.originEventId {
                        Button {
                            app.paths[.home, default: []].append(.event(ev))
                        } label: {
                            Label("Open \(o.fromMe ? "your" : (o.sender.map { "\($0)'s" } ?? "the")) message",
                                  systemImage: "message")
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .safeAreaInset(edge: .bottom) { actions }
        .task(id: [AnyHashable(e.id), AnyHashable(app.tick)]) { await load() }
        .sheet(isPresented: $editing) { if let id = e.itemId { ItemEditSheet(itemId: id) } }
        .sheet(isPresented: $picking) {
            TimePickSheet(title: e.title) { date in await app.move(e, to: date) }
                .presentationDetents([.large])   // the calendar + time don't fit a half sheet
        }
        .onChange(of: app.inspectEdit) { _, on in
            if on { editing = e.itemId != nil; app.inspectEdit = false }
        }
        .confirmationDialog("Delete “\(e.title)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                guard let id = e.itemId else { return }
                app.inspect = nil
                Task {
                    await app.run("Deleted", undo: { await app.run("Restored") { try await $0.restore(id) } }) {
                        try await $0.delete(id)
                    }
                }
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button { Task { await app.setDone(e, !e.done) } } label: {
                Label(e.done ? "Not Done" : "Done", systemImage: "checkmark").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.return, modifiers: .command)
            Menu {
                Button("Later Today", systemImage: "clock.arrow.circlepath") { Task { await app.moveQuick(e, "later") } }
                if Calendar.current.component(.hour, from: Date()) < 18 {
                    Button("This Evening", systemImage: "moon") { Task { await app.moveQuick(e, "tonight") } }
                }
                Button("Tomorrow", systemImage: "sunrise") { Task { await app.moveQuick(e, "tomorrow") } }
                Button("Next Week", systemImage: "calendar") { Task { await app.moveQuick(e, "nextweek") } }
                Divider()
                Button("Pick a Date & Time…", systemImage: "calendar.badge.clock") { picking = true }
            } label: {
                Label("Move", systemImage: "arrow.right").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            if e.itemId != nil {
                Menu {
                    Button("Edit…", systemImage: "pencil") { editing = true }
                    Button("Focus on This", systemImage: "scope") { app.focusItem = e.itemId }
                    if e.ours {
                        Divider()
                        Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 28)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("More")
            }
        }
        .controlSize(.large)
        .buttonBorderShape(.capsule)
        .padding(14)
        .background(.bar)
    }

    private var kind: String {
        switch e.category {
        case "promise": return "Promise"
        case "waiting": return "Waiting on"
        default: return e.ours ? "Reminder · added by your brain" : "Reminder"
        }
    }

    private var due: String {
        // Overdue and carried items sit at the now line; show when they were actually due.
        if e.late || e.carried { return BrainDate.due(e.due, e.dueTime) ?? "No date" }
        if let a = e.atDate, e.dueTime != nil || !e.allDay {
            return "\(BrainDate.niceDay(a)), \(BrainDate.time(a))"
        }
        return BrainDate.due(e.due, e.dueTime) ?? "No date"
    }

    private func load() async {
        guard let id = e.itemId, let api = app.api else { item = nil; return }
        if item?.id != id { item = nil }
        item = try? await api.item(id)
    }
}

// MARK: - iPad: the column beside the timeline

/// Anytime to-dos and the week's weather, next to the timeline when there's room.
struct SideColumn: View {
    @Environment(AppModel.self) private var app
    let anytime: [TimelineEntry]
    let isToday: Bool
    @State private var weather: WeatherInfo?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !anytime.isEmpty {
                Text(isToday ? "Anytime Today" : "Anytime").font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary).textCase(.uppercase)
                    .padding(.horizontal, 6).padding(.top, 6)
                VStack(spacing: 0) {
                    ForEach(anytime) { e in
                        AnytimeRow(e: e)
                        if e.id != anytime.last?.id { Divider().padding(.leading, 48) }
                    }
                }
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: Radius.card, style: .continuous))
            }
            if let days = weather?.days, !days.isEmpty {
                Text("This Week").font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary).textCase(.uppercase)
                    .padding(.horizontal, 6).padding(.top, 6)
                HStack(spacing: 2) {
                    ForEach(days.prefix(5)) { d in WeatherDayCell(d: d) }
                }
                .padding(8)
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: Radius.card, style: .continuous))
            }
        }
        .task(id: app.tick) { weather = try? await app.api?.weather() }
    }
}

private struct AnytimeRow: View {
    @Environment(AppModel.self) private var app
    let e: TimelineEntry

    var body: some View {
        HStack(spacing: 12) {
            Button { Task { await app.setDone(e, !e.done) } } label: {
                Image(systemName: e.done ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(e.done ? Color.accentColor : Color.secondary.opacity(0.7))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(e.done ? "Mark not done" : "Mark done")
            VStack(alignment: .leading, spacing: 1) {
                Text(e.title).strikethrough(e.done).foregroundStyle(e.done ? .secondary : .primary).lineLimit(2)
                if let p = e.person { Text(p.label).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(app.inspect?.id == e.id ? Color.accentColor.opacity(0.12) : .clear)
        .contentShape(.rect)
        .onTapGesture { withAnimation(.snappy) { app.learnedInline = false; app.inspect = e } }
    }
}

struct WeatherDayCell: View {
    let d: WeatherDay

    var body: some View {
        let wet = d.rainPct >= 50
        VStack(spacing: 4) {
            Text(weekday).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Image(systemName: WeatherSymbol.name(d.code, rain: d.rainPct))
                .symbolRenderingMode(.multicolor).font(.title3)
            Text(d.high.map { "\($0)°" } ?? "–").font(.subheadline.weight(.semibold))
            Text(wet ? "\(d.rainPct)%" : (d.low.map { "\($0)°" } ?? ""))
                .font(.caption).foregroundStyle(wet ? .orange : .secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(wet ? Color.orange.opacity(0.14) : .clear, in: .rect(cornerRadius: Radius.inner, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var weekday: String {
        guard let day = BrainDate.day(d.date) else { return "" }
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE")
        return f.string(from: day)
    }
}
