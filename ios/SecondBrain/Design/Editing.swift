import PhotosUI
import SecondBrainKit
import SwiftUI

// MARK: - Edit an item (title, who it's tied to, notes)

/// Works for anything Second Brain made: reminders, promises, waiting-ons, events, saved notes.
struct ItemEditSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let itemId: String

    @State private var item: Item?
    @State private var title = ""
    @State private var person: String?
    @State private var notes = ""
    @State private var hasDate = false
    @State private var hasTime = false
    @State private var when = Date()
    @State private var repeatKey = "never"
    @State private var short = ""
    @State private var people: [String] = []
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if let item {
                    Section {
                        TextField("Title", text: $title, axis: .vertical)
                            .font(.body.weight(.medium))
                            .accessibilityIdentifier("edit-title")
                    } header: {
                        Text("Title")
                    }
                    Section {
                        TextField(item.shortTitleMine == true ? "Lock Screen title" : (item.shortTitle ?? "Fits as it is"),
                                  text: $short)
                            .accessibilityIdentifier("edit-short-title")
                    } header: {
                        Text("Lock Screen title")
                    } footer: {
                        Text(short.count > 21 ? "\(short.count) characters — about 21 fit on a Lock Screen line."
                             : "What the Lock Screen widget shows. Leave it empty and your model writes one when the title is too long.")
                    }
                    if item.kind == "event" {
                        Section("When") {
                            DatePicker(item.allDay ? "Day" : "Starts", selection: $when,
                                       displayedComponents: item.allDay ? [.date] : [.date, .hourAndMinute])
                                .accessibilityIdentifier("edit-start")
                        }
                    } else if item.collection == nil {
                        Section {
                            Toggle("Date", isOn: $hasDate.animation())
                            if hasDate {
                                DatePicker("Day", selection: $when, displayedComponents: [.date])
                                    .datePickerStyle(.compact)
                                Toggle("Time", isOn: $hasTime.animation())
                                if hasTime {
                                    DatePicker("Time", selection: $when, displayedComponents: [.hourAndMinute])
                                }
                            }
                            Picker("Repeat", selection: $repeatKey) {
                                ForEach(RepeatChoice.all, id: \.key) { c in Text(c.label).tag(c.key) }
                            }
                            .onChange(of: repeatKey) { _, k in
                                if k != "never" && !hasDate { withAnimation { hasDate = true } }
                            }
                            .accessibilityIdentifier("edit-repeat")
                        } header: {
                            Text("Due")
                        } footer: {
                            if repeatKey != "never" {
                                Text("When you tick it off, it comes back \(RepeatChoice.find(repeatKey).label.lowercased()).")
                            } else if hasDate && !hasTime {
                                Text("No time: it reminds you at your default time that day.")
                            }
                        }
                    }
                    Section {
                        PersonPickerRow(label: item.category == "waiting" ? "Waiting on" : "Tied to",
                                        person: $person, people: people)
                    } footer: {
                        Text("Pick someone you already have, add a new name, or choose None.")
                    }
                    Section("Notes") {
                        TextField("Add a note", text: $notes, axis: .vertical).lineLimit(2...6)
                    }
                    if let error {
                        Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() } else {
                        Button("Save") { Task { await save() } }
                            .bold()
                            .disabled(item == nil || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("edit-save")
                    }
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard let api = app.api else { return }
        async let it = api.item(itemId)
        async let ppl = try? api.people()
        do {
            let i = try await it
            item = i
            title = i.title
            person = i.person
            notes = i.myNotes ?? ""
            repeatKey = RepeatChoice.key(for: i.repeatRule)
            short = i.shortTitleMine == true ? (i.shortTitle ?? "") : ""
            if i.kind == "event" {
                when = BrainDate.parse(i.start) ?? Date()
            } else if let d = BrainDate.day(i.due) {
                hasDate = true
                hasTime = i.dueTime != nil
                when = BrainDate.parse(i.due.map { $0 + "T" + (i.dueTime ?? "09:00") }) ?? d
            } else {
                when = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
            }
        } catch {
            self.error = error.localizedDescription
        }
        people = (await ppl ?? []).filter { !$0.group }.map(\.label)
    }

    private func save() async {
        guard let item else { return }
        let newTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = newTitle == item.title ? nil : newTitle
        let personChanged = (person ?? "") != (item.person ?? "")
        let n = notes == (item.myNotes ?? "") ? nil : notes
        let move = dateChange(item)
        let newRepeat = RepeatChoice.find(repeatKey).rule
        let repeatChanged = item.isReminder && item.collection == nil && newRepeat != item.repeatRule
        let newShort = short.trimmingCharacters(in: .whitespaces)
        let oldShort = item.shortTitleMine == true ? (item.shortTitle ?? "") : ""
        // A new title clears the old short one on the brain, so a short title you typed is sent again.
        let shortChanged = newShort != oldShort || (t != nil && !newShort.isEmpty)
        guard t != nil || personChanged || n != nil || move != nil || repeatChanged || shortChanged else { dismiss(); return }
        busy = true
        let p = person
        let ok = await app.run("Saved") {
            if t != nil || personChanged || n != nil {
                _ = try await $0.editItem(item.id, title: t, person: personChanged ? p : nil,
                                          clearPerson: personChanged && (p ?? "").isEmpty, notes: n)
            }
            if let move {
                _ = try await $0.reschedule(item.id, due: move.due, dueTime: move.time, start: move.start)
            }
            if repeatChanged {
                _ = try await $0.setRepeat(item.id, newRepeat)
            }
            if shortChanged {
                _ = try await $0.setShortTitle(item.id, newShort.isEmpty ? nil : newShort)
            }
        }
        busy = false
        if ok { dismiss() }
    }

    /// What changed about when it's due (nil = nothing).
    private func dateChange(_ item: Item) -> (due: String?, time: String?, start: String?)? {
        if item.kind == "event" {
            guard let old = BrainDate.parse(item.start), abs(old.timeIntervalSince(when)) >= 60 else { return nil }
            return (nil, nil, BrainDate.localISO(when))
        }
        guard item.collection == nil else { return nil }
        let due = hasDate ? BrainDate.dayString(when) : nil
        let time = hasDate && hasTime ? String(BrainDate.timeString(when).prefix(5)) : nil
        if due == item.due && time == item.dueTime.map({ String($0.prefix(5)) }) { return nil }
        return (due, time, nil)
    }
}

/// The repeat options the Edit sheet offers.
struct RepeatChoice {
    let key: String
    let label: String
    let rule: RepeatRule?

    static let all: [RepeatChoice] = [
        .init(key: "never", label: "Never", rule: nil),
        .init(key: "daily", label: "Every day", rule: RepeatRule(freq: "daily", interval: 1)),
        .init(key: "weekly", label: "Every week", rule: RepeatRule(freq: "weekly", interval: 1)),
        .init(key: "biweekly", label: "Every 2 weeks", rule: RepeatRule(freq: "weekly", interval: 2)),
        .init(key: "monthly", label: "Every month", rule: RepeatRule(freq: "monthly", interval: 1)),
        .init(key: "quarterly", label: "Every 3 months", rule: RepeatRule(freq: "monthly", interval: 3)),
        .init(key: "halfyear", label: "Every 6 months", rule: RepeatRule(freq: "monthly", interval: 6)),
        .init(key: "yearly", label: "Every year", rule: RepeatRule(freq: "yearly", interval: 1)),
    ]

    static func find(_ key: String) -> RepeatChoice { all.first { $0.key == key } ?? all[0] }

    /// The matching choice, or a custom one so an unusual rule (every 4 days) still shows.
    static func key(for rule: RepeatRule?) -> String {
        guard let rule else { return "never" }
        return all.first { $0.rule == rule }?.key ?? "never"
    }
}

/// "Tied to: Sarah ⌄" — your people, Me, None, or a new name.
struct PersonPickerRow: View {
    let label: String
    @Binding var person: String?
    let people: [String]
    @State private var askName = false
    @State private var newName = ""

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Menu {
                Button { person = nil } label: {
                    if person == nil { Label("None", systemImage: "checkmark") } else { Text("None") }
                }
                Divider()
                ForEach(choices, id: \.self) { name in
                    Button { person = name } label: {
                        if name == person { Label(name, systemImage: "checkmark") } else { Text(name) }
                    }
                }
                Divider()
                Button("Someone Else…", systemImage: "person.badge.plus") { newName = ""; askName = true }
            } label: {
                HStack(spacing: 6) {
                    if let person { AvatarView(name: person, size: 22) }
                    Text(person ?? "None").foregroundStyle(person == nil ? .secondary : .primary)
                    Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("person-picker")
        }
        .alert("Who is it?", isPresented: $askName) {
            TextField("Name", text: $newName).textInputAutocapitalization(.words)
            Button("Use") { if let n = newName.nonEmpty { person = n.trimmingCharacters(in: .whitespaces) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They'll show up in People.")
        }
    }

    private var choices: [String] {
        var out: [String] = []
        for n in [person].compactMap({ $0 }) + people + ["Me"] where !out.contains(n) { out.append(n) }
        return out
    }
}

// MARK: - Rename or merge a person

/// "Alex's brother" → "Nick": everything tied to them moves over (into Nick if Nick already exists).
struct RenamePersonSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let key: String
    let label: String
    var done: (Person) -> Void = { _ in }

    @State private var name = ""
    @State private var people: [String] = []
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name).textInputAutocapitalization(.words)
                        .accessibilityIdentifier("rename-field")
                } header: {
                    Text("New name")
                } footer: {
                    Text("Everything tied to “\(label)” moves to this name. Pick someone you already have to merge them.")
                }
                let others = people.filter { $0 != label }
                if !others.isEmpty {
                    Section("Merge into") {
                        ForEach(others, id: \.self) { p in
                            Button { name = p } label: {
                                HStack(spacing: 10) {
                                    AvatarView(name: p, size: 28)
                                    Text(p).foregroundStyle(.primary)
                                    Spacer()
                                    if name == p { Image(systemName: "checkmark").foregroundStyle(.tint) }
                                }
                            }
                        }
                    }
                }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                }
            }
            .navigationTitle("Rename or Merge")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() } else {
                        Button(people.contains(name) && name != label ? "Merge" : "Save") { Task { await save() } }
                            .bold()
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || name == label)
                    }
                }
            }
        }
        .task {
            name = label
            people = ((try? await app.api?.people()) ?? []).filter { !$0.group }.map(\.label)
        }
    }

    private func save() async {
        guard let api = app.api else { return }
        busy = true
        defer { busy = false }
        do {
            let p = try await api.renamePerson(key, to: name.trimmingCharacters(in: .whitespaces))
            app.show("Now tied to \(p.label)")
            app.changed()
            done(p)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Photos

enum ImageTools {
    /// A small square JPEG (the brain keeps photos under 200 KB).
    static func squareJPEG(_ data: Data, side: CGFloat = 256) -> Data? {
        guard let img = UIImage(data: data) else { return nil }
        let scale = side / max(1, min(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let out = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt).image { _ in
            img.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
        return out.jpegData(compressionQuality: 0.8)
    }
}

/// Wraps an avatar: tap it to choose a photo from the library or remove it.
struct EditablePhoto<Content: View>: View {
    var hasPhoto: Bool
    var save: (Data?) async -> Void
    @ViewBuilder var content: () -> Content

    @State private var showLibrary = false
    @State private var showMenu = false
    @State private var picked: PhotosPickerItem?

    var body: some View {
        Button { showMenu = true } label: {
            content()
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "camera.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(.white)
                        .padding(6).background(Color.accentColor, in: .circle)
                        .overlay(Circle().stroke(Color(.systemGroupedBackground), lineWidth: 2))
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Change photo")
        .confirmationDialog("Photo", isPresented: $showMenu) {
            Button("Choose Photo") { showLibrary = true }
            if hasPhoto { Button("Remove Photo", role: .destructive) { Task { await save(nil) } } }
        }
        .photosPicker(isPresented: $showLibrary, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let jpeg = ImageTools.squareJPEG(data) {
                    await save(jpeg)
                }
                picked = nil
            }
        }
    }
}

// MARK: - You

/// Your name and photo, shown at the top of More and on things you promised.
struct ProfileCard: View {
    @Environment(AppModel.self) private var app
    @State private var me: Profile?
    @State private var editingName = false
    @State private var name = ""

    var body: some View {
        HStack(spacing: 14) {
            EditablePhoto(hasPhoto: me?.photo != nil, save: { data in await setPhoto(data) }) {
                AvatarView(name: me?.name ?? "Me", photo: me?.photo, size: 60, symbol: me?.name == nil ? "person.fill" : nil)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(me?.name ?? "Add your name").font(.title3.weight(.semibold))
                    .foregroundStyle(me?.name == nil ? .secondary : .primary)
                Text("Your second brain").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Edit") { name = me?.name ?? ""; editingName = true }
                .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
        .task(id: app.tick) { me = try? await app.api?.me() }
        .alert("Your name", isPresented: $editingName) {
            TextField("Name", text: $name).textInputAutocapitalization(.words)
            Button("Save") { Task { await setName() } }
            Button("Cancel", role: .cancel) {}
        }
        .accessibilityIdentifier("profile-card")
    }

    private func setPhoto(_ data: Data?) async {
        guard let api = app.api else { return }
        do {
            me = try await api.setMe(photo: data, removePhoto: data == nil)
            app.show(data == nil ? "Photo removed" : "Photo updated")
        } catch { app.show(error.localizedDescription, error: true) }
    }

    private func setName() async {
        guard let api = app.api else { return }
        do { me = try await api.setMe(name: name.trimmingCharacters(in: .whitespaces)) }
        catch { app.show(error.localizedDescription, error: true) }
    }
}
