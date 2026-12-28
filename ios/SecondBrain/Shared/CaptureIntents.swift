import AppIntents
import Foundation

// Compiled into both the app and the widget extension (Control Center control, Lock Screen widget).
// The control's intent opens the app; the system runs `perform()` in the app's process, which then
// shows the capture sheet already listening.

// Each OpenIntent needs its own target type (App Intents requires them to be unique).
enum CaptureTarget: String, AppEnum {
    case capture

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Screen"
    static let caseDisplayRepresentations: [CaptureTarget: DisplayRepresentation] = [.capture: "Capture a thought"]
}

enum TypeCaptureTarget: String, AppEnum {
    case type

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Typing screen"
    static let caseDisplayRepresentations: [TypeCaptureTarget: DisplayRepresentation] = [.type: "Type a thought"]
}

enum AskTarget: String, AppEnum {
    case ask

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Ask screen"
    static let caseDisplayRepresentations: [AskTarget: DisplayRepresentation] = [.ask: "Ask your brain"]
}

/// "Capture a thought": opens Second Brain with the capture sheet listening.
struct OpenCaptureIntent: OpenIntent {
    static let title: LocalizedStringResource = "Capture a thought"
    static let description = IntentDescription("Opens Second Brain, already listening — just start talking.")

    @Parameter(title: "Screen", default: .capture)
    var target: CaptureTarget

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        CaptureRouter.request(dictate: true)
        return .result()
    }
}

/// "Type a thought": opens the capture sheet with the keyboard instead of listening.
struct OpenTypeCaptureIntent: OpenIntent {
    static let title: LocalizedStringResource = "Type a thought"
    static let description = IntentDescription("Opens Second Brain’s capture sheet, ready to type.")

    @Parameter(title: "Screen", default: .type)
    var target: TypeCaptureTarget

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        CaptureRouter.request(dictate: false)
        return .result()
    }
}

/// "Ask your brain": opens Second Brain's Ask screen, ready to type.
struct OpenAskIntent: OpenIntent {
    static let title: LocalizedStringResource = "Ask your brain"
    static let description = IntentDescription("Opens Second Brain’s Ask screen: what’s Sarah’s ring size, what am I waiting on?")

    @Parameter(title: "Screen", default: .ask)
    var target: AskTarget

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        CaptureRouter.requestAsk()
        return .result()
    }
}

/// Hands a request from an intent (control, widget button, Shortcut) to the running app.
enum CaptureRouter {
    static let requested = Notification.Name("SecondBrainCaptureRequested")
    @MainActor private(set) static var pending: Bool?
    @MainActor private(set) static var askPending = false
    @MainActor private(set) static var linkPending: URL?

    @MainActor
    static func request(dictate: Bool) {
        pending = dictate
        NotificationCenter.default.post(name: requested, object: nil)
    }

    @MainActor
    static func requestAsk() {
        askPending = true
        NotificationCenter.default.post(name: requested, object: nil)
    }

    /// Opens the app on a page ("Add to Groceries").
    @MainActor
    static func request(link: URL) {
        linkPending = link
        NotificationCenter.default.post(name: requested, object: nil)
    }

    /// The page asked for, cleared once read.
    @MainActor
    static func takeLink() -> URL? {
        defer { linkPending = nil }
        return linkPending
    }

    /// The pending capture request (nil if none), cleared once read.
    @MainActor
    static func take() -> Bool? {
        defer { pending = nil }
        return pending
    }

    /// Whether Ask was requested, cleared once read.
    @MainActor
    static func takeAsk() -> Bool {
        defer { askPending = false }
        return askPending
    }
}
