import SwiftUI

/// "This row opens a page." Rows that open a sheet have none.
struct Chevron: View {
    init() {}

    var body: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}

/// A separator one device pixel thick.
struct Hairline: View {
    @Environment(\.displayScale) private var displayScale

    init() {}

    var body: some View {
        Rectangle()
            .fill(Tone.hairline)
            .frame(height: 1 / max(displayScale, 1))
            .accessibilityHidden(true)
    }
}

extension View {
    /// An accessibility identifier only when there is one, so a row never wipes out an identifier set
    /// further out.
    @ViewBuilder
    func identifier(_ id: String?) -> some View {
        if let id {
            accessibilityIdentifier(id)
        } else {
            self
        }
    }

    /// A tap on the whole view, only when there is something to run: a row with nothing to open must not
    /// swallow the taps of whatever it sits in.
    @ViewBuilder
    func onTap(_ action: (() -> Void)?) -> some View {
        if let action {
            onTapGesture(perform: action)
        } else {
            self
        }
    }

    /// A hit area of at least 44 x 44 pt around a smaller control, without moving anything around it.
    /// Goes on a button's label (or in a button style), where the button takes its shape from.
    func hitArea(width: CGFloat, height: CGFloat) -> some View {
        let dx = max(0, (Size.hit - width) / 2)
        let dy = max(0, (Size.hit - height) / 2)
        return padding(.horizontal, dx).padding(.vertical, dy)
            .contentShape(.rect)
            .padding(.horizontal, -dx).padding(.vertical, -dy)
    }
}
