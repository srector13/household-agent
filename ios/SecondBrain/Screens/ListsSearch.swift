import SecondBrainKit
import SwiftUI

// Search over everything open, on the phone: one saved payload, filtered as you type, so it is
// instant and works with no signal.

/// The results card under the search field: hits under the list or collection they are on.
struct ListsSearchResults: View {
    @Environment(AppModel.self) private var app

    let all: ListsLoadState<ListsAll>
    let home: ListsHome?
    let query: String
    @Binding var sheet: BrainSheet?
    @Binding var saved: SavedCard?

    /// Ticked here and about to leave the results.
    @State private var ticked: Set<String> = []
    @State private var adding = false

    var body: some View {
        if let everything = all.value {
            let groups = ListSearch.groups(everything, home: home, query: query)
            if groups.isEmpty {
                nothing
            } else {
                ListCard {
                    ForEach(groups) { group in
                        label(group)
                        ForEach(group.hits) { hit in
                            row(hit)
                        }
                    }
                }
            }
        } else if all.failed {
            StateBlock.unreachable(retry: all.reload)
                .frame(minHeight: 280)
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 120)
        }
    }

    // MARK: Rows

    /// The label names the list or collection; a tap opens it.
    @ViewBuilder
    private func label(_ group: ListSearchGroup) -> some View {
        switch group.kind {
        case .list(let name):
            ListsLabel(group.title, lead: .dot(Color(hex: group.color) ?? Color(uiColor: .systemGray)),
                       open: { app.navigate(.list("mine:" + name), in: .lists) })
                .cardRule(inset: Space.l, isLabel: true)
        case .saved(let key):
            ListsLabel(group.title, open: { app.navigate(.list("saved:" + key), in: .lists) })
                .cardRule(inset: Space.l, isLabel: true)
        case .calendar:
            ListsLabel(group.title)
                .cardRule(inset: Space.l, isLabel: true)
        case .review:
            ListsLabel(group.title, open: { app.openReview() })
                .cardRule(inset: Space.l, isLabel: true)
        }
    }

    /// A tap always opens, never ticks; only the ring ticks.
    @ViewBuilder
    private func row(_ hit: ListSearchHit) -> some View {
        switch hit {
        case .todo(let line):
            ListsTodoRow(line: line, when: .full, done: ticked.contains(line.id), struck: ticked.contains(line.id),
                         rule: nil, toast: true, open: opener(for: line), sheet: $sheet, tick: tick,
                         record: recordOnly)
        case .saved(let card):
            BrainRow(lead: .tile(symbol: ListStyle.symbol(card.collection ?? ""), fill: .solid(Color.accentColor)),
                     title: card.title, meta: savedMeta(card), id: "found-" + card.title) {
                saved = card
            }
        case .event(let item):
            BrainRow(lead: .tile(symbol: "calendar", fill: .neutral), title: item.title, short: item.shortTitle,
                     meta: [MetaPart(EventRef(item).when())], sparkle: item.originEventId != nil, strong: true,
                     id: "found-" + item.title) {
                sheet = BrainSheet.event(EventRef(item))
            }
        case .review(let item):
            BrainRow(lead: .tile(symbol: "tray", fill: .neutral), title: item.title, short: item.shortTitle,
                     trailing: .chevron, id: "found-" + item.title) {
                app.openReview()
            }
        }
    }

    private func savedMeta(_ card: SavedCard) -> [MetaPart] {
        if let who = card.whoRef {
            return [MetaPart.who(who.label, photo: who.photo)]
        }
        if let who = card.who, !who.isEmpty {
            return [MetaPart.who(who)]
        }
        return []
    }

    /// A grocery opens its list, with its row lit once; any other to-do opens its sheet.
    private func opener(for line: ListLine) -> ((ListLine) -> Void)? {
        let name = ListGroups.listName(line)
        guard let list = home?.mine.first(where: { $0.name == name }), list.shopping else { return nil }
        return { found in
            ListsKnown.flash = found.id
            app.navigate(.list("mine:" + name), in: .lists)
        }
    }

    // MARK: Nothing found

    /// "No Results", and one button per shopping list that adds what was typed.
    private var nothing: some View {
        StateBlock(symbol: "magnifyingglass", title: "No Results", actions: addActions)
            .frame(minHeight: 280)
    }

    private var addActions: [CapsuleAction] {
        let lists = (home?.mine ?? []).filter { $0.shopping && !$0.hidden }
        return lists.map { list in
            CapsuleAction("Add to " + list.displayName, busy: adding, id: "search-add-" + list.name) {
                add(to: list.name)
            }
        }
    }

    private func add(to list: String) {
        let title = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !adding, let api = app.api else { return }
        adding = true
        Task {
            defer { adding = false }
            do {
                let reply = try await api.addToList(list, title: title, force: true)
                app.show(reply.aisle.map { "Added to " + $0 } ?? "Added")
                app.changed()
            } catch {
                app.show(error.localizedDescription, error: true)
            }
        }
    }

    // MARK: Ticking

    /// The row leaves the results, so the toast carries the Undo.
    private func tick(_ line: ListLine, _ on: Bool) {
        recordOnly(line, on)
        Task {
            let ok = await TodoWork.setDone(TodoRef(line), on, app: app)
            if !ok { recordOnly(line, !on) }
        }
    }

    private func recordOnly(_ line: ListLine, _ on: Bool) {
        if on {
            ticked.insert(line.id)
        } else {
            ticked.remove(line.id)
        }
    }
}
