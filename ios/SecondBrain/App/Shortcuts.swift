import AppIntents
import Foundation
import SecondBrainKit

/// "Hey Siri, brain dump in Second Brain" → Siri asks what's on your mind, you say it, it's sent.
/// Runs without opening the app, so it also works from the Action button and the Lock Screen.
struct CaptureThoughtIntent: AppIntent {
    static let title: LocalizedStringResource = "Capture a thought by voice"
    static let description = IntentDescription("Sends a thought to your brain to be sorted into to-dos, events and notes.")
    static let openAppWhenRun = false

    @Parameter(title: "Thought", requestValueDialog: IntentDialog("What's on your mind?"))
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Capture \(\.$text)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let thought = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !thought.isEmpty else { return .result(dialog: "Nothing to capture.") }
        guard let cfg = Store.load() else {
            return .result(dialog: "Open Second Brain once to connect it to your brain first.")
        }
        do {
            try await BrainAPI(config: cfg).capture(thought)
            return .result(dialog: "Got it — sorting it out.")
        } catch {
            return .result(dialog: IntentDialog(stringLiteral: "Couldn't reach your brain: \(error.localizedDescription)"))
        }
    }
}

/// "Hey Siri, ask Second Brain what Sarah's ring size is."
struct AskBrainIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask your brain"
    static let description = IntentDescription("Answers from your messages, reminders, gift ideas and notes.")
    static let openAppWhenRun = false

    @Parameter(title: "Question", requestValueDialog: IntentDialog("What do you want to know?"))
    var question: String

    static var parameterSummary: some ParameterSummary {
        Summary("Ask \(\.$question)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let cfg = Store.load() else {
            return .result(dialog: "Open Second Brain once to connect it to your brain first.")
        }
        do {
            let a = try await BrainAPI(config: cfg).ask(question)
            return .result(dialog: IntentDialog(stringLiteral: a.answer))
        } catch {
            return .result(dialog: IntentDialog(stringLiteral: "Couldn't reach your brain: \(error.localizedDescription)"))
        }
    }
}

/// "Hey Siri, what's next in Second Brain?" — your next event or timed reminder, and the top to-do.
struct WhatsNextIntent: AppIntent {
    static let title: LocalizedStringResource = "What's next"
    static let description = IntentDescription("Says your next event or timed reminder and your top to-do.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let cfg = Store.load() else {
            return .result(dialog: "Open Second Brain once to connect it to your brain first.")
        }
        do {
            let w = try await BrainAPI(config: cfg).widget()
            return .result(dialog: IntentDialog(stringLiteral: Self.say(w)))
        } catch {
            return .result(dialog: IntentDialog(stringLiteral: "Couldn't reach your brain: \(error.localizedDescription)"))
        }
    }

    static func say(_ w: WidgetData) -> String {
        var parts: [String] = []
        let now = Date()
        if let n = w.next {
            let start = n.startDate ?? n.atDate
            if let s = start, s <= now, let end = n.endDate {
                parts.append("Right now: \(n.title), until \(BrainDate.time(end)).")
            } else if let s = start {
                let day = Calendar.current.isDateInToday(s) ? "" : " \(BrainDate.niceDay(s))"
                parts.append("Next up: \(n.title) at \(BrainDate.time(s))\(day).")
            } else {
                parts.append("Next up: \(n.title).")
            }
        }
        let overdue = w.todos.filter(\.late)
        if overdue.count > 1, let first = overdue.first {
            parts.append("You have \(overdue.count) overdue to-dos, starting with \(first.title).")
        } else if let first = w.todos.first {
            parts.append((first.late ? "Overdue: " : "Top to-do: ") + first.title + ".")
        }
        if w.review > 0 { parts.append("And \(w.review) thing\(w.review == 1 ? "" : "s") to review.") }
        return parts.isEmpty ? "Nothing else today. Enjoy it." : parts.joined(separator: " ")
    }
}

struct SecondBrainShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CaptureThoughtIntent(),
            phrases: [
                "Brain dump in \(.applicationName)",
                "Capture a thought in \(.applicationName)",
                "Tell \(.applicationName) something",
                "Remember something in \(.applicationName)",
            ],
            shortTitle: "Brain dump",
            systemImageName: "brain"
        )
        AppShortcut(
            intent: WhatsNextIntent(),
            phrases: ["What's next in \(.applicationName)", "What's next on \(.applicationName)",
                      "What do I have next in \(.applicationName)"],
            shortTitle: "What's next",
            systemImageName: "forward.fill"
        )
        AppShortcut(
            intent: AskBrainIntent(),
            phrases: ["Ask \(.applicationName)", "Ask my \(.applicationName)", "Search \(.applicationName)"],
            shortTitle: "Ask your brain",
            systemImageName: "sparkle.magnifyingglass"
        )
        AppShortcut(
            intent: OpenCaptureIntent(),
            phrases: ["Open capture in \(.applicationName)", "Start a capture in \(.applicationName)"],
            shortTitle: "Capture (open the app)",
            systemImageName: "mic.fill"
        )
    }
}
