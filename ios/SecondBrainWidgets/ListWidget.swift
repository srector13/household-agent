import AppIntents
import SecondBrainKit
import SwiftUI
import WidgetKit

/// The pickers use the code pasted into any Second Brain widget.
enum ListConnection {
    static func config() -> ServerConfig? { WidgetConnection.config(from: WidgetStore.resolve(nil)) }
}

// MARK: - Configuration

struct ListWidgetConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "List"
    static var description = IntentDescription("One of your lists.")

    @Parameter(title: "List")
    var list: ListChoice?

    @Parameter(title: "Connection code", description: "Copy it in Second Brain → Settings → Widgets & Share. Paste it once; your other Second Brain widgets pick it up.")
    var connection: String?

    @Parameter(title: "Background", default: .automatic)
    var background: WidgetBackgroundChoice
}

// MARK: - Timeline

struct ListEntry: WidgetKit.TimelineEntry {
    var date: Date
    var list: ListDetail?
    var connection: String?
    var problem: DayEntry.Problem?
    var background: WidgetBackgroundChoice = .automatic

    /// The widget gallery's list.
    static let sample: ListEntry = {
        let names = ["Bananas", "Avocados", "Eggs", "Coffee beans", "Olive oil", "Peanut butter", "Paper towels"]
        let lines = names.enumerated().map { i, name in
            ListLine(entry: TLEntry(id: "s\(i)", kind: "reminder", title: name, color: "#FF9500", calendar: "Groceries"))
        }
        let json = ##"{"name":"Groceries","color":"#FF9500","shopping":true,"count":7,"hidden":false,"sections":[],"checked":[],"aisles":[]}"##
        var list = try? BrainAPI.decoder.decode(ListDetail.self, from: Data(json.utf8))
        list?.sections = (try? BrainAPI.decoder.decode([ListDetail.Section].self, from: Data(#"[{"entries":[]}]"#.utf8))) ?? []
        if list?.sections.isEmpty == false { list?.sections[0].entries = lines }
        return ListEntry(date: Date(), list: list)
    }()
}

/// The last copy of each list that loaded, shown when the brain can't be reached.
enum ListStore {
    static func save(_ list: ListDetail) {
        if let d = try? JSONEncoder().encode(list) { UserDefaults.standard.set(d, forKey: "list:" + list.name) }
    }

    static func last(_ name: String) -> ListDetail? {
        guard let d = UserDefaults.standard.data(forKey: "list:" + name) else { return nil }
        return try? BrainAPI.decoder.decode(ListDetail.self, from: d)
    }
}

struct ListProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ListEntry { .sample }

    func snapshot(for configuration: ListWidgetConfig, in context: Context) async -> ListEntry {
        if context.isPreview {
            var e = ListEntry.sample
            e.background = configuration.background
            return e
        }
        return await load(configuration)
    }

    func timeline(for configuration: ListWidgetConfig, in context: Context) async -> WidgetKit.Timeline<ListEntry> {
        WidgetKit.Timeline(entries: [await load(configuration)], policy: .after(Date().addingTimeInterval(15 * 60)))
    }

    private func load(_ c: ListWidgetConfig) async -> ListEntry {
        var e = await fetch(c)
        e.background = c.background
        return e
    }

    private func fetch(_ c: ListWidgetConfig) async -> ListEntry {
        guard let code = WidgetStore.resolve(c.connection), let cfg = WidgetConnection.config(from: code) else {
            return ListEntry(date: Date(), problem: .setup)
        }
        var name = c.list?.id
        if name == nil { name = await ListChoices.first()?.id }
        guard let name else { return ListEntry(date: Date(), connection: code, problem: .offline) }
        do {
            let list = try await BrainAPI(config: cfg).myList(name)
            ListStore.save(list)
            return ListEntry(date: Date(), list: list, connection: code)
        } catch {
            return ListEntry(date: Date(), list: ListStore.last(name), connection: code, problem: .offline)
        }
    }
}

// MARK: - The widget

/// List: one of your lists, ticked off from the Home Screen.
struct ListWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PolarReality.SecondBrain.list", intent: ListWidgetConfig.self,
                               provider: ListProvider()) { entry in
            ListWidgetView(entry: entry)
                .solidBackground(entry.background, light: WidgetTone.plain(entry.list?.color).map { AmbientKind.tint($0) } ?? .neutral)
                .widgetURL(entry.list.map { ListLink.mine($0.name) } ?? ListLink.today)
        }
        .configurationDisplayName("List")
        .description("Groceries, or any of your lists. Tick things off here.")
        .supportedFamilies(WidgetFamily.home(tall: true) + [.accessoryRectangular])
    }
}

struct ListWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: ListEntry

    /// Aisle by aisle for a shopping list, as the app shows it.
    private var lines: [TLEntry] { (entry.list?.sections ?? []).flatMap(\.entries).map(\.entry) }
    private var name: String { entry.list?.displayName ?? "" }
    private var columns: Int { family == .systemExtraLarge ? 3 : family == .systemMedium ? 2 : 1 }

    private var empty: FitPhrase {
        entry.list?.shopping == true ? FitPhrase(["Nothing to Get", "All Clear"]) : FitPhrase(["All Clear"])
    }

    /// Rows per column to try, most first; the first that fits wins.
    private var tries: [Int] {
        if family.isTall { return [22, 19, 16, 14, 12, 10, 8, 6] }
        switch family {
        case .systemExtraLarge, .systemLarge: return [10, 9, 8, 7, 6, 5, 4, 3]
        default: return [4, 3, 2, 1]
        }
    }

    var body: some View {
        if entry.problem == .setup {
            if family.isAccessory { FitPhrase.setUp.font(.footnote) } else { SetupView() }
        } else if entry.list == nil {
            if family.isAccessory { Label("Offline", systemImage: "wifi.slash").font(.footnote) } else { OfflineView() }
        } else if family == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.headline).widgetAccentable()
                if lines.isEmpty { empty.font(.footnote) }
                ForEach(lines.prefix(2)) { e in
                    Label { FitLine(forms: e.titleForms) } icon: { Image(systemName: "circle") }.font(.footnote)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ViewThatFits(in: .vertical) {
                ForEach(tries, id: \.self) { n in content(rows: n) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func content(rows n: Int) -> some View {
        let shown = Array(lines.prefix(n * columns))
        let more = lines.count - shown.count
        return VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
            header(more: family == .systemSmall ? 0 : more)
            if lines.isEmpty {
                empty.font(.subheadline).foregroundStyle(.secondary)
            } else if columns > 1 {
                HStack(alignment: .top, spacing: columns == 3 ? 18 : 12) {
                    ForEach(0..<columns, id: \.self) { c in column(Array(shown.dropFirst(c * n).prefix(n))) }
                }
            } else {
                column(shown)
            }
            if family == .systemSmall, more > 0 {
                Text("\(more) more ›").font(.footnote.weight(.semibold)).foregroundStyle(Color.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// The name on up to two lines, with what didn't fit and the count beside it; the name alone, on as
    /// many lines as it needs, when even that is too narrow.
    private func header(more: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            if more > 0 { headerRow(more: more) }
            headerRow(more: 0)
            title.fixedSize(horizontal: false, vertical: true)
        }
    }

    private func headerRow(more: Int) -> some View {
        HStack(alignment: .top, spacing: 8) {
            TwoLines { title }.padding(.top, 4)
            Spacer(minLength: 0)
            if entry.problem == .offline {
                Image(systemName: "wifi.slash").font(.caption2).foregroundStyle(.secondary).padding(.top, 9)
            }
            if more > 0 {
                Text("\(more) more ›").font(.footnote.weight(.semibold)).foregroundStyle(Color.secondary)
                    .fixedSize().padding(.top, 9)
            }
            // A bare 0 beside "Nothing to Get" says nothing.
            if !lines.isEmpty {
                Text("\(lines.count)").font(.system(.title2, design: .rounded).weight(.bold)).fixedSize()
            }
        }
    }

    private var title: some View {
        Text(name).font(.headline)
            .foregroundStyle(WidgetTone.ink(entry.list?.color, scheme) ?? Color.accentColor)
            .widgetAccentable()
    }

    private func column(_ rows: [TLEntry]) -> some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 7) {
            ForEach(rows) { e in
                TodoRow(e: e, connection: entry.connection, showMeta: false, showTime: false, listColor: entry.list?.color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Add to List (Control Center, Lock Screen corners, Action button)

struct AddToListConfig: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Add to List"

    @Parameter(title: "List")
    var list: ListChoice?
}

struct AddToListProvider: AppIntentControlValueProvider {
    private static let groceries = ListChoice(id: "Groceries", title: "Groceries", shopping: true)

    func previewValue(configuration: AddToListConfig) -> ListChoice { configuration.list ?? Self.groceries }

    func currentValue(configuration: AddToListConfig) async throws -> ListChoice {
        if let list = configuration.list { return list }
        return await ListChoices.first() ?? Self.groceries
    }
}

/// One tap opens the list with the cursor in its add field.
struct AddToListControl: ControlWidget {
    static let kind = "PolarReality.SecondBrain.add-to-list"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: AddToListProvider()) { list in
            ControlWidgetButton(action: OpenAddToListIntent(target: list)) {
                Label("Add to \(list.title)", systemImage: "cart.badge.plus")
            }
        }
        .displayName("Add to List")
        .description("Opens a list, ready to type.")
    }
}
