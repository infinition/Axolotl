import AxolotlModules
import AxolotlCore
import AxolotlKit
import XCTest

final class ToolsTests: XCTestCase {
    func testCustomAccentKeepsDarkButtonsReadable() {
        let dark = AccentColor(rgb: 0x002040)
        XCTAssertTrue(dark.needsLightText)
        XCTAssertEqual(AccentColor(dark.color()), dark)
        XCTAssertFalse(AccentColor(rgb: 0xFFFF00).needsLightText)
    }

    func testOpeningMessagesClearsOnlyItsBadgeUntilNewActivity() {
        var tracker = BadgeTracker()
        let badges = ["Messages": "4", "Mail": "1"]
        XCTAssertEqual(tracker.visible(badges, active: nil), badges)
        tracker.acknowledge("Messages")
        XCTAssertEqual(tracker.visible(badges, active: nil), ["Mail": "1"])
        XCTAssertTrue(tracker.visible(["Messages": "2"], active: nil).isEmpty)
        XCTAssertEqual(tracker.visible(["Messages": "3"], active: nil), ["Messages": "3"])
        XCTAssertTrue(tracker.visible(["Messages": "5"], active: "Messages").isEmpty)
        XCTAssertTrue(tracker.visible([:], active: nil).isEmpty)
        XCTAssertEqual(tracker.visible(["Messages": "1"], active: nil), ["Messages": "1"])
    }

    func testContextPinsPrecedeGlobalFavoritesWithoutDuplicatesOrStaleEntries() {
        let names = ["A", "B", "C", "D"]
        let result = ShortcutsStore.prioritize(names, pinned: ["D", "C", "X"], favorites: ["B", "C"])
        XCTAssertEqual(result, ["D", "C", "B", "A"])
        XCTAssertEqual(ShortcutsStore.prioritize(names, pinned: [], favorites: ["B"]), ["B", "A", "C", "D"])
    }

    func testReadsNewestValidQuotaAndIgnoresText() throws {
        let data = Data("""
        {"type":"event_msg","timestamp":"2026-03-05T05:10:08.345Z","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":12,"window_minutes":300,"resets_at":1772701600},"secondary":{"used_percent":97.5}}}}
        {"type":"response_item","timestamp":"2026-03-05T05:10:09.345Z","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":96}}}}
        {"type":"event_msg","timestamp":"broken","payload":
        """.utf8)
        let result = try XCTUnwrap(UsageReport.parse(data))
        XCTAssertEqual(result.windows.map(\.remaining), [88, 2.5])
        XCTAssertEqual(result.windows[0].windowMinutes, 300)
    }

    func testOnlyRecognizedAgentEventsCanProduceResumeCommands() throws {
        let id = UUID().uuidString
        let session = try XCTUnwrap(AgentSession(client: "codex", id: id, event: "PermissionRequest"))
        XCTAssertEqual(session.state, .waiting)
        XCTAssertEqual(session.resume, "codex resume \(id.lowercased())")
        XCTAssertNil(AgentSession(client: "codex", id: "invalid", event: "Stop"))
        XCTAssertEqual(AgentSession(client: "cursor", id: id, event: "Stop")?.state, .done)
        XCTAssertNil(AgentSession(client: "unknown", id: id, event: "Stop"))
    }

    func testColorRangeAndContrast() {
        let white = SampledColor(red: 1.1, green: 1, blue: 1)
        let black = SampledColor(red: 0, green: -0.1, blue: 0)
        XCTAssertEqual(white.hexString, "#FFFFFF")
        XCTAssertEqual(black.hexString, "#000000")
        XCTAssertEqual(white.contrast(with: black), 21, accuracy: 0.001)
    }
}
