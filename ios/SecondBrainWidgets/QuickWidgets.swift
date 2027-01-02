import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Controls (Control Center, Lock Screen corners, Action button)

/// Opens Second Brain's Ask screen.
struct AskControl: ControlWidget {
    static let kind = "PolarReality.SecondBrain.ask"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenAskIntent()) {
                Label("Ask your brain", systemImage: "sparkle.magnifyingglass")
            }
        }
        .displayName("Ask your brain")
        .description("What’s Sarah’s ring size? What am I waiting on?")
    }
}

/// Opens the capture sheet ready to type (the other control starts listening).
struct TypeCaptureControl: ControlWidget {
    static let kind = "PolarReality.SecondBrain.type"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenTypeCaptureIntent()) {
                Label("Type a thought", systemImage: "square.and.pencil")
            }
        }
        .displayName("Type a thought")
        .description("Opens Second Brain’s capture sheet with the keyboard.")
    }
}

// MARK: - Lock Screen: Ask

struct AskLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PolarReality.SecondBrain.ask-widget", provider: StaticProvider()) { _ in
            AskLockView()
        }
        .configurationDisplayName("Ask your brain")
        .description("Tap to ask anything you’ve saved.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct AskLockView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "sparkle.magnifyingglass").font(.system(size: 20, weight: .semibold))
                }
            case .accessoryInline:
                Label("Ask your brain", systemImage: "sparkle.magnifyingglass")
            default:
                HStack(spacing: 8) {
                    Image(systemName: "sparkle.magnifyingglass").font(.title2)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Ask").font(.headline)
                        Text("your brain").font(.footnote)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .widgetURL(URL(string: "secondbrain://ask"))
        .containerBackground(for: .widget) { Color.clear }
    }
}

// MARK: - Home Screen: Quick Actions

/// Talk, type or ask — one tap each.
struct QuickActionsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PolarReality.SecondBrain.quick", provider: StaticProvider()) { _ in
            QuickActionsView()
                .containerBackground(for: .widget) { SolidSystemBackground() }
        }
        .configurationDisplayName("Quick Actions")
        .description("Talk a thought in, type one, or ask your brain.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct QuickActionsView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if family == .systemSmall {
            VStack(spacing: 8) {
                tile(OpenCaptureIntent(), "Talk", "mic.fill", tall: true)
                HStack(spacing: 8) {
                    tile(OpenTypeCaptureIntent(), "Type", "square.and.pencil")
                    tile(OpenAskIntent(), "Ask", "sparkle.magnifyingglass")
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image("LogoMark-Caught").resizable().scaledToFit().frame(width: 18, height: 18)
                    Text("Second Brain").font(.subheadline.weight(.semibold))
                }
                HStack(spacing: 8) {
                    tile(OpenCaptureIntent(), "Talk", "mic.fill", tall: true)
                    tile(OpenTypeCaptureIntent(), "Type", "square.and.pencil", tall: true)
                    tile(OpenAskIntent(), "Ask", "sparkle.magnifyingglass", tall: true)
                }
            }
        }
    }

    private func tile<I: AppIntent>(_ intent: I, _ title: String, _ symbol: String, tall: Bool = false) -> some View {
        Button(intent: intent) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: tall ? 22 : 17, weight: .semibold))
                Text(title).font(.footnote.weight(.semibold))
            }
            .foregroundStyle(.tint)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .widgetAccentable()
        .accessibilityLabel(title)
    }
}

/// Black in Dark Mode, white in Light Mode — never gray.
struct SolidSystemBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View { scheme == .dark ? Color.black : Color.white }
}
