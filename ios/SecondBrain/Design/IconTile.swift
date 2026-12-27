import SwiftUI

/// A glyph on a small rounded square. Two fills only: solid (a list, a collection, a calendar, a date)
/// and neutral (a kind of history row). 30 pt, centred in a row's 36 pt lead slot.
struct IconTile: View {
    enum Fill {
        /// White glyph on the colour as sent.
        case solid(Color)
        /// Primary glyph on the neutral fill.
        case neutral
    }

    private let symbol: String
    private let fill: Fill
    /// Set by the older initialiser only: a gradient tile at any size.
    private let legacySide: CGFloat?

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    init(_ symbol: String, fill: Fill) {
        self.symbol = symbol
        self.fill = fill
        self.legacySide = nil
    }

    /// The tile as Settings and the rows not yet on `BrainRow` draw it. Goes when they move to `init(_:fill:)`.
    init(symbol: String, color: Color, size: CGFloat = 30) {
        self.symbol = symbol
        self.fill = .solid(color)
        self.legacySide = size
    }

    var body: some View {
        if let legacySide {
            Image(systemName: symbol)
                .font(.system(size: legacySide * 0.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: legacySide, height: legacySide)
                .background(ground.gradient, in: .rect(cornerRadius: legacySide * 0.28))
        } else {
            let side = Size.scaled(Size.tile, by: scale)
            Image(systemName: symbol)
                .symbolVariant(.fill)
                .font(.system(size: side * 0.5, weight: .semibold))
                .foregroundStyle(glyph)
                .frame(width: side, height: side)
                .background(ground, in: .rect(cornerRadius: Radius.chip, style: .continuous))
                .accessibilityHidden(true)
        }
    }

    private var ground: Color {
        switch fill {
        case .solid(let color): return color
        case .neutral: return Tone.fill
        }
    }

    private var glyph: Color {
        switch fill {
        case .solid: return .white
        case .neutral: return .primary
        }
    }
}
