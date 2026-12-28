import SecondBrainKit
import SwiftUI

// The rest of Lists: Edit Lists (order and what is hidden) and the Completed page.

// MARK: - Edit Lists

/// Drag to set the order; Hide and Show. Shopping lists stay first as a group.
struct ListsEditSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var shown: [ListsHome.MyList]
    @State private var hidden: [ListsHome.MyList]

    init(home: ListsHome) {
        _shown = State(initialValue: home.mine.filter { !$0.hidden })
        _hidden = State(initialValue: home.mine.filter { $0.hidden })
    }

    var body: some View {
        NavigationStack {
            List {
                if !shown.isEmpty {
                    Section {
                        ForEach(shown) { list in
                            row(list, word: "Hide") { hide(list) }
                        }
                        .onMove(perform: move)
                    }
                }
                if !hidden.isEmpty {
                    Section {
                        ForEach(hidden) { list in
                            row(list, word: "Show", open: { open(list) }) { show(list) }
                        }
                    } header: {
                        SectionHeader("Hidden", spaced: false).peopleHeaderRow()
                    }
                }
            }
            .listStyle(.insetGrouped)
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Edit Lists")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .sheetGround()
    }

    private func row(_ list: ListsHome.MyList, word: String, open: (() -> Void)? = nil,
                     change: @escaping () -> Void) -> some View {
        HStack(alignment: .center, spacing: Space.m) {
            Circle()
                .fill(Color(hex: list.color) ?? Color(uiColor: .systemGray))
                .frame(width: 12, height: 12)
                .accessibilityHidden(true)
            name(list, open: open)
            Spacer(minLength: Space.s)
            Button(word, action: change)
                .buttonStyle(.textLink)
                .accessibilityLabel(Text(verbatim: word + " " + list.displayName))
        }
        .frame(minHeight: Size.row)
        .listRowInsets(EdgeInsets(top: 0, leading: Space.l, bottom: 0, trailing: Space.l))
    }

    /// A hidden list opens from its name: it can still be read.
    @ViewBuilder
    private func name(_ list: ListsHome.MyList, open: (() -> Void)?) -> some View {
        let words = Text(verbatim: list.displayName)
            .font(.body)
            .foregroundStyle(.primary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        if let open {
            Button(action: open) { words }.buttonStyle(.borderless)
        } else {
            words
        }
    }

    // MARK: Actions

    private func move(from: IndexSet, to: Int) {
        shown.move(fromOffsets: from, toOffset: to)
        shown = Self.shoppingFirst(shown)
        let names = (shown + hidden).map(\.name)
        Task { await app.run { _ = try await $0.setListOrder(names) } }
    }

    private func hide(_ list: ListsHome.MyList) {
        withAnimation {
            shown.removeAll { $0.id == list.id }
            hidden.append(list)
        }
        save(list, hidden: true)
    }

    private func show(_ list: ListsHome.MyList) {
        withAnimation {
            hidden.removeAll { $0.id == list.id }
            shown = Self.shoppingFirst(shown + [list])
        }
        save(list, hidden: false)
    }

    private func save(_ list: ListsHome.MyList, hidden: Bool) {
        let name = list.name
        Task { await app.run { _ = try await $0.setListHidden(name, hidden) } }
    }

    private func open(_ list: ListsHome.MyList) {
        dismiss()
        app.navigate(.list("mine:" + list.name), in: .lists)
    }

    private static func shoppingFirst(_ lists: [ListsHome.MyList]) -> [ListsHome.MyList] {
        lists.filter(\.shopping) + lists.filter { !$0.shopping }
    }
}

// MARK: - Completed

/// What was finished in Second Brain, newest first, by day; what was deleted folds away at the end.
struct ListsCompletedPage: View {
    var body: some View {
        ListsLoader(saveAs: "lists.completed", { api in try await api.items(tab: "history", apple: true).items }) { state in
            ListsCompletedBody(state: state)
        }
    }
}

private struct ListsCompletedBody: View {
    @Environment(AppModel.self) private var app

    let state: ListsLoadState<[Item]>

    @State private var sheet: BrainSheet?
    @State private var removedOpen = false
    /// Put back or restored on this visit, and gone from here until the brain's answer agrees.
    @State private var gone: Set<String> = []

    var body: some View {
        ListsPage("Completed") {
            if let since = state.offlineSince {
                Section { ListsOfflineRow(since: since, retry: state.reload) }
            }
            content
        }
        .brainSheets($sheet)
        .onChange(of: state.value) { _, _ in gone = [] }
    }

    @ViewBuilder private var content: some View {
        if let all = state.value {
            let items = all.filter { !gone.contains($0.id) }
            let groups = ListCompleted.groups(items)
            let removed = ListCompleted.removed(items)
            if groups.isEmpty {
                Section {
                    ListsStateRow(block: StateBlock(symbol: "checkmark.circle", title: "Nothing Completed Yet"))
                }
            }
            if !groups.isEmpty || !removed.isEmpty {
                Section {
                    ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                        ListsLabel(group.title, detail: group.detail)
                            .listsCardRow(index == 0 ? ListsRule.bare : ListsRule.label)
                        ForEach(Array(group.items.enumerated()), id: \.element.id) { place, item in
                            doneRow(item, first: place == 0)
                        }
                    }
                    if !removed.isEmpty { removedRows(removed, first: groups.isEmpty) }
                }
            }
        } else if state.failed {
            Section { ListsStateRow(block: StateBlock.unreachable(retry: state.reload)) }
        } else {
            Section { ListsPlaceholderRows() }
        }
    }

    private func meta(_ item: Item) -> [MetaPart] {
        guard let list = (item.collectionLabel ?? item.list)?.nonEmpty else { return [] }
        return [MetaPart(list)]
    }

    private func doneRow(_ item: Item, first: Bool) -> some View {
        BrainRow(lead: .ring(done: true, color: .secondary, id: "completed-done", toggle: { putBack(item) }),
                 title: item.title, short: item.shortTitle, meta: meta(item), id: "completed-row",
                 action: { sheet = BrainSheet.todo(TodoRef(item)) })
            .listsCardRow(first ? ListsRule.bare : ListsRule.text)
    }

    @ViewBuilder
    private func removedRows(_ items: [Item], first: Bool) -> some View {
        FinishedGroupRow("Removed", count: items.count, isOpen: removedOpen, id: "removed-group") {
            withAnimation { removedOpen.toggle() }
        }
        .listsCardRow(first ? ListsRule.bare : ListsRule.label)
        if removedOpen {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                BrainRow(lead: .glyph(symbol: "trash", color: .secondary), title: item.title, short: item.shortTitle,
                         meta: meta(item), id: "removed-row")
                    .listsCardRow(index == 0 ? ListsRule.bare : ListsRule.text)
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        // Only what was deleted in the app can come back.
                        if item.status == "cancelled" {
                            SwipeAction("Restore", symbol: "arrow.uturn.backward") { restore(item) }
                        }
                    }
                    .contextMenu {
                        if item.status == "cancelled" {
                            Button {
                                restore(item)
                            } label: {
                                Label("Restore", systemImage: "arrow.uturn.backward")
                            }
                        }
                    }
            }
        }
    }

    // MARK: Actions

    private func putBack(_ item: Item) {
        let todo = TodoRef(item)
        gone.insert(item.id)
        let app = self.app
        let place = item.list?.nonEmpty.map { "Back on " + $0 } ?? "Not done"
        Task {
            if await TodoWork.setDone(todo, false, app: app, toast: false) {
                app.show(place, undo: { _ = await TodoWork.setDone(todo, true, app: app, toast: false) })
            } else {
                gone.remove(item.id)
            }
        }
    }

    private func restore(_ item: Item) {
        gone.insert(item.id)
        let id = item.id
        Task {
            if !(await app.run("Restored") { _ = try await $0.restore(id) }) { gone.remove(id) }
        }
    }
}
