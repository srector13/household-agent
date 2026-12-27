import SwiftUI

/// The one tick ring. Open: a 2 pt ring filled with the colour of whatever it sits on, so Today's spine
/// never shows through it. Done: filled in its own colour with a white checkmark.
struct CheckRing: View {
    private let done: Bool
    private let tone: Color
    private let surface: Color
    private let id: String?
    private let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    /// - Parameters:
    ///   - color: from `CheckRing.color(late:promise:waiting:saved:list:)`.
    ///   - surface: what the ring sits on: `Tone.surface` in a card, `Tone.page` on Today's rail.
    init(done: Bool, color: Color = .secondary, surface: Color = Tone.surface, id: String? = nil,
         action: @escaping () -> Void) {
        self.done = done
        self.tone = color
        self.surface = surface
        self.id = id
        self.action = action
    }

    /// The ring's colour, in the one order every tab uses: late, promise, waiting, saved, the list's own.
    /// Already clamped for a 2 pt stroke.
    static func color(late: Bool = false, promise: Bool = false, waiting: Bool = false, saved: Bool = false,
                      list: Color? = nil) -> Color {
        if late { return Tone.red }
        if promise { return Tone.teal }
        if waiting { return Tone.orangeRing }
        if saved { return Tone.stroke(.accentColor) }
        if let list { return Tone.stroke(list) }
        return .secondary
    }

    var body: some View {
        let side = Size.scaled(Size.check, by: scale)
        Button(action: action) {
            ZStack {
                Circle().fill(done ? tone : surface)
                Circle().strokeBorder(tone, lineWidth: 2)
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: side * 0.5, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: side, height: side)
            .hitArea(width: side, height: side)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: done) { _, now in now }
        .accessibilityLabel(done ? "Mark Not Done" : "Mark Done")
        .identifier(id)
    }
}
