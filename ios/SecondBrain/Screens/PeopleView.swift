import SecondBrainKit
import SwiftUI

struct PeopleView: View {
    @Environment(AppModel.self) private var app
    @State private var picked: PickedContact?
    @State private var query = ""

    var body: some View {
        Loader(saveAs: "people.v2", { api in try await api.peopleHome() }) { d in
            PeopleHome(d: d, query: query)
        }
        .navigationTitle("People")
        .searchable(text: $query, prompt: "Search people")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { ContactPicker.present { picked = $0 } } label: { Image(systemName: "person.badge.plus") }
                    .accessibilityLabel("Add someone from Contacts")
                    .accessibilityIdentifier("add-person")
            }
        }
        .sheet(item: $picked) { c in AddPersonSheet(contact: c) }
    }
}

/// Needs attention first (owed replies, late promises, birthdays, keep-in-touch), then everyone by group:
/// family as faces, the rest as rows that say why they matter right now.
private struct PeopleHome: View {
    @Environment(AppModel.self) private var app
    let d: PeopleList
    var query = ""

    private let columns = [GridItem(.adaptive(minimum: 78, maximum: 110), spacing: 8)]

    var body: some View {
        let people = filtered
        let watched = people.filter { !$0.mentioned }
        let mentioned = people.filter(\.mentioned)
        List {
            if d.people.isEmpty {
                ContentUnavailableView {
                    Label("No one yet", systemImage: "person.2")
                } description: {
                    Text("Tap + to pick someone from Contacts. Second Brain starts reading your texts with them right away.")
                }
            }
            if query.isEmpty, let att = d.attention, !att.isEmpty {
                Section {
                    ForEach(att) { a in AttentionRow(a: a, person: d.people.first { $0.key == a.key }) }
                } header: {
                    HeaderRow("Needs Attention", detail: "\(att.count)")
                }
                .headerProminence(.increased)
            }
            ForEach(sections(watched), id: \.0.key) { sec, ps in
                Section {
                    if sec.key == "family" {
                        LazyVGrid(columns: columns, alignment: .center, spacing: 16) {
                            ForEach(ps) { p in Face(p: p) }
                        }
                        .padding(.vertical, 8)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
                    } else {
                        ForEach(ps) { p in PersonLine(p: p) }
                    }
                } header: {
                    HeaderRow(sec.title)
                }
                .headerProminence(.increased)
            }
            if !mentioned.isEmpty {
                Section {
                    ForEach(mentioned) { p in PersonLine(p: p) }
                } header: {
                    HeaderRow("Also Mentioned")
                }
                .headerProminence(.increased)
            }
        }
        .listStyle(.insetGrouped)
        .accessibilityIdentifier("people-grid")
    }

    private var filtered: [Person] {
        guard let q = query.nonEmpty?.lowercased() else { return d.people }
        return d.people.filter { ($0.label + " " + ($0.contactName ?? "") + " " + ($0.relationship ?? "")).lowercased().contains(q) }
    }

    /// The brain's sections in order (older brains: everyone in one "Watched" group).
    private func sections(_ people: [Person]) -> [(PeopleSection, [Person])] {
        let secs = d.sections ?? [PeopleSection(key: "other", title: "Watched")]
        return secs.compactMap { sec in
            let ps = people.filter { ($0.section ?? "other") == sec.key }
            return ps.isEmpty ? nil : (sec, ps)
        }
    }
}

/// "Sarah asked you something · Reply", "Mom's birthday in 9 days · Gifts", "Call Mom? · Call".
private struct AttentionRow: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    let a: PeopleAttention
    let person: Person?

    var body: some View {
        HStack(spacing: 12) {
            Button { app.navigate(.person(a.key), in: .people) } label: {
                HStack(spacing: 12) {
                    AvatarView(name: a.label, photo: a.photo ?? person?.photo, size: 38)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: a.symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                .frame(width: 18, height: 18).background(tint, in: .circle)
                                .overlay(Circle().stroke(Color(.secondarySystemGroupedBackground), lineWidth: 2))
                                .offset(x: 3, y: 3)
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                        if let s = a.subtitle { Text(s).font(.footnote).foregroundStyle(.secondary).lineLimit(2) }
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if let action = a.action {
                Button(action) { act() }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small).tint(tint)
                    .accessibilityIdentifier("attention-\(a.kind)")
            }
        }
        // Not now: snooze it, or dismiss it (a keep-in-touch nudge comes back next cycle).
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if a.nudgeId != nil {
                Button { Task { await nudge(.dismiss) } } label: { Label(dismissLabel, systemImage: "xmark") }
                    .tint(.gray)
                Button { Task { await nudge(.snooze, days: 3) } } label: { Label("Snooze", systemImage: "moon.zzz") }
                    .tint(.blue)
            }
        }
        .contextMenu {
            if a.nudgeId != nil { NudgeMenu(dismissLabel: dismissLabel) { action, days in Task { await nudge(action, days: days) } } }
        }
    }

    private var dismissLabel: String { a.kind == "checkin" ? "Not This Time" : "Dismiss" }

    private func nudge(_ action: NudgeAction, days: Int? = nil) async {
        guard let id = a.nudgeId else { return }
        let msg: String
        switch action {
        case .snooze: msg = "Snoozed until " + NudgeMenu.until(days ?? 1)
        case .dismiss: msg = a.kind == "checkin" ? "Okay — it'll come back next cycle" : "Dismissed"
        case .clear: msg = "Back"
        }
        await app.run(msg, undo: { await app.run(nil) { try await $0.nudge(id, .clear) } }) {
            try await $0.nudge(id, action, days: days)
        }
    }

    private var tint: Color {
        switch a.kind {
        case "reply": .blue
        case "waiting": .orange
        case "date": .pink
        default: .green
        }
    }

    /// Reply / Call open Messages or the phone; everything else opens their page.
    private func act() {
        let h = person?.handle
        switch a.kind {
        case "reply" where h != nil:
            if let u = URL(string: "sms:\(h!.filter { !$0.isWhitespace })") { openURL(u) }
        case "checkin" where h != nil && !h!.contains("@"):
            if let u = URL(string: "tel:\(h!.filter { $0.isNumber || $0 == "+" })") { openURL(u) }
        default:
            app.navigate(.person(a.key), in: .people)
        }
    }
}

/// A row under School / Providers / Others: who, and the one thing that matters about them now.
private struct PersonLine: View {
    @Environment(AppModel.self) private var app
    let p: Person

    var body: some View {
        Button { app.navigate(.person(p.key), in: .people) } label: {
            HStack(spacing: 12) {
                AvatarView(name: p.label, photo: p.photo, size: 34, symbol: p.group ? "person.3.fill" : nil)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.label)
                    if let s = PersonCaption.line(p) { Text(s).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer()
                let open = p.promises + p.waiting + p.todos
                if open > 0 { Text("\(open)").font(.subheadline).foregroundStyle(.secondary).monospacedDigit() }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .tint(.primary)
    }
}

enum PersonCaption {
    /// "Emma's teacher · birthday in 5 days", "Last talked 3 days ago".
    static func line(_ p: Person) -> String? {
        var parts: [String] = []
        if let r = p.relationship?.nonEmpty { parts.append(r) }
        if let nd = p.nextDate, let days = nd.days, days <= 30 { parts.append("\(nd.label.lowercased()) \(nd.whenText)") }
        else if let t = p.lastTalked ?? p.last { parts.append("talked \(BrainDate.ago(t))") }
        else if p.mentioned { parts.append("mentioned in messages") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

private struct Face: View {
    @Environment(AppModel.self) private var app
    let p: Person

    var body: some View {
        let open = p.promises + p.waiting + p.todos
        // A button, not a NavigationLink: inside a List a link would draw a chevron next to each face.
        Button { app.navigate(.person(p.key), in: .people) } label: {
            VStack(spacing: 4) {
                AvatarView(name: p.label, photo: p.photo, size: 64, symbol: p.group ? "person.3.fill" : nil)
                    .overlay(alignment: .topTrailing) {
                        if open > 0 {
                            Text("\(open)").font(.caption2.weight(.bold)).foregroundStyle(.white)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.accentColor, in: .capsule)
                                .overlay(Capsule().stroke(Color(.systemGroupedBackground), lineWidth: 2))
                                .offset(x: 4, y: -2)
                        }
                    }
                Text(p.label).font(.footnote.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                if let t = p.lastTalked ?? p.last {
                    Text(BrainDate.ago(t)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(p.label + (open > 0 ? ", \(open) open" : ""))
    }
}

struct PersonView: View {
    @Environment(AppModel.self) private var app
    let key: String
    @State private var removing = false
    @State private var renaming: String?

    var body: some View {
        Loader({ try await $0.person(key) }) { d in
            PersonDetailList(d: d)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Rename or Merge…", systemImage: "person.2.badge.gearshape") {
                        Task { renaming = (try? await app.api?.person(key))?.person.label ?? "" }
                    }
                    Divider()
                    Button("Remove…", systemImage: "person.crop.circle.badge.minus", role: .destructive) { removing = true }
                        .accessibilityIdentifier("person-remove")
                } label: { Image(systemName: "ellipsis") }
                .accessibilityIdentifier("person-menu")
            }
        }
        .sheet(item: Binding(get: { renaming.map(RenameTarget.init) }, set: { renaming = $0?.label })) { t in
            RenamePersonSheet(key: key, label: t.label) { p in
                // the person may have a new key now (merged into someone else)
                guard p.key != key else { return }
                for tab in AppTab.allCases {
                    if var path = app.paths[tab], path.last == .person(key) {
                        path[path.count - 1] = .person(p.key)
                        app.paths[tab] = path
                    }
                }
            }
        }
        .sheet(isPresented: $removing) {
            RemovePersonSheet(key: key) {
                // gone: back to the list (on iPad, clear the detail column)
                for tab in AppTab.allCases {
                    if var path = app.paths[tab], let i = path.lastIndex(of: .person(key)) {
                        path.removeSubrange(i...)
                        app.paths[tab] = path
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

/// "Remove Nick?" — for anyone in People, watched or just mentioned. Nothing is deleted, and it can be undone.
struct RemovePersonSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let key: String
    var removed: () -> Void
    @State private var detail: PersonDetail?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let d = detail {
                let p = d.person
                let open = d.promises.count + d.waiting.count + d.todos.count + d.gifts.count + d.facts.count + d.other.count
                HStack(spacing: 12) {
                    AvatarView(name: p.label, photo: p.photo, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Remove \(p.label)?").font(.title3.bold())
                        Text(subtitle(p, open: open)).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Text(p.mentioned
                     ? "\(p.label) leaves People and your brain stops tying new things to them. Nothing is deleted:"
                     : "\(p.label) leaves People and your brain stops reading their texts. Nothing is deleted:")
                    .font(.subheadline)
                VStack(alignment: .leading, spacing: 8) {
                    point(open == 0 ? "Nothing open is tied to them" : "Their \(open) open item\(open == 1 ? "" : "s") stay, just not tied to anyone")
                    point("What it learned about them is set aside")
                    point("Undo right after, or later in Settings → Removed People")
                }
                .font(.subheadline)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
                Spacer(minLength: 0)
                Button(role: .destructive) { Task { await remove(p.label) } } label: {
                    Text(busy ? "Removing…" : "Remove \(p.label)").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(.red).controlSize(.large).buttonBorderShape(.capsule)
                .disabled(busy)
                .accessibilityIdentifier("person-remove-confirm")
                Button("Cancel") { dismiss() }.frame(maxWidth: .infinity)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(22)
        .task { detail = try? await app.api?.person(key) }
    }

    private func subtitle(_ p: Person, open: Int) -> String {
        if p.group { return "A group chat you watch" }
        if !p.mentioned { return "You watch their texts" }
        return open == 0 ? "Mentioned in messages" : "Mentioned in \(open) open item\(open == 1 ? "" : "s")"
    }

    private func point(_ t: String) -> some View {
        Label { Text(t) } icon: { Image(systemName: "checkmark").foregroundStyle(.green) }
    }

    private func remove(_ label: String) async {
        busy = true
        let ok = await app.run("Removed \(label)", undo: {
            await app.run("\(label) is back") { try await $0.restorePerson(label: label) }
        }) { try await $0.removePerson(key) }
        busy = false
        if ok {
            dismiss()
            removed()
        }
    }
}

/// Settings → Removed People: everyone you removed, with Restore.
struct RemovedPeoplePage: View {
    @Environment(AppModel.self) private var app
    @State private var removed: [RemovedPerson]?

    var body: some View {
        List {
            if let removed {
                if removed.isEmpty {
                    ContentUnavailableView("No one removed", systemImage: "person.2",
                                           description: Text("When you remove someone from People, they're listed here so you can bring them back."))
                } else {
                    Section {
                        ForEach(removed) { r in
                            HStack(spacing: 12) {
                                AvatarView(name: r.label, size: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.label)
                                    Text(detail(r)).font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Restore") { Task { await restore(r) } }
                                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
                            }
                        }
                    } footer: {
                        Text("Restoring brings them back to People (and watches their texts again if you did), re-ties the items that were theirs, and returns what it had learned about them.")
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Removed People")
        .task(id: app.tick) { removed = try? await app.api?.removedPeople() }
    }

    private func detail(_ r: RemovedPerson) -> String {
        var parts: [String] = []
        if r.at != nil { parts.append("Removed " + BrainDate.ago(r.at)) }
        if r.watched { parts.append("was watched") }
        if r.untied > 0 { parts.append("\(r.untied) item\(r.untied == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }

    private func restore(_ r: RemovedPerson) async {
        await app.run("\(r.label) is back") { try await $0.restorePerson(label: r.label) }
    }
}

private struct RenameTarget: Identifiable {
    let label: String
    var id: String { label }
}

// MARK: - Add from Contacts

/// What we need from a contact the user picked.
struct PickedContact: Identifiable {
    let id = UUID()
    var name: String
    var nickname: String?
    var phones: [Handle]
    var emails: [Handle]
    var photo: Data?

    struct Handle: Hashable {
        var label: String
        var value: String
    }

    var handles: [Handle] { phones + emails }
    var short: String { nickname?.nonEmpty ?? name.split(separator: " ").first.map(String.init) ?? name }
}

struct AddPersonSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let contact: PickedContact
    @State private var label = ""
    @State private var handle = ""
    @State private var isMe = false
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 6) {
                        Group {
                            if let d = contact.photo, let img = UIImage(data: d) {
                                Image(uiImage: img).resizable().scaledToFill()
                            } else {
                                AvatarView(name: contact.name, size: 96)
                            }
                        }
                        .frame(width: 96, height: 96).clipShape(Circle())
                        Text(contact.name).font(.title2.bold())
                        Label(contact.photo == nil ? "From Contacts" : "From Contacts · photo included", systemImage: "person.crop.circle")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                Section("Show As") {
                    TextField("Name", text: $label).textInputAutocapitalization(.words)
                }
                Section {
                    if contact.handles.isEmpty {
                        Text("This contact has no phone number or email.").foregroundStyle(.secondary)
                    }
                    Picker("Watch texts from", selection: $handle) {
                        ForEach(contact.handles, id: \.value) { h in
                            VStack(alignment: .leading) {
                                Text(h.value)
                                Text(h.label).font(.footnote).foregroundStyle(.secondary)
                            }
                            .tag(h.value)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Watch Texts From")
                }
                Section {
                    Toggle("This is me", isOn: $isMe)
                } footer: {
                    Text("Turn on for notes you text yourself. Only the conversations you add are read, starting now.")
                }
            }
            .navigationTitle("Add Someone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { Task { await add() } }
                        .disabled(busy || handle.isEmpty || label.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("add-person-confirm")
                }
            }
        }
        .onAppear {
            label = contact.short
            handle = contact.phones.first?.value ?? contact.emails.first?.value ?? ""
        }
    }

    private func add() async {
        busy = true
        let (name, l, h, photo, me) = (contact.name, label.trimmingCharacters(in: .whitespaces), handle, contact.photo, isMe)
        let ok = await app.run("Watching texts from \(l)") {
            _ = try await $0.addPerson(name: name, label: l, handle: h, photo: photo, isMe: me)
        }
        busy = false
        if ok { dismiss() }
    }
}

