import SecondBrainKit
import SwiftUI

// What a row can do besides being tapped: its swipes, its touch-and-hold menu, and the sheets those
// open. Every swipe is also in the menu. On iPad the menu opens on a secondary click.

extension View {
    /// The sheets of a page: the to-do sheet, Move, the event sheet, Edit and Move to Aisle. Add it
    /// once per page and set `sheet` from a row's tap, swipe or menu.
    /// - Parameter onTick: the page's own record of a tick made in the to-do sheet.
    func brainSheets(_ sheet: Binding<BrainSheet?>, onTick: ((TodoRef, Bool) -> Void)? = nil) -> some View {
        modifier(BrainSheets(sheet: sheet, onTick: onTick))
    }

    /// A to-do's swipes and menu. Swipe right: Done. Swipe left: Later (opens Move) and Delete; a
    /// reminder that lives only in Apple Reminders has Later alone; a grocery has Aisle in Later's place.
    /// - Parameters:
    ///   - toast: false on a list page, where a ticked row stays put and is its own undo.
    ///   - onTick: the page's own record of a tick. Called at once, and again with the opposite value
    ///     if the brain refuses.
    func todoActions(_ todo: TodoRef, sheet: Binding<BrainSheet?>, toast: Bool = true,
                     onTick: ((TodoRef, Bool) -> Void)? = nil) -> some View {
        modifier(TodoActions(todo: todo, sheet: sheet, toast: toast, onTick: onTick))
    }

    /// A saved thing's swipes and menu. Swipe right: Done. Swipe left: Open (with a link) and Delete.
    /// The page draws the ring from its own state, so it passes that state and the way to flip it.
    func savedActions(_ saved: TodoRef, done: Bool, toggleDone: @escaping () -> Void) -> some View {
        modifier(SavedActions(saved: saved, done: done, toggleDone: toggleDone))
    }

    /// An event's menu: Show Message, Edit, Open Calendar. Events have no swipes.
    func eventActions(_ event: EventRef, sheet: Binding<BrainSheet?>) -> some View {
        modifier(EventActions(event: event, sheet: sheet))
    }

    /// For a scroll view whose rows swipe outside a system `List` (Today's rail). Before iOS 27 such
    /// rows do not swipe, and the touch-and-hold menu carries the same actions.
    @ViewBuilder
    func swipeRail() -> some View {
        // The modifier is in the iOS 27 SDK only (Xcode 27), like the tall widget family.
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            swipeActionsContainer()
        } else {
            self
        }
        #else
        self
        #endif
    }
}

// MARK: - One swipe action

/// A swipe action: a white word and glyph on one of three fills, the same in Light and Dark.
struct SwipeAction: View {
    enum Fill {
        case done
        case delete
        /// Later, Aisle, Open, Snooze, Dismiss, Restore.
        case neutral
    }

    private let title: String
    private let symbol: String
    private let fill: Fill
    private let action: () -> Void

    init(_ title: String, symbol: String, fill: Fill = .neutral, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.fill = fill
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
        }
        .tint(color)
    }

    private var color: Color {
        switch fill {
        case .done: return Tone.green
        case .delete: return Tone.swipeDelete
        case .neutral: return Tone.swipeNeutral
        }
    }
}

// MARK: - Sheets

private struct BrainSheets: ViewModifier {
    @Binding var sheet: BrainSheet?
    let onTick: ((TodoRef, Bool) -> Void)?

    func body(content: Content) -> some View {
        content.sheet(item: $sheet) { open in
            switch open {
            case .todo(let todo, let breakDown):
                TodoSheet(todo, breakDown: breakDown, onTick: onTick)
            case .move(let todos, let title):
                MoveSheet(todos, title: title)
            case .event(let event):
                EventSheet(event)
            case .edit(let itemId):
                ItemEditSheet(itemId: itemId)
            case .aisle(let todo):
                AisleSheet(todo)
            }
        }
    }
}

// MARK: - To-do

private struct TodoActions: ViewModifier {
    @Environment(AppModel.self) private var app

    let todo: TodoRef
    @Binding var sheet: BrainSheet?
    let toast: Bool
    let onTick: ((TodoRef, Bool) -> Void)?

    @ViewBuilder
    func body(content: Content) -> some View {
        if todo.readOnly {
            content
        } else {
            content
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    if !todo.done {
                        SwipeAction("Done", symbol: "checkmark", fill: .done) { tick(true) }
                    }
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if !todo.done {
                        if todo.isOwn {
                            SwipeAction("Delete", symbol: "trash", fill: .delete) { delete() }
                        }
                        if todo.isGrocery {
                            SwipeAction("Aisle", symbol: "arrow.up.arrow.down") { sheet = .aisle(todo) }
                        } else {
                            SwipeAction("Later", symbol: "clock") { sheet = .move([todo]) }
                        }
                    }
                }
                .contextMenu { menu }
        }
    }

    /// To-do: Mark Done · Move · Focus on This · Break It Down · Show Message · Edit · Delete.
    /// Grocery: Mark Done · Move to Aisle · Details · Edit · Delete. Only what applies is shown.
    @ViewBuilder private var menu: some View {
        Button {
            tick(!todo.done)
        } label: {
            Label(todo.done ? "Mark Not Done" : "Mark Done", systemImage: todo.done ? "circle" : "checkmark.circle")
        }
        if !todo.done {
            if todo.isGrocery {
                Button {
                    sheet = .aisle(todo)
                } label: {
                    Label("Move to Aisle", systemImage: "arrow.up.arrow.down")
                }
                Button {
                    sheet = .todo(todo)
                } label: {
                    Label("Details", systemImage: "info.circle")
                }
            } else {
                Button {
                    sheet = .move([todo])
                } label: {
                    Label("Move", systemImage: "clock")
                }
                if todo.isOwn {
                    Button {
                        TodoWork.focus(todo, app: app)
                    } label: {
                        Label("Focus on This", systemImage: "scope")
                    }
                    Button {
                        sheet = .todo(todo, breakDown: true)
                    } label: {
                        Label("Break It Down", systemImage: "wand.and.stars")
                    }
                }
            }
        }
        if let eventId = todo.originEventId, !todo.isGrocery {
            Button {
                EventWork.showMessage(eventId, app: app)
            } label: {
                Label("Show Message", systemImage: "message")
            }
        }
        if let itemId = todo.itemId {
            Button {
                sheet = .edit(itemId: itemId)
            } label: {
                Label("Edit", systemImage: "pencil")
            }
        }
        if todo.isOwn, !todo.done {
            Divider()
            Button(role: .destructive) {
                delete()
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func tick(_ on: Bool) {
        onTick?(todo, on)
        Task {
            if !(await TodoWork.setDone(todo, on, app: app, toast: toast)) { onTick?(todo, !on) }
        }
    }

    private func delete() {
        Task { await TodoWork.delete(todo, app: app) }
    }
}

// MARK: - Saved thing

private struct SavedActions: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    let saved: TodoRef
    let done: Bool
    let toggleDone: () -> Void

    private var link: URL? { saved.url.flatMap { URL(string: $0) } }

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                if !done {
                    SwipeAction("Done", symbol: "checkmark", fill: .done, action: toggleDone)
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if saved.isOwn {
                    SwipeAction("Delete", symbol: "trash", fill: .delete) { delete() }
                }
                if let link {
                    SwipeAction("Open", symbol: "safari") { openURL(link) }
                }
            }
            .contextMenu {
                Button(action: toggleDone) {
                    Label(done ? "Mark Not Done" : "Mark Done", systemImage: done ? "circle" : "checkmark.circle")
                }
                if let link {
                    Button {
                        openURL(link)
                    } label: {
                        Label("Open Link", systemImage: "safari")
                    }
                }
                if saved.isOwn {
                    Divider()
                    Button(role: .destructive) {
                        delete()
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
    }

    private func delete() {
        Task { await TodoWork.delete(saved, app: app) }
    }
}

// MARK: - Event

private struct EventActions: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    let event: EventRef
    @Binding var sheet: BrainSheet?

    func body(content: Content) -> some View {
        content.contextMenu {
            if let eventId = event.originEventId {
                Button {
                    EventWork.showMessage(eventId, app: app)
                } label: {
                    Label("Show Message", systemImage: "message")
                }
            }
            if let itemId = event.itemId {
                Button {
                    sheet = .edit(itemId: itemId)
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
            }
            Button {
                if let url = EventWork.calendarURL(event) { openURL(url) }
            } label: {
                Label("Open Calendar", systemImage: "calendar")
            }
        }
    }
}
