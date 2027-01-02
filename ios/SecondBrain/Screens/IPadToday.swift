import SecondBrainKit
import SwiftUI

// MARK: - iPad: under the cards beside the day

/// The week's weather, in the column beside the day.
struct SideColumn: View {
    @Environment(AppModel.self) private var app
    @State private var weather: WeatherInfo?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let days = weather?.days, !days.isEmpty {
                SectionHeader("This Week")
                HStack(spacing: Space.hair) {
                    ForEach(days.prefix(5)) { d in WeatherDayCell(d: d) }
                }
                .padding(Space.s)
                .cardSurface()
            }
        }
        .task(id: app.tick) { weather = try? await app.api?.weather() }
    }
}

struct WeatherDayCell: View {
    let d: WeatherDay

    var body: some View {
        let wet = d.rainPct >= 50
        VStack(spacing: 4) {
            Text(weekday).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            let symbol = WeatherSymbol.name(d.code, rain: d.rainPct)
            let palette = WeatherSymbol.palette(symbol)
            Image(systemName: symbol)
                .symbolRenderingMode(.palette)
                .foregroundStyle(palette.0, palette.1)
                .font(.title2)
            Text(d.high.map { "\($0)°" } ?? "–").font(.subheadline.weight(.semibold))
            Text(wet ? "\(d.rainPct)%" : (d.low.map { "\($0)°" } ?? ""))
                .font(.footnote).foregroundStyle(wet ? .primary : .secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(wet ? Tone.wash(Tone.orange) : Color.clear, in: .rect(cornerRadius: Radius.inner, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var weekday: String {
        guard let day = BrainDate.day(d.date) else { return "" }
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE")
        return f.string(from: day)
    }
}
