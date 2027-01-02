import SecondBrainKit
import SwiftUI

/// The People tab: the people you pinned as faces, what you owe somebody right now, then everyone else
/// in one list.
struct PeopleView: View {
    @Environment(AppModel.self) private var app
    @State private var picked: PickedContact?
    @State private var searching = false
    /// True while no 48 pt "People" is on screen: scrolled away, or a state with no hero.
    @State private var heroGone = true

    var body: some View {
        PeopleLoader(saveAs: "people.v2", { api in try await api.peopleHome() }) { state in
            PeopleStage(state: state, searching: $searching, heroGone: $heroGone, addSomeone: addSomeone)
        }
        .navigationTitle("People")
        // The page says its own name at 48 pt; the bar takes it over once that has scrolled away.
        .toolbarTitleDisplayMode(.inline)
        .toolbar(removing: app.wide ? .title : nil)
        .toolbar {
            if !app.wide {
                ToolbarItem(placement: .principal) { HeroBarTitle(title: "People", shown: heroGone) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    searching = true
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .accessibilityLabel("Search")
                .accessibilityIdentifier("people-search")
            }
            // Two circles 12 pt apart, not one shared capsule.
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    addSomeone()
                } label: {
                    Image(systemName: "person.badge.plus")
                }
                .accessibilityLabel("Add Someone")
                .accessibilityIdentifier("add-person")
            }
        }
        .sheet(item: $picked) { contact in AddPersonSheet(contact: contact) }
    }

    private func addSomeone() {
        ContactPicker.present { contact in picked = contact }
    }
}

/// What the tab shows for each way the load can stand.
private struct PeopleStage: View {
    let state: PeopleLoad<PeopleList>
    @Binding var searching: Bool
    @Binding var heroGone: Bool
    let addSomeone: () -> Void

    var body: some View {
        if let list = state.value {
            if list.people.isEmpty {
                StateBlock(symbol: "person.2", title: "No One Yet",
                           actions: [CapsuleAction("Add Someone", prominent: true, id: "people-empty-add", run: addSomeone)])
                    .ambientGround(.warm)
            } else {
                PeopleHome(list: list, offlineSince: state.offlineSince, retry: state.retry, searching: $searching,
                           heroGone: $heroGone)
            }
        } else if state.failed {
            StateBlock.unreachable(retry: state.retry)
                .ambientGround(.warm)
        } else {
            PeopleLoadingList()
        }
    }
}

/// The first load, before anything is saved on the phone: the real layout as grey shapes.
private struct PeopleLoadingList: View {
    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: Space.s) {
                    ForEach(0..<4, id: \.self) { _ in
                        VStack(spacing: Space.s) {
                            Circle().fill(Tone.fill).frame(width: Size.avatarL, height: Size.avatarL)
                            Text(verbatim: "Someone").font(.footnote.weight(.medium))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .peopleBareRow()
            }
            Section {
                rows(2)
            } header: {
                SectionHeader("Needs Attention", spaced: false).peopleHeaderRow()
            }
            Section {
                rows(3)
            } header: {
                SectionHeader("Everyone Else", spaced: false).peopleHeaderRow()
            }
        }
        .peopleListStyle()
        .ambientList(.warm)
        .redacted(reason: .placeholder)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func rows(_ count: Int) -> some View {
        ForEach(0..<count, id: \.self) { _ in
            BrainRow(lead: .photo(name: nil, photo: nil), title: "Someone you know", meta: [MetaPart("Who they are")])
                .brainListRow()
        }
    }
}

/// Who Ask is opened about, and with what already typed.
private struct PeopleAskTarget: Identifiable {
    let id = UUID()
    let about: Person?
    let question: String
}

/// Whose Gifts sheet is open.
private struct PeopleGiftsTarget: Identifiable {
    let key: String
    let label: String
    let photo: String?
    var id: String { key }
}

/// The tab's one list. Pinned faces (no header, no card), Needs Attention (three rows at most, each
/// with one button that does its word), then Everyone Else in the order the brain sends.
private struct PeopleHome: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    let list: PeopleList
    let offlineSince: Date?
    let retry: () -> Void
    @Binding var searching: Bool
    @Binding var heroGone: Bool

    @State private var query = ""
    @State private var width: CGFloat = 0
    @State private var allAttention = false
    @State private var allOthers = false
    @State private var asking: PeopleAskTarget?
    @State private var renaming: Person?
    @State private var removing: Person?
    @State private var gifts: PeopleGiftsTarget?

    var body: some View {
        page
            .sheet(item: $asking) { target in
                AskView(initial: target.question,
                        about: target.about.map { (key: $0.key, label: $0.label, photo: $0.photo) })
            }
            .sheet(item: $renaming) { person in
                RenamePersonSheet(key: person.key, label: person.label)
            }
            .sheet(item: $removing) { person in
                RemovePersonSheet(key: person.key, removed: { PeopleRoutes.close(person.key, app: app) })
                    .presentationDetents([.medium, .large])
            }
            .sheet(item: $gifts) { target in
                PeopleGiftsSheet(key: target.key, label: target.label, photo: target.photo)
            }
    }

    private var page: some View {
        List {
            if let offlineSince {
                Section {
                    OfflineRow(since: offlineSince, retry: retry).peopleBareRow()
                }
                .listSectionSpacing(Space.m)
            }
            if searching {
                searchSections
            } else {
                heroSection
                pinnedSection
                attentionSection
                everyoneSection
            }
        }
        .peopleListStyle()
        .ambientList(.warm)
        .heroGone($heroGone)
        .onChange(of: searching, initial: true) { _, now in heroGone = now }
        .onDisappear { heroGone = true }
        .accessibilityIdentifier("people-grid")
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: list, initial: true) { _, now in PeopleMemo.remember(now) }
        .onChange(of: searching) { _, now in
            if !now { query = "" }
        }
        .onChange(of: app.findTaps) { _, _ in if app.tab == .people { searching = true } }
        .picksFirst(firstPage, in: .people)
    }

    /// iPad opens on the first pin, else whoever needs you, else the first row.
    private var firstPage: Route? {
        let key = pinned.first?.key ?? list.attention?.first?.key ?? list.people.first?.key
        return key.map { Route.person($0) }
    }

    // MARK: Who goes where

    /// Your pins, in the order you pinned them; eight at most.
    private var pinned: [Person] {
        let chosen = list.people.filter { $0.isPinned }
        let ordered = chosen.sorted { ($0.pinOrder ?? Int.max) < ($1.pinOrder ?? Int.max) }
        return Array(ordered.prefix(PeopleMemo.mostPinned))
    }

    /// Everybody else, in the order the brain sends: people you text, most recent first, then the rest.
    private func others(besides pinned: [Person]) -> [Person] {
        let keys = Set(pinned.map { $0.key })
        return list.people.filter { !keys.contains($0.key) }
    }

    /// People you do not text fold after five.
    private func unfolded(_ others: [Person]) -> [Person] {
        guard !allOthers, foldsOthers(others) else { return others }
        var quiet = 0
        var out: [Person] = []
        for person in others {
            if person.mentioned {
                if quiet == 5 { continue }
                quiet += 1
            }
            out.append(person)
        }
        return out
    }

    private func foldsOthers(_ others: [Person]) -> Bool {
        others.filter { $0.mentioned }.count > 5
    }

    private var matches: [Person] {
        guard let words = query.nonEmpty?.lowercased() else { return list.people }
        return list.people.filter { person in
            let hay = person.label + " " + (person.contactName ?? "") + " " + (person.relationship ?? "")
            return hay.lowercased().contains(words)
        }
    }

    // MARK: Sections

    @ViewBuilder private var pinnedSection: some View {
        let faces = pinned
        if !faces.isEmpty {
            let columns = PeopleFaceFit.columns(names: faces.map { $0.label }, listWidth: width,
                                                accessibility: typeSize.isAccessibilitySize)
            if columns > 0 {
                Section {
                    PeopleFaceGrid(people: faces, columns: columns, open: open, actions: actions)
                        .peopleBareRow(top: 6)   // room for the badge, which sits above the photo's corner
                }
            } else {
                // A name that does not fit under a face is never cut: the faces become ordinary rows.
                Section {
                    ForEach(faces) { person in personRow(person) }
                } header: {
                    SectionHeader("Pinned", spaced: false).peopleHeaderRow()
                }
            }
        }
    }

    /// "2 need you" in small capitals, and the tab's name at 48 pt.
    private var heroSection: some View {
        let waiting = list.attention?.count ?? 0
        return Section {
            HeroHeader(label: waiting > 0 ? "\(waiting) \(waiting == 1 ? "needs" : "need") you" : nil, title: "People")
                .padding(.horizontal, Space.l)
                .peopleBareRow()
        }
        .listSectionSpacing(Space.m)
    }

    /// The first thing you owe somebody is the tab's one bright panel; the rest follow on one card.
    @ViewBuilder private var attentionSection: some View {
        let all = list.attention ?? []
        if let first = all.first {
            Section {
                attentionRow(first, focus: true)
            }
            .listSectionSpacing(all.count > 1 ? Space.s : Space.xxl)
        }
        if all.count > 1 {
            let rest = Array(all.dropFirst())
            let shown = allAttention || rest.count <= 3 ? rest : Array(rest.prefix(3))
            Section {
                ForEach(shown) { item in
                    attentionRow(item)
                }
                if rest.count > 3 {
                    FoldRow(allAttention ? "Show Less" : "Show All \(all.count)", isOpen: allAttention,
                            id: "attention-all") {
                        withAnimation { allAttention.toggle() }
                    }
                    .brainListRow()
                }
            }
        }
    }

    @ViewBuilder private var everyoneSection: some View {
        let faces = pinned
        let rest = others(besides: faces)
        if !rest.isEmpty {
            Section {
                ForEach(unfolded(rest)) { person in personRow(person) }
                if foldsOthers(rest) {
                    FoldRow(allOthers ? "Show Less" : "Show All \(rest.count)", isOpen: allOthers, id: "people-all") {
                        withAnimation { allOthers.toggle() }
                    }
                    .brainListRow()
                }
            } header: {
                if let title = everyoneTitle(pinned: !faces.isEmpty) {
                    SectionHeader(title, spaced: false).peopleHeaderRow()
                }
            }
        }
    }

    /// "Everyone Else" under faces, "Everyone" with nobody pinned, nothing when the list is all there is.
    private func everyoneTitle(pinned: Bool) -> String? {
        if pinned { return "Everyone Else" }
        if !(list.attention ?? []).isEmpty { return "Everyone" }
        return nil
    }

    /// Searching: the field under the title, then one flat card of people, pinned ones included.
    @ViewBuilder private var searchSections: some View {
        Section {
            SearchField(text: $query, prompt: "Search", id: "people-search-field", onCancel: { searching = false })
                .peopleBareRow()
        }
        .listSectionSpacing(Space.m)
        let found = matches
        if found.isEmpty {
            Section {
                StateBlock(symbol: "magnifyingglass", title: "No Results",
                           actions: [CapsuleAction("Ask Your Brain", id: "people-search-ask", run: askTyped)])
                    .peopleBareRow()
            }
        } else {
            Section {
                ForEach(found) { person in personRow(person) }
            }
        }
    }

    // MARK: Rows

    private func personRow(_ person: Person) -> some View {
        PeoplePersonRow(person: person, open: { open(person) })
            .contextMenu { PeoplePersonMenu(person: person, actions: actions) }
    }

    private func attentionRow(_ item: PeopleAttention, focus: Bool = false) -> some View {
        let person = list.people.first { $0.key == item.key }
        return PeopleAttentionRow(item: item, person: person, focus: focus, showGifts: {
            gifts = PeopleGiftsTarget(key: item.key, label: item.label, photo: item.photo ?? person?.photo)
        })
    }

    // MARK: Actions

    private var actions: PeoplePersonActions {
        PeoplePersonActions(
            pin: { person, on in pin(person, on) },
            ask: { person in asking = PeopleAskTarget(about: person, question: "") },
            rename: { person in renaming = person },
            remove: { person in removing = person })
    }

    private func open(_ person: Person) {
        app.navigate(.person(person.key), in: .people)
    }

    private func pin(_ person: Person, _ on: Bool) {
        Task {
            await app.run { _ = try await $0.pin(person.key, pinned: on) }
        }
    }

    private func askTyped() {
        asking = PeopleAskTarget(about: nil, question: query)
    }
}

// MARK: - A person's page

/// Where a person's page sits in the tabs: closing it when they are gone, following them when a merge
/// gives them a new key.
@MainActor
enum PeopleRoutes {
    /// Back to the list (on iPad, clears the detail column).
    static func close(_ key: String, app: AppModel) {
        for tab in AppTab.allCases {
            if var path = app.paths[tab], let index = path.lastIndex(of: .person(key)) {
                path.removeSubrange(index...)
                app.paths[tab] = path
            }
        }
    }

    static func replace(_ key: String, with newKey: String, app: AppModel) {
        guard newKey != key else { return }
        for tab in AppTab.allCases {
            if var path = app.paths[tab], path.last == .person(key) {
                path[path.count - 1] = .person(newKey)
                app.paths[tab] = path
            }
        }
    }
}

struct PersonView: View {
    @Environment(AppModel.self) private var app
    let key: String

    var body: some View {
        PeopleLoader(saveAs: "person." + key, { api in try await api.person(key) }) { state in
            PersonStage(key: key, state: state)
        }
        .id(key)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// What a person's page shows for each way the load can stand.
private struct PersonStage: View {
    @Environment(AppModel.self) private var app
    let key: String
    let state: PeopleLoad<PersonDetail>

    var body: some View {
        if let detail = state.value {
            PersonDetailList(d: detail, offlineSince: state.offlineSince, retry: state.retry)
        } else if state.gone {
            // Merged or removed on another device.
            StateBlock(symbol: "person.2", title: "No Longer Here",
                       actions: [CapsuleAction("Back to People", prominent: true, id: "person-gone-back",
                                               run: { PeopleRoutes.close(key, app: app) })])
                .ambientGround(.warm)
        } else if state.failed {
            StateBlock.unreachable(retry: state.retry)
                .ambientGround(.warm)
        } else {
            PersonLoadingList(person: PeopleMemo.people[key])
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
                        Text("Remove \(p.label)?").font(.title2.bold())
                        Text(subtitle(p, open: open)).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Text("Nothing is deleted.")
                    .font(.subheadline)
                VStack(alignment: .leading, spacing: 8) {
                    point(open == 0 ? "Nothing open is tied to them" : "Their \(open) open item\(open == 1 ? "" : "s") stay, just not tied to anyone")
                    point("What it learned about them is set aside")
                    point("Undo right after, or later in Settings → What It Reads")
                }
                .font(.subheadline)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: Radius.card, style: .continuous))
                Spacer(minLength: 0)
                Button(role: .destructive) { Task { await remove(p.label) } } label: {
                    // While it works the button keeps its words and shows a spinner beside them.
                    HStack(spacing: 8) {
                        if busy { ProgressView() }
                        Text("Remove \(p.label)").font(.headline)
                    }
                    .frame(maxWidth: .infinity)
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
        Label { Text(t) } icon: { Image(systemName: "checkmark").foregroundStyle(.secondary) }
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
                    ContentUnavailableView("No One Removed", systemImage: "person.2")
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
                    VStack(spacing: Space.s) {
                        Group {
                            if let d = contact.photo, let img = UIImage(data: d) {
                                Image(uiImage: img).resizable().scaledToFill()
                            } else {
                                AvatarView(name: contact.name, size: Size.avatarXL)
                            }
                        }
                        .frame(width: Size.avatarXL, height: Size.avatarXL).clipShape(Circle())
                        Text(contact.name).font(.title2.bold())
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Label("From Contacts", systemImage: "person.crop.circle")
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
                    Picker("Watch Texts From", selection: $handle) {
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
                    Toggle("This Is Me", isOn: $isMe)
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
