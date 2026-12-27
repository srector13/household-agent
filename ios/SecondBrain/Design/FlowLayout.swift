import SwiftUI

/// Lays its subviews out like words: left to right, onto as many lines as they need. Chips use it so
/// they never scroll sideways. A subview wider than a line gets the whole line and may wrap inside itself.
struct FlowLayout: Layout {
    private let gap: CGFloat
    private let lineGap: CGFloat

    init(spacing: CGFloat = Space.s, lineSpacing: CGFloat = Space.s) {
        self.gap = spacing
        self.lineGap = lineSpacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(subviews, width: bounds.width).frames
        for (index, frame) in frames.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                                  anchor: .topLeading,
                                  proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat?) -> (frames: [CGRect], size: CGSize) {
        let limit = width ?? .infinity
        let offer = ProposedViewSize(width: width, height: nil)
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var lineStart = 0
        var widest: CGFloat = 0

        // Everything on a line is centred on the line's tallest subview.
        func closeLine(upTo end: Int) {
            for index in lineStart..<end {
                frames[index].origin.y = y + (lineHeight - frames[index].height) / 2
            }
            y += lineHeight + lineGap
            x = 0
            lineHeight = 0
            lineStart = end
        }

        for (index, subview) in subviews.enumerated() {
            var size = subview.sizeThatFits(offer)
            size.width = min(size.width, limit)
            if x > 0, x + size.width > limit { closeLine(upTo: index) }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            lineHeight = max(lineHeight, size.height)
            widest = max(widest, x + size.width)
            x += size.width + gap
        }
        guard !frames.isEmpty else { return ([], .zero) }
        closeLine(upTo: frames.count)
        return (frames, CGSize(width: widest, height: y - lineGap))
    }
}
