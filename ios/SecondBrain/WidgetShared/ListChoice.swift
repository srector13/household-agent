import AppIntents
import Foundation
import SecondBrainKit

// Compiled into the app and the widget extension: the List widget's and the Add to List control's
// picker, and the intent that opens the app on a list. Each target says where its connection comes
// from in `ListConnection`.

/// One of your lists, as the pickers show it. Its name is its key everywhere.
struct ListChoice: AppEntity, Codable, Hashable {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "List"
    static let defaultQuery = ListChoiceQuery()

    /// The list's name, exactly as the brain knows it.
    let id: String
    var title: String
    var shopping = false

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
}

struct ListChoiceQuery: EntityQuery {
    /// Never needs the brain, so a chosen list stays chosen with no signal.
    func entities(for identifiers: [String]) async throws -> [ListChoice] {
        let known = ListChoices.saved
        return identifiers.map { name in known.first { $0.id == name } ?? ListChoice(id: name, title: name) }
    }

    func suggestedEntities() async throws -> [ListChoice] { await ListChoices.fetch() }

    func defaultResult() async -> ListChoice? { await ListChoices.first() }
}

/// Your lists as last fetched, kept for the picker.
enum ListChoices {
    private static let key = "list-choices"

    static var saved: [ListChoice] {
        guard let d = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([ListChoice].self, from: d)) ?? []
    }

    /// The lists on the Lists home, in its order; the ones last fetched when the brain can't be reached.
    static func fetch() async -> [ListChoice] {
        guard let cfg = ListConnection.config(), let home = try? await BrainAPI(config: cfg).listsHome() else { return saved }
        let lists = home.mine.filter { !$0.hidden }
            .map { ListChoice(id: $0.name, title: $0.displayName, shopping: $0.shopping) }
        if let d = try? JSONEncoder().encode(lists) { UserDefaults.standard.set(d, forKey: key) }
        return lists
    }

    /// What a new widget shows until you pick: the first shopping list, else your first list.
    static func first() async -> ListChoice? {
        let lists = await fetch()
        return lists.first { $0.shopping } ?? lists.first
    }
}

/// Links into the app's Lists tab.
enum ListLink {
    static let today = URL(string: "secondbrain:///lists/smart/today")!

    static func mine(_ name: String, add: Bool = false) -> URL {
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let path = name.addingPercentEncoding(withAllowedCharacters: safe) ?? ""
        return URL(string: "secondbrain:///lists/mine/" + path + (add ? "?add=1" : "")) ?? today
    }
}

/// "Add to Groceries": opens that list with the cursor in its add field.
struct OpenAddToListIntent: OpenIntent {
    static let title: LocalizedStringResource = "Add to a list"
    static let description = IntentDescription("Opens one of your lists, ready to type.")

    @Parameter(title: "List")
    var target: ListChoice

    init() {}

    init(target: ListChoice) {
        self.target = target
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        CaptureRouter.request(link: ListLink.mine(target.id, add: true))
        return .result()
    }
}
