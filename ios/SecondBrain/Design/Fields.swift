import SwiftUI

/// The one search field of People and Lists: a grey capsule under the title, with `Cancel` beside it.
/// The title row above it does not change.
struct SearchField: View {
    @Binding private var text: String
    private let prompt: String
    private let autofocus: Bool
    private let id: String?
    private let submit: (() -> Void)?
    private let cancel: (() -> Void)?

    @FocusState private var focused: Bool

    /// - Parameters:
    ///   - autofocus: put the cursor in the field as it appears.
    ///   - onCancel: shows `Cancel`; it clears the text and drops the keyboard before calling this.
    init(text: Binding<String>, prompt: String = "Search", autofocus: Bool = true, id: String? = nil,
         onSubmit: (() -> Void)? = nil, onCancel: (() -> Void)? = nil) {
        self._text = text
        self.prompt = prompt
        self.autofocus = autofocus
        self.id = id
        self.submit = onSubmit
        self.cancel = onCancel
    }

    var body: some View {
        HStack(spacing: Space.m) {
            FieldCapsule {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("", text: $text, prompt: Text(verbatim: prompt).foregroundStyle(.secondary))
                    .focused($focused)
                    .submitLabel(.search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit { submit?() }
                    .accessibilityLabel(Text(verbatim: prompt))
                    .identifier(id)
                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .hitArea(width: 22, height: Size.field)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear")
                }
            }
            if let cancel {
                Button("Cancel") {
                    text = ""
                    focused = false
                    cancel()
                }
                .buttonStyle(TextLinkButtonStyle(font: .body))
            }
        }
        .onAppear { if autofocus { focused = true } }
    }
}

/// The add field at the top of a list page: the same capsule, with a plus in the list's colour.
/// It keeps the keyboard up after each entry, so several things can go in one after another.
struct AddField: View {
    @Binding private var text: String
    private let prompt: String
    private let tint: Color
    private let id: String?
    private let autofocus: Bool
    private let focusTaps: Int
    private let submit: () -> Void

    @FocusState private var focused: Bool

    /// - Parameters:
    ///   - prompt: "Add to Groceries".
    ///   - tint: the list's colour; it is clamped for a glyph here.
    ///   - autofocus: put the cursor in the field as it appears ("Add Item" on the Lists home).
    ///   - focusTaps: put it there again, on a page already open, each time this goes up.
    init(text: Binding<String>, prompt: String, tint: Color = .accentColor, id: String? = nil,
         autofocus: Bool = false, focusTaps: Int = 0, onSubmit: @escaping () -> Void) {
        self._text = text
        self.prompt = prompt
        self.tint = tint
        self.id = id
        self.autofocus = autofocus
        self.focusTaps = focusTaps
        self.submit = onSubmit
    }

    var body: some View {
        FieldCapsule {
            Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .foregroundStyle(Tone.stroke(tint))
                .accessibilityHidden(true)
            TextField("", text: $text, prompt: Text(verbatim: prompt).foregroundStyle(.secondary))
                .focused($focused)
                .submitLabel(.done)
                .onSubmit {
                    submit()
                    focused = true
                }
                .accessibilityLabel(Text(verbatim: prompt))
                .identifier(id)
        }
        .onAppear { if autofocus { focused = true } }
        .onChange(of: focusTaps) { _, now in if now > 0 { focused = true } }
    }
}

/// The grey capsule both fields share: 44 pt, body text, opaque.
private struct FieldCapsule<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        HStack(spacing: Space.s) { content }
            .font(.body)
            .padding(.horizontal, Space.m)
            .frame(maxWidth: .infinity, minHeight: Size.field, alignment: .leading)
            .background(Tone.fill, in: .capsule)
    }
}
