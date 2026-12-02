import Foundation

// Screenshots → the brain, as text read on the Mac.
//
//   Photos (iCloud Photos syncs the phone's screenshots to the Mac) → the Screenshots smart album →
//   on-device text recognition (Vision) → SensitiveText filter → POST /api/agent/screenshots
//   ← {"items": [{"asset_id", "taken_at", "text"}]}
//
// Images never leave the Mac; screenshots that look like passwords, codes or bank screens are
// dropped before anything is sent.

/// A screenshot in the Photos library.
public struct ScreenshotAsset: Equatable, Sendable {
    public var id: String          // PHAsset.localIdentifier
    public var createdAt: Date

    public init(id: String, createdAt: Date) {
        self.id = id
        self.createdAt = createdAt
    }
}

/// Photos authorization as the heartbeat reports it.
public enum PhotosAccess: String, Codable, Sendable {
    case granted, limited, denied
    case notDetermined = "not_determined"

    public var canRead: Bool { self == .granted || self == .limited }
}

/// Abstraction over PhotoKit + Vision so the agent logic can be tested anywhere.
public protocol ScreenshotSource: Sendable {
    /// Current authorization (no prompt).
    func access() async -> PhotosAccess
    /// Prompts when not determined yet. Returns the resulting authorization.
    func requestAccess() async -> PhotosAccess
    /// Screenshots created at or after `date`, oldest first, at most `limit`.
    func screenshots(since date: Date, limit: Int) async throws -> [ScreenshotAsset]
    /// The text in the image (lines joined by newlines). Downloads the original from iCloud if needed.
    func recognizeText(_ asset: ScreenshotAsset) async throws -> String
}

/// No Photos here (Linux, or screenshots off).
public struct NoScreenshotSource: ScreenshotSource {
    public init() {}
    public func access() async -> PhotosAccess { .notDetermined }
    public func requestAccess() async -> PhotosAccess { .notDetermined }
    public func screenshots(since date: Date, limit: Int) async throws -> [ScreenshotAsset] { [] }
    public func recognizeText(_ asset: ScreenshotAsset) async throws -> String { "" }
}

/// One entry of POST /api/agent/screenshots.
public struct ScreenshotItem: Codable, Equatable, Sendable {
    public var assetId: String
    public var takenAt: String
    public var text: String

    public init(assetId: String, takenAt: String, text: String) {
        self.assetId = assetId
        self.takenAt = takenAt
        self.text = text
    }
}

struct ScreenshotBatch: Encodable, Sendable {
    var items: [ScreenshotItem]
}

/// Where we are in the Screenshots album (screenshots_state.json).
public struct ScreenshotCheckpoint: Codable, Equatable, Sendable {
    /// Newest creation date handled (Unix seconds), and the asset ids at exactly that time.
    public var lastDate: Double
    public var idsAtLastDate: [String]
    /// The largest "catch up on the last N days" already applied.
    public var catchUpDays: Int

    public init(lastDate: Double, idsAtLastDate: [String] = [], catchUpDays: Int = 0) {
        self.lastDate = lastDate
        self.idsAtLastDate = idsAtLastDate
        self.catchUpDays = catchUpDays
    }

    enum CodingKeys: String, CodingKey {
        case lastDate = "last_date", idsAtLastDate = "ids_at_last_date", catchUpDays = "catch_up_days"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lastDate = try c.decode(Double.self, forKey: .lastDate)
        idsAtLastDate = try c.decodeIfPresent([String].self, forKey: .idsAtLastDate) ?? []
        catchUpDays = try c.decodeIfPresent(Int.self, forKey: .catchUpDays) ?? 0
    }

    /// First run: start now, or `catchUpDays` back.
    public static func start(now: Date, catchUpDays: Int) -> ScreenshotCheckpoint {
        let days = max(0, min(7, catchUpDays))
        return ScreenshotCheckpoint(lastDate: now.timeIntervalSince1970 - Double(days) * 86_400, catchUpDays: days)
    }

    /// The setting was raised later ("catch up on the last 3 days"): go back once. Already-sent
    /// screenshots in that window are duplicates the brain ignores.
    public func applyingCatchUp(_ days: Int, now: Date) -> ScreenshotCheckpoint {
        let d = max(0, min(7, days))
        guard d > catchUpDays else { return self }
        let back = now.timeIntervalSince1970 - Double(d) * 86_400
        return ScreenshotCheckpoint(lastDate: min(lastDate, back), idsAtLastDate: back < lastDate ? [] : idsAtLastDate,
                                    catchUpDays: d)
    }

    public var since: Date { Date(timeIntervalSince1970: lastDate) }

    public func unsent(_ assets: [ScreenshotAsset]) -> [ScreenshotAsset] {
        assets.filter { a in
            let t = a.createdAt.timeIntervalSince1970
            return t > lastDate || (t == lastDate && !idsAtLastDate.contains(a.id))
        }
    }

    public func advanced(by assets: [ScreenshotAsset]) -> ScreenshotCheckpoint {
        guard let newest = assets.map({ $0.createdAt.timeIntervalSince1970 }).max(), newest >= lastDate else { return self }
        let ids = assets.filter { $0.createdAt.timeIntervalSince1970 == newest }.map(\.id)
        let merged = newest == lastDate ? Array(Set(idsAtLastDate + ids)).sorted() : ids.sorted()
        return ScreenshotCheckpoint(lastDate: newest, idsAtLastDate: merged, catchUpDays: catchUpDays)
    }

    public static func load(from url: URL) -> ScreenshotCheckpoint? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(ScreenshotCheckpoint.self, from: data)
    }

    public func save(to url: URL) throws {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        try writeAtomically(try enc.encode(self), to: url)
    }
}

/// OCR output → what may be sent (nil = drop it, nothing is sent).
public enum ScreenshotText {
    public static let maxLength = 4000

    public static func prepare(_ raw: String) -> (text: String?, dropped: String?) {
        let lines = raw.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let text = lines.joined(separator: "\n")
        if let why = SensitiveText.reason(text) { return (nil, why) }
        return (String(text.prefix(maxLength)), nil)
    }
}

#if canImport(Photos) && canImport(Vision)
import Photos
import Vision

/// PhotoKit + Vision. Read-only: the agent never changes the library (macOS only offers read-write
/// authorization for fetching assets).
public final class PhotosScreenshotSource: ScreenshotSource, @unchecked Sendable {
    public init() {}

    static func map(_ status: PHAuthorizationStatus) -> PhotosAccess {
        switch status {
        case .authorized: return .granted
        case .limited: return .limited
        case .denied, .restricted: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    public func access() async -> PhotosAccess {
        Self.map(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    public func requestAccess() async -> PhotosAccess {
        let now = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard now == .notDetermined else { return Self.map(now) }
        // A command-line agent may never get the prompt; don't wait forever (the request itself can't be
        // cancelled, so it races a timer instead of living in a task group that would wait for it).
        let once = ResumeOnce()
        return await withCheckedContinuation { (cont: CheckedContinuation<PhotosAccess, Never>) in
            Task {
                let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
                if once.claim() { cont.resume(returning: Self.map(status)) }
            }
            Task {
                try? await Task.sleep(nanoseconds: 120 * 1_000_000_000)
                if once.claim() { cont.resume(returning: Self.map(PHPhotoLibrary.authorizationStatus(for: .readWrite))) }
            }
        }
    }

    public func screenshots(since date: Date, limit: Int) async throws -> [ScreenshotAsset] {
        let albums = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumScreenshots,
                                                             options: nil)
        guard let album = albums.firstObject else { return [] }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "creationDate >= %@", date as NSDate)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        options.fetchLimit = limit
        let assets = PHAsset.fetchAssets(in: album, options: options)
        var out: [ScreenshotAsset] = []
        assets.enumerateObjects { asset, _, _ in
            if let created = asset.creationDate {
                out.append(ScreenshotAsset(id: asset.localIdentifier, createdAt: created))
            }
        }
        return out
    }

    public func recognizeText(_ shot: ScreenshotAsset) async throws -> String {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [shot.id], options: nil).firstObject else {
            throw ScreenshotError("screenshot is gone from the library")
        }
        let data = try await imageData(asset)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(data: data, options: [:])
        try handler.perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }

    private func imageData(_ asset: PHAsset) async throws -> Data {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true      // the original may only be in iCloud
        options.deliveryMode = .highQualityFormat
        options.version = .current
        let once = ResumeOnce()
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, info in
                guard once.claim() else { return }
                if let data, !data.isEmpty {
                    cont.resume(returning: data)
                } else {
                    let err = info?[PHImageErrorKey] as? Error
                    cont.resume(throwing: err ?? ScreenshotError("no image data (still downloading from iCloud?)"))
                }
            }
        }
    }
}

/// Guards a continuation against a second callback.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if done { return false }
        done = true
        return true
    }
}
#endif

public struct ScreenshotError: Error, CustomStringConvertible, Sendable {
    public let description: String
    public init(_ d: String) { description = d }
}
