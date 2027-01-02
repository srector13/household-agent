import PhotosUI
import SecondBrainKit
import SwiftUI

// MARK: - Ticks on a person's page

/// The rings a person's page has filled but the brain has not been told about yet. A ticked row stays in
/// its place, struck through, until 2 s after the last touch; then the brain is told, the toast offers
/// Undo and the row leaves with the next load.
@MainActor
@Observable
final class PersonTicks {
    /// What each touched row shows, by the to-do's id, until the page loads again.
    private(set) var shown: [String: Bool] = [:]
    @ObservationIgnored private var waiting: [String: TodoRef] = [:]
    @ObservationIgnored private var timer: Task<Void, Never>?

    func isDone(_ todo: TodoRef) -> Bool {
        shown[todo.id] ?? todo.done
    }

    /// A tap on a ring.
    func toggle(_ todo: TodoRef, app: AppModel) {
        let on = !isDone(todo)
        shown[todo.id] = on
        waiting[todo.id] = on == todo.done ? nil : todo
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if Task.isCancelled { return }
            await self?.send(app: app)
        }
    }

    /// A tick made by a swipe, a menu or the to-do sheet, which tell the brain themselves.
    func record(_ todo: TodoRef, _ on: Bool) {
        shown[todo.id] = on
        waiting[todo.id] = nil
    }

    /// The page has loaded again: what it shows is the truth, except for rings still waiting to be sent.
    func settle() {
        shown = shown.filter { waiting[$0.key] != nil }
    }

    private func send(app: AppModel) async {
        let batch = waiting
        waiting = [:]
        for (id, todo) in batch {
            let on = shown[id] ?? !todo.done
            let ok = await TodoWork.setDone(todo, on, app: app)
            if !ok { shown[id] = nil }
        }
    }
}

/// A to-do as a person's page draws it.
enum PersonTodo {
    /// The row's to-do, knowing whose page it is on. Past its time today counts as late (a red ring,
    /// "Earlier today"), as on Today.
    static func ref(_ item: Item, person: Person, now: Date = Date()) -> TodoRef {
        var todo = TodoRef(item)
        todo.personKey = person.key
        todo.personPhoto = person.photo
        if !todo.late, !todo.done, !todo.saved, item.isOpen, item.status != "proposed",
           let due = item.due, let time = item.dueTime, let day = BrainDate.day(due),
           Calendar.current.isDate(day, inSameDayAs: now),
           let moment = BrainDate.parse(String(due.prefix(10)) + "T" + String(time.prefix(5))), moment < now {
            todo.late = true
        }
        return todo
    }

    /// Status, then when. The list and the person are left out: this is their own page.
    static func meta(_ todo: TodoRef, done: Bool, now: Date = Date()) -> [MetaPart] {
        var dueToday = false
        if let day = BrainDate.day(todo.due) { dueToday = Calendar.current.isDate(day, inSameDayAs: now) }
        let overdue = todo.late && !done && todo.due != nil && !dueToday
        return MetaPart.parts(overdue: overdue, standing: todo.standing, when: todo.dueWords(now: now), showWho: false)
    }

    /// `gift.fill` for a birthday, `heart.fill` for an anniversary, a clock on a calendar for the rest.
    static func dateSymbol(_ label: String) -> String {
        let words = label.lowercased()
        if words.contains("birthday") { return "gift" }
        if words.contains("anniversary") { return "heart" }
        return "calendar.badge.clock"
    }
}

/// A to-do or a saved thing on a person's page: the ring ticks, the row opens the shared sheet, and it
/// swipes and holds like the same row on Today and in Lists.
struct PersonTodoRow: View {
    @Environment(AppModel.self) private var app

    let todo: TodoRef
    let ticks: PersonTicks
    @Binding var sheet: BrainSheet?
    var trailing: BrainRow.Trailing = .none
    var meta: [MetaPart]? = nil
    var id: String = "person-todo"

    var body: some View {
        let done = ticks.isDone(todo)
        let row = BrainRow(lead: .ring(done: done, color: todo.ringColor(done: done), id: "tick-" + todo.title,
                                       toggle: { ticks.toggle(todo, app: app) }),
                           title: todo.title,
                           short: todo.short,
                           meta: meta ?? PersonTodo.meta(todo, done: done),
                           trailing: trailing,
                           sparkle: todo.fromMessage,
                           struck: done,
                           id: id,
                           action: { sheet = BrainSheet.todo(current) })
            .brainListRow()
        if todo.saved {
            row.savedActions(current, done: done, toggleDone: { ticks.toggle(todo, app: app) })
        } else {
            row.todoActions(current, sheet: $sheet, onTick: { ticked, on in ticks.record(ticked, on) })
        }
    }

    /// The to-do as it stands on screen, for the sheet and the menu.
    private var current: TodoRef {
        var copy = todo
        copy.done = ticks.isDone(todo)
        return copy
    }
}

// MARK: - The page

/// One person: who they are, the ways to reach them, what is open between the two of you, what is
/// coming up, every other to-do, then gift ideas, about, things to remember, saved things and history.
/// Each thing is listed once.
struct PersonDetailList: View {
    @Environment(AppModel.self) private var app

    let d: PersonDetail
    var offlineSince: Date? = nil
    var retry: () -> Void = {}

    @State private var sheet: BrainSheet?
    @State private var ticks = PersonTicks()
    @State private var headerGone = false
    @State private var backdrop: UIImage?
    @State private var light: Color?
    @State private var scroll = ScrollTrack()
    @State private var heroBottom: CGFloat = 0
    @State private var asking = false
    @State private var showingGifts = false
    @State private var editing: PersonEditField?
    @State private var addingDate = false
    @State private var renaming = false
    @State private var removing = false
    @State private var choosingPhoto = false
    @State private var chosenPhoto: PhotosPickerItem?

    var body: some View {
        withSheets
            .photosPicker(isPresented: $choosingPhoto, selection: $chosenPhoto, matching: .images)
            .onChange(of: chosenPhoto) { _, item in usePhoto(item) }
            .onChange(of: d) { _, _ in ticks.settle() }
    }

    private var page: some View {
        List {
            if let offlineSince {
                Section {
                    OfflineRow(since: offlineSince, retry: retry).peopleBareRow()
                }
                .listSectionSpacing(Space.m)
            }
            // Where the hero ends on screen while the page is at rest: the photo behind it ends there too.
            PersonHeaderSection(d: d, ask: { asking = true }, onPhoto: backdrop != nil) { bottom in
                if abs(scroll.y) < 1 { heroBottom = bottom }
            }
            openSections
            moreSections
        }
        .peopleListStyle()
        .accessibilityIdentifier("person-page")
        // Once the hero has gone under the bar, the bar carries the photo and the name.
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > 140
        } action: { _, gone in
            headerGone = gone
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, y in
            scroll.y = y
        }
        .scrollContentBackground(.hidden)
        .background(alignment: .top) {
            if let backdrop, heroBottom > 0 {
                HeroBackdrop(image: backdrop, height: heroBottom + Space.l, scroll: scroll)
            }
        }
        .ambientGround(.tint(light ?? Tone.slate))
        .task(id: d.person.photo) { await loadBackdrop() }
    }

    /// The person's photo, for the blur behind the hero and the colour of the light.
    private func loadBackdrop() async {
        guard let photo = d.person.photo, let api = app.api, let image = await ImageCache.shared.image(photo, api: api) else {
            backdrop = nil
            light = nil
            return
        }
        backdrop = image
        light = image.ambientColor
    }

    @ViewBuilder private var openSections: some View {
        PersonBetweenSection(d: d, ticks: ticks, sheet: $sheet)
        PersonComingUpSection(d: d, sheet: $sheet, showGifts: { showingGifts = true })
        PersonTodosSection(d: d, ticks: ticks, sheet: $sheet)
    }

    @ViewBuilder private var moreSections: some View {
        PersonGiftSection(d: d, ticks: ticks, sheet: $sheet, addIdea: addIdea, editLikes: { editing = .likes })
        if !d.person.group {
            PersonAboutSection(d: d, edit: { field in editing = field }, addDate: { addingDate = true })
        }
        PersonRememberSection(d: d, sheet: $sheet, edit: { editing = .facts }, add: addFact)
        PersonSavedSection(d: d, ticks: ticks, sheet: $sheet)
        PersonHistory(key: d.person.key, moments: d.timeline ?? [], more: d.timelineMore ?? false,
                      messages: d.messages, sheet: $sheet)
    }

    private var withBar: some View {
        page
            .toolbar {
                ToolbarItem(placement: .principal) { barTitle }
                ToolbarItem(placement: .topBarTrailing) { moreMenu }
            }
            .brainSheets($sheet, onTick: { todo, on in ticks.record(todo, on) })
    }

    private var withSheets: some View {
        let person = d.person
        return withBar
            .sheet(isPresented: $asking) {
                AskView(about: (key: person.key, label: person.label, photo: person.photo))
            }
            .sheet(isPresented: $showingGifts) {
                PeopleGiftsSheet(key: person.key, label: person.label, photo: person.photo, detail: d)
            }
            .sheet(item: $editing) { field in
                PersonEditDetailsSheet(detail: d, focus: field)
            }
            .sheet(isPresented: $addingDate) {
                PersonAddDateSheet(label: person.label) { line in await addDate(line) }
                    .presentationDetents([.medium])
            }
            .sheet(isPresented: $renaming) {
                // They may have a new key now (merged into someone else).
                RenamePersonSheet(key: person.key, label: person.label) { renamed in
                    PeopleRoutes.replace(person.key, with: renamed.key, app: app)
                }
            }
            .sheet(isPresented: $removing) {
                RemovePersonSheet(key: person.key) {
                    PeopleRoutes.close(person.key, app: app)
                }
                .presentationDetents([.medium, .large])
            }
    }

    // MARK: The bar

    /// A 20 pt photo and the whole name, or the photo alone when the name does not fit whole.
    @ViewBuilder private var barTitle: some View {
        if headerGone {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.xs) {
                    barPhoto
                    Text(verbatim: d.person.label).font(.headline).fixedSize()
                }
                barPhoto
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: d.person.label))
            .accessibilityAddTraits(.isHeader)
        }
    }

    private var barPhoto: some View {
        AvatarView(name: d.person.label, photo: d.person.photo, size: Size.avatarS,
                   symbol: d.person.group ? "person.3.fill" : nil)
    }

    private var moreMenu: some View {
        Menu {
            pinButton
            Button {
                choosingPhoto = true
            } label: {
                Label("Choose Photo…", systemImage: "photo")
            }
            if d.person.photo != nil {
                Button {
                    removePhoto()
                } label: {
                    Label("Remove Photo", systemImage: "person.crop.circle.badge.xmark")
                }
            }
            Button("Rename or Merge…", systemImage: "person.2.badge.gearshape") { renaming = true }
            Divider()
            Button("Remove…", systemImage: "person.crop.circle.badge.minus", role: .destructive) { removing = true }
                .accessibilityIdentifier("person-remove")
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("More")
        .accessibilityIdentifier("person-menu")
    }

    @ViewBuilder private var pinButton: some View {
        if d.person.isPinned {
            Button {
                pin(false)
            } label: {
                Label("Unpin", systemImage: "pin.slash")
            }
        } else {
            Button {
                pin(true)
            } label: {
                Label("Pin to Top", systemImage: "pin")
            }
            .disabled(!PeopleMemo.canPinMore)
        }
    }

    // MARK: Actions

    private func pin(_ on: Bool) {
        let key = d.person.key
        Task {
            await app.run { _ = try await $0.pin(key, pinned: on) }
        }
    }

    private func addIdea() {
        app.startCapture(dictate: false, seed: "Gift idea for \(d.person.label): ")
    }

    private func addFact() {
        app.startCapture(dictate: false, seed: "Remember about \(d.person.label): ")
    }

    private func addDate(_ line: String) async -> Bool {
        let key = d.person.key
        let all = (d.profile?.dates ?? []) + [line]
        return await app.run("Date added") {
            _ = try await $0.setProfile(key, ["dates": .array(all.map(JSONValue.string))])
        }
    }

    private func usePhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        let key = d.person.key
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let jpeg = ImageTools.squareJPEG(data) {
                await app.run("Photo updated") { _ = try await $0.setPersonPhoto(key, photo: jpeg) }
            }
            chosenPhoto = nil
        }
    }

    private func removePhoto() {
        let key = d.person.key
        Task {
            await app.run("Photo removed") { _ = try await $0.setPersonPhoto(key, photo: nil) }
        }
    }
}

/// A person's page before it has loaded for the first time: the name and photo from the row that was
/// tapped, and grey shapes where the cards will be.
struct PersonLoadingList: View {
    let person: Person?

    var body: some View {
        List {
            if let person {
                Section {
                    PersonHeader(name: person.label, photo: person.photo,
                                 symbol: person.group ? "person.3.fill" : nil,
                                 caption: PeopleWords.caption(person))
                        .peopleBareRow()
                }
            }
            Section {
                rows(2)
            } header: {
                SectionHeader("Between You", spaced: false).peopleHeaderRow().redacted(reason: .placeholder)
            }
            Section {
                rows(3)
            } header: {
                SectionHeader("To-Dos", spaced: false).peopleHeaderRow().redacted(reason: .placeholder)
            }
        }
        .peopleListStyle()
        .ambientList(.tint(Tone.slate))
        .allowsHitTesting(false)
    }

    private func rows(_ count: Int) -> some View {
        ForEach(0..<count, id: \.self) { _ in
            BrainRow(lead: .tile(symbol: "circle", fill: .neutral), title: "Something to do",
                     meta: [MetaPart("Sometime soon")])
                .brainListRow()
                .redacted(reason: .placeholder)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Header and actions

/// A person's hero: the round photo, one caption in small capitals ("Wife · Talked 21 min ago") and the
/// name at 48 pt. The name wraps and never shrinks. On their own blurred photo the words are white.
struct PersonHeader: View {
    let name: String
    let photo: String?
    let symbol: String?
    let caption: [MetaPart]
    /// True when the words sit on the person's photo.
    var onPhoto = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            AvatarView(name: name, photo: photo, size: Size.avatarHero, symbol: symbol)
                .overlay { Circle().strokeBorder(Color.white.opacity(onPhoto ? 0.85 : 0), lineWidth: 2) }
            HeroHeader(label: caption.map(\.spoken).filter { !$0.isEmpty }.joined(separator: " · "), title: name,
                       tint: onPhoto ? Color.white : nil)
                .shadow(color: Color.black.opacity(onPhoto ? 0.28 : 0), radius: 8, y: 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One of the circles under the name.
struct PersonAction: Identifiable {
    /// The button's accessibility identifier.
    let id: String
    let word: String
    /// Nil draws the logo mark, which means Ask.
    let symbol: String?
    /// The page's one accent-filled control (Message).
    let prominent: Bool
    /// "Message Sarah".
    let spoken: String
    let run: () -> Void
}

private struct PersonHeaderSection: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    let d: PersonDetail
    let ask: () -> Void

    /// True when the page has the person's photo behind its top.
    var onPhoto = false
    /// Told where the hero's bottom edge is on screen. (Measured inside the row: a modifier around the
    /// section would take the row's clear background away.)
    var bottom: (CGFloat) -> Void = { _ in }

    var body: some View {
        let person = d.person
        Section {
            VStack(alignment: .leading, spacing: Space.xl) {
                PersonHeader(name: person.label, photo: person.photo, symbol: person.group ? "person.3.fill" : nil,
                             caption: PeopleWords.headerCaption(d), onPhoto: onPhoto)
                PersonActionRow(actions: actions, onPhoto: onPhoto)
            }
            .padding(.horizontal, Space.l)
            .padding(.bottom, Space.s)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { bottom($0) }
            .peopleBareRow()
        }
    }

    /// Message and Call (or Mail) only for someone the brain says you can reach; Ask and Add for everyone.
    private var actions: [PersonAction] {
        let person = d.person
        let name = person.label
        var out: [PersonAction] = []
        if PeopleWords.canMessage(person), let message = PeopleLinks.sms(person.handle) {
            out.append(PersonAction(id: "person-message", word: "Message", symbol: "message.fill", prominent: true,
                                    spoken: "Message " + name, run: { openURL(message) }))
            if PeopleWords.canCall(person), let call = PeopleLinks.tel(person.handle) {
                out.append(PersonAction(id: "person-call", word: "Call", symbol: "phone.fill", prominent: false,
                                        spoken: "Call " + name, run: { openURL(call) }))
            } else if let mail = PeopleLinks.mail(person.handle) {
                out.append(PersonAction(id: "person-mail", word: "Mail", symbol: "envelope.fill", prominent: false,
                                        spoken: "Mail " + name, run: { openURL(mail) }))
            }
        }
        out.append(PersonAction(id: "person-ask", word: "Ask", symbol: nil, prominent: false,
                                spoken: "Ask about " + name, run: ask))
        out.append(PersonAction(id: "person-add", word: "Add", symbol: "plus", prominent: false,
                                spoken: "Add for " + name,
                                run: { app.startCapture(dictate: false, seed: "For \(name): ") }))
        return out
    }
}

/// One filled button with its word (Message, or whatever comes first), then round glass buttons for the
/// rest. At the largest text sizes every button has its word and they stack.
private struct PersonActionRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let actions: [PersonAction]
    var onPhoto = false

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Space.s) {
                ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                    PersonActionButton(action: action, style: index == 0 ? .filled : .worded)
                }
            }
        } else {
            HStack(alignment: .center, spacing: Space.s) {
                ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                    PersonActionButton(action: action, style: index == 0 ? .filled : .round)
                }
            }
        }
    }
}

private struct PersonActionButton: View {
    enum Style {
        /// The page's one accent-filled control, as wide as the row allows.
        case filled
        /// A 48 pt glass circle with the symbol alone.
        case round
        /// A glass capsule with the symbol and its word.
        case worded
    }

    let action: PersonAction
    let style: Style

    var body: some View {
        Button(action: action.run) {
            switch style {
            case .filled:
                label
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: Size.control)
                    .background(Color.accentColor, in: .capsule)
            case .round:
                glyph
                    .frame(width: Size.control, height: Size.control)
                    .glassEffect(.regular.interactive(), in: .circle)
            case .worded:
                label
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, Space.l)
                    .frame(maxWidth: .infinity, minHeight: Size.control, alignment: .leading)
                    .glassEffect(.regular.interactive(), in: .capsule)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: action.spoken))
        .identifier(action.id)
    }

    private var label: some View {
        HStack(alignment: .center, spacing: Space.s) {
            if style == .filled, action.symbol == nil {
                Image(systemName: "sparkle").font(Typo.bodyStrong)
            } else {
                glyph
            }
            Text(verbatim: action.word)
                .font(Typo.bodyStrong)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Space.xs)
    }

    @ViewBuilder private var glyph: some View {
        if let symbol = action.symbol {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(style == .filled ? Color.white : Color.primary)
                .accessibilityHidden(true)
        } else {
            LogoMark(size: 26).accessibilityHidden(true)
        }
    }
}

// MARK: - Between You

/// Only what the two of you owe each other: a question of theirs you have not answered, a call to
/// return, your promises, what you are waiting on.
private struct PersonBetweenSection: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    let d: PersonDetail
    let ticks: PersonTicks
    @Binding var sheet: BrainSheet?

    @State private var showAll = false

    private enum Entry: Identifiable {
        case reply(PersonDetail.OwedReply)
        case callback(PersonDetail.Callback)
        case todo(Item)

        var id: String {
            switch self {
            case .reply(let reply): return "reply:" + (reply.eventId ?? reply.text)
            case .callback(let callback): return "callback:" + callback.id
            case .todo(let item): return "todo:" + item.id
            }
        }
    }

    private var entries: [Entry] {
        var out: [Entry] = []
        if let reply = d.owesReply { out.append(.reply(reply)) }
        for callback in d.callbacks ?? [] { out.append(.callback(callback)) }
        for item in d.promises { out.append(.todo(item)) }
        for item in d.waiting { out.append(.todo(item)) }
        return out
    }

    var body: some View {
        let all = entries
        if !all.isEmpty {
            // Five rows, then the rest behind a fold; six or fewer are all shown.
            let shown = showAll || all.count <= 6 ? all : Array(all.prefix(5))
            Section {
                ForEach(shown) { entry in
                    row(entry)
                }
                if all.count > 6 {
                    FoldRow(showAll ? "Show Less" : "Show All \(all.count)", isOpen: showAll, id: "person-open-all") {
                        withAnimation { showAll.toggle() }
                    }
                    .brainListRow()
                }
            } header: {
                SectionHeader("Between You", count: all.count, spaced: false).peopleHeaderRow()
            }
        }
    }

    @ViewBuilder private func row(_ entry: Entry) -> some View {
        switch entry {
        case .reply(let reply):
            replyRow(reply)
        case .callback(let callback):
            callbackRow(callback)
        case .todo(let item):
            PersonTodoRow(todo: PersonTodo.ref(item, person: d.person), ticks: ticks, sheet: $sheet)
        }
    }

    /// "“Can you get Emma from piano at 5?”" with Reply; the row opens the message.
    private func replyRow(_ reply: PersonDetail.OwedReply) -> some View {
        let person = d.person
        var title = person.label + " asked you something"
        if let question = reply.questionShort?.nonEmpty { title = "“" + question + "”" }
        var meta: [MetaPart] = []
        if let ago = PeopleWords.ago(reply.at) { meta.append(MetaPart("Asked " + ago)) }
        let icons = reachIcons(person.handle, call: PeopleWords.canCall(person))
        var open: (() -> Void)? = nil
        if let eventId = reply.eventId {
            open = { EventWork.showMessage(eventId, app: app) }
        }
        // The same id the brain gives this question in Needs Attention: dismissed here, gone there too.
        let nudgeId = reply.eventId.map { "reply:" + $0 }
        return BrainRow(lead: .tile(symbol: "bubble.left", fill: .neutral), title: title, meta: meta,
                        trailing: icons.isEmpty ? .none : .icons(icons), id: "person-owed-reply", action: open)
            .brainListRow()
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if let nudgeId {
                    SwipeAction("Dismiss", symbol: "xmark") { Task { await nudge(nudgeId, .dismiss) } }
                    SwipeAction("Snooze", symbol: "moon.zzz") { Task { await nudge(nudgeId, .snooze, days: 3) } }
                }
            }
            .contextMenu {
                if let nudgeId {
                    NudgeMenu { action, days in Task { await nudge(nudgeId, action, days: days) } }
                }
            }
    }

    /// Message and Call as round buttons, for a row about reaching them; only the ways there are.
    private func reachIcons(_ handle: String?, call: Bool) -> [BrainRow.Icon] {
        let person = d.person
        var icons: [BrainRow.Icon] = []
        if PeopleWords.canMessage(person), let url = PeopleLinks.sms(person.handle) {
            icons.append(BrainRow.Icon("message.fill", id: "person-reach-message", label: "Message " + person.label,
                                       action: { openURL(url) }))
        }
        if call, let url = PeopleLinks.tel(handle) {
            icons.append(BrainRow.Icon("phone.fill", id: "person-reach-call", label: "Call " + person.label,
                                       action: { openURL(url) }))
        }
        return icons
    }

    private func nudge(_ id: String, _ action: NudgeAction, days: Int? = nil) async {
        let message: String
        switch action {
        case .snooze: message = "Snoozed until " + NudgeMenu.until(days ?? 1)
        case .dismiss: message = "Dismissed"
        case .clear: message = "Back"
        }
        await app.run(message, undo: { await app.run(nil) { try await $0.nudge(id, .clear) } }) {
            _ = try await $0.nudge(id, action, days: days)
        }
    }

    /// "Call back Dr. Lee’s office": a to-do with a ring, and Call when the number is known.
    private func callbackRow(_ callback: PersonDetail.Callback) -> some View {
        let person = d.person
        var meta: [MetaPart] = [MetaPart("Missed call")]
        if let ago = PeopleWords.ago(callback.at) { meta.append(MetaPart(ago)) }
        let icons = reachIcons(callback.handle ?? person.handle, call: callback.canCall ?? true)
        return PersonTodoRow(todo: PersonTodo.ref(callback.item, person: person), ticks: ticks, sheet: $sheet,
                             trailing: icons.isEmpty ? .none : .icons(icons), meta: meta, id: "person-callback")
    }
}

// MARK: - Coming Up

/// Events with them that have not happened yet, and their dates in the next 30 days, soonest first.
/// An event listed here is not listed again under To-Dos.
private struct PersonComingUpSection: View {
    let d: PersonDetail
    @Binding var sheet: BrainSheet?
    let showGifts: () -> Void

    @State private var showAll = false

    private var entries: [PersonDetail.ComingUp] {
        (d.comingUp ?? []).filter { coming in
            coming.kind != "date" || (coming.days ?? 0) <= 30
        }
    }

    var body: some View {
        let all = entries
        if !all.isEmpty {
            let shown = showAll || all.count <= 3 ? all : Array(all.prefix(3))
            Section {
                ForEach(shown) { coming in
                    row(coming)
                }
                if all.count > 3 {
                    FoldRow(showAll ? "Show Less" : "Show All \(all.count)", isOpen: showAll, id: "person-coming-all") {
                        withAnimation { showAll.toggle() }
                    }
                    .brainListRow()
                }
            } header: {
                SectionHeader("Coming Up", spaced: false).peopleHeaderRow()
            }
        }
    }

    @ViewBuilder private func row(_ coming: PersonDetail.ComingUp) -> some View {
        if coming.kind == "date" {
            dateRow(coming)
        } else {
            eventRow(coming)
        }
    }

    /// A tile in the calendar's own colour; the row opens the event sheet every tab uses.
    private func eventRow(_ coming: PersonDetail.ComingUp) -> some View {
        let event = EventRef(coming)
        var fill = IconTile.Fill.neutral
        if let color = Color(hex: coming.color) { fill = IconTile.Fill.solid(color) }
        return BrainRow(lead: .tile(symbol: "calendar", fill: fill), title: coming.title,
                        meta: [MetaPart(event.when())], id: "person-event",
                        action: { sheet = BrainSheet.event(event) })
            .brainListRow()
            .eventActions(event, sheet: $sheet)
    }

    /// "Birthday" / "Jan 4 · In 9 days" with Gifts. The row and the button both open the Gifts sheet:
    /// for a date they mean the same thing.
    private func dateRow(_ coming: PersonDetail.ComingUp) -> some View {
        let label = MetaPart.capitalised(coming.dateLabel ?? coming.title)
        var meta: [MetaPart] = []
        if let day = PeopleWords.day(coming.on) { meta.append(MetaPart(day)) }
        if let days = coming.days { meta.append(MetaPart(PeopleWords.untilPart(days))) }
        return BrainRow(lead: .tile(symbol: PersonTodo.dateSymbol(label), fill: .solid(Tone.pink)), title: label,
                        meta: meta,
                        trailing: .button("Gifts", id: "person-gifts", label: "Gifts for " + d.person.label,
                                          action: showGifts),
                        id: "person-date", action: showGifts)
            .brainListRow()
    }
}

// MARK: - To-Dos

/// Every other open to-do tied to them: dated ones first, soonest first, then undated ones.
private struct PersonTodosSection: View {
    let d: PersonDetail
    let ticks: PersonTicks
    @Binding var sheet: BrainSheet?

    @State private var showAll = false

    /// The brain's own list; an older brain sends only `todos`, events and call-backs among them.
    private var items: [Item] {
        if let open = d.openTodos { return open }
        return d.todos.filter { $0.kind != "event" }
    }

    var body: some View {
        let all = items
        if !all.isEmpty {
            let shown = showAll || all.count <= 6 ? all : Array(all.prefix(5))
            Section {
                ForEach(shown) { item in
                    PersonTodoRow(todo: PersonTodo.ref(item, person: d.person), ticks: ticks, sheet: $sheet)
                }
                if all.count > 6 {
                    FoldRow(showAll ? "Show Less" : "Show All \(all.count)", isOpen: showAll, id: "person-todos-all") {
                        withAnimation { showAll.toggle() }
                    }
                    .brainListRow()
                }
            } header: {
                SectionHeader("To-Dos", count: all.count, spaced: false).peopleHeaderRow()
            }
        }
    }
}

// MARK: - About

/// The summary sentence, relationship, other names, one row per date, Keep in Touch and "Add a Date".
/// "Edit" beside the header opens Edit Details; so does every row, at its own field.
private struct PersonAboutSection: View {
    @Environment(AppModel.self) private var app

    let d: PersonDetail
    let edit: (PersonEditField) -> Void
    let addDate: () -> Void

    var body: some View {
        Section {
            summaryRow
            PersonAboutRow("Relationship", value: relationship, id: "person-relationship") { edit(.relationship) }
            alsoCalledRow
            ForEach(d.dates ?? []) { date in
                dateRow(date)
            }
            if PeopleWords.canMessage(d.person) {
                PersonCadenceRow(person: d.person)
            }
            PeopleAddRow("Add a Date", id: "person-add-date", action: addDate)
        } header: {
            SectionHeader("About", actionTitle: "Edit", spaced: false, actionID: "about-edit") {
                edit(.top)
            }
            .peopleHeaderRow()
        }
    }

    private var relationship: String? {
        guard let whole = (d.profile?.relationship ?? d.person.relationship)?.nonEmpty else { return nil }
        return TitleForms.capitalFirst(whole)
    }

    @ViewBuilder private var summaryRow: some View {
        if let summary = d.profile?.summary?.nonEmpty {
            Text(verbatim: summary)
                .font(.body)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.l)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
                .peoplePlainRule()
                .brainListRow()
        }
    }

    @ViewBuilder private var alsoCalledRow: some View {
        if let names = d.profile?.alsoCalled, !names.isEmpty {
            PersonAboutRow("Also Called", value: names.joined(separator: ", "), id: "person-also-called") {
                edit(.alsoCalled)
            }
        }
    }

    /// "Birthday" / "Jan 4". The countdown lives in Coming Up only. A date you added swipes to Remove.
    private func dateRow(_ date: PersonDate) -> some View {
        let day = PeopleWords.day(date.on) ?? PeopleWords.day(date.date) ?? date.date
        return PersonAboutRow(MetaPart.capitalised(date.label), value: day, id: "person-date-row") { edit(.dates) }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if date.source != "contacts" {
                    SwipeAction("Remove", symbol: "trash", fill: .delete) { remove(date) }
                }
            }
    }

    private func remove(_ date: PersonDate) {
        let key = d.person.key
        let prefix = date.label.lowercased() + ":"
        let kept = (d.profile?.dates ?? []).filter { !$0.lowercased().hasPrefix(prefix) }
        Task {
            await app.run("Removed") {
                _ = try await $0.setProfile(key, ["dates": .array(kept.map(JSONValue.string))])
            }
        }
    }
}

/// A label and its value as a row that opens Edit Details: side by side, or the value under the label
/// when the two do not fit one line. A value that is not set shows "Add" in link ink in its place.
private struct PersonAboutRow: View {
    private let label: String
    private let value: String?
    private let id: String
    private let action: () -> Void

    init(_ label: String, value: String?, id: String, action: @escaping () -> Void) {
        self.label = label
        self.value = value
        self.id = id
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    name.fixedSize()
                    Spacer(minLength: Space.s)
                    amount.fixedSize()
                }
                VStack(alignment: .leading, spacing: Space.hair) {
                    name.fixedSize(horizontal: false, vertical: true)
                    amount.fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, Space.l)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .identifier(id)
        .peoplePlainRule()
        .brainListRow()
    }

    private var name: some View {
        Text(verbatim: label).font(.body).foregroundStyle(.primary)
    }

    private var amount: some View {
        Text(verbatim: value ?? "Add")
            .font(.body)
            .foregroundStyle(value == nil ? Tone.link : Color.secondary)
    }
}

/// Keep in Touch: the whole row is a menu, and a choice saves at once. Past the rhythm you pick, the
/// person shows in Needs Attention.
private struct PersonCadenceRow: View {
    @Environment(AppModel.self) private var app

    let person: Person
    /// What you just picked, shown before the brain has answered.
    @State private var picked: Int?

    private struct Choice: Identifiable {
        let title: String
        /// 0 is Off.
        let days: Int
        var id: Int { days }
    }

    private static let usual: [Choice] = [
        Choice(title: "Off", days: 0),
        Choice(title: "Every Week", days: 7),
        Choice(title: "Every 2 Weeks", days: 14),
        Choice(title: "Every Month", days: 30),
        Choice(title: "Every 3 Months", days: 90),
    ]

    private var current: Int { picked ?? person.cadenceDays ?? 0 }

    /// The five choices, and the rhythm in force when it is none of them.
    private var choices: [Choice] {
        let days = current
        if Self.usual.contains(where: { $0.days == days }) { return Self.usual }
        return Self.usual + [Choice(title: days == 1 ? "Every Day" : "Every \(days) Days", days: days)]
    }

    var body: some View {
        let all = choices
        let title = all.first { $0.days == current }?.title ?? "Off"
        Menu {
            ForEach(all) { choice in
                Button {
                    change(choice.days)
                } label: {
                    if choice.days == current {
                        Label(choice.title, systemImage: "checkmark")
                    } else {
                        Text(verbatim: choice.title)
                    }
                }
            }
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    name.fixedSize()
                    Spacer(minLength: Space.s)
                    value(title).fixedSize()
                }
                VStack(alignment: .leading, spacing: Space.hair) {
                    name.fixedSize(horizontal: false, vertical: true)
                    value(title)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, Space.l)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
            .contentShape(.rect)
        }
        .accessibilityIdentifier("person-cadence")
        .peoplePlainRule()
        .brainListRow()
    }

    private var name: some View {
        Text(verbatim: "Keep in Touch").font(.body).foregroundStyle(Color.primary)   // `.primary` alone is the menu's tint
    }

    private func value(_ title: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
            Text(verbatim: title)
                .font(.body)
                .foregroundStyle(Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.up.chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color(.tertiaryLabel))
                .accessibilityHidden(true)
        }
    }

    private func change(_ days: Int) {
        picked = days
        let key = person.key
        let label = person.label
        Task {
            let ok = await app.run(days > 0 ? "You’ll be reminded to keep in touch with \(label)" : "Keep in touch off") {
                _ = try await $0.setCadence(key, days: days > 0 ? days : nil)
            }
            if !ok { picked = nil }
        }
    }
}

// MARK: - Things to Remember

/// One list for the two places facts live: notes you saved and what the brain learned. A fact in both
/// places is shown once, as the note (it knows where it came from).
private struct PersonRememberSection: View {
    let d: PersonDetail
    @Binding var sheet: BrainSheet?
    let edit: () -> Void
    let add: () -> Void

    @State private var showAll = false

    private struct Fact: Identifiable {
        let id: String
        let text: String
        /// The saved note; nil for something the brain learned.
        let item: Item?
    }

    private var facts: [Fact] {
        var out: [Fact] = []
        var seen: Set<String> = []
        for item in d.facts {
            let plain = PeopleWords.plain(item.title)
            if seen.contains(plain) { continue }
            seen.insert(plain)
            out.append(Fact(id: "note:" + item.id, text: item.title, item: item))
        }
        for learned in d.profile?.facts ?? [] {
            let plain = PeopleWords.plain(learned)
            if plain.isEmpty || seen.contains(plain) { continue }
            seen.insert(plain)
            out.append(Fact(id: "learned:" + plain, text: MetaPart.capitalised(learned), item: nil))
        }
        return out
    }

    var body: some View {
        let all = facts
        if !all.isEmpty {
            let shown = showAll || all.count <= 5 ? all : Array(all.prefix(5))
            Section {
                ForEach(shown) { fact in
                    row(fact)
                }
                if all.count > 5 {
                    FoldRow(showAll ? "Show Less" : "Show All \(all.count)", isOpen: showAll, inset: 0,
                            id: "person-facts-all") {
                        withAnimation { showAll.toggle() }
                    }
                    .brainListRow()
                }
                PeopleAddRow("Add", id: "person-add-fact", action: add)
            } header: {
                SectionHeader("Things to Remember", count: all.count, spaced: false).peopleHeaderRow()
            }
        }
    }

    /// A note opens its details; a learned fact opens Edit Details at its line and carries the sparkle.
    private func row(_ fact: Fact) -> some View {
        var open: () -> Void = edit
        var sparkle = true
        if let item = fact.item {
            let todo = TodoRef(item)
            open = { sheet = BrainSheet.todo(todo) }
            sparkle = todo.fromMessage
        }
        return BrainRow(title: fact.text, sparkle: sparkle, id: "person-fact", action: open)
            .brainListRow()
    }
}

// MARK: - Saved

/// Other saved things tied to them: "Taqueria El Sol on Main St" / "Places to try".
private struct PersonSavedSection: View {
    let d: PersonDetail
    let ticks: PersonTicks
    @Binding var sheet: BrainSheet?

    @State private var showAll = false

    var body: some View {
        let all = d.other
        if !all.isEmpty {
            let shown = showAll || all.count <= 3 ? all : Array(all.prefix(3))
            Section {
                ForEach(shown) { item in
                    row(item)
                }
                if all.count > 3 {
                    FoldRow(showAll ? "Show Less" : "Show All \(all.count)", isOpen: showAll, id: "person-saved-all") {
                        withAnimation { showAll.toggle() }
                    }
                    .brainListRow()
                }
            } header: {
                SectionHeader("Saved", count: all.count, spaced: false).peopleHeaderRow()
            }
        }
    }

    private func row(_ item: Item) -> some View {
        var meta: [MetaPart] = []
        if let collection = item.collectionLabel?.nonEmpty { meta.append(MetaPart(collection)) }
        return PersonTodoRow(todo: PersonTodo.ref(item, person: d.person), ticks: ticks, sheet: $sheet,
                             meta: meta, id: "person-saved")
    }
}
