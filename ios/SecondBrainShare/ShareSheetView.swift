import SwiftUI
import UIKit

/// The share sheet: what Second Brain read from it (editable), an optional note, Send.
struct ShareSheetView: View {
    @Bindable var model: ShareModel
    @FocusState private var noteFocused: Bool

    var body: some View {
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        HStack(spacing: 7) {
                            Image("LogoMark-Caught").resizable().scaledToFit().frame(width: 22, height: 22)
                                .accessibilityHidden(true)
                            Text("Second Brain").font(.headline)
                        }
                    }
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { model.cancel() }
                    }
                    if model.phase == .ready || model.phase == .sending {
                        ToolbarItem(placement: .confirmationAction) {
                            if model.phase == .sending {
                                ProgressView()
                            } else {
                                Button("Send") { Task { await model.send() } }
                                    .fontWeight(.semibold)
                                    .disabled(model.composed().isEmpty)
                            }
                        }
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .connect:
            ConnectView(model: model)
        case .reading:
            VStack(spacing: 12) {
                ProgressView()
                Text("Reading…").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .sent:
            VStack(spacing: 14) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 56)).foregroundStyle(.green)
                    .symbolEffect(.bounce, value: model.phase)
                Text("Sent — it'll show up in a moment").font(.headline)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .ready, .sending:
            Form {
                Section {
                    TextField("Add a note", text: $model.note, prompt: Text("Add a note — “for Emma's party”"), axis: .vertical)
                        .lineLimit(1...3)
                        .focused($noteFocused)
                } footer: {
                    Text("Optional. Tells Second Brain what this is for.")
                }
                Section {
                    TextEditor(text: $model.text)
                        .frame(minHeight: 180)
                        .font(.callout)
                } header: {
                    Text("What it says")
                } footer: {
                    Text("Trim anything that doesn't matter. Second Brain reads this like a message from you and adds any reminders or events. Photos are read on this iPhone; only the text is sent.")
                }
                if let e = model.error {
                    Section { Label(e, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                }
            }
            .disabled(model.phase == .sending)
        }
    }
}

/// First run: the extension can't see the app's settings, so it gets the same code as the widgets.
private struct ConnectView: View {
    @Bindable var model: ShareModel
    @State private var busy = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Connect Second Brain").font(.title3.bold())
                    Text("Open Second Brain → Settings → Widgets & Share, tap Copy Connection Code, then come back and paste it here. You only do this once.")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            Section {
                PasteButton(payloadType: String.self) { strings in
                    guard let code = strings.first else { return }
                    Task { @MainActor in
                        busy = true
                        await model.connect(with: code)
                        busy = false
                    }
                }
                .disabled(busy)
            }
            Section {
                TextField("Or type the brain's address", text: $model.connectText)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button {
                    Task { busy = true; await model.connect(with: model.connectText); busy = false }
                } label: {
                    if busy { ProgressView() } else { Text("Connect") }
                }
                .disabled(busy || model.connectText.trimmingCharacters(in: .whitespaces).isEmpty)
            } footer: {
                Text("A plain address like 100.64.0.1:8080 works when the brain has no password.")
            }
            if let e = model.error {
                Section { Label(e, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
            }
        }
    }
}
