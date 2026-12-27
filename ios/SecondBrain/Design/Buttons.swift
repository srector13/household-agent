import SwiftUI

/// The capsule button of rows, cards and sheets. Neutral (grey fill, primary word) unless it is the one
/// prominent control of its screen or sheet. Never glass: glass is for what floats.
struct CapsuleButtonStyle: ButtonStyle {
    enum Height {
        /// 34 pt, in a row or card.
        case regular
        /// 44 pt, under a state block.
        case tall
        /// 50 pt and as wide as it is given: the pair at the foot of a sheet or a deck.
        case large
    }

    private let prominent: Bool
    private let height: Height
    private let wide: Bool
    private let busy: Bool

    /// - Parameters:
    ///   - wide: fill the width offered (two equal buttons in a card). `.large` always does.
    ///   - busy: a spinner beside the word, which stays; also disable the button yourself.
    init(prominent: Bool = false, height: Height = .regular, wide: Bool = false, busy: Bool = false) {
        self.prominent = prominent
        self.height = height
        self.wide = wide
        self.busy = busy
    }

    func makeBody(configuration: Configuration) -> some View {
        CapsuleButtonBody(configuration: configuration, prominent: prominent, height: height, wide: wide, busy: busy)
    }
}

private struct CapsuleButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    let height: CapsuleButtonStyle.Height
    let wide: Bool
    let busy: Bool

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: Space.xs) {
            if busy { ProgressView().controlSize(.small) }
            configuration.label.multilineTextAlignment(.center)
        }
        .font(height == .large ? Font.body.weight(.semibold) : Font.subheadline.weight(.semibold))
        .foregroundStyle(prominent ? Color.white : Color.primary)
        .padding(.horizontal, height == .regular ? Space.m : Space.l)
        .padding(.vertical, Space.xs)
        .frame(minWidth: Size.buttonMinWidth, maxWidth: wide || height == .large ? .infinity : nil, minHeight: drawn)
        .background {
            if prominent {
                Capsule().fill(.tint)
            } else {
                Capsule().fill(Tone.fill)
            }
        }
        .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
        .hitArea(width: Size.hit, height: drawn)
    }

    private var drawn: CGFloat {
        switch height {
        case .regular: return Size.button
        case .tall: return Size.hit
        case .large: return Size.buttonLarge
        }
    }
}

/// A word that is a button: `Edit` beside a header, `Retry`, `Cancel`. Link ink, because the accent
/// itself is too pale for small text.
struct TextLinkButtonStyle: ButtonStyle {
    private let font: Font

    init(font: Font = .subheadline.weight(.medium)) {
        self.font = font
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(Tone.link)
            .opacity(configuration.isPressed ? 0.5 : 1)
            // A short word is about 30 x 20 pt; the rest of the 44 pt comes from around it.
            .hitArea(width: 30, height: 20)
    }
}

extension ButtonStyle where Self == CapsuleButtonStyle {
    /// Neutral, 34 pt.
    static var capsule: CapsuleButtonStyle { CapsuleButtonStyle() }
    /// The one accent-filled control of a screen or sheet, 34 pt.
    static var capsuleProminent: CapsuleButtonStyle { CapsuleButtonStyle(prominent: true) }
    /// Neutral, 50 pt, full width.
    static var largeCapsule: CapsuleButtonStyle { CapsuleButtonStyle(height: .large) }
    /// Accent, 50 pt, full width.
    static var largeCapsuleProminent: CapsuleButtonStyle { CapsuleButtonStyle(prominent: true, height: .large) }
}

extension ButtonStyle where Self == TextLinkButtonStyle {
    static var textLink: TextLinkButtonStyle { TextLinkButtonStyle() }
}

/// A button as plain values, for the components that draw their own (state blocks, banner cards).
struct CapsuleAction: Identifiable {
    let id: String
    let title: String
    let prominent: Bool
    let busy: Bool
    let run: () -> Void

    /// - Parameter id: the accessibility identifier; the title when nil.
    init(_ title: String, prominent: Bool = false, busy: Bool = false, id: String? = nil, run: @escaping () -> Void) {
        self.id = id ?? title
        self.title = title
        self.prominent = prominent
        self.busy = busy
        self.run = run
    }
}

/// The ✕ on a card: a 28 pt circle of the neutral fill. In a sheet's bar, use the system's glass button.
struct CloseCircle: View {
    private let label: String
    private let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    init(label: String = "Close", action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    var body: some View {
        let side = Size.scaled(Size.close, by: scale)
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: side * 0.42, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: side, height: side)
                .background(Tone.fill, in: .circle)
                .hitArea(width: side, height: side)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
