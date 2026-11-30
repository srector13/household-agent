import XCTest
@testable import MacAgentCore

/// Repeating reminders: the "repeat" rule on creates and updates.
final class RepeatTests: XCTestCase {
    func decode(_ json: String) throws -> AgentCommand {
        try Wire.decoder().decode(AgentCommand.self, from: Data(json.utf8))
    }

    func testDecodeRepeatOnCreate() throws {
        let cmd = try decode("""
        {"command_id":"c","op":"create_reminder","payload":{"title":"Water the plants","due":"2026-12-01",
          "due_time":"09:00","repeat":{"freq":"weekly","interval":2}}}
        """)
        guard case .createReminder(let p) = cmd.payload else { return XCTFail("\(cmd.payload)") }
        XCTAssertEqual(p.repeat, RepeatRule(freq: "weekly", interval: 2))
        let plain = try decode("""
        {"command_id":"c","op":"create_reminder","payload":{"title":"Milk","repeat":null}}
        """)
        guard case .createReminder(let q) = plain.payload else { return XCTFail() }
        XCTAssertNil(q.repeat)
    }

    func testDecodeRepeatPatch() throws {
        func changes(_ json: String) throws -> ItemChanges {
            let cmd = try decode("""
            {"command_id":"u","op":"update_item","payload":{"apple_item_id":"x","kind":"reminder","changes":\(json)}}
            """)
            guard case .updateItem(let p) = cmd.payload else { throw ItemStoreError("not an update") }
            return p.changes
        }
        XCTAssertEqual(try changes(#"{"repeat":{"freq":"monthly","interval":3}}"#).repeatRule,
                       .set(RepeatRule(freq: "monthly", interval: 3)))
        XCTAssertEqual(try changes(#"{"repeat":null}"#).repeatRule, .clear)
        XCTAssertEqual(try changes(#"{"title":"x"}"#).repeatRule, .keep)
    }

    func testExecutorAppliesRepeat() async {
        let store = FakeItemStore()
        let ex = CommandExecutor(store: store)
        let created = await ex.execute(AgentCommand(commandId: "c", eventId: "imessage:1", op: "create_reminder",
            payload: .createReminder(ReminderPayload(title: "Water the plants", due: "2026-12-01", notes: "[ha:imessage:1]",
                                                     tag: "[ha:imessage:1]", repeat: RepeatRule(freq: "weekly")))))
        let id = created.appleItemId!
        var item = await store.items[id]!
        XCTAssertEqual(item.repeatRule, RepeatRule(freq: "weekly", interval: 1))
        let update = AgentCommand(commandId: "u", eventId: "imessage:2", op: "update_item", payload: .updateItem(
            UpdatePayload(appleItemId: id, tag: nil, kind: .reminder, changes: ItemChanges(repeatRule: .clear))))
        let r = await ex.execute(update)
        XCTAssertEqual(r, .done(id))
        item = await store.items[id]!
        XCTAssertNil(item.repeatRule)
    }
}
