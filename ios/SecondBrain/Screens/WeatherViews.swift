import SecondBrainKit
import SwiftUI

// MARK: - "Rain Saturday — move Mow the lawn to Friday?" on Today

struct WeatherSuggestionCard: View {
    @Environment(AppModel.self) private var app
    let s: WeatherSuggestion
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol).font(.title3).symbolRenderingMode(.multicolor)
                    .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.reason).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    Text(prompt).font(.subheadline)
                    if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Button { Task { await act(true) } } label: {
                    Text("Move It").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                Button { Task { await act(false) } } label: {
                    Text("Keep").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.secondary)
            }
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .disabled(busy)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
        .accessibilityIdentifier("weather-suggestion")
    }

    /// "Tomorrow — dry, 61°" → day "tomorrow", detail "Dry, 61°".
    private var parts: (day: String, detail: String?) {
        let bits = s.suggestReason.components(separatedBy: " — ")
        var day = bits[0].trimmingCharacters(in: .whitespaces)
        if ["today", "tomorrow", "tonight"].contains(day.lowercased()) { day = day.lowercased() }
        let rest = bits.dropFirst().joined(separator: " — ").trimmingCharacters(in: .whitespaces)
        return (day, rest.isEmpty ? nil : rest.prefix(1).uppercased() + rest.dropFirst())
    }

    private var detail: String? { parts.detail }

    /// Move **Mow the lawn** to tomorrow?
    private var prompt: AttributedString {
        var title = AttributedString(s.title)
        title.font = .subheadline.bold()
        return AttributedString("Move ") + title + AttributedString(" to \(parts.day)?")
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
        await app.run(accept ? "Moved to \(s.suggestReason)" : nil) { _ = try await $0.weatherSuggestion(s.id, accept: accept) }
        busy = false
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
                ToggleField(store: store, path: "weather.enabled", label: "Weather-aware planning")
            } footer: {
                Text("Your model marks which reminders and events happen outside. When rain, frost or heat lands on one, Today suggests a better day, and outdoor events get a heads-up.")
            }
            Section {
                if let h = info?.home {
                    LabeledContent("Home", value: h.label ?? String(format: "%.2f, %.2f", h.lat, h.lon))
                } else {
                    Text("Not set yet").foregroundStyle(.secondary)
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
                Text("Only your town's rough coordinates are sent to Open-Meteo for the forecast. No account, nothing else.")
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
                NumberField(store: store, path: "weather.rain_pct", label: "Rain chance that counts (%)")
                NumberField(store: store, path: "weather.cold_f", label: "Too cold at or below (°F)")
                NumberField(store: store, path: "weather.hot_f", label: "Too hot at or above (°F)")
            } header: {
                Text("When to Speak Up")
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
                ToggleField(store: store, path: "watch.screenshots.enabled", label: "Read new screenshots")
            } footer: {
                Text("Your Mac reads the text in new screenshots from your Screenshots album (iCloud Photos) and sends it like a note from you: a flyer becomes an event, a product page a gift idea, a meme nothing. Anything that looks like a password, code, card number or bank screen is skipped on the Mac and never sent.")
            }
            Section {
                Stepper("Catch up on the last \(store.int("watch.screenshots.catch_up_days")) days",
                        value: Binding(get: { store.int("watch.screenshots.catch_up_days") },
                                       set: { store.set("watch.screenshots.catch_up_days", .from($0)) }), in: 0...7)
            } footer: {
                Text("0 = only screenshots from now on. The Mac needs Photos access — see the README.")
            }
        }
    }
}

struct CallsPage: View {
    let store: SettingsStore

    var body: some View {
        Form {
            Section {
                ToggleField(store: store, path: "watch.calls.enabled", label: "Remind me to call back")
                NumberField(store: store, path: "watch.calls.wait_min", label: "Wait before reminding (minutes)")
                ToggleField(store: store, path: "watch.calls.voicemail", label: "Include voicemail transcripts")
            } footer: {
                Text("A missed call from someone in your Contacts, or from a number that called twice, becomes “Call back …” — unless you call back or they text first. Calling them later ticks it off. Uses your iPhone's call history on the Mac (“Calls on Other Devices”).")
            }
        }
    }
}
