import SecondBrainKit
import SwiftUI
import WidgetKit

// Test only: the widget views at the sizes iOS gives them, a page at a time ("-page list").

/// WidgetKit's own value is fixed outside a widget, so the views read this one here (a declaration in
/// this module wins over an imported one).
private struct FamilyKey: EnvironmentKey {
    static let defaultValue: WidgetFamily = .systemSmall
}

extension EnvironmentValues {
    var widgetFamily: WidgetFamily {
        get { self[FamilyKey.self] }
        set { self[FamilyKey.self] = newValue }
    }
}

@main
struct WidgetGalleryApp: App {
    var body: some Scene {
        WindowGroup { Gallery(page: UserDefaults.standard.string(forKey: "page") ?? "today") }
    }
}

private struct Gallery: View {
    let page: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) { tiles }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 8)
            .background(Color(red: 0.36, green: 0.42, blue: 0.50))
    }

    @ViewBuilder private var tiles: some View {
        switch page {
        case "today-quiet":
            HStack(spacing: 14) {
                Tile(.systemSmall) { TodayWidgetView(entry: Demo.quiet) }
                // The small size on the narrowest phones.
                Tile(.systemSmall, CGSize(width: 148, height: 148)) { TodayWidgetView(entry: Demo.quiet) }
            }
            Tile(.systemMedium) { TodayWidgetView(entry: Demo.quiet) }
            Tile(.systemLarge, CGSize(width: 364, height: 300)) { TodayWidgetView(entry: Demo.quiet) }
            HStack(spacing: 14) {
                Tile(.accessoryRectangular) { TodayWidgetView(entry: Demo.quiet) }
                Tile(.accessoryRectangular) { TodosWidgetView(entry: Demo.quiet) }
            }
        case "todos":
            HStack(spacing: 14) {
                Tile(.systemSmall) { TodosWidgetView(entry: .sample) }
                Tile(.systemSmall) { TodosWidgetView(entry: Demo.quiet) }
            }
            Tile(.systemMedium, dark: true) { TodosWidgetView(entry: .sample) }
            Tile(.systemLarge) { TodosWidgetView(entry: .sample) }
        case "list":
            HStack(spacing: 14) {
                Tile(.systemSmall) { ListWidgetView(entry: .sample) }
                Tile(.systemSmall) { ListWidgetView(entry: Demo.longName) }
            }
            Tile(.systemMedium) { ListWidgetView(entry: .sample) }
            Tile(.systemLarge, dark: true) { ListWidgetView(entry: .sample) }
        case "list-states":
            HStack(spacing: 14) {
                Tile(.systemSmall) { ListWidgetView(entry: Demo.emptyList) }
                Tile(.systemSmall) { ListWidgetView(entry: Demo.veryLongName) }
            }
            HStack(spacing: 14) {
                Tile(.systemSmall) { ListWidgetView(entry: ListEntry(date: .now, problem: .setup)) }
                Tile(.systemSmall) { ListWidgetView(entry: ListEntry(date: .now, problem: .offline)) }
            }
            Tile(.systemMedium) { ListWidgetView(entry: Demo.longName) }
            HStack(spacing: 14) {
                Tile(.accessoryRectangular) { ListWidgetView(entry: .sample) }
                Tile(.accessoryRectangular) { ListWidgetView(entry: Demo.emptyList) }
            }
        case "next":
            HStack(spacing: 14) {
                Tile(.systemSmall) { UpNextView(entry: .sample) }
                Tile(.systemSmall) { UpNextView(entry: Demo.quiet) }
            }
            Tile(.systemMedium) { UpNextView(entry: .sample) }
            Tile(.systemMedium) { UpNextView(entry: Demo.quiet) }
            HStack(spacing: 14) {
                Tile(.accessoryRectangular) { UpNextView(entry: .sample) }
                Tile(.accessoryRectangular) { UpNextView(entry: Demo.quiet) }
            }
        default:
            HStack(spacing: 14) {
                Tile(.systemSmall) { TodayWidgetView(entry: .sample) }
                Tile(.systemSmall, dark: true) { TodayWidgetView(entry: .sample) }
            }
            Tile(.systemMedium) { TodayWidgetView(entry: .sample) }
            Tile(.systemLarge) { TodayWidgetView(entry: .sample) }
        }
    }
}

/// One widget: its size on a 402-pt iPhone, iOS's margins and corners.
private struct Tile<Content: View>: View {
    let family: WidgetFamily
    let size: CGSize
    let dark: Bool
    let content: Content

    init(_ family: WidgetFamily, _ size: CGSize? = nil, dark: Bool = false, @ViewBuilder content: () -> Content) {
        self.family = family
        self.dark = dark
        self.content = content()
        self.size = size ?? {
            switch family {
            case .systemMedium: CGSize(width: 364, height: 170)
            case .systemLarge: CGSize(width: 364, height: 382)
            case .accessoryRectangular: CGSize(width: 172, height: 76)
            default: CGSize(width: 170, height: 170)
            }
        }()
    }

    var body: some View {
        let lock = family == .accessoryRectangular
        content
            .environment(\.widgetFamily, family)
            .padding(lock ? 0 : 16)
            .frame(width: size.width, height: size.height)
            .background {
                // As the widget's Automatic background draws it: the light over white or black.
                if !lock {
                    ZStack {
                        dark ? Color.black : Color.white
                        AmbientGlow(kind: dark ? .night : .day, dark: dark, strength: dark ? 0.9 : 0.6)
                    }
                }
            }
            .clipShape(.rect(cornerRadius: lock ? 0 : 26))
            .environment(\.colorScheme, lock || dark ? .dark : .light)
    }
}

@MainActor
private enum Demo {
    /// The evening: nothing left on today.
    static let quiet: DayEntry = {
        var e = DayEntry.sample
        let now = Date()
        e.data = WidgetData(now: BrainDate.localISO(now), date: BrainDate.dayString(now), next: nil, schedule: [], todos: [],
                            counts: .init(schedule: 0, todos: 0, overdue: 0, doneToday: 5, faded: 0),
                            weather: WidgetWeather(temp: 31, high: 38, low: 24, code: 0, summary: "Clear"))
        return e
    }()

    static let emptyList = list { $0.sections = []; $0.count = 0 }

    static let longName = list {
        $0.name = "Hardware store run"
        $0.color = "#5856D6"
        let titles = ["Furnace filter", "Picture hooks", "Wood glue"]
        for i in titles.indices { $0.sections[0].entries[i].entry.title = titles[i]; $0.sections[0].entries[i].entry.color = nil }
        $0.sections[0].entries = Array($0.sections[0].entries.prefix(titles.count))
    }

    static let veryLongName = list { $0.name = "Costco, Target and pharmacy run for the holidays" }

    private static func list(_ change: (inout ListDetail) -> Void) -> ListEntry {
        var e = ListEntry.sample
        if var l = e.list { change(&l); e.list = l }
        return e
    }
}
