import SecondBrainKit
import SwiftUI

// MARK: - iPad: the sidebar, split views, and the menu bar

/// The top of the iPad sidebar: the logo (tap to ask) and the app's name.
struct SidebarHeader: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Button { app.showAsk = true } label: {
            HStack(spacing: 10) {
                LogoMark(size: 30)
                Text("Second Brain").font(.headline)
                Spacer()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ask your brain")
        .padding(.horizontal, 4)
        .padding(.bottom, 4)
    }
}

/// Under the tabs: your people and the lists saved from your messages, one tap away.
struct SidebarShortcuts: View {
    @Environment(AppModel.self) private var app
    @State private var people: [Person] = []
    @State private var groups: [ItemsPage.Group] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !groups.isEmpty {
                header("Saved Lists")
                ForEach(groups.prefix(5)) { g in
                    row(selected: app.tab == .lists && app.isOpen(.list("saved:" + g.key), in: .lists)) {
                        Image(systemName: ListStyle.symbol(g.key)).symbolVariant(.fill).foregroundStyle(.tint).frame(width: 22)
                        Text(g.label ?? g.key).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Text("\(g.people.flatMap(\.items).count)").foregroundStyle(.secondary).monospacedDigit()
                    } action: {
                        app.tab = .lists
                        app.navigate(.list("saved:" + g.key), in: .lists)
                    }
                }
            }
            if !people.isEmpty {
                header("People")
                ForEach(people.prefix(6)) { p in
                    row(selected: app.tab == .people && app.isOpen(.person(p.key), in: .people)) {
                        AvatarView(name: p.label, photo: p.photo, size: 22)
                        Text(p.label).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                    } action: {
                        app.tab = .people
                        app.navigate(.person(p.key), in: .people)
                    }
                }
            }
        }
        .task(id: app.tick) { await load() }
    }

    private func header(_ t: String) -> some View {
        Text(t).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 4)
    }

    private func row<Label: View>(selected: Bool, @ViewBuilder _ label: () -> Label, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // A long name ("Things to remember") wraps, and its row grows with it.
            HStack(spacing: 10) { label() }
                .font(.subheadline)
                .padding(.horizontal, 12).padding(.vertical, 6).frame(minHeight: 34)
                .background(selected ? Tone.selection : Color.clear, in: .rect(cornerRadius: Radius.inner, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        guard let api = app.api else { return }
        async let ppl = try? api.people()
        async let cols = try? api.items(tab: "collections")
        // The people you pinned, in your order; the ones you text most while nobody is pinned.
        let all = await ppl ?? []
        let pinned = all.filter { $0.isPinned }.sorted { ($0.pinOrder ?? Int.max) < ($1.pinOrder ?? Int.max) }
        people = pinned.isEmpty ? all.filter { !$0.mentioned && !$0.group } : pinned
        groups = (await cols)?.groups ?? []
    }
}

/// The bottom of the iPad sidebar: Ask and Capture, where the iPhone has its round + button.
struct SidebarActions: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 8) {
            Button { app.showAsk = true } label: {
                HStack(spacing: 10) {
                    LogoMark(size: 22)
                    Text("Ask your brain")
                    Spacer()
                    Text("⌘K").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(.primary)
            .accessibilityIdentifier("sidebar-ask")
            // Glass with a blue +, as on iPhone: the one filled button belongs to the page beside it.
            Button { app.startCapture(dictate: false) } label: {
                Label("Capture", systemImage: "plus")
                    .font(.headline)
                    .foregroundStyle(Tone.link)
                    .frame(maxWidth: .infinity, minHeight: Size.control)
                    .glassEffect(.regular.interactive(), in: .capsule)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sidebar-capture")
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.m)
    }
}

/// People and Lists: on iPad a list beside the page you picked; on iPhone (or a narrow window) one stack.
struct SplitTab<Primary: View, Placeholder: View>: View {
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    let tab: AppTab
    let primary: Primary
    let placeholder: Placeholder

    init(tab: AppTab, @ViewBuilder _ primary: () -> Primary, @ViewBuilder placeholder: () -> Placeholder) {
        self.tab = tab
        self.primary = primary()
        self.placeholder = placeholder()
    }

    var body: some View {
        if sizeClass == .regular {
            NavigationSplitView {
                primary
                    .withRoutes()
                    .navigationSplitViewColumnWidth(min: 300, ideal: 350, max: 420)
            } detail: {
                // The page you picked is the root here, so it has no back button; what it opens stacks on it.
                NavigationStack(path: deeper) {
                    Group {
                        if let first = app.paths[tab]?.first {
                            RoutePage(route: first).id(first)
                        } else {
                            placeholder
                        }
                    }
                    .withRoutes()
                }
            }
            .navigationSplitViewStyle(.balanced)
        } else {
            NavigationStack(path: app.path(tab)) {
                primary.withRoutes()
            }
        }
    }

    /// Everything after the page the detail column starts with.
    private var deeper: Binding<[Route]> {
        Binding(get: { Array((app.paths[tab] ?? []).dropFirst()) },
                set: { rest in
                    if let first = app.paths[tab]?.first {
                        app.paths[tab] = [first] + rest
                    } else {
                        app.paths[tab] = rest
                    }
                })
    }
}

extension View {
    /// iPad: a split view never opens on an empty pane. `route` is shown when nothing is picked.
    func picksFirst(_ route: Route?, in tab: AppTab) -> some View {
        modifier(PicksFirst(route: route, tab: tab))
    }
}

private struct PicksFirst: ViewModifier {
    @Environment(AppModel.self) private var app
    let route: Route?
    let tab: AppTab

    func body(content: Content) -> some View {
        content.onChange(of: wanted, initial: true) { _, route in
            guard let route else { return }
            app.autoPicked[tab] = route
            app.paths[tab] = [route]
        }
    }

    private var wanted: Route? {
        app.wide && (app.paths[tab] ?? []).isEmpty ? route : nil
    }
}

/// Lists on iPad when there is no list at all to open.
struct ListsPlaceholder: View {
    var body: some View {
        StateBlock(symbol: "list.bullet", title: "No Lists Yet")
            .background(Tone.page.ignoresSafeArea())
    }
}

// MARK: - Dropping text from another app

extension AppModel {
    /// Text or a link dropped on the app (Split View, Slide Over, Stage Manager): your brain reads it
    /// like something you shared to it.
    func captureDropped(_ texts: [String]) -> Bool {
        let text = texts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, api != nil else { return false }
        Task { await run("Captured — your brain is reading it") { try await $0.capture(text, via: "share") } }
        return true
    }
}

// MARK: - The menu bar (iPadOS) and keyboard shortcuts (hold ⌘ to see them)

struct BrainCommands: Commands {
    let app: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Capture…") { app.startCapture(dictate: false) }
                .keyboardShortcut("n")
            Button("Ask Your Brain…") { app.showAsk = true }
                .keyboardShortcut("k")
        }
        CommandMenu("Go") {
            Button("Today") { app.tab = .home }.keyboardShortcut("1")
            Button("People") { app.tab = .people }.keyboardShortcut("2")
            Button("Lists") { app.tab = .lists }.keyboardShortcut("3")
            Button("Review") { app.openReview() }.keyboardShortcut("4")
            Button("Settings") { app.tab = .more }.keyboardShortcut(",")
            Divider()
            Button("Previous Day") { app.shiftDay(-1) }.keyboardShortcut("[")
            Button("Next Day") { app.shiftDay(1) }.keyboardShortcut("]")
            Button("Jump to Today") { app.timelineDay = nil; app.tab = .home }.keyboardShortcut("t")
            Button("Pick a Date…") { app.pickDate() }.keyboardShortcut("d")
            Button("Search People or Lists") { app.find() }.keyboardShortcut("f")
            Divider()
            Button("Plan Today") { app.tab = .home; app.planSheet = .plan }
                .keyboardShortcut("p", modifiers: [.command, .shift])
            Button("Wrap Up Today") { app.tab = .home; app.planSheet = .wrapup }
                .keyboardShortcut("w", modifiers: [.command, .shift])
        }
        CommandMenu("Item") {
            let e = app.inspect
            Button(e?.done == true ? "Mark Not Done" : "Mark Done") {
                if let e { Task { await app.setDone(e, !e.done) } }
            }
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(e == nil)
            Button("Edit…") { app.inspectEdit = true }
                .keyboardShortcut("e")
                .disabled(e?.itemId == nil)
            Divider()
            Button("Later Today") { if let e { Task { await app.moveQuick(e, "later") } } }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(e == nil)
            Button("This Evening") { if let e { Task { await app.moveQuick(e, "tonight") } } }
                .disabled(e == nil)
            Button("Tomorrow") { if let e { Task { await app.moveQuick(e, "tomorrow") } } }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .disabled(e == nil)
            Button("Next Week") { if let e { Task { await app.moveQuick(e, "nextweek") } } }
                .disabled(e == nil)
            Divider()
            Button("Break It Down") {
                if let id = e?.itemId { Task { await app.run("Broken down") { _ = try await $0.breakdown(id) } } }
            }
            .keyboardShortcut("b")
            .disabled(e?.itemId == nil)
            Button("Focus on This") { app.focusItem = e?.itemId }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(e?.itemId == nil)
            Button("Show Message") {
                if let ev = e?.originEventId { app.tab = .home; app.paths[.home, default: []].append(.event(ev)) }
            }
            .keyboardShortcut("o")
            .disabled(e?.originEventId == nil)
            Divider()
            Button("Delete", role: .destructive) {
                if let id = e?.itemId {
                    app.inspect = nil
                    Task { await app.run("Deleted") { try await $0.delete(id) } }
                }
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(e?.itemId == nil || e?.ours != true)
        }
    }
}
