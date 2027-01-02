import SwiftUI

// What the to-do, Move and event sheets are built from, besides the shared rows and cards.

/// The close button of a sheet that has no bar of its own: `xmark` on a 44 pt glass circle.
/// A sheet with a navigation bar puts the system's `Button(role: .close)` in its toolbar instead.
struct GlassClose: View {
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: Size.control, height: Size.control)
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
        .accessibilityIdentifier("sheet-close")
    }
}

/// The two 50 pt capsules at the foot of a sheet: neutral on the left, the sheet's one accent-filled
/// control on the right. Pin it with `sheetFoot`.
struct SheetPair: View {
    struct Side {
        let title: String
        let symbol: String?
        let prominent: Bool
        let selected: Bool
        let disabled: Bool
        let id: String?
        let action: () -> Void

        /// - Parameters:
        ///   - prominent: accent-filled. One per sheet.
        ///   - selected: a neutral button that is on (a saved thing's Done or Loved).
        init(_ title: String, symbol: String? = nil, prominent: Bool = false, selected: Bool = false,
             disabled: Bool = false, id: String? = nil, action: @escaping () -> Void) {
            self.title = title
            self.symbol = symbol
            self.prominent = prominent
            self.selected = selected
            self.disabled = disabled
            self.id = id
            self.action = action
        }
    }

    private let left: Side
    private let right: Side

    init(left: Side, right: Side) {
        self.left = left
        self.right = right
    }

    var body: some View {
        // Side by side and equal while both words fit; one above the other when they do not.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.m) { both }
            VStack(spacing: Space.s) { both }
        }
    }

    @ViewBuilder private var both: some View {
        button(left)
        button(right)
    }

    private func button(_ side: Side) -> some View {
        Button(action: side.action) {
            HStack(spacing: Space.xs) {
                if let symbol = side.symbol {
                    Image(systemName: symbol).accessibilityHidden(true)
                }
                Text(verbatim: side.title)
            }
        }
        .buttonStyle(CapsuleButtonStyle(prominent: side.prominent, height: .large))
        .disabled(side.disabled)
        .accessibilityAddTraits(side.selected ? .isSelected : [])
        .identifier(side.id)
    }
}

/// A label and its value as a plain row of a card: side by side, or the value under the label when
/// the two do not fit one line.
struct ValueRow: View {
    private let label: String
    private let value: String
    private let id: String?

    init(_ label: String, value: String, id: String? = nil) {
        self.label = label
        self.value = value
        self.id = id
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                name.fixedSize()
                Spacer(minLength: Space.s)
                amount.fixedSize()
            }
            VStack(alignment: .leading, spacing: Space.hair) {
                name.fixedSize(horizontal: false, vertical: true)
                amount.fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, Space.l)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
        .accessibilityElement(children: .combine)
        .identifier(id)
        .cardRule(inset: Space.l)
    }

    private var name: some View {
        Text(verbatim: label).font(.body).foregroundStyle(.primary)
    }

    private var amount: some View {
        Text(verbatim: value).font(.body).foregroundStyle(.secondary)
    }
}

extension View {
    /// Pins `foot` under a sheet's scrolling content at every detent, on the sheet's own opaque
    /// ground, so rows never show through the buttons.
    func sheetFoot<Foot: View>(@ViewBuilder _ foot: () -> Foot) -> some View {
        let pinned = foot()
        return safeAreaInset(edge: .bottom, spacing: 0) {
            pinned
                .padding(.horizontal, Space.l)
                .padding(.top, Space.m)
                .padding(.bottom, Space.s)
                .frame(maxWidth: .infinity)
                .background(.thinMaterial)
        }
    }

    /// What every one of our sheets has: the grabber and sheet glass, the thickest layer, so the screen
    /// behind is a soft colour under it and never words. Solid with Reduce Transparency.
    func sheetGround() -> some View {
        scrollContentBackground(.hidden)
            .presentationDragIndicator(.visible)
            .presentationBackground { SheetGlass() }
    }
}

/// Sheet glass: thick material with a wash of the page colour over it.
private struct SheetGlass: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if reduceTransparency || contrast == .increased {
            Tone.page
        } else {
            Rectangle().fill(.thickMaterial).overlay(Tone.page.opacity(0.55))
        }
    }
}

/// How tall the pinned pair is with its padding, for a sheet that fits itself to its content.
enum SheetMetrics {
    static let foot: CGFloat = Size.buttonLarge + Space.m + Space.s
    /// The bar of a sheet that has one: the grabber and the row of the close button.
    static let bar: CGFloat = 56
}
