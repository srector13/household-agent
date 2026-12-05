import SecondBrainKit
import SwiftUI

struct PeopleView: View {
    @Environment(AppModel.self) private var app
    @State private var picked: PickedContact?
    @State private var query = ""

    var body: some View {
        Loader(saveAs: "people", { api -> PeopleAndItems in
            async let people = api.people()
            async let page = api.items(tab: "todos")
            return PeopleAndItems(people: try await people, items: try await page.items)
        }) { d in
            PeopleGrid(people: filter(d.people), items: d.items.filter { matches($0) })
        }
        .navigationTitle("People")
        .searchable(text: $query, prompt: "Search people")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { ContactPicker.present { picked = $0 } } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add someone from Contacts")
                    .accessibilityIdentifier("add-person")
            }
        }
        .sheet(item: $picked) { c in AddPersonSheet(contact: c) }
    }

    private func filter(_ people: [Person]) -> [Person] {
        guard let q = query.nonEmpty?.lowercased() else { return people }
        return people.filter { ($0.label + " " + ($0.contactName ?? "")).lowercased().contains(q) }
    }

    private func matches(_ it: Item) -> Bool {
        guard let q = query.nonEmpty?.lowercased() else { return true }
        return (it.title + " " + (it.person ?? "")).lowercased().contains(q)
    }
}

private struct PeopleAndItems: Codable {
    var people: [Person]
    var items: [Item]
}

/// Faces first, like a Contacts favorites row, then what's open between you and them.
private struct PeopleGrid: View {
    @Environment(AppModel.self) private var app
    let people: [Person]
    let items: [Item]

    private let columns = [GridItem(.adaptive(minimum: 78, maximum: 110), spacing: 8)]

    var body: some View {
        let watched = people.filter { !$0.mentioned }
        let mentioned = people.filter(\.mentioned)
        let between = items.filter { ($0.category == "promise" || $0.category == "waiting") && $0.person != nil }
        List {
            if people.isEmpty {
                ContentUnavailableView {
                    Label("No one yet", systemImage: "person.2")
                } description: {
                    Text("Tap + to pick someone from Contacts. Second Brain starts reading your texts with them right away.")
                }
            }
            if !watched.isEmpty {
                Section {
                    LazyVGrid(columns: columns, alignment: .center, spacing: 16) {
                        ForEach(watched) { p in Face(p: p) }
                    }
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
                }
            }
            if !between.isEmpty {
                Section {
                    ForEach(between) { it in ReminderRow(item: it, showPerson: true) }
                } header: {
                    HeaderRow("Between You")
                }
                .headerProminence(.increased)
            }
            if !mentioned.isEmpty {
                Section {
                    ForEach(mentioned) { p in
                        Button { app.navigate(.person(p.key), in: .people) } label: {
                            HStack(spacing: 12) {
                                AvatarView(name: p.label, photo: p.photo, size: 34)
                                Text(p.label)
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                            .contentShape(.rect)
                        }
                        .tint(.primary)
                    }
                } header: {
                    HeaderRow("Also Mentioned")
                }
                .headerProminence(.increased)
            }
        }
        .listStyle(.insetGrouped)
        .accessibilityIdentifier("people-grid")
    }
}

private struct Face: View {
    @Environment(AppModel.self) private var app
    let p: Person

    var body: some View {
        let open = p.promises + p.waiting + p.todos
        // A button, not a NavigationLink: inside a List a link would draw a chevron next to each face.
        Button { app.navigate(.person(p.key), in: .people) } label: {
            VStack(spacing: 6) {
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

/// Like a Contacts card: big photo and name, quick actions, then everything you're tracking.
private struct PersonDetailList: View {
    @Environment(AppModel.self) private var app
    let d: PersonDetail

    var body: some View {
        let p = d.person
        List {
            Section {
                VStack(spacing: 10) {
                    EditablePhoto(hasPhoto: p.photo != nil, save: { data in
                        _ = await app.run(data == nil ? "Photo removed" : "Photo updated") {
                            _ = try await $0.setPersonPhoto(p.key, photo: data)
                        }
                    }) {
                        AvatarView(name: p.label, photo: p.photo, size: 104, symbol: p.group ? "person.3.fill" : nil)
                    }
                    Text(p.label).font(.title.bold())
                    if !caption.isEmpty { Text(caption).font(.subheadline).foregroundStyle(.secondary) }
                    if let h = p.handle, !p.group {
                        HStack(spacing: 10) {
                            ContactAction(title: "Message", symbol: "message.fill", url: URL(string: "sms:\(h.filter { !$0.isWhitespace })"))
                            if !h.contains("@") {
                                ContactAction(title: "Call", symbol: "phone.fill", url: URL(string: "tel:\(h.filter { $0.isNumber || $0 == "+" })"))
                            } else {
                                ContactAction(title: "Mail", symbol: "envelope.fill", url: URL(string: "mailto:\(h)"))
                            }
                        }
                        .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }

            if !p.group { AboutSection(key: p.key, label: p.label, profile: d.profile) }

            section("You Promised", d.promises)
            section("Waiting On \(p.label)", d.waiting)
            section("To-Dos", d.todos)
            section("Gift Ideas", d.gifts)
            section("Things to Remember", d.facts)
            section("Saved", d.other)
            if [d.promises, d.waiting, d.todos, d.gifts, d.facts, d.other].allSatisfy(\.isEmpty) {
                Section { Text("Nothing open with \(p.label) right now.").foregroundStyle(.secondary) }
            }
            if !d.messages.isEmpty {
                Section {
                    ForEach(d.messages) { m in
                        NavigationLink(value: Route.event(m.eventId)) { Bubble(m: m) }
                            .listRowSeparator(.hidden)
                    }
                } header: {
                    HeaderRow("Recent Messages")
                }
                .headerProminence(.increased)
            }
            if !d.done.isEmpty {
                Section {
                    ForEach(d.done) { it in ReminderRow(item: it, showPerson: false) }
                } header: {
                    HeaderRow("Done Lately")
                }
                .headerProminence(.increased)
            }
        }
        .listStyle(.insetGrouped)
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

    private var caption: String {
        let p = d.person
        var parts: [String] = []
        if let c = p.contactName, c != p.label { parts.append(c) }
        if let last = p.last { parts.append("Last message \(BrainDate.ago(last))") } else if p.mentioned { parts.append("Mentioned in your messages") }
        return parts.joined(separator: " · ")
    }
}

/// The Message / Call buttons under a contact's name.
private struct ContactAction: View {
    let title: String
    let symbol: String
    let url: URL?

    var body: some View {
        if let url {
            Link(destination: url) {
                VStack(spacing: 4) {
                    Image(systemName: symbol).font(.title3)
                    Text(title).font(.caption.weight(.medium))
                }
                .frame(width: 84, height: 56)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: 14))
        }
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
