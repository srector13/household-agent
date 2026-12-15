import SecondBrainKit
import SwiftUI

/// One person: who they are and when you last talked, Message / Call / Ask / Add, then what's coming up,
/// what's open between you, gift ideas (and what you gave), about, dates, keep in touch and a timeline.
struct PersonDetailList: View {
    @Environment(AppModel.self) private var app
    let d: PersonDetail
    @State private var asking = false
    @State private var addingDate = false
    @State private var showAllOpen = false

    var body: some View {
        let p = d.person
        List {
            Section {
                header(p)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 8, trailing: 4))
            }

            if let up = d.comingUp, !up.isEmpty {
                Section {
                    ForEach(up) { c in ComingUpRow(c: c) }
                } header: { HeaderRow("Coming Up") }
                .headerProminence(.increased)
            }

            let open = d.promises.count + d.waiting.count + d.todos.count + (d.owesReply == nil ? 0 : 1)
            if open > 0 {
                Section {
                    if let r = d.owesReply { OwedReplyRow(r: r, label: p.label, handle: p.handle) }
                    // Promises first, then what they owe you, then the rest; a long list folds after five.
                    let items = d.promises + d.waiting + d.todos
                    let shown = showAllOpen || items.count <= 6 ? items : Array(items.prefix(5))
                    ForEach(shown) { it in ReminderRow(item: it, showPerson: false) }
                    if shown.count < items.count {
                        Button("Show all \(items.count)") { withAnimation { showAllOpen = true } }
                            .font(.subheadline.weight(.semibold))
                            .accessibilityIdentifier("person-open-all")
                    }
                } header: {
                    HeaderRow("Open Between You", detail: "\(open)")
                }
                .headerProminence(.increased)
            }

            let given = d.giftsGiven ?? []
            if !d.gifts.isEmpty || !given.isEmpty {
                Section {
                    ForEach(d.gifts) { it in ReminderRow(item: it, showPerson: false, showCollection: false) }
                    ForEach(given) { g in
                        Label {
                            HStack {
                                Text(g.title).foregroundStyle(.secondary)
                                Spacer()
                                Text("Given" + (BrainDate.parse(g.at).map { " · " + BrainDate.relativeDay($0) } ?? ""))
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "checkmark").foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    HeaderRow("Gift Ideas", detail: d.gifts.isEmpty ? nil : "\(d.gifts.count)")
                }
                .headerProminence(.increased)
            }

            if !p.group { AboutSection(key: p.key, label: p.label, profile: d.profile) }

            if !p.group, d.dates != nil {
                DatesSection(key: p.key, label: p.label, dates: d.dates ?? [], profile: d.profile, adding: $addingDate)
                KeepInTouchSection(person: p)
            }

            section("Things to Remember", d.facts)
            section("Saved", d.other)

            if let tl = d.timeline, !tl.isEmpty {
                TimelineSection(moments: tl)
            } else if !d.messages.isEmpty {
                Section {
                    ForEach(d.messages) { m in
                        NavigationLink(value: Route.event(m.eventId)) { Bubble(m: m) }
                            .listRowSeparator(.hidden)
                    }
                } header: { HeaderRow("Recent Messages") }
                .headerProminence(.increased)
            }

            if !d.done.isEmpty {
                Section {
                    ForEach(d.done) { it in ReminderRow(item: it, showPerson: false) }
                } header: { HeaderRow("Done Lately") }
                .headerProminence(.increased)
            }
        }
        .listStyle(.insetGrouped)
        .sheet(isPresented: $asking) {
            AskView(about: (key: p.key, label: p.label, photo: p.photo))
        }
    }

    private func header(_ p: Person) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                EditablePhoto(hasPhoto: p.photo != nil, save: { data in
                    _ = await app.run(data == nil ? "Photo removed" : "Photo updated") {
                        _ = try await $0.setPersonPhoto(p.key, photo: data)
                    }
                }) {
                    AvatarView(name: p.label, photo: p.photo, size: 72, symbol: p.group ? "person.3.fill" : nil)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.label).font(.title.bold()).lineLimit(1).minimumScaleFactor(0.7)
                    if !caption.isEmpty { Text(caption).font(.subheadline).foregroundStyle(.secondary).lineLimit(2) }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                if let h = p.handle, !p.group {
                    PersonAction(title: "Message", symbol: "message.fill", primary: true,
                                 url: URL(string: "sms:\(h.filter { !$0.isWhitespace })"))
                    if !h.contains("@") {
                        PersonAction(title: "Call", symbol: "phone.fill", url: URL(string: "tel:\(h.filter { $0.isNumber || $0 == "+" })"))
                    } else {
                        PersonAction(title: "Mail", symbol: "envelope.fill", url: URL(string: "mailto:\(h)"))
                    }
                }
                PersonAction(title: "Ask", symbol: "sparkle.magnifyingglass") { asking = true }
                    .accessibilityIdentifier("person-ask")
                PersonAction(title: "Add", symbol: "plus") { app.startCapture(dictate: false, seed: "For \(p.label): ") }
                    .accessibilityIdentifier("person-add")
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [Item]) -> some View {
        if !items.isEmpty {
            Section {
                ForEach(items) { it in ReminderRow(item: it, showPerson: false) }
            } header: {
                HeaderRow(title, detail: "\(items.count)")
            }
            .headerProminence(.increased)
        }
    }

    /// "Wife · last talked 2h ago"
    private var caption: String {
        let p = d.person
        var parts: [String] = []
        if let r = d.profile?.relationship?.nonEmpty ?? p.relationship?.nonEmpty { parts.append(r) }
        else if let c = p.contactName, c != p.label { parts.append(c) }
        if let last = p.lastTalked ?? p.last { parts.append("last talked \(BrainDate.ago(last))") }
        else if p.mentioned { parts.append("mentioned in your messages") }
        return parts.joined(separator: " · ")
    }
}

/// Message / Call / Ask / Add under their name.
private struct PersonAction: View {
    let title: String
    let symbol: String
    var primary = false
    var url: URL?
    var action: (() -> Void)?

    init(title: String, symbol: String, primary: Bool = false, url: URL?) {
        self.title = title; self.symbol = symbol; self.primary = primary; self.url = url
    }

    init(title: String, symbol: String, action: @escaping () -> Void) {
        self.title = title; self.symbol = symbol; self.action = action
    }

    var body: some View {
        if let url {
            if primary {
                Link(destination: url) { label }.buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 14))
            } else {
                Link(destination: url) { label }.buttonStyle(.bordered).buttonBorderShape(.roundedRectangle(radius: 14))
            }
        } else if let action {
            Button(action: action) { label }
                .buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: 14))
        }
    }

    private var label: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.body.weight(.semibold))
            Text(title).font(.caption.weight(.medium))
        }
        .frame(maxWidth: .infinity, minHeight: 50)
    }
}

private struct ComingUpRow: View {
    let c: PersonDetail.ComingUp

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: c.kind == "date" ? "gift.fill" : "calendar")
                .font(.subheadline.weight(.semibold)).foregroundStyle(c.kind == "date" ? Color.pink : Color.green)
                .frame(width: 30, height: 30)
                .background((c.kind == "date" ? Color.pink : Color.green).opacity(0.14), in: .rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(c.title).font(.subheadline.weight(.semibold))
                Text([days, c.detail].compactMap { $0 }.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var days: String? {
        guard let d = c.days else { return nil }
        return d == 0 ? "Today" : d == 1 ? "Tomorrow" : "In \(d) days"
    }
}

/// "Can you pick up Emma at 3?" — she asked and you haven't answered.
private struct OwedReplyRow: View {
    let r: PersonDetail.OwedReply
    let label: String
    let handle: String?
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("“\(r.text)”").font(.subheadline).lineLimit(2)
                Text("\(label) asked \(BrainDate.ago(r.at))").font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if let h = handle, let u = URL(string: "sms:\(h.filter { !$0.isWhitespace })") {
                Button("Reply") { openURL(u) }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.small)
            }
        }
    }
}

/// Birthday and anniversary from Contacts, dates it learned or you added; add your own.
private struct DatesSection: View {
    @Environment(AppModel.self) private var app
    let key: String
    let label: String
    let dates: [PersonDate]
    let profile: PersonProfile?
    @Binding var adding: Bool

    var body: some View {
        Section {
            ForEach(dates) { d in
                HStack {
                    Text(d.label)
                    Spacer()
                    Text(detail(d)).font(.subheadline).foregroundStyle(.secondary)
                }
                .swipeActions {
                    if d.source != "contacts" {
                        Button("Remove", role: .destructive) { Task { await remove(d) } }
                    }
                }
            }
            Button("Add a Date", systemImage: "plus") { adding = true }
                .accessibilityIdentifier("person-add-date")
        } header: {
            HeaderRow("Dates")
        } footer: {
            Text("You get a heads-up two weeks before, the day before and on the day — with any gift ideas saved.")
        }
        .headerProminence(.increased)
        .sheet(isPresented: $adding) {
            AddDateSheet(label: label) { line in await add(line) }
                .presentationDetents([.medium])
        }
    }

    private func detail(_ d: PersonDate) -> String {
        var parts = [BrainDate.shortDay(d.on) ?? BrainDate.shortDay(d.date.count == 5 ? "2000-" + d.date : d.date) ?? d.date]
        if let days = d.days, days <= 30 { parts.append(d.whenText) }
        parts.append(d.source == "contacts" ? "from Contacts" : "from your texts")
        return parts.joined(separator: " · ")
    }

    private func add(_ line: String) async -> Bool {
        let all = (profile?.dates ?? []) + [line]
        return await app.run("Date added") { _ = try await $0.setProfile(key, ["dates": .array(all.map(JSONValue.string))]) }
    }

    private func remove(_ d: PersonDate) async {
        let all = (profile?.dates ?? []).filter { !$0.lowercased().hasPrefix(d.label.lowercased() + ":") }
        await app.run("Removed") { _ = try await $0.setProfile(key, ["dates": .array(all.map(JSONValue.string))]) }
    }
}

private struct AddDateSheet: View {
    @Environment(\.dismiss) private var dismiss
    let label: String
    var save: (String) async -> Bool
    @State private var name = "Anniversary"
    @State private var date = Date()
    @State private var yearly = true
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("What", text: $name).textInputAutocapitalization(.words)
                DatePicker("When", selection: $date, displayedComponents: .date)
                Toggle("Every year", isOn: $yearly)
            }
            .navigationTitle("Date for \(label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        Task {
                            busy = true
                            let day = BrainDate.dayString(date)
                            let what = name.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ":", with: "")
                            if await save("\(what): \(yearly ? String(day.dropFirst(5)) : day)") { dismiss() }
                            busy = false
                        }
                    }
                    .bold().disabled(busy || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

/// Keep in touch: every week / 2 weeks / month / 3 months. Past it, they show in Needs attention
/// and as a card in Plan my day.
private struct KeepInTouchSection: View {
    @Environment(AppModel.self) private var app
    let person: Person
    @State private var days: Int?

    static let choices: [(String, Int?)] = [("Off", nil), ("Every week", 7), ("Every 2 weeks", 14),
                                            ("Every month", 30), ("Every 3 months", 90)]

    var body: some View {
        Section {
            Picker("How often", selection: Binding(get: { days ?? person.cadenceDays ?? 0 }, set: { change($0 == 0 ? nil : $0) })) {
                ForEach(Self.choices, id: \.0) { c in Text(c.0).tag(c.1 ?? 0) }
                if let d = person.cadenceDays, !Self.choices.contains(where: { $0.1 == d }) {
                    Text("Every \(d) days").tag(d)
                }
            }
            .accessibilityIdentifier("person-cadence")
            if let t = person.lastTalked ?? person.last {
                LabeledContent("Last talked", value: BrainDate.ago(t))
            }
        } header: {
            HeaderRow("Keep in Touch")
        } footer: {
            Text("Texts and calls count. When it's been longer, \(person.label) shows up in Needs attention and as a card in Plan my day.")
        }
        .headerProminence(.increased)
    }

    private func change(_ d: Int?) {
        days = d ?? 0
        Task {
            let label = person.label
            await app.run(d.map { _ in "You'll be reminded to keep in touch with \(label)" } ?? "Keep in touch off") {
                _ = try await $0.setCadence(person.key, days: d)
            }
        }
    }
}

/// Messages, things added, events and what got done, by day.
private struct TimelineSection: View {
    let moments: [PersonDetail.Moment]

    var body: some View {
        let days = grouped
        ForEach(days, id: \.0) { day, ms in
            Section {
                ForEach(ms) { m in
                    if let ev = m.eventId {
                        NavigationLink(value: Route.event(ev)) { MomentRow(m: m) }
                    } else {
                        MomentRow(m: m)
                    }
                }
            } header: {
                if day == days.first?.0 { HeaderRow("Timeline", detail: day) } else { Text(day) }
            }
            .headerProminence(day == days.first?.0 ? .increased : .standard)
        }
    }

    private var grouped: [(String, [PersonDetail.Moment])] {
        var order: [String] = []
        var by: [String: [PersonDetail.Moment]] = [:]
        for m in moments.prefix(30) {
            let k = BrainDate.parse(m.at).map { BrainDate.niceDay($0) } ?? "Earlier"
            if by[k] == nil { order.append(k) }
            by[k, default: []].append(m)
        }
        return order.map { ($0, by[$0]!) }
    }
}

private struct MomentRow: View {
    let m: PersonDetail.Moment

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: m.symbol).font(.footnote.weight(.semibold)).foregroundStyle(tint)
                .frame(width: 26, height: 26).background(tint.opacity(0.14), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(m.kind == "message" || m.kind == "sent" ? "“\(m.title)”" : m.title).font(.subheadline).lineLimit(2)
                Text(sub).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var tint: Color {
        switch m.kind {
        case "message": .blue
        case "sent": .cyan
        case "added": .teal
        case "event": .green
        default: .gray
        }
    }

    private var sub: String {
        let t = BrainDate.parse(m.at).map { BrainDate.time($0) } ?? ""
        let what = ["message": "Message", "sent": "You", "added": "Added", "event": "Event", "done": "Done"][m.kind] ?? m.kind.capitalized
        return t.isEmpty ? what : "\(what) · \(t)"
    }
}

private struct Bubble: View {
    let m: PersonDetail.ChatMessage

    var body: some View {
        HStack {
            if m.fromMe { Spacer(minLength: 40) }
            Text(m.text)
                .font(.subheadline)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .foregroundStyle(m.fromMe ? Color.white : Color.primary)
                .background(m.fromMe ? Color.blue : Color(uiColor: .systemGray5), in: .rect(cornerRadius: 18))
            if !m.fromMe { Spacer(minLength: 40) }
        }
    }
}
