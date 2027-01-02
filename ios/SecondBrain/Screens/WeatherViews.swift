import SecondBrainKit
import SwiftUI

// MARK: - "Move Mow the lawn to tomorrow?" on Today

/// One of Today's banner cards: an outdoor to-do on a day of bad weather, with a better day to move it
/// to. The glyph says the weather, the sentence asks, the second line gives both days' weather.
///
/// ```
/// ╭──────────────────────────────────────────────────╮
/// │ [☂]  Move Mow the lawn to tomorrow?       1 of 3 │
/// │      Rain 70% Monday · Tomorrow dry, 61°         │
/// │ (        Move It        )  (        Keep       ) │
/// ╰──────────────────────────────────────────────────╯
/// ```
struct WeatherSuggestionCard: View {
    @Environment(AppModel.self) private var app
    let s: WeatherSuggestion
    /// Where this suggestion stands among those waiting: "1 of 3". Shown when there is more than one.
    var index: Int = 1
    var total: Int = 1
    var focus = false
    @State private var busy = false

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            head
            buttons
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(focus: focus)
    }

    private var head: some View {
        let slot = Size.scaled(Size.lead, by: scale)
        let palette = WeatherSymbol.palette(symbol)
        return HStack(alignment: .top, spacing: Space.s) {
            HStack(alignment: .center, spacing: Space.m) {
                Image(systemName: symbol)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(palette.0, palette.1)
                    .font(.title2)
                    .frame(width: slot)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(prompt)
                        .font(Typo.body)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: detail)
                        .font(Typo.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: slot)
            if total > 1 {
                Text(verbatim: "\(index) of \(total)")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("weather-suggestion")
    }

    /// Side by side and equal while both words fit; one above the other when they do not.
    private var buttons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s) { pair }
            VStack(spacing: Space.s) { pair }
        }
        .frame(minHeight: Size.hit)
    }

    @ViewBuilder private var pair: some View {
        Button("Move It") { Task { await act(true) } }
            .buttonStyle(CapsuleButtonStyle(prominent: true, wide: true, busy: busy))
            .disabled(busy)
            .accessibilityIdentifier("weather-move")
        Button("Keep") { Task { await act(false) } }
            .buttonStyle(CapsuleButtonStyle(wide: true))
            .disabled(busy)
            .accessibilityIdentifier("weather-keep")
    }

    /// "Tomorrow — dry, 61°" → the day word "tomorrow", for the sentence.
    private var dayWord: String {
        let bits = s.suggestReason.components(separatedBy: " — ")
        let day = bits[0].trimmingCharacters(in: .whitespaces)
        if ["today", "tomorrow", "tonight"].contains(day.lowercased()) { return day.lowercased() }
        return day
    }

    /// "Rain 70% Monday · Tomorrow dry, 61°": the brain's two sentences, each naming its own day.
    private var detail: String {
        let better = s.suggestReason.replacingOccurrences(of: " — ", with: " ")
        return [s.reason, better].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Move **Mow the lawn** to tomorrow?
    private var prompt: AttributedString {
        var title = AttributedString(s.title)
        title.font = .subheadline.bold()
        return AttributedString("Move ") + title + AttributedString(" to \(dayWord)?")
    }

    private var symbol: String {
        let r = s.reason.lowercased()
        if r.contains("rain") || r.contains("storm") { return "cloud.rain.fill" }
        if r.contains("snow") { return "cloud.snow.fill" }
        if r.contains("°") && (r.contains("cold") || r.contains("freez")) { return "thermometer.snowflake" }
        if r.contains("hot") || r.contains("heat") { return "thermometer.sun.fill" }
        return "cloud.sun.fill"
    }

    private func act(_ accept: Bool) async {
        busy = true
        defer { busy = false }
        let id = s.id
        guard accept else {
            // Keep: the card leaves, and the next suggestion, if any, takes its place.
            await app.run { api in _ = try await api.weatherSuggestion(id, accept: false) }
            return
        }
        let before = s
        let model = app
        let day = BrainDate.day(s.suggestDue).map { DayWords.day($0) } ?? dayWord
        await app.run("Moved to " + day, undo: { await Self.putBack(before, app: model) }) { api in
            _ = try await api.weatherSuggestion(id, accept: true)
        }
    }

    /// Undo: the to-do goes back to the day and time it had.
    private static func putBack(_ suggestion: WeatherSuggestion, app: AppModel) async {
        await app.run { api in
            if let itemId = suggestion.itemId {
                _ = try await api.reschedule(itemId, due: suggestion.due, dueTime: suggestion.dueTime)
            } else if let appleId = suggestion.appleId {
                _ = try await api.appleMove(appleId, due: suggestion.due, dueTime: suggestion.dueTime)
            }
        }
    }
}

// MARK: - Settings → Weather

struct WeatherPage: View {
    @Environment(AppModel.self) private var app
    let store: SettingsStore
    @State private var info: WeatherInfo?
    @State private var locating = false
    @State private var error: String?
    @State private var locator: LocationOnce?

    var body: some View {
        Form {
            Section {
                ToggleField(store: store, path: "weather.enabled", label: "Weather-Aware Planning")
            } footer: {
                Text("Suggests a better day when weather hits something outdoors.")
            }
            Section {
                if let h = info?.home {
                    LabeledContent("Home", value: h.label ?? String(format: "%.2f, %.2f", h.lat, h.lon))
                } else {
                    Text("Not Set").foregroundStyle(.secondary)
                }
                Button {
                    Task { await useMyLocation() }
                } label: {
                    Label(locating ? "Finding you…" : (info?.home == nil ? "Use My Current Location" : "Update to My Current Location"),
                          systemImage: "location.fill")
                }
                .disabled(locating)
                .accessibilityIdentifier("use-location")
                if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            } header: {
                Text("Home")
            } footer: {
                Text("Only your town's rough location is used.")
            }
            if let days = info?.days, !days.isEmpty {
                Section("Next Days") {
                    ForEach(days) { d in
                        HStack {
                            Text(BrainDate.day(d.date).map { BrainDate.niceDay($0) } ?? d.date)
                            Spacer()
                            Text(d.summary).foregroundStyle(.secondary).lineLimit(1)
                            Text("\(d.high.map(String.init) ?? "–")° / \(d.low.map(String.init) ?? "–")°").monospacedDigit()
                        }
                        .font(.subheadline)
                    }
                }
            }
            Section {
                NumberField(store: store, path: "weather.rain_pct", label: "Rain Chance (%)")
                NumberField(store: store, path: "weather.cold_f", label: "Too Cold Below (°F)")
                NumberField(store: store, path: "weather.hot_f", label: "Too Hot Above (°F)")
            } header: {
                Text("Thresholds")
            }
        }
        .task { info = try? await app.api?.weather() }
    }

    private func useMyLocation() async {
        locating = true
        error = nil
        defer { locating = false }
        let l = LocationOnce()
        locator = l
        do {
            let (loc, name) = try await l.fetch()
            // A town-level fix is plenty for the weather (and keeps your exact spot private).
            let lat = (loc.coordinate.latitude * 100).rounded() / 100
            let lon = (loc.coordinate.longitude * 100).rounded() / 100
            info = try await app.api?.setHome(lat: lat, lon: lon, label: name)
            app.show("Home set\(name.map { " to \($0)" } ?? "")")
        } catch {
            self.error = error.localizedDescription
        }
        locator = nil
    }
}

// MARK: - Settings → Screenshots / Missed Calls

struct ScreenshotsPage: View {
    let store: SettingsStore

    var body: some View {
        Form {
            Section {
                ToggleField(store: store, path: "watch.screenshots.enabled", label: "Read New Screenshots")
            } footer: {
                Text("Read on your Mac. Passwords, codes and card numbers are skipped.")
            }
            Section {
                Stepper("Catch Up: \(store.int("watch.screenshots.catch_up_days")) Days",
                        value: Binding(get: { store.int("watch.screenshots.catch_up_days") },
                                       set: { store.set("watch.screenshots.catch_up_days", .from($0)) }), in: 0...7)
            }
        }
    }
}

struct CallsPage: View {
    let store: SettingsStore

    var body: some View {
        Form {
            Section {
                ToggleField(store: store, path: "watch.calls.enabled", label: "Remind Me to Call Back")
                NumberField(store: store, path: "watch.calls.wait_min", label: "Wait (Minutes)")
                ToggleField(store: store, path: "watch.calls.voicemail", label: "Voicemail Transcripts")
            } footer: {
                Text("For contacts, and numbers that call twice.")
            }
        }
    }
}
