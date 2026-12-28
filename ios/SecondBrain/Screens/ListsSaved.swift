import Observation
import SecondBrainKit
import SwiftUI
import UIKit

// Saved things: places to try, shows to watch, gift ideas, facts about people. One card with the same
// ring and the same timing as a to-do list; the sheet has the whole message and the picture.

// MARK: - What was changed on this visit

/// The page's own record of Done and Loved, drawn over the brain's answer. A ticked row stays in its
/// place, struck through, until two seconds after the last touch; then it joins "Done".
@MainActor
@Observable
final class SavedMarks {
    /// What each touched card is now: want, done or loved.
    private(set) var status: [String: String] = [:]
    /// Ticked and still in place.
    private(set) var struck: Set<String> = []
    @ObservationIgnored private var timer: Task<Void, Never>?

    func status(of card: SavedCard) -> String { status[card.id] ?? card.status }

    func set(_ card: SavedCard, _ new: String) {
        let before = status(of: card)
        status[card.id] = new
        if before == "want", new != "want" {
            struck.insert(card.id)
        } else if new == "want" {
            struck.remove(card.id)
        }
        restart()
    }

    /// The brain refused: back to what it was.
    func revert(_ card: SavedCard, to old: String) {
        status[card.id] = old
        struck.remove(card.id)
    }

    func settle() {
        timer?.cancel()
        timer = nil
        guard !struck.isEmpty else { return }
        if UIAccessibility.isReduceMotionEnabled {
            struck = []
        } else {
            withAnimation(.snappy) { struck = [] }
        }
    }

    private func restart() {
        timer?.cancel()
        timer = nil
        // With VoiceOver or Switch Control on, focus must never move by itself.
        if UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning { return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.settle()
        }
    }
}

// MARK: - The page

struct SavedCardsPage: View {
    let key: String

    var body: some View {
        ListsLoader(key: key, saveAs: "lists.saved." + key, { [key] api in try await api.savedCards(key) }) { state in
            SavedCardsBody(key: key, state: state)
        }
        .id(key)
    }
}

private struct SavedCardsBody: View {
    @Environment(AppModel.self) private var app

    let key: String
    let state: ListsLoadState<SavedCards>

    @State private var marks = SavedMarks()
    @State private var open: SavedCard?
    @State private var doneOpen = false

    var body: some View {
        ListsPage(title) {
            if let since = state.offlineSince {
                Section { ListsOfflineRow(since: since, retry: state.reload) }
            }
            content
        }
        .sheet(item: $open) { card in
            ListsSavedSheet(card: card, label: title, tracksStatus: tracksStatus,
                            status: marks.status(of: card), onStatus: { marks.set(card, $0) })
        }
        .onDisappear { marks.settle() }
    }

    private var title: String { state.value?.label ?? ListsKnown.saved[key]?.label ?? "Saved" }

    private var tracksStatus: Bool {
        state.value?.hasStatus ?? ListsKnown.saved[key]?.hasStatus ?? (key != "about_person")
    }

    // MARK: Groups

    /// A struck card is still among the ones not done yet.
    private func isOpen(_ card: SavedCard) -> Bool {
        marks.struck.contains(card.id) || marks.status(of: card) == "want"
    }

    @ViewBuilder private var content: some View {
        if let cards = state.value?.cards {
            if cards.isEmpty {
                Section { ListsStateRow(block: StateBlock(symbol: ListStyle.symbol(key), title: "Nothing Saved Yet")) }
            } else if tracksStatus {
                Section { groups(cards) }
            } else {
                Section { facts(cards) }
            }
        } else if state.failed {
            Section { ListsStateRow(block: StateBlock.unreachable(retry: state.reload)) }
        } else {
            Section { ListsPlaceholderRows() }
        }
    }

    /// Not done yet (no label), then Loved, then Done, folded.
    @ViewBuilder
    private func groups(_ cards: [SavedCard]) -> some View {
        let want = cards.filter { isOpen($0) }
        let loved = cards.filter { !isOpen($0) && marks.status(of: $0) == "loved" }
        let done = cards.filter { !isOpen($0) && marks.status(of: $0) != "loved" }
        ForEach(Array(want.enumerated()), id: \.element.id) { index, card in
            SavedOpenRow(card: card, gift: isGift, done: marks.status(of: card) != "want",
                         rule: index == 0 ? ListsRule.bare : ListsRule.text,
                         toggle: { toggle(card) }, open: { open = card })
                .savedActions(ref(card), done: marks.status(of: card) != "want", toggleDone: { toggle(card) })
        }
        if !loved.isEmpty {
            ListsLabel("Loved").listsCardRow(want.isEmpty ? ListsRule.bare : ListsRule.label)
            finished(loved)
        }
        if !done.isEmpty {
            FinishedGroupRow("Done", count: done.count, isOpen: doneOpen, id: "finished-group") {
                withAnimation { doneOpen.toggle() }
            }
            .listsCardRow(want.isEmpty && loved.isEmpty ? ListsRule.bare : ListsRule.label)
            if doneOpen { finished(done) }
        }
    }

    private func finished(_ cards: [SavedCard]) -> some View {
        ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
            let isLoved = marks.status(of: card) == "loved"
            BrainRow(lead: .ring(done: true, color: CheckRing.color(saved: true), id: "saved-status-done",
                                 toggle: { set(card, "want") }),
                     title: card.title, meta: SavedWords.meta(card, gift: isGift, site: false),
                     trailing: .heart(on: isLoved, toggle: { set(card, isLoved ? "done" : "loved") }),
                     id: "saved-row", action: { open = card })
                .listsCardRow(index == 0 ? ListsRule.bare : ListsRule.text)
                .savedActions(ref(card), done: true, toggleDone: { set(card, "want") })
        }
    }

    /// Facts about people: nothing to tick, so the person leads the row.
    private func facts(_ cards: [SavedCard]) -> some View {
        ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
            let person = card.personRef
            let name = person?.label ?? card.person
            BrainRow(lead: SavedWords.factLead(name: name, photo: person?.photo), title: card.title,
                     meta: name.map { [MetaPart($0)] } ?? [], id: "saved-row", action: { open = card })
                .listsCardRow(index == 0 ? ListsRule.bare : ListsRule.text)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    SwipeAction("Delete", symbol: "trash", fill: .delete) {
                        let todo = ref(card)
                        Task { await TodoWork.delete(todo, app: app) }
                    }
                }
        }
    }

    // MARK: Actions

    private var isGift: Bool { key == "gift_ideas" }

    private func ref(_ card: SavedCard) -> TodoRef {
        TodoRef(itemId: card.itemId, title: card.title, done: marks.status(of: card) != "want", saved: true,
                list: title, url: card.url)
    }

    private func toggle(_ card: SavedCard) {
        set(card, marks.status(of: card) == "want" ? "done" : "want")
    }

    private func set(_ card: SavedCard, _ new: String) {
        let before = marks.status(of: card)
        marks.set(card, new)
        Task {
            let ok = await app.run { _ = try await $0.setSavedStatus(card.itemId, new) }
            if !ok { marks.revert(card, to: before) }
        }
    }
}

// MARK: - Words

enum SavedWords {
    /// "(S) Sarah · example.com"; a gift idea says who it is for: "For (S) Sarah".
    static func meta(_ card: SavedCard, gift: Bool, site: Bool = true) -> [MetaPart] {
        var parts: [MetaPart] = []
        if gift, let name = card.personRef?.label ?? card.person, !name.isEmpty, name != "Me" {
            parts.append(MetaPart("For", person: name, photo: card.personRef?.photo))
        } else if let name = card.whoRef?.label ?? card.who, !name.isEmpty {
            parts.append(MetaPart.who(name, photo: card.whoRef?.photo))
        }
        if site, let from = card.site, !from.isEmpty { parts.append(MetaPart(from)) }
        return parts
    }

    static func factLead(name: String?, photo: String?) -> BrainRow.Lead {
        guard let name, !name.isEmpty else {
            return .tile(symbol: ListStyle.symbol("about_person"), fill: .solid(Color.accentColor))
        }
        return .photo(name: name, photo: photo)
    }
}

// MARK: - A row not done yet

/// The ring, the title, who said it, their words when they fit whole, and the link's picture.
private struct SavedOpenRow: View {
    let card: SavedCard
    let gift: Bool
    let done: Bool
    let rule: ListsRule
    let toggle: () -> Void
    let open: () -> Void

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @ScaledMetric(relativeTo: .body) private var titleLine: CGFloat = 22
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    private static let picture: CGFloat = 56

    var body: some View {
        let ring = Size.scaled(Size.check, by: scale)
        let slot = Size.scaled(Size.lead, by: scale)
        HStack(alignment: .top, spacing: Space.m) {
            CheckRing(done: done, color: CheckRing.color(saved: true), id: "saved-status-done", action: toggle)
                .frame(width: slot)
                .alignmentGuide(.top) { d in d.height / 2 - max(ring, titleLine) / 2 }
            words
                .frame(maxWidth: .infinity, alignment: .leading)
            if let url = pictureURL, showsPicture(slot: slot) {
                SavedPicture(url: url)
                    .frame(width: Self.picture, height: Self.picture)
                    .clipShape(.rect(cornerRadius: Radius.chip, style: .continuous))
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.s)
        .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
        .contentShape(.rect)
        .onTapGesture(perform: open)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .listsCardRow(rule)
    }

    private var words: some View {
        let meta = SavedWords.meta(card, gift: gift)
        return VStack(alignment: .leading, spacing: Space.hair) {
            FitTitle(card.title, struck: done)
                .font(.body)
                .foregroundStyle(.primary)
            if !meta.isEmpty { MetaLine(meta) }
            if let quote = card.rowQuote {
                Text(verbatim: "“" + quote + "”")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, open)
        .accessibilityIdentifier("saved-row")
    }

    private var pictureURL: URL? { card.image.flatMap { URL(string: $0) } }

    /// Only when the words beside it keep at least 200 pt.
    private func showsPicture(slot: CGFloat) -> Bool {
        guard !typeSize.isAccessibilitySize else { return false }
        return width - Space.l * 2 - slot - Space.m * 2 - Self.picture >= 200
    }
}

/// The link's own picture, or nothing while it loads and when it cannot be loaded.
private struct SavedPicture: View {
    let url: URL

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - The sheet

/// A saved thing, whole: the picture, who said it and their message, Done and Loved, the link.
struct ListsSavedSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let card: SavedCard
    let label: String
    let tracksStatus: Bool
    /// The page's own record of a change; without one (search) the sheet keeps its own.
    private let onStatus: ((String) -> Void)?

    @State private var status: String
    @State private var item: Item?
    @State private var editing = false

    init(card: SavedCard, label: String, tracksStatus: Bool, status: String? = nil,
         onStatus: ((String) -> Void)? = nil) {
        self.card = card
        self.label = label
        self.tracksStatus = tracksStatus
        self.onStatus = onStatus
        _status = State(initialValue: status ?? card.status)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    picture
                    heading
                    message
                    if tracksStatus { pair }
                    if let link {
                        Button("Open Link") { openURL(link) }
                            .buttonStyle(.largeCapsuleProminent)
                            .accessibilityIdentifier("saved-open-link")
                    }
                    rows
                }
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.m)
            }
            .background(Tone.page)
            .navigationTitle(label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Edit") { editing = true } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .sheetGround()
        .sheet(isPresented: $editing) { ItemEditSheet(itemId: card.itemId) }
        .task(id: app.tick) {
            if let fresh = try? await app.api?.item(card.itemId) { item = fresh }
        }
    }

    private var title: String { item?.title ?? card.title }

    private var link: URL? { card.url.flatMap { URL(string: $0) } }

    @ViewBuilder private var picture: some View {
        if let url = card.image.flatMap({ URL(string: $0) }) {
            Color.clear
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay { SavedPicture(url: url) }
                .clipShape(.rect(cornerRadius: Radius.inner, style: .continuous))
                .accessibilityHidden(true)
        }
    }

    private var heading: some View {
        var meta = SavedWords.meta(card, gift: card.collection == "gift_ideas", site: false)
        if let at = BrainDate.parse(card.at) { meta.append(MetaPart(DayWords.day(at))) }
        return VStack(alignment: .leading, spacing: Space.xs) {
            Text(verbatim: title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !meta.isEmpty { MetaLine(meta) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The whole message, from the item once it has loaded.
    @ViewBuilder private var message: some View {
        if let words = (item?.origin?.text ?? card.quote)?.nonEmpty {
            Text(verbatim: "“" + words + "”")
                .font(.body)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .padding(Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Tone.fill, in: .rect(cornerRadius: Radius.inner, style: .continuous))
        }
    }

    private var pair: some View {
        let done = status == "done"
        let loved = status == "loved"
        return SheetPair(
            left: SheetPair.Side("Done", symbol: "checkmark", prominent: done, selected: done, id: "saved-done",
                                 action: { set(done ? "want" : "done") }),
            right: SheetPair.Side("Loved", symbol: loved ? "heart.fill" : "heart", prominent: loved, selected: loved,
                                  id: "saved-status-loved", action: { set(loved ? "done" : "loved") }))
    }

    private var rows: some View {
        ListCard {
            if let person = card.personRef ?? card.whoRef {
                BrainRow(lead: .photo(name: person.label, photo: person.photo), title: person.label,
                         trailing: .chevron, id: "saved-person") {
                    dismiss()
                    EventWork.showPerson(person.key, app: app)
                }
            }
            if let eventId = item?.originEventId {
                BrainRow(lead: .tile(symbol: "message", fill: .neutral), title: "Show Message", trailing: .chevron,
                         id: "saved-message") {
                    dismiss()
                    EventWork.showMessage(eventId, app: app)
                }
            }
            Button(role: .destructive) {
                let todo = TodoRef(itemId: card.itemId, title: card.title, saved: true)
                Task {
                    if await TodoWork.delete(todo, app: app) { dismiss() }
                }
            } label: {
                Text("Delete")
                    .font(.body)
                    .foregroundStyle(Tone.red)
                    .padding(.horizontal, Space.l)
                    .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("saved-delete")
            .cardRule(inset: Space.l)
        }
    }

    private func set(_ new: String) {
        let before = status
        status = new
        onStatus?(new)
        Task {
            let ok = await app.run { _ = try await $0.setSavedStatus(card.itemId, new) }
            if !ok {
                status = before
                onStatus?(before)
            }
        }
    }
}
