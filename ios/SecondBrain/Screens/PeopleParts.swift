import SecondBrainKit
import SwiftUI
import UIKit

// What the People tab, a person's page and the Gifts sheet share: the words, the links out to Messages
// and Phone, loading with a saved copy, and the rows that sit in their system lists.

// MARK: - Words

/// Every string People composes from the brain's fields, so a title can be laid out (and wrapped) here.
enum PeopleWords {
    /// A no-break space: it keeps "in 9 days" and a short name on one line when a title wraps.
    static let tie = "\u{00A0}"

    /// A short name is kept whole on its line; a long one is left to wrap between its words.
    static func tied(_ name: String) -> String {
        name.count <= 16 ? name.replacingOccurrences(of: " ", with: tie) : name
    }

    /// "just now", "21 min ago", "2 h ago", "yesterday", "3 days ago", then "Dec 3".
    static func ago(_ when: Date, now: Date = Date()) -> String {
        let seconds = Int(now.timeIntervalSince(when))
        if seconds < 60 { return "just now" }
        if seconds < 3600 { return "\(seconds / 60) min ago" }
        if seconds < 86_400 { return "\(seconds / 3600) h ago" }
        let days = seconds / 86_400
        if days == 1 { return "yesterday" }
        if days < 14 { return "\(days) days ago" }
        return BrainDate.shortDay(when, weekday: false)
    }

    static func ago(_ stamp: String?, now: Date = Date()) -> String? {
        guard let when = BrainDate.parse(stamp) else { return nil }
        return ago(when, now: now)
    }

    /// "Talked 21 min ago", "Talked 3 days ago", then "Talked Dec 3".
    static func talked(_ stamp: String?, now: Date = Date()) -> String? {
        guard let words = ago(stamp, now: now) else { return nil }
        return "Talked " + words
    }

    /// A keep-in-touch gap: "Talked 3 weeks ago" between two and eight weeks, otherwise as `talked`.
    static func talkedGap(days: Int?, at stamp: String?, now: Date = Date()) -> String? {
        if let days, days >= 14, days < 56 { return "Talked \(days / 7) weeks ago" }
        return talked(stamp, now: now)
    }

    /// "today", "tomorrow", "in 9 days", for the end of a title.
    static func until(_ days: Int) -> String {
        if days < 1 { return "today" }
        if days == 1 { return "tomorrow" }
        return "in" + tie + "\(days)" + tie + "days"
    }

    /// "Today", "Tomorrow", "In 9 days", as a part of a meta line.
    static func untilPart(_ days: Int) -> String {
        if days < 1 { return "Today" }
        if days == 1 { return "Tomorrow" }
        return "In \(days) days"
    }

    /// "Jan 4" from "2027-01-04", or from a yearly "01-04".
    static func day(_ date: String?) -> String? {
        guard let date, !date.isEmpty else { return nil }
        return BrainDate.shortDay(date.count == 5 ? "2000-" + date : date)
    }

    /// The day something was due, in the words every row uses: "Yesterday", "Thursday", "Thu, Dec 17".
    static func dueDay(_ date: String?, now: Date = Date()) -> String? {
        guard let day = BrainDate.day(date) else { return nil }
        return DayWords.day(day, now: now)
    }

    /// Open between the two of you: the number on a face and in "1 open".
    static func open(_ person: Person) -> Int {
        person.betweenYou ?? (person.promises + person.waiting)
    }

    /// Someone you text one to one.
    static func canMessage(_ person: Person) -> Bool {
        person.canMessage ?? (person.handle != nil && !person.group && !person.mentioned)
    }

    static func canCall(_ person: Person) -> Bool {
        person.canCall ?? (canMessage(person) && !(person.handle ?? "@").contains("@"))
    }

    /// A row's caption, two parts at most: who they are, then when ("Piano teacher · Talked 5 days ago").
    static func caption(_ person: Person, now: Date = Date()) -> [MetaPart] {
        var parts: [MetaPart] = []
        if let who = person.whoCaption?.nonEmpty {
            parts.append(MetaPart(MetaPart.capitalised(who)))
        }
        if let next = person.nextDate, let days = next.days, days >= 0, days <= 30 {
            parts.append(MetaPart(next.label + " " + until(days)))
        } else if !person.mentioned, let words = talked(person.lastTalked ?? person.last, now: now) {
            parts.append(MetaPart(words))
        }
        return parts
    }

    /// Under the name on their page: the whole relationship, then when you last talked.
    static func headerCaption(_ detail: PersonDetail, now: Date = Date()) -> [MetaPart] {
        let person = detail.person
        var parts: [MetaPart] = []
        if let whole = (detail.profile?.relationship ?? person.relationship)?.nonEmpty {
            parts.append(MetaPart(TitleForms.capitalFirst(whole)))
        } else if let group = person.sectionLabel?.nonEmpty {
            parts.append(MetaPart(group))
        }
        if !person.mentioned, let words = talked(person.lastTalked ?? person.last, now: now) {
            parts.append(MetaPart(words))
        }
        return parts
    }

    /// "Sarah, 2 open": what VoiceOver says for a face.
    static func spokenFace(_ person: Person) -> String {
        let count = open(person)
        return count > 0 ? "\(person.label), \(count) open" : person.label
    }

    /// The same words for a fact or a note, whatever their capitals and punctuation.
    static func plain(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}

/// The way out to Messages, Phone and Mail for a number or an address.
enum PeopleLinks {
    static func sms(_ handle: String?) -> URL? {
        guard let handle, !handle.isEmpty else { return nil }
        return URL(string: "sms:" + handle.filter { !$0.isWhitespace })
    }

    static func tel(_ handle: String?) -> URL? {
        guard let handle, !handle.contains("@") else { return nil }
        let digits = handle.filter { $0.isNumber || $0 == "+" }
        guard !digits.isEmpty else { return nil }
        return URL(string: "tel:" + digits)
    }

    static func mail(_ handle: String?) -> URL? {
        guard let handle, handle.contains("@") else { return nil }
        return URL(string: "mailto:" + handle.filter { !$0.isWhitespace })
    }
}

/// What a Needs Attention row says and what its one button does, from the fields the brain sends.
struct PeopleAttentionWords {
    enum Verb {
        /// Opens the Gifts sheet.
        case gifts
        case call(URL)
        /// Opens your Messages thread, to answer a question.
        case reply(URL)
        /// Opens your Messages thread, to ask after something you are waiting on.
        case text(URL)
        /// Marks the to-do with this id done.
        case done(String)

        var word: String {
            switch self {
            case .gifts: return "Gifts"
            case .call: return "Call"
            case .reply: return "Reply"
            case .text: return "Text"
            case .done: return "Done"
            }
        }
    }

    let title: String
    let short: String?
    let meta: [MetaPart]
    /// Nil when the verb is impossible (no number to call or text): the row then only opens the person.
    let verb: Verb?
    /// A row about reaching someone (a call to return, a question, keeping in touch, something they owe
    /// you): every way there is, Message first as on their page. Empty for any other row.
    let reach: [Reach]

    struct Reach: Identifiable {
        enum Way {
            case message
            case call
        }

        let way: Way
        let url: URL
        /// The one the row is about: Call on a call to return, Message on a question.
        let primary: Bool

        var id: String { way == .call ? "call" : "message" }
        var symbol: String { way == .call ? "phone.fill" : "message.fill" }

        func spoken(_ name: String) -> String { (way == .call ? "Call " : "Message ") + name }
    }

    init(_ item: PeopleAttention, now: Date = Date()) {
        let name = item.label
        var title = item.title
        var short: String? = nil
        var meta: [MetaPart] = []
        var verb: Verb? = nil
        let messageURL: URL? = (item.canMessage ?? false) ? PeopleLinks.sms(item.handle) : nil
        let callURL: URL? = (item.canCall ?? false) ? PeopleLinks.tel(item.handle) : nil

        switch item.kind {
        case "date":
            if let days = item.days {
                title = name + "’s " + (item.dateLabel ?? "date").lowercased() + " " + PeopleWords.until(days)
            }
            if let day = PeopleWords.day(item.on) { meta.append(MetaPart(day)) }
            if let count = item.giftCount, count > 0 {
                meta.append(MetaPart(count == 1 ? "1 gift idea" : "\(count) gift ideas"))
            }
            verb = .gifts
        case "callback":
            let whole = item.itemTitle ?? item.title
            title = whole == "Call back " + name ? "Call back " + PeopleWords.tied(name) : whole
            short = item.itemShortTitle
            meta.append(MetaPart("Missed call"))
            if let ago = PeopleWords.ago(item.at, now: now) { meta.append(MetaPart(ago)) }
            if let callURL { verb = .call(callURL) }
        case "reply":
            let ago = PeopleWords.ago(item.at, now: now)
            if let question = item.questionShort?.nonEmpty {
                title = "“" + question + "”"
                meta.append(MetaPart(name + " asked"))
                if let ago { meta.append(MetaPart(ago)) }
            } else {
                title = name + " asked you something"
                if let ago { meta.append(MetaPart("Asked " + ago)) }
            }
            if let messageURL { verb = .reply(messageURL) }
        case "promise":
            title = item.itemTitle ?? item.title
            short = item.itemShortTitle
            meta = MetaPart.parts(overdue: true, standing: .promise, when: PeopleWords.dueDay(item.due, now: now))
            if let id = item.itemId { verb = .done(id) }
        case "waiting":
            title = item.itemTitle ?? item.title
            short = item.itemShortTitle
            meta = MetaPart.parts(overdue: true, standing: .waiting, when: PeopleWords.dueDay(item.due, now: now),
                                  who: name, photo: item.photo)
            if let messageURL { verb = .text(messageURL) }
        case "checkin":
            if let callURL {
                title = "Call " + PeopleWords.tied(name)
                verb = .call(callURL)
            } else if let messageURL {
                title = "Text " + PeopleWords.tied(name)
                verb = .text(messageURL)
            } else {
                title = "Call " + PeopleWords.tied(name)
            }
            if let words = PeopleWords.talkedGap(days: item.gapDays, at: item.at, now: now) {
                meta.append(MetaPart(words))
            }
        default:
            // A kind this app does not know yet: the brain's own sentence, and the row opens the person.
            if let line = item.subtitle?.nonEmpty { meta.append(MetaPart(line)) }
        }

        self.title = title
        self.short = short
        self.meta = meta
        self.verb = verb
        var reach: [Reach] = []
        if ["callback", "reply", "waiting", "checkin"].contains(item.kind) {
            let calls = item.kind == "callback" || (item.kind == "checkin" && callURL != nil)
            if let messageURL { reach.append(Reach(way: .message, url: messageURL, primary: !calls)) }
            if let callURL { reach.append(Reach(way: .call, url: callURL, primary: calls)) }
        }
        self.reach = reach
    }

    /// The button's full name for VoiceOver: "Call Dr. Lee’s office", "Mark Send Sarah the photos done".
    func spoken(_ verb: Verb, name: String) -> String {
        switch verb {
        case .gifts: return "Gifts for " + name
        case .call: return "Call " + name
        case .reply: return "Reply to " + name
        case .text: return "Text " + name
        case .done: return "Mark " + title + " done"
        }
    }
}

// MARK: - What the tab has already loaded

/// The people the tab last showed, so a person's page can draw its name and photo before it has loaded,
/// and so "Pin to Top" knows when all eight places are taken.
@MainActor
enum PeopleMemo {
    static var people: [String: Person] = [:]
    static var pinned = 0
    static let mostPinned = 8

    static func remember(_ list: PeopleList) {
        var byKey: [String: Person] = [:]
        for person in list.people { byKey[person.key] = person }
        people = byKey
        pinned = list.people.filter { $0.isPinned }.count
    }

    static var canPinMore: Bool { pinned < mostPinned }
}

// MARK: - Loading, with a saved copy

/// What a People screen has to draw from: the value once there is one, and how it stands.
struct PeopleLoad<T> {
    let value: T?
    /// Nothing could be loaded and nothing is saved.
    let failed: Bool
    /// The brain says there is no such thing any more (a person merged or removed elsewhere).
    let gone: Bool
    /// Set while the value on screen is the copy saved on the phone.
    let offlineSince: Date?
    let retry: () -> Void
}

/// Loads `T` and keeps a copy on the phone. The saved copy is shown at once and refreshed in place; the
/// screen itself draws its placeholder, its offline row and its "cannot load" state from `PeopleLoad`.
struct PeopleLoader<T: Codable, Content: View>: View {
    @Environment(AppModel.self) private var app

    private let name: String
    private let load: (BrainAPI) async throws -> T
    private let content: (PeopleLoad<T>) -> Content

    @State private var value: T?
    @State private var fresh = false
    @State private var failed = false
    @State private var gone = false
    @State private var offlineSince: Date?

    init(saveAs name: String, _ load: @escaping (BrainAPI) async throws -> T,
         @ViewBuilder content: @escaping (PeopleLoad<T>) -> Content) {
        self.name = name
        self.load = load
        self.content = content
    }

    var body: some View {
        content(PeopleLoad(value: value, failed: failed, gone: gone, offlineSince: offlineSince,
                           retry: { Task { await reload() } }))
            .task(id: app.tick) { await reload() }
            .refreshable { await reload() }
    }

    private func reload() async {
        guard let api = app.api else { return }
        let file = OfflineStore.url(name)
        if value == nil, let saved = OfflineStore.read(T.self, from: file) {
            value = saved.0
        }
        do {
            let loaded = try await load(api)
            value = loaded
            fresh = true
            failed = false
            gone = false
            offlineSince = nil
            OfflineStore.write(loaded, to: file)
        } catch is CancellationError {
        } catch {
            if (error as? URLError)?.code == .cancelled { return }
            if let refused = error as? BrainError, case .server(let status, _) = refused, status == 404 {
                value = nil
                gone = true
                return
            }
            if !fresh, let saved = OfflineStore.read(T.self, from: file) {
                value = saved.0
                offlineSince = saved.1
            } else if value == nil {
                failed = true
            }
        }
    }
}

// MARK: - Rows of a system list

extension View {
    /// A row that sits on the page, not on a card: the offline row, the faces, a person's header.
    func peopleBareRow(top: CGFloat = 0, bottom: CGFloat = 0) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    /// A `SectionHeader(spaced: false)` as the header of a list section: on the section's own edge,
    /// 8 pt above its card.
    func peopleHeaderRow() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: Space.s, trailing: 0))
    }

    /// The list's separator under a row with no lead: from the card's inner edge to its inner edge.
    func peoplePlainRule() -> some View {
        alignmentGuide(.listRowSeparatorLeading) { _ in Space.l }
            .alignmentGuide(.listRowSeparatorTrailing) { d in d.width - Space.l }
    }

    /// What every People list has: grouped cards 32 pt apart, the first content 8 pt under the bar,
    /// and rows as short as their own design (a 40 pt label row).
    func peopleListStyle() -> some View {
        listStyle(.insetGrouped)
            .listSectionSpacing(Space.xxl)
            .contentMargins(.top, Space.s, for: .scrollContent)
            .readableRows()
            .environment(\.defaultMinListRowHeight, 1)
    }
}

/// A group's name inside a card of a system list ("Likes", a day of History): the shared label row,
/// with its hairline from the card's inner edge unless it is the first row.
struct PeopleLabelRow: View {
    private let title: String
    private let first: Bool

    init(_ title: String, first: Bool) {
        self.title = title
        self.first = first
    }

    var body: some View {
        LabelRow(title)
            .overlay(alignment: .top) {
                if !first { Hairline().padding(.horizontal, Space.l) }
            }
            .brainListRow()
            .listRowSeparator(.hidden)
    }
}

/// "+ Add Idea", "+ Add a Date", "+ Add": the last row of a card, in link ink.
struct PeopleAddRow: View {
    private let title: String
    private let id: String
    private let action: () -> Void

    init(_ title: String, id: String, action: @escaping () -> Void) {
        self.title = title
        self.id = id
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: Space.s) {
                Image(systemName: "plus")
                    .font(.body.weight(.semibold))
                    .accessibilityHidden(true)
                Text(verbatim: title)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Tone.link)
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .identifier(id)
        .peoplePlainRule()
        .brainListRow()
    }
}

// MARK: - A person, as a row and as a face

/// What a person's touch-and-hold menu can do that needs the page behind it.
struct PeoplePersonActions {
    let pin: (Person, Bool) -> Void
    let ask: (Person) -> Void
    let rename: (Person) -> Void
    let remove: (Person) -> Void
}

/// Pin to Top (or Unpin) · Message · Call · Ask About Sarah · Rename or Merge… · Remove…
/// Only the ones that apply.
struct PeoplePersonMenu: View {
    @Environment(\.openURL) private var openURL

    let person: Person
    let actions: PeoplePersonActions

    var body: some View {
        pinButton
        if PeopleWords.canMessage(person), let url = PeopleLinks.sms(person.handle) {
            Button {
                openURL(url)
            } label: {
                Label("Message", systemImage: "message")
            }
        }
        if PeopleWords.canCall(person), let url = PeopleLinks.tel(person.handle) {
            Button {
                openURL(url)
            } label: {
                Label("Call", systemImage: "phone")
            }
        }
        Button("Ask About \(person.label)") { actions.ask(person) }
        Button {
            actions.rename(person)
        } label: {
            Label("Rename or Merge…", systemImage: "person.2.badge.gearshape")
        }
        Divider()
        Button(role: .destructive) {
            actions.remove(person)
        } label: {
            Label("Remove…", systemImage: "person.crop.circle.badge.minus")
        }
    }

    @ViewBuilder private var pinButton: some View {
        if person.isPinned {
            Button {
                actions.pin(person, false)
            } label: {
                Label("Unpin", systemImage: "pin.slash")
            }
        } else {
            Button {
                actions.pin(person, true)
            } label: {
                Label("Pin to Top", systemImage: "pin")
            }
            .disabled(!PeopleMemo.canPinMore)
        }
    }
}

/// Someone in Everyone Else, under "Pinned" at large text, or in search results.
struct PeoplePersonRow: View {
    @Environment(AppModel.self) private var app
    let person: Person
    let open: () -> Void

    var body: some View {
        let count = PeopleWords.open(person)
        BrainRow(lead: .photo(name: person.label, photo: person.photo, symbol: person.group ? "person.3.fill" : nil),
                 title: person.label,
                 meta: PeopleWords.caption(person),
                 trailing: count > 0 ? BrainRow.Trailing.count("\(count) open") : BrainRow.Trailing.chevron,
                 selected: app.isOpen(.person(person.key), in: .people),
                 id: "person-row",
                 action: open)
            .brainListRow()
    }
}

/// A pinned person: the photo, the number open between you, the whole name under it.
struct PeopleFace: View {
    @Environment(AppModel.self) private var app
    let person: Person
    let open: () -> Void

    var body: some View {
        let count = PeopleWords.open(person)
        Button(action: open) {
            VStack(spacing: Space.s) {
                AvatarView(name: person.label, photo: person.photo, size: Size.avatarL,
                           symbol: person.group ? "person.3.fill" : nil)
                    .overlay {
                        // iPad: the person whose page is open.
                        if app.isOpen(.person(person.key), in: .people) {
                            Circle().strokeBorder(Color.accentColor, lineWidth: 3).padding(-5)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if count > 0 {
                            // 4 pt right and 2 pt up from the photo's corner, plus the 2 pt ring.
                            CountBadge(count, kind: .neutral, ring: Tone.ground).offset(x: 6, y: -4)
                        }
                    }
                Text(verbatim: person.label)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: PeopleWords.spokenFace(person)))
        .accessibilityIdentifier("person-face")
    }
}

/// The pinned faces: equal columns 8 pt apart, rows 16 pt apart, never scrolling sideways.
struct PeopleFaceGrid: View {
    let people: [Person]
    let columns: Int
    let open: (Person) -> Void
    let actions: PeoplePersonActions

    var body: some View {
        let cells = Array(repeating: GridItem(.flexible(), spacing: Space.s, alignment: .top), count: max(columns, 1))
        LazyVGrid(columns: cells, alignment: .center, spacing: Space.l) {
            ForEach(people) { person in
                PeopleFace(person: person, open: { open(person) })
                    .contextMenu { PeoplePersonMenu(person: person, actions: actions) }
            }
        }
    }
}

/// How the pinned people are drawn, decided by measuring their names, never by counting letters.
enum PeopleFaceFit {
    /// 4 columns; 3 when one word of a name is wider than a column of four; 0 (ordinary rows under
    /// "Pinned") when it is wider than a column of three too, or the text is an accessibility size.
    static func columns(names: [String], listWidth: CGFloat, accessibility: Bool) -> Int {
        if accessibility { return 0 }
        guard listWidth > 0 else { return 4 }
        let widest = widestWord(names)
        // The list keeps 16 or 20 pt a side; taking the wider keeps a close call on the safe side.
        let room = listWidth - 40
        for count in [4, 3] {
            let column = (room - CGFloat(count - 1) * Space.s) / CGFloat(count)
            if widest <= column { return count }
        }
        return 0
    }

    /// The widest single word among the names, in the face's own font at the current text size.
    static func widestWord(_ names: [String]) -> CGFloat {
        let size = UIFont.preferredFont(forTextStyle: .footnote).pointSize
        let font = UIFont.systemFont(ofSize: size, weight: .medium)
        var widest: CGFloat = 0
        for name in names {
            for word in name.split(separator: " ") {
                let width = (String(word) as NSString).size(withAttributes: [NSAttributedString.Key.font: font]).width
                widest = max(widest, width.rounded(.up))
            }
        }
        return widest
    }
}

// MARK: - Needs Attention

/// One thing you owe somebody: who, what, and one button that does its word. A tap on the row opens
/// the person; no button repeats that.
struct PeopleAttentionRow: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    let item: PeopleAttention
    let person: Person?
    /// The first row of the tab: on focus glass, with the one filled button.
    var focus = false
    let showGifts: () -> Void

    var body: some View {
        let words = PeopleAttentionWords(item)
        BrainRow(lead: .photo(name: item.label, photo: item.photo ?? person?.photo,
                              symbol: person?.group == true ? "person.3.fill" : nil),
                 title: words.title,
                 short: words.short,
                 meta: words.meta,
                 trailing: trailing(words),
                 strong: focus,
                 id: "attention-row",
                 action: { app.navigate(.person(item.key), in: .people) })
            .brainListRow(focus: focus)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if item.nudgeId != nil {
                    SwipeAction(dismissLabel, symbol: "xmark") { Task { await nudge(.dismiss) } }
                    SwipeAction("Snooze", symbol: "moon.zzz") { Task { await nudge(.snooze, days: 3) } }
                }
            }
            .contextMenu {
                if item.nudgeId != nil {
                    NudgeMenu(dismissLabel: dismissLabel) { action, days in
                        Task { await nudge(action, days: days) }
                    }
                }
            }
    }

    private func trailing(_ words: PeopleAttentionWords) -> BrainRow.Trailing {
        if !words.reach.isEmpty {
            return .icons(words.reach.map { way in
                BrainRow.Icon(way.symbol, prominent: focus && way.primary, id: "attention-" + way.id,
                              label: way.spoken(item.label), action: { openURL(way.url) })
            })
        }
        guard let verb = words.verb else { return .chevron }
        return .button(verb.word, prominent: focus, id: "attention-" + item.kind, label: words.spoken(verb, name: item.label),
                       action: { act(verb, words: words) })
    }

    private var dismissLabel: String { item.kind == "checkin" ? "Not This Time" : "Dismiss" }

    private func act(_ verb: PeopleAttentionWords.Verb, words: PeopleAttentionWords) {
        switch verb {
        case .gifts:
            showGifts()
        case .call(let url), .reply(let url), .text(let url):
            openURL(url)
        case .done(let id):
            let todo = TodoRef(itemId: id, title: words.title, short: words.short, late: true, standing: .promise,
                               due: item.due, person: item.label, personKey: item.key, personPhoto: item.photo)
            Task { await TodoWork.setDone(todo, true, app: app) }
        }
    }

    private func nudge(_ action: NudgeAction, days: Int? = nil) async {
        guard let id = item.nudgeId else { return }
        let message: String
        switch action {
        case .snooze: message = "Snoozed until " + NudgeMenu.until(days ?? 1)
        case .dismiss: message = item.kind == "checkin" ? "Okay, it’ll come back next cycle" : "Dismissed"
        case .clear: message = "Back"
        }
        await app.run(message, undo: { await app.run(nil) { try await $0.nudge(id, .clear) } }) {
            _ = try await $0.nudge(id, action, days: days)
        }
    }
}
