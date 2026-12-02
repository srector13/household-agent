import Foundation

// Missed calls → the brain (which decides whether a "Call back …" reminder is worth making).
//
//   ~/Library/Application Support/CallHistoryDB/CallHistory.storedata   (Core Data SQLite, read-only;
//   synced from the iPhone through iCloud; needs Full Disk Access like chat.db)
//   POST /api/agent/calls ← {"calls": [CallReportEntry], "voicemails": [VoicemailEntry]}
//
// Only new rows since the last post are sent. Nothing is sent when the brain has calls switched off.

/// One row of ZCALLRECORD as read from SQLite (nil = column missing or NULL).
public struct CallRecordRow: Equatable, Sendable {
    public var pk: Int64
    public var uniqueId: String?
    public var address: String?
    public var date: Double?        // Core Data: seconds since 2001-01-01
    public var duration: Double?
    public var answered: Int64?
    public var originated: Int64?
    public var callType: Int64?
    public var name: String?

    public init(pk: Int64, uniqueId: String? = nil, address: String? = nil, date: Double? = nil,
                duration: Double? = nil, answered: Int64? = nil, originated: Int64? = nil,
                callType: Int64? = nil, name: String? = nil) {
        self.pk = pk
        self.uniqueId = uniqueId
        self.address = address
        self.date = date
        self.duration = duration
        self.answered = answered
        self.originated = originated
        self.callType = callType
        self.name = name
    }
}

/// One entry of POST /api/agent/calls `calls`. Optional fields are explicit nulls.
public struct CallReportEntry: Codable, Equatable, Sendable {
    public var id: String
    public var handle: String
    public var name: String?
    public var inContacts: Bool
    public var at: String
    public var answered: Bool
    public var outgoing: Bool
    public var duration: Double

    public init(id: String, handle: String, name: String? = nil, inContacts: Bool = false, at: String,
                answered: Bool, outgoing: Bool, duration: Double) {
        self.id = id
        self.handle = handle
        self.name = name
        self.inContacts = inContacts
        self.at = at
        self.answered = answered
        self.outgoing = outgoing
        self.duration = duration
    }

    enum CodingKeys: String, CodingKey { case id, handle, name, inContacts, at, answered, outgoing, duration }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(handle, forKey: .handle)
        try c.encode(name, forKey: .name)
        try c.encode(inContacts, forKey: .inContacts)
        try c.encode(at, forKey: .at)
        try c.encode(answered, forKey: .answered)
        try c.encode(outgoing, forKey: .outgoing)
        try c.encode(duration, forKey: .duration)
    }
}

/// One entry of POST /api/agent/calls `voicemails`.
public struct VoicemailEntry: Codable, Equatable, Sendable {
    public var id: String
    public var handle: String
    public var at: String
    public var transcript: String?

    public init(id: String, handle: String, at: String, transcript: String? = nil) {
        self.id = id
        self.handle = handle
        self.at = at
        self.transcript = transcript
    }

    enum CodingKeys: String, CodingKey { case id, handle, at, transcript }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(handle, forKey: .handle)
        try c.encode(at, forKey: .at)
        try c.encode(transcript, forKey: .transcript)
    }
}

struct CallBatch: Encodable, Sendable {
    var calls: [CallReportEntry]
    var voicemails: [VoicemailEntry]
}

public struct CallPostAck: Codable, Equatable, Sendable {
    public var ok: Bool?
    public var stored: Int?
    public var completed: Int?
    public var reminded: Int?
    public var disabled: Bool?
}

/// Pure mapping from ZCALLRECORD rows to what the brain gets.
public enum CallRecordMapper {
    /// nil = not a usable call (no number, no date).
    public static func entry(_ row: CallRecordRow, timeZone: TimeZone = .current) -> CallReportEntry? {
        let handle = HandleNormalizer.normalize(row.address)
        guard !handle.isEmpty, let seconds = row.date else { return nil }
        let at = Date(timeIntervalSinceReferenceDate: seconds)   // Core Data epoch: 2001-01-01
        let name = row.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = (row.uniqueId?.isEmpty == false ? row.uniqueId! : "pk-\(row.pk)")
        return CallReportEntry(id: id, handle: handle, name: (name?.isEmpty ?? true) ? nil : name,
                               at: AppleDate.iso8601(at, timeZone: timeZone),
                               answered: (row.answered ?? 0) != 0, outgoing: (row.originated ?? 0) != 0,
                               duration: max(0, row.duration ?? 0))
    }

    /// Fills `name` / `inContacts` from the matching contact cards (Contacts wins over the call log's name).
    public static func withContacts(_ entries: [CallReportEntry], cards: [ContactCard]) -> [CallReportEntry] {
        entries.map { e in
            var e = e
            if let card = cards.first(where: { AvatarMatcher.matches($0, handle: e.handle) }) {
                e.inContacts = true
                if let n = card.name?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty { e.name = n }
            }
            return e
        }
    }
}

/// Where we are in the call log (calls_state.json): the newest ZDATE sent, and the ids sent at that second.
public struct CallCheckpoint: Codable, Equatable, Sendable {
    public var lastDate: Double
    public var idsAtLastDate: [String]

    public init(lastDate: Double, idsAtLastDate: [String] = []) {
        self.lastDate = lastDate
        self.idsAtLastDate = idsAtLastDate
    }

    enum CodingKeys: String, CodingKey { case lastDate = "last_date", idsAtLastDate = "ids_at_last_date" }

    public static func load(from url: URL) -> CallCheckpoint? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CallCheckpoint.self, from: data)
    }

    public func save(to url: URL) throws {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        try writeAtomically(try enc.encode(self), to: url)
    }

    /// Rows not sent yet (rows at the same second as the checkpoint are told apart by id).
    public func unsent(_ rows: [CallRecordRow]) -> [CallRecordRow] {
        rows.filter { r in
            guard let d = r.date else { return false }
            let id = r.uniqueId ?? "pk-\(r.pk)"
            return d > lastDate || (d == lastDate && !idsAtLastDate.contains(id))
        }
    }

    /// The checkpoint after sending `rows`.
    public func advanced(by rows: [CallRecordRow]) -> CallCheckpoint {
        guard let newest = rows.compactMap(\.date).max(), newest >= lastDate else { return self }
        let ids = rows.filter { $0.date == newest }.map { $0.uniqueId ?? "pk-\($0.pk)" }
        return CallCheckpoint(lastDate: newest, idsAtLastDate: newest == lastDate ? Array(Set(idsAtLastDate + ids)).sorted() : ids.sorted())
    }
}

public enum CallHistoryError: Error, CustomStringConvertible {
    case schema(String)
    public var description: String {
        switch self { case .schema(let s): return "call history schema: \(s)" }
    }
}

/// Read-only access to CallHistory.storedata. Columns are looked up first, so a missing optional column
/// is NULL and a missing required one is a clear error (logged once by the agent).
public final class CallHistoryDatabase {
    public static var defaultURL: URL {
        AgentPaths.home.appendingPathComponent("Library/Application Support/CallHistoryDB/CallHistory.storedata")
    }

    static let required = ["ZADDRESS", "ZDATE", "ZANSWERED", "ZORIGINATED"]
    static let optional = ["ZUNIQUE_ID", "ZDURATION", "ZCALLTYPE", "ZNAME"]

    private let db: SQLiteDatabase
    private let columns: Set<String>

    public init(path: String) throws {
        db = try SQLiteDatabase(path: path, readOnly: true)
        let info = try db.query("PRAGMA table_info(ZCALLRECORD)")
        columns = Set(info.compactMap { $0.count > 1 ? $0[1].string?.uppercased() : nil })
        if columns.isEmpty { throw CallHistoryError.schema("no ZCALLRECORD table") }
        let missing = Self.required.filter { !columns.contains($0) }
        if !missing.isEmpty { throw CallHistoryError.schema("missing \(missing.joined(separator: ", "))") }
    }

    private func col(_ name: String) -> String { columns.contains(name) ? name : "NULL" }

    /// Newest call date (Core Data seconds), or nil when the log is empty.
    public func newestDate() throws -> Double? {
        guard let v = try db.query("SELECT MAX(ZDATE) FROM ZCALLRECORD").first?.first else { return nil }
        return v.double
    }

    /// Rows with ZDATE ≥ `since` (oldest first), at most `limit`.
    public func rows(since: Double, limit: Int = 500) throws -> [CallRecordRow] {
        let sql = """
        SELECT Z_PK, \(col("ZUNIQUE_ID")), ZADDRESS, ZDATE, \(col("ZDURATION")), ZANSWERED, ZORIGINATED,
               \(col("ZCALLTYPE")), \(col("ZNAME"))
        FROM ZCALLRECORD WHERE ZDATE >= ? ORDER BY ZDATE ASC, Z_PK ASC LIMIT ?
        """
        return try db.query(sql, [.int(Int64(since.rounded(.down))), .int(Int64(limit))]).map { r in
            CallRecordRow(pk: r[0].int ?? 0, uniqueId: r[1].string, address: Self.text(r[2]), date: r[3].double,
                          duration: r[4].double, answered: r[5].int, originated: r[6].int, callType: r[7].int,
                          name: Self.text(r[8]))
        }
    }

    /// ZADDRESS is TEXT on most systems but a BLOB of UTF-8 on some.
    static func text(_ v: SQLiteDatabase.Value) -> String? {
        switch v {
        case .text(let s): return s
        case .blob(let d): return String(data: d, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
        case .int(let i): return String(i)
        case .null: return nil
        }
    }
}

/// Voicemail on the Mac, if it's readable at all. Only well-known places are tried; when none is
/// there the agent logs "no voicemail store" once and sends none.
public enum VoicemailStore {
    public static var candidates: [URL] {
        [AgentPaths.home.appendingPathComponent("Library/Voicemail/voicemail.db")]
    }

    /// Voicemails newer than `since` (Unix seconds) from the first readable candidate; nil = no store.
    public static func read(since: Date, candidates: [URL] = VoicemailStore.candidates,
                            timeZone: TimeZone = .current) -> [VoicemailEntry]? {
        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            guard let db = try? SQLiteDatabase(path: url.path, readOnly: true),
                  let info = try? db.query("PRAGMA table_info(voicemail)") else { continue }
            let cols = Set(info.compactMap { $0.count > 1 ? $0[1].string?.lowercased() : nil })
            guard cols.contains("sender"), cols.contains("date") else { continue }
            let transcript = ["transcription", "transcript"].first { cols.contains($0) }
            let sql = "SELECT ROWID, sender, date, \(transcript ?? "NULL") FROM voicemail WHERE date > ? ORDER BY date"
            guard let rows = try? db.query(sql, [.int(Int64(since.timeIntervalSince1970))]) else { continue }
            return rows.compactMap { r in
                let handle = HandleNormalizer.normalize(r[1].string)
                guard !handle.isEmpty, let t = r[2].double else { return nil }
                return VoicemailEntry(id: "vm-\(r[0].int ?? 0)", handle: handle,
                                      at: AppleDate.iso8601(Date(timeIntervalSince1970: t), timeZone: timeZone),
                                      transcript: r[3].string.flatMap { $0.isEmpty ? nil : String($0.prefix(4000)) })
            }
        }
        return nil
    }
}
