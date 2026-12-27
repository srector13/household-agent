import AppIntents
import SwiftUI
import WidgetKit

@main
struct SecondBrainWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        TodosWidget()
        UpNextWidget()
        WeekWidget()
        QuickActionsWidget()
        CaptureControl()
        TypeCaptureControl()
        AskControl()
        CaptureLockWidget()
        AskLockWidget()
    }
}

/// Control Center, the Lock Screen's bottom corners and the Action button:
/// one tap opens Second Brain already listening.
struct CaptureControl: ControlWidget {
    static let kind = "PolarReality.SecondBrain.capture"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenCaptureIntent()) {
                Label("Capture a thought", systemImage: "brain")
            }
        }
        .displayName("Capture a thought")
        .description("Opens Second Brain, already listening.")
    }
}

/// A Lock Screen widget that does the same (for the widget row under the clock).
struct CaptureLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PolarReality.SecondBrain.capture-widget", provider: StaticProvider()) { _ in
            CaptureLockView()
        }
        .configurationDisplayName("Capture a thought")
        .description("Tap to talk a thought into Second Brain.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .systemSmall])
    }
}

struct StaticEntry: TimelineEntry {
    let date: Date
}

struct StaticProvider: TimelineProvider {
    func placeholder(in context: Context) -> StaticEntry { StaticEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (StaticEntry) -> Void) { completion(StaticEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<StaticEntry>) -> Void) {
        completion(Timeline(entries: [StaticEntry(date: .now)], policy: .never))
    }
}

struct CaptureLockView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "brain").font(.system(size: 22, weight: .semibold))
                }
            case .accessoryRectangular:
                HStack(spacing: 8) {
                    Image(systemName: "brain").font(.title2)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Capture").font(.headline)
                        Text("a thought").font(.caption)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "mic.fill").font(.system(size: 28, weight: .semibold)).foregroundStyle(.tint)
                    Spacer()
                    FitPhrase(["Capture a thought", "Capture"]).font(.headline).layoutPriority(1)
                    Text("Tap and talk").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .widgetURL(URL(string: "secondbrain://capture?dictate=1"))
        .containerBackground(for: .widget) { SolidSystemBackground() }
    }
}
