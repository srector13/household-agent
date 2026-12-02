import Foundation
import XCTest
@testable import MacAgentCore

// Screenshots (sensitive filter, checkpoint, posting) and missed calls (CallHistory rows, posting).

final class SensitiveTextTests: XCTestCase {
    func testFineTextPasses() {
        XCTAssertNil(SensitiveText.reason("Emma's recital is Friday at 6pm in the school gym"))
        XCTAssertNil(SensitiveText.reason("Order #12345678 is shipping to 123 Main St"), "shipping ≠ pin")
        XCTAssertNil(SensitiveText.reason("Code review moved to Tuesday, 2026 roadmap after"), "a year is not a code")
        XCTAssertNil(SensitiveText.reason("Spinach, eggs, milk and 2 loaves of bread"))
        XCTAssertNil(SensitiveText.reason("Call me at (785) 555-0000 about Saturday's party"))
    }

    func testDropsSecretsCodesAndBankScreens() {
        XCTAssertNotNil(SensitiveText.reason("9:41"), "too short")
        XCTAssertNotNil(SensitiveText.reason("Your verification code is 482913. Don't share it."))
        XCTAssertNotNil(SensitiveText.reason("G-123456 is your Google verification code."))
        XCTAssertNotNil(SensitiveText.reason("Messages\nYour code:\n482 913\nExpires in 10 minutes"))
        XCTAssertNotNil(SensitiveText.reason("Wi-Fi network: Home\nPassword: hunter22horse"))
        XCTAssertNotNil(SensitiveText.reason("Your PIN is 4821 — keep it safe"))
        XCTAssertNotNil(SensitiveText.reason("Checking ••1234\nAvailable balance $1,234.56"))
        XCTAssertNotNil(SensitiveText.reason("Visa account ending in 4242, statement due"))
        XCTAssertNotNil(SensitiveText.reason("Pay to card 4111 1111 1111 1111 exp 12/29"), "Luhn-valid card")
        XCTAssertNotNil(SensitiveText.reason("Direct deposit\nRouting: 021000021\nAcct: 12345678901"))
    }

    func testLuhnAndRuns() {
        XCTAssertTrue(SensitiveText.luhn("4111111111111111"))
        XCTAssertTrue(SensitiveText.luhn("378282246310005"))
        XCTAssertFalse(SensitiveText.luhn("4111111111111112"))
        XCTAssertNil(SensitiveText.reason("Tracking 4111 1111 1111 1112 arriving Monday"), "not Luhn-valid")
        XCTAssertEqual(SensitiveText.digitRuns("4111 1111-1111 1111 and 42"), ["4111111111111111", "42"])
        XCTAssertTrue(SensitiveText.abaChecksum("021000021"))
        XCTAssertFalse(SensitiveText.abaChecksum("021000022"))
    }

    func testPrepareTrimsAndCaps() {
        let p = ScreenshotText.prepare("  Soccer moved  \n\n  to Saturday 9am at Field 3 \n")
        XCTAssertEqual(p.text, "Soccer moved\nto Saturday 9am at Field 3")
        XCTAssertNil(p.dropped)
        let long = ScreenshotText.prepare(String(repeating: "Bake sale Friday. ", count: 400))
        XCTAssertEqual(long.text?.count, ScreenshotText.maxLength)
        let secret = ScreenshotText.prepare("Your one-time code is 123456")
        XCTAssertNil(secret.text)
        XCTAssertNotNil(secret.dropped)
    }
}

/// Photos stand-in: a fixed list of screenshots with their text.
actor FakeScreenshotSource: ScreenshotSource {
    var accessState: PhotosAccess
    var shots: [(ScreenshotAsset, String)]
    var ocrCalls = 0
    var requested = 0

    init(access: PhotosAccess = .granted, shots: [(ScreenshotAsset, String)] = []) {
        accessState = access
        self.shots = shots
    }

    func add(_ asset: ScreenshotAsset, _ text: String) { shots.append((asset, text)) }
    func access() async -> PhotosAccess { accessState }
    func requestAccess() async -> PhotosAccess { requested += 1; return accessState }
    func screenshots(since date: Date, limit: Int) async throws -> [ScreenshotAsset] {
        Array(shots.map(\.0).filter { $0.createdAt >= date }.sorted { $0.createdAt < $1.createdAt }.prefix(limit))
    }
    func recognizeText(_ asset: ScreenshotAsset) async throws -> String {
        ocrCalls += 1
        return shots.first { $0.0.id == asset.id }?.1 ?? ""
    }
}

final class ScreenshotSyncTests: XCTestCase {
    func makeAgent(_ server: StubBrainServer, source: FakeScreenshotSource, dir: URL) -> Agent {
        var cfg = AgentConfig(brainURL: server.baseURL.absoluteString, syncAllowlist: true)
        cfg.chatDBPath = dir.appendingPathComponent("missing-chat.db").path
        return Agent(config: cfg, client: BrainClient(baseURL: server.baseURL, token: "t"), store: FakeItemStore(),
                     stateURL: dir.appendingPathComponent("state.json"),
                     bufferURL: dir.appendingPathComponent("outbox.jsonl"),
                     syncedConfigURL: dir.appendingPathComponent("synced.json"),
                     screenshots: source, screenshotStateURL: dir.appendingPathComponent("shots.json"),
                     callHistoryURL: dir.appendingPathComponent("no-calls.storedata"),
                     callStateURL: dir.appendingPathComponent("calls.json"), voicemailCandidates: [])
    }

    func remote(screenshots: Bool, catchUp: Int = 0) -> RemoteAgentConfig {
        RemoteAgentConfig(settingsVersion: 1, allow: .init(handles: [], chatIds: []),
                          screenshots: .init(enabled: screenshots, catchUpDays: catchUp), calls: .init(enabled: false))
    }

    func posts(_ s: StubBrainServer) -> [[String: Any]] {
        s.requests.filter { $0.path == "/api/agent/screenshots" }.compactMap {
            try? JSONSerialization.jsonObject(with: $0.body) as? [String: Any]
        }
    }

    func testSendsNewScreenshotsAndDropsSensitiveOnes() async throws {
        let server = try StubBrainServer { _, _, _ in (200, #"{"ok": true}"#) }
        defer { server.stop() }
        let now = Date()
        let old = ScreenshotAsset(id: "old/L0/001", createdAt: now.addingTimeInterval(-2 * 86_400))
        let source = FakeScreenshotSource(shots: [(old, "Bake sale on Friday, bring cookies for 24 kids")])
        let dir = tempDir()
        let agent = makeAgent(server, source: source, dir: dir)

        let off = await agent.syncScreenshots(now: now)
        XCTAssertEqual(off, .disabled, "no switch from the brain yet")
        await agent.applyRemoteConfig(remote(screenshots: true))
        let first = await agent.syncScreenshots(now: now)
        XCTAssertEqual(first, .sent(sent: 0, dropped: 0), "first run starts now: no history")

        await source.add(ScreenshotAsset(id: "A/L0/001", createdAt: now.addingTimeInterval(60)),
                         "Emma's recital is Friday at 6pm in the school gym")
        await source.add(ScreenshotAsset(id: "B/L0/001", createdAt: now.addingTimeInterval(61)),
                         "Your verification code is 482913")
        let r = await agent.syncScreenshots(now: now.addingTimeInterval(120))
        XCTAssertEqual(r, .sent(sent: 1, dropped: 1))
        let body = try XCTUnwrap(posts(server).last)
        let items = try XCTUnwrap(body["items"] as? [[String: Any]])
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0]["asset_id"] as? String, "A/L0/001")
        XCTAssertEqual(items[0]["text"] as? String, "Emma's recital is Friday at 6pm in the school gym")
        XCTAssertNotNil(items[0]["taken_at"] as? String)
        XCTAssertFalse(String(decoding: server.requests.last!.body, as: UTF8.self).contains("482913"))

        let again = await agent.syncScreenshots(now: now.addingTimeInterval(240))
        XCTAssertEqual(again, .sent(sent: 0, dropped: 0), "checkpoint: nothing twice")
        XCTAssertEqual(posts(server).count, 1)

        // raising "catch up" goes back once: the 2-day-old one is sent now
        await agent.applyRemoteConfig(remote(screenshots: true, catchUp: 3))
        let caught = await agent.syncScreenshots(now: now.addingTimeInterval(300))
        XCTAssertEqual(caught, .sent(sent: 2, dropped: 1), "old + recital again (brain ignores the duplicate)")
        let hb = await agent.makeHeartbeat()
        XCTAssertEqual(hb.photos, "granted")
    }

    func testNoAccessAndOlderBrain() async throws {
        let server = try StubBrainServer { _, _, _ in (404, #"{"detail":"Not Found"}"#) }
        defer { server.stop() }
        let source = FakeScreenshotSource(access: .notDetermined)
        let agent = makeAgent(server, source: source, dir: tempDir())
        await agent.applyRemoteConfig(remote(screenshots: true))
        let asked = await agent.requestPhotosAccessIfNeeded()
        XCTAssertEqual(asked, .notDetermined)
        let r = await agent.syncScreenshots()
        XCTAssertEqual(r, .skipped("no Photos access (not_determined)"))
        let hb = await agent.makeHeartbeat()
        XCTAssertEqual(hb.photos, "not_determined")

        let granted = FakeScreenshotSource(shots: [])
        let agent2 = makeAgent(server, source: granted, dir: tempDir())
        await agent2.applyRemoteConfig(remote(screenshots: true))
        let start = Date()
        _ = await agent2.syncScreenshots(now: start)
        await granted.add(ScreenshotAsset(id: "C", createdAt: start.addingTimeInterval(5)),
                          "Pick up the dry cleaning on Thursday after work")
        let r2 = await agent2.syncScreenshots(now: start.addingTimeInterval(10))
        XCTAssertEqual(r2, .disabled, "404 → off until restart")
    }

    func testCheckpointLogic() {
        let t = Date(timeIntervalSince1970: 1_000_000)
        let a = ScreenshotAsset(id: "a", createdAt: t)
        let b = ScreenshotAsset(id: "b", createdAt: t)
        let c = ScreenshotAsset(id: "c", createdAt: t.addingTimeInterval(1))
        var cp = ScreenshotCheckpoint(lastDate: t.timeIntervalSince1970, idsAtLastDate: ["a"])
        XCTAssertEqual(cp.unsent([a, b, c]).map(\.id), ["b", "c"])
        cp = cp.advanced(by: [b])
        XCTAssertEqual(cp.idsAtLastDate, ["a", "b"])
        cp = cp.advanced(by: [c])
        XCTAssertEqual(cp.idsAtLastDate, ["c"])
        XCTAssertEqual(cp.unsent([a, b, c]), [])
        let start = ScreenshotCheckpoint.start(now: t, catchUpDays: 9)
        XCTAssertEqual(start.catchUpDays, 7, "capped at a week")
    }
}

final class CallHistoryTests: XCTestCase {
    /// A CallHistory.storedata look-alike.
    func makeCallDB(_ dir: URL, columns: String = "Z_PK INTEGER PRIMARY KEY, ZADDRESS, ZDATE REAL, ZDURATION REAL, ZANSWERED INTEGER, ZORIGINATED INTEGER, ZCALLTYPE INTEGER, ZNAME VARCHAR, ZUNIQUE_ID VARCHAR") throws -> (URL, SQLiteDatabase) {
        let url = dir.appendingPathComponent("CallHistory.storedata")
        let db = try SQLiteDatabase(path: url.path, readOnly: false)
        try db.execute("CREATE TABLE ZCALLRECORD (\(columns))")
        return (url, db)
    }

    func addCall(_ db: SQLiteDatabase, pk: Int, address: String, date: Double, answered: Int = 0, originated: Int = 0,
                 duration: Double = 0, name: String? = nil, unique: String? = nil) throws {
        let n = name.map { "'\($0.replacingOccurrences(of: "'", with: "''"))'" } ?? "NULL"
        let u = unique.map { "'\($0)'" } ?? "NULL"
        try db.execute("""
            INSERT INTO ZCALLRECORD (Z_PK, ZADDRESS, ZDATE, ZDURATION, ZANSWERED, ZORIGINATED, ZCALLTYPE, ZNAME, ZUNIQUE_ID)
            VALUES (\(pk), '\(address)', \(date), \(duration), \(answered), \(originated), 1, \(n), \(u))
            """)
    }

    func testMapperUsesCoreDataEpoch() {
        let utc = TimeZone(identifier: "UTC")!
        let row = CallRecordRow(pk: 7, uniqueId: "U-1", address: "(555) 201-3000", date: 786_000_000, duration: 0,
                                answered: 0, originated: 0, callType: 1, name: "  ")
        let e = CallRecordMapper.entry(row, timeZone: utc)
        XCTAssertEqual(e, CallReportEntry(id: "U-1", handle: "+15552013000", name: nil, at: "2025-11-28T05:20:00Z",
                                          answered: false, outgoing: false, duration: 0))
        XCTAssertNil(CallRecordMapper.entry(CallRecordRow(pk: 1, address: nil, date: 1)), "no number")
        XCTAssertEqual(CallRecordMapper.entry(CallRecordRow(pk: 9, address: "+15550001111", date: 5, originated: 1),
                                              timeZone: utc)?.id, "pk-9")
        let named = CallRecordMapper.withContacts([e!], cards: [ContactCard(name: "Dr. Lee's office", phones: ["555-201-3000"])])
        XCTAssertEqual(named.first?.name, "Dr. Lee's office")
        XCTAssertEqual(named.first?.inContacts, true)
    }

    func testWireShape() throws {
        let e = CallReportEntry(id: "U-1", handle: "+15552013000", at: "2025-11-28T05:20:00Z", answered: false,
                                outgoing: false, duration: 0)
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: Wire.encoder().encode(e)) as? [String: Any])
        XCTAssertEqual(Set(obj.keys), ["id", "handle", "name", "in_contacts", "at", "answered", "outgoing", "duration"])
        XCTAssertTrue(obj["name"] is NSNull)
        let cfg = try Wire.decoder().decode(RemoteAgentConfig.self, from: Data("""
            {"settings_version": 3, "allow": {"handles": [], "chat_ids": []}, "allow_self_notes": false,
             "screenshots": {"enabled": true, "catch_up_days": 2}, "calls": {"enabled": true, "voicemail": false}}
            """.utf8))
        XCTAssertEqual(cfg.screenshots, .init(enabled: true, catchUpDays: 2))
        XCTAssertEqual(cfg.calls, .init(enabled: true, voicemail: false))
        let older = try Wire.decoder().decode(RemoteAgentConfig.self, from: Data(#"{"settings_version": 1, "allow": {}}"#.utf8))
        XCTAssertNil(older.screenshots)
        XCTAssertNil(older.calls)
    }

    func testReaderAndSchemaChecks() throws {
        let dir = tempDir()
        let (url, db) = try makeCallDB(dir)
        try addCall(db, pk: 1, address: "+15552013000", date: 786_000_000.75, name: "Dr. Lee's office", unique: "U-1")
        try addCall(db, pk: 2, address: "+15552013000", date: 786_000_100, answered: 1, duration: 63.5, unique: "U-2")
        let reader = try CallHistoryDatabase(path: url.path)
        XCTAssertEqual(try reader.newestDate(), 786_000_100)
        let rows = try reader.rows(since: 786_000_000)
        XCTAssertEqual(rows.map(\.uniqueId), ["U-1", "U-2"])
        XCTAssertEqual(rows[0].date, 786_000_000, "REAL arrives as whole seconds")
        XCTAssertEqual(rows[0].name, "Dr. Lee's office")
        XCTAssertEqual(rows[1].answered, 1)
        XCTAssertEqual(rows[1].duration, 63)

        // optional columns missing → NULL; required missing → a clear error
        let dir2 = tempDir()
        let (url2, db2) = try makeCallDB(dir2, columns: "Z_PK INTEGER PRIMARY KEY, ZADDRESS, ZDATE REAL, ZANSWERED INTEGER, ZORIGINATED INTEGER")
        try db2.execute("INSERT INTO ZCALLRECORD VALUES (1, '+15550001111', 786000000, 0, 0)")
        let lean = try CallHistoryDatabase(path: url2.path).rows(since: 0)
        XCTAssertEqual(lean.first?.uniqueId, nil)
        XCTAssertEqual(lean.first?.name, nil)
        let dir3 = tempDir()
        let (url3, _) = try makeCallDB(dir3, columns: "Z_PK INTEGER PRIMARY KEY, ZADDRESS, ZDATE REAL")
        XCTAssertThrowsError(try CallHistoryDatabase(path: url3.path))
        XCTAssertThrowsError(try CallHistoryDatabase(path: dir3.appendingPathComponent("nope.storedata").path))
    }

    func testVoicemailStore() throws {
        XCTAssertNil(VoicemailStore.read(since: .distantPast, candidates: [tempDir().appendingPathComponent("voicemail.db")]))
        let dir = tempDir()
        let url = dir.appendingPathComponent("voicemail.db")
        let db = try SQLiteDatabase(path: url.path, readOnly: false)
        try db.execute("CREATE TABLE voicemail (ROWID INTEGER PRIMARY KEY, sender TEXT, date INTEGER, transcription TEXT)")
        try db.execute("INSERT INTO voicemail VALUES (4, '5552013000', 1764307300, 'Calling to confirm Tuesday.')")
        let got = try XCTUnwrap(VoicemailStore.read(since: Date(timeIntervalSince1970: 1764307200), candidates: [url],
                                                    timeZone: TimeZone(identifier: "UTC")!))
        XCTAssertEqual(got, [VoicemailEntry(id: "vm-4", handle: "+15552013000", at: "2025-11-28T05:21:40Z",
                                            transcript: "Calling to confirm Tuesday.")])
    }

    func makeAgent(_ server: StubBrainServer, dir: URL, callDB: URL, contacts: ContactsSource) -> Agent {
        var cfg = AgentConfig(brainURL: server.baseURL.absoluteString, syncAllowlist: true)
        cfg.chatDBPath = dir.appendingPathComponent("missing-chat.db").path
        return Agent(config: cfg, client: BrainClient(baseURL: server.baseURL, token: "t"), store: FakeItemStore(),
                     stateURL: dir.appendingPathComponent("state.json"),
                     bufferURL: dir.appendingPathComponent("outbox.jsonl"),
                     syncedConfigURL: dir.appendingPathComponent("synced.json"), contacts: contacts,
                     callHistoryURL: callDB, callStateURL: dir.appendingPathComponent("calls.json"),
                     voicemailCandidates: [])
    }

    func testAgentSendsOnlyNewCalls() async throws {
        let server = try StubBrainServer { _, _, _ in (200, #"{"ok": true, "stored": 1}"#) }
        defer { server.stop() }
        let dir = tempDir()
        let (url, db) = try makeCallDB(dir)
        try addCall(db, pk: 1, address: "+15550009999", date: 786_000_000, unique: "OLD")
        let contacts = FakeContactsSource(cards: [ContactCard(name: "Dr. Lee's office", phones: ["+1 555 201 3000"])])
        let agent = makeAgent(server, dir: dir, callDB: url, contacts: contacts)
        let off = await agent.syncCalls()
        XCTAssertEqual(off, .disabled)
        await agent.applyRemoteConfig(RemoteAgentConfig(settingsVersion: 1, allow: .init(handles: [], chatIds: []),
                                                        calls: .init(enabled: true, voicemail: true)))
        let first = await agent.syncCalls()
        XCTAssertEqual(first, .sent(calls: 0, voicemails: 0), "first run: no history")
        try addCall(db, pk: 2, address: "(555) 201-3000", date: 786_000_500, unique: "NEW-1")
        try addCall(db, pk: 3, address: "+15550001111", date: 786_000_500, originated: 1, duration: 30, unique: "NEW-2")
        let r = await agent.syncCalls()
        XCTAssertEqual(r, .sent(calls: 2, voicemails: 0))
        let posts = server.requests.filter { $0.path == "/api/agent/calls" }
        XCTAssertEqual(posts.count, 1)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: posts[0].body) as? [String: Any])
        let calls = try XCTUnwrap(body["calls"] as? [[String: Any]])
        XCTAssertEqual(calls.map { $0["id"] as? String }, ["NEW-1", "NEW-2"])
        XCTAssertEqual(calls[0]["handle"] as? String, "+15552013000")
        XCTAssertEqual(calls[0]["name"] as? String, "Dr. Lee's office")
        XCTAssertEqual(calls[0]["in_contacts"] as? Bool, true)
        XCTAssertEqual(calls[1]["outgoing"] as? Bool, true)
        XCTAssertEqual((body["voicemails"] as? [Any])?.count, 0)
        let again = await agent.syncCalls()
        XCTAssertEqual(again, .sent(calls: 0, voicemails: 0))
        XCTAssertEqual(server.requests.filter { $0.path == "/api/agent/calls" }.count, 1)
        let hb = await agent.makeHeartbeat()
        XCTAssertEqual(hb.callsOk, true)
    }

    func testUnreadableHistoryReportsNotOK() async throws {
        let server = try StubBrainServer { _, _, _ in (200, "{}") }
        defer { server.stop() }
        let dir = tempDir()
        let agent = makeAgent(server, dir: dir, callDB: dir.appendingPathComponent("missing.storedata"),
                              contacts: FakeContactsSource())
        await agent.applyRemoteConfig(RemoteAgentConfig(settingsVersion: 1, allow: .init(handles: [], chatIds: []),
                                                        calls: .init(enabled: true)))
        let r = await agent.syncCalls()
        XCTAssertEqual(r, .skipped("call history not readable"))
        let hb = await agent.makeHeartbeat()
        XCTAssertEqual(hb.callsOk, false)
        XCTAssertNil(hb.photos)
    }
}
