import SwiftUI

/// A number on a capsule. Three jobs, three tones; a plain number in a row is never a badge.
struct CountBadge: View {
    enum Kind {
        /// To review: orange fill, black digits.
        case orange
        /// Open with a person: primary fill, page-colour digits.
        case neutral
        /// The gear: the one red.
        case red
    }

    private let count: Int
    private let kind: Kind
    private let ring: Color?

    @ScaledMetric(relativeTo: .caption2) private var side: CGFloat = Size.badge

    /// - Parameter ring: a 2 pt ring in the colour behind the badge, for one that overlaps a photo
    ///   (offset it 4 pt right and 2 pt up from the photo's corner).
    init(_ count: Int, kind: Kind = .neutral, ring: Color? = nil) {
        self.count = count
        self.kind = kind
        self.ring = ring
    }

    var body: some View {
        Text(verbatim: "\(count)")
            .font(.caption2.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(digits)
            .padding(.horizontal, 6)
            .frame(minWidth: side, minHeight: side)
            .background(fill, in: .capsule)
            .padding(ring == nil ? 0 : 2)
            .background(ring ?? Color.clear, in: .capsule)
    }

    private var fill: Color {
        switch kind {
        case .orange: return Tone.orange
        // Plain black and white: beside a sidebar the system washes out its own label colour.
        case .neutral: return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .white : .black })
        case .red: return Tone.red
        }
    }

    private var digits: Color {
        switch kind {
        case .orange: return Tone.onOrange
        case .neutral: return Tone.page
        case .red: return Tone.onRed
        }
    }
}

/// A tag on a wash of its colour, for all-day events. It shows the longest of its forms that fits one
/// line; if none does, the last form wraps as a small rounded tag. Put several in a `FlowLayout`.
struct Chip: View {
    private let forms: [String]
    private let color: Color
    private let sparkle: Bool

    @ScaledMetric(relativeTo: .footnote) private var dot: CGFloat = Size.chipDot
    @ScaledMetric(relativeTo: .footnote) private var halfCap: CGFloat = 4.5

    /// - Parameter forms: longest first; empty and repeated forms are skipped.
    init(_ forms: [String], color: Color, sparkle: Bool = false) {
        var kept: [String] = []
        for form in forms where !form.isEmpty && !kept.contains(form) { kept.append(form) }
        self.forms = kept.isEmpty ? [""] : kept
        self.color = color
        self.sparkle = sparkle
    }

    init(_ title: String, short: String? = nil, color: Color, sparkle: Bool = false) {
        self.init([title, short ?? ""], color: color, sparkle: sparkle)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(forms, id: \.self) { form in
                face(form, wraps: false)
            }
            face(forms[forms.count - 1], wraps: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sparkle ? forms[0] + ", from a message" : forms[0])
    }

    private func face(_ form: String, wraps: Bool) -> some View {
        let shape = wraps
            ? AnyShape(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
            : AnyShape(Capsule())
        return HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
            Circle()
                .fill(color)
                .frame(width: dot, height: dot)
                // Level with the middle of the first line's capitals, on one line or two.
                .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + halfCap }
            FitTitle.text(form, sparkle: sparkle)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.primary)
        .fixedSize(horizontal: !wraps, vertical: true)
        .padding(.horizontal, 10)
        .padding(.vertical, Space.xs)
        .background(Tone.wash(color), in: shape)
    }
}
