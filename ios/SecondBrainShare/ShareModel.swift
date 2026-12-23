import Foundation
import Observation
import PDFKit
import SecondBrainKit
import UIKit
import UniformTypeIdentifiers
import Vision

/// Reads the shared things into plain text (images through on-device OCR), keeps the brain connection
/// (pasted once, stored in the extension's own storage: no App Group, so any certificate can re-sign the
/// app), and sends the text to the brain like a message you wrote yourself.
@MainActor
@Observable
final class ShareModel {
    enum Phase: Equatable { case connect, reading, ready, sending, sent }

    var phase: Phase = .reading
    var text = ""
    var note = ""
    var kind = "text"            // what was shared: "a photo", "a web page", "a PDF", "text"
    var error: String?
    var connectText = ""

    private let context: NSExtensionContext?
    private static let connectionKey = "connection"
    static let maxLength = 4000

    init(context: NSExtensionContext?) {
        self.context = context
    }

    // MARK: connection

    var config: ServerConfig? {
        WidgetConnection.config(from: UserDefaults.standard.string(forKey: Self.connectionKey))
    }

    /// The code from Second Brain → Settings → Widgets & Share, or a plain address like 100.64.0.1:8080.
    func connect(with code: String) async {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let cfg = WidgetConnection.config(from: trimmed) else {
            error = "That isn't a Second Brain code. Copy it in Second Brain → Settings → Widgets & Share."
            return
        }
        do {
            _ = try await BrainAPI(config: cfg).info()
            UserDefaults.standard.set(trimmed, forKey: Self.connectionKey)
            error = nil
            phase = text.isEmpty ? .reading : .ready
            if text.isEmpty { await read() }
        } catch {
            self.error = "Couldn't reach your brain: \(error.localizedDescription)"
        }
    }

    // MARK: lifecycle

    func start() async {
        if config == nil {
            phase = .connect
            return
        }
        await read()
    }

    func cancel() {
        context?.cancelRequest(withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
    }

    func send() async {
        guard let cfg = config else { phase = .connect; return }
        let body = composed()
        guard !body.isEmpty else { return }
        phase = .sending
        error = nil
        do {
            let api = BrainAPI(config: cfg)
            _ = try await api.capture(body, via: "share")
            phase = .sent
            try? await Task.sleep(for: .milliseconds(1200))
            context?.completeRequest(returningItems: [], completionHandler: nil)
        } catch {
            self.error = error.localizedDescription
            phase = .ready
        }
    }

    /// Your note first (it tells the model what this is for), then what was shared.
    func composed() -> String {
        let shared = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String] = []
        if !n.isEmpty { parts.append(n) }
        if !shared.isEmpty { parts.append("Shared (\(kind)):\n\(shared)") }
        return String(parts.joined(separator: "\n\n").prefix(Self.maxLength))
    }

    // MARK: reading what was shared

    func read() async {
        phase = .reading
        var pieces: [String] = []
        var kinds: [String] = []
        let items = (context?.inputItems as? [NSExtensionItem]) ?? []
        for item in items {
            let title = item.attributedTitle?.string ?? item.attributedContentText?.string
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier) {
                    if let data = try? await Self.data(provider, UTType.pdf), let t = Self.pdfText(data), !t.isEmpty {
                        pieces.append(t); kinds.append("a PDF")
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    if let data = try? await Self.data(provider, UTType.image), let img = UIImage(data: data) {
                        let t = await Self.ocr(img)
                        if !t.isEmpty { pieces.append(t); kinds.append("a photo") }
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    if let url = await Self.url(provider), !url.isFileURL {
                        var page = url.absoluteString
                        if let title, !title.isEmpty, title != page { page = title + "\n" + page }
                        pieces.append(page); kinds.append("a web page")
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    if let s = await Self.string(provider), !s.isEmpty { pieces.append(s); kinds.append("text") }
                }
            }
            if pieces.isEmpty, let title, !title.isEmpty {   // some apps only send text in the item itself
                pieces.append(title); kinds.append("text")
            }
        }
        kind = Set(kinds).count == 1 ? kinds[0] : (kinds.isEmpty ? "text" : "several things")
        text = String(pieces.joined(separator: "\n\n").prefix(Self.maxLength))
        if text.isEmpty { error = "Couldn't find any text in that. Type what it's about below and send it anyway." }
        phase = .ready
    }

    private nonisolated static func data(_ p: NSItemProvider, _ type: UTType) async throws -> Data {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Data, Error>) in
            _ = p.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, err in
                if let data { c.resume(returning: data) } else { c.resume(throwing: err ?? CocoaError(.fileReadUnknown)) }
            }
        }
    }

    private nonisolated static func url(_ p: NSItemProvider) async -> URL? {
        await withCheckedContinuation { (c: CheckedContinuation<URL?, Never>) in
            _ = p.loadObject(ofClass: URL.self) { url, _ in c.resume(returning: url) }
        }
    }

    private nonisolated static func string(_ p: NSItemProvider) async -> String? {
        await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
            _ = p.loadObject(ofClass: String.self) { s, _ in c.resume(returning: s) }
        }
    }

    /// The first ten pages' text.
    private nonisolated static func pdfText(_ data: Data) -> String? {
        guard let doc = PDFDocument(data: data) else { return nil }
        var out: [String] = []
        for i in 0..<min(doc.pageCount, 10) {
            if let s = doc.page(at: i)?.string { out.append(s) }
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Reads the text in a photo or screenshot on this iPhone (nothing is uploaded but the text).
    private nonisolated static func ocr(_ image: UIImage) async -> String {
        guard let cg = image.cgImage else { return "" }
        let orientation = CGImagePropertyOrientation(ui: image.imageOrientation)
        return await Task.detached(priority: .userInitiated) { () -> String in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cg, orientation: orientation, options: [:])
            do { try handler.perform([request]) } catch { return "" }
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            return lines.joined(separator: "\n")
        }.value
    }
}

extension CGImagePropertyOrientation {
    init(ui o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
