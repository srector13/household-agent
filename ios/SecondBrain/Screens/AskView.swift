import SecondBrainKit
import SwiftUI

/// Ask your brain anything it has seen: "What's Sarah's ring size?", "What am I waiting on?"
/// Answers come from your own model, using only what's saved — with the sources underneath.
struct AskView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    var initial: String = ""
    /// Ask about one person (their key, name and photo): answers only from what's tied to them.
    var about: (key: String, label: String, photo: String?)? = nil

    @State private var question = ""
    @State private var turns: [Turn] = []
    @State private var busy = false
    @State private var openItem: Item?
    @FocusState private var focused: Bool

    struct Turn: Identifiable {
        let id = UUID()
        let question: String
        var answer: AskAnswer?
        var error: String?
    }

    private var suggestions: [String] {
        if let a = about {
            return ["What would \(a.label) like as a gift?", "What did \(a.label) say lately?",
                    "What did I promise \(a.label)?", "What do I know about \(a.label)?"]
        }
        return ["What gift ideas do I have?", "What am I waiting on?", "What did I promise this week?",
                "What's coming up this weekend?"]
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if turns.isEmpty {
                            VStack(spacing: 10) {
                                if let a = about { AvatarView(name: a.label, photo: a.photo, size: 56) } else { LogoMark(size: 56) }
                                Text(about.map { "Ask about \($0.label)" } ?? "Ask your brain").font(.title2.bold())
                                Text(about.map { "From their texts, what you're tracking with them, and what Second Brain learned about \($0.label)." }
                                     ?? "Anything from your messages, reminders, gift ideas and notes.")
                                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 24)
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(suggestions, id: \.self) { s in
                                    Button { Task { await ask(s) } } label: {
                                        Label(s, systemImage: "sparkle.magnifyingglass")
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.horizontal, 14).padding(.vertical, 12)
                                            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        ForEach(turns) { t in
                            TurnView(turn: t, openItem: { id in Task { await show(id) } }, openEvent: { ev in
                                dismiss()
                                app.open(link: "/events/\(ev)")
                            })
                            .id(t.id)
                        }
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: turns.count) { _, _ in
                    if let last = turns.last { withAnimation { proxy.scrollTo(last.id, anchor: .top) } }
                }
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaBar(edge: .bottom) {
                HStack(spacing: 10) {
                    TextField(about.map { "Ask anything about \($0.label)…" } ?? "Ask anything…", text: $question, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($focused)
                        .submitLabel(.send)
                        .onSubmit { Task { await ask(question) } }
                        .accessibilityIdentifier("ask-field")
                    Button { Task { await ask(question) } } label: {
                        Image(systemName: busy ? "ellipsis" : "arrow.up")
                            .font(.body.weight(.bold)).foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(question.nonEmpty == nil || busy ? Color.secondary.opacity(0.4) : Color.accentColor, in: .circle)
                            .symbolEffect(.pulse, isActive: busy)
                    }
                    .disabled(question.nonEmpty == nil || busy)
                    .accessibilityLabel("Ask")
                }
                .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8)
                .background(.regularMaterial, in: .capsule)
                .padding(.horizontal, 12).padding(.bottom, 8)
            }
            .navigationTitle(about.map { "Ask about \($0.label)" } ?? "Ask")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } }
            }
            .sheet(item: $openItem) { it in ItemDetailSheet(item: it) }
        }
        .task {
            if let q = initial.nonEmpty { await ask(q) } else { focused = true }
        }
    }

    private func ask(_ q: String) async {
        let text = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !busy, let api = app.api else { return }
        busy = true
        question = ""
        turns.append(Turn(question: text))
        let i = turns.count - 1
        do {
            turns[i].answer = try await api.ask(text, person: about?.key)
        } catch {
            turns[i].error = error.localizedDescription
        }
        busy = false
    }

    private func show(_ id: String) async {
        guard let api = app.api else { return }
        do { openItem = try await api.item(id) } catch { app.show(error.localizedDescription, error: true) }
    }
}

private struct TurnView: View {
    let turn: AskView.Turn
    var openItem: (String) -> Void
    var openEvent: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Spacer(minLength: 40)
                Text(turn.question)
                    .padding(.horizontal, 13).padding(.vertical, 9)
                    .foregroundStyle(.white)
                    .background(Color.accentColor, in: UnevenRoundedRectangle(
                        topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 6, topTrailingRadius: 18))
            }
            if let a = turn.answer {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 10) {
                        LogoMark(size: 24)
                        Text(a.answer).textSelection(.enabled)
                    }
                    if !a.ok {
                        Label("Your model didn't answer — try again in a moment.", systemImage: "exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                }
            } else if let e = turn.error {
                Label(e, systemImage: "wifi.exclamationmark").foregroundStyle(.red).font(.subheadline)
            } else {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Thinking…").foregroundStyle(.secondary)
                }
            }
        }
    }
}
