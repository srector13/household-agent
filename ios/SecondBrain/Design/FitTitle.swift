import SwiftUI

/// A title that is never cut. It shows the first of its forms (the full title, then the brain's short
/// form) that fits whole in `lines` lines at the width it is given; if none does, the last form keeps
/// wrapping. Set the font from outside; it is read with the full title whichever form is showing.
struct FitTitle: View {
    private let forms: [String]
    private let lines: Int
    private let sparkle: Bool
    private let struck: Bool

    /// - Parameters:
    ///   - forms: longest first; empty and repeated forms are skipped.
    ///   - sparkle: Second Brain made this from a message. Joined to the last word, so it never wraps alone.
    ///   - struck: a ticked row still sitting among open ones.
    init(_ forms: [String], lines: Int = 3, sparkle: Bool = false, struck: Bool = false) {
        var kept: [String] = []
        for form in forms where !form.isEmpty && !kept.contains(form) { kept.append(form) }
        self.forms = kept.isEmpty ? [""] : kept
        self.lines = lines
        self.sparkle = sparkle
        self.struck = struck
    }

    init(_ title: String, short: String? = nil, lines: Int = 3, sparkle: Bool = false, struck: Bool = false) {
        self.init([title, short ?? ""], lines: lines, sparkle: sparkle, struck: struck)
    }

    var body: some View {
        let spoken = sparkle ? forms[0] + ", from a message" : forms[0]
        Group {
            if forms.count == 1 || lines < 1 {
                Self.text(forms[0], sparkle: sparkle, struck: struck)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                LineCap(lines: lines) {
                    Text(verbatim: Array(repeating: "X", count: lines).joined(separator: "\n"))
                        .hidden()
                    ViewThatFits(in: .vertical) {
                        ForEach(forms, id: \.self) { form in
                            Self.text(form, sparkle: sparkle, struck: struck)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isStaticText)
    }

    /// The title as one `Text`, with the sparkle tied to its last word by a no-break space.
    static func text(_ title: String, sparkle: Bool = false, struck: Bool = false) -> Text {
        let words: Text = Text(verbatim: title).strikethrough(struck)
        guard sparkle else { return words }
        let mark: Text = Text(Image(systemName: "sparkle"))
            .font(.caption2.weight(.bold))
            .foregroundStyle(Color.accentColor)
        return Text("\(words)\u{00A0}\(mark)")
    }
}

/// Offers its second subview the height of its first (a hidden ruler `lines` lines tall, in the same
/// font) and takes the second's size. `ViewThatFits` needs a height to fit into, and a scroll view
/// offers none.
private struct LineCap: Layout {
    let lines: Int

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        return subviews[1].sizeThatFits(offer(width: proposal.width, subviews: subviews))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
        subviews[1].place(at: bounds.origin, anchor: .topLeading,
                          proposal: offer(width: bounds.width, subviews: subviews))
    }

    private func offer(width: CGFloat?, subviews: Subviews) -> ProposedViewSize {
        let ruler = subviews[0].sizeThatFits(.unspecified).height
        // Half a line of slack: a line holding an emoji is a little taller than the ruler's.
        let slack = ruler / CGFloat(max(lines, 1)) / 2
        return ProposedViewSize(width: width, height: ruler + slack)
    }
}
