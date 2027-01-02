import SecondBrainKit
import SwiftUI

/// What tapping an event opens, on every tab: when it is, where, on which calendar, and the way into
/// the Calendar app. It is as tall as its rows; everything it shows is already on the row that opened it.
struct EventSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private let event: EventRef

    @State private var editing = false
    @State private var edited = false
    @State private var height: CGFloat

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    /// Past this the sheet stops growing with its rows and becomes an ordinary half sheet that scrolls.
    private static let tallest: CGFloat = 440

    init(_ event: EventRef) {
        self.event = event
        _height = State(initialValue: Self.guess(event))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                header
                if hasFacts { ListCard { facts } }
                ListCard { actions }
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.xl)
            .padding(.bottom, Space.l)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents(detents)
        .sheetGround()
        // The form closes first; only then does this sheet go.
        .sheet(isPresented: $editing, onDismiss: { if edited { dismiss() } }) {
            if let id = event.itemId {
                ItemEditSheet(itemId: id, onSaved: { edited = true })
            }
        }
    }

    private var detents: Set<PresentationDetent> {
        height <= Self.tallest ? [.height(height)] : [.medium, .large]
    }

    /// Close to the measured height, so the sheet does not jump as it opens.
    private static func guess(_ event: EventRef) -> CGFloat {
        var rows = 1
        if event.location != nil { rows += 1 }
        if event.calendar != nil { rows += 1 }
        if event.weather != nil { rows += 1 }
        if event.alsoOn != nil { rows += 1 }
        if event.originEventId != nil { rows += 1 }
        if event.itemId != nil { rows += 1 }
        return Space.xl + 52 + Space.m + CGFloat(rows) * Size.row + Space.m + Space.l
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: Space.m) {
            Capsule()
                .fill(event.tint)
                .frame(width: 6, height: 40)
                .frame(width: Size.scaled(Size.lead, by: scale))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.hair) {
                FitTitle(event.title, sparkle: event.fromMessage)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)
                let when = event.when()
                if !when.isEmpty {
                    Text(verbatim: when)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            GlassClose { dismiss() }
        }
        .padding(.leading, Space.l)
    }

    // MARK: Rows

    private var place: String? {
        guard let place = event.location?.trimmingCharacters(in: .whitespacesAndNewlines), !place.isEmpty else { return nil }
        return place
    }

    private var hasFacts: Bool {
        place != nil || event.calendar != nil || event.weather != nil || event.alsoOn != nil
    }

    @ViewBuilder private var facts: some View {
        if let place {
            // A chevron and Maps only when it is somewhere a map can find.
            BrainRow(lead: .glyph(symbol: "mappin.and.ellipse"), title: place,
                     trailing: mapsTap == nil ? .none : .chevron, id: "event-place", action: mapsTap)
        }
        if let calendar = event.calendar {
            BrainRow(lead: .glyph(symbol: "circle.fill", color: event.tint), title: calendar, id: "event-calendar")
        }
        if let weather = event.weather {
            BrainRow(lead: .glyph(symbol: Self.weatherSymbol(weather)), title: weather, id: "event-weather")
        }
        if let also = event.alsoOn {
            BrainRow(lead: .glyph(symbol: "calendar.badge.checkmark"), title: also)
        }
    }

    @ViewBuilder private var actions: some View {
        if let eventId = event.originEventId {
            BrainRow(lead: .glyph(symbol: "message"), title: "Show Message", trailing: .chevron,
                     id: "event-message") {
                dismiss()
                EventWork.showMessage(eventId, app: app)
            }
        }
        if event.itemId != nil {
            BrainRow(lead: .glyph(symbol: "pencil"), title: "Edit", id: "event-edit") { editing = true }
        }
        BrainRow(lead: .glyph(symbol: "calendar"), title: "Open Calendar", id: "event-calendar-app") {
            if let url = EventWork.calendarURL(event) { openURL(url) }
        }
    }

    private var mapsTap: (() -> Void)? {
        guard let query = event.mapQuery, let url = EventWork.mapsURL(query) else { return nil }
        return { openURL(url) }
    }

    /// The heads-up is a sentence from the brain ("70% rain at 11 PM", "28° at 7 AM").
    private static func weatherSymbol(_ words: String) -> String {
        let lower = words.lowercased()
        if lower.contains("snow") { return "cloud.snow" }
        if lower.contains("rain") || lower.contains("storm") || lower.contains("shower") { return "cloud.rain" }
        return "thermometer.medium"
    }
}
