import AxolotlKit
@testable import AxolotlModules
import XCTest

final class AgendaTests: XCTestCase {
    func testSixWeeksAcrossDaylightSaving() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Paris"))
        calendar.firstWeekday = 2
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 30)))
        let grid = MonthGrid(date: date, calendar: calendar)
        XCTAssertEqual(grid.days.count, 42)
        XCTAssertEqual(calendar.component(.weekday, from: grid.days[0]), 2)
        XCTAssertEqual(Set(grid.days).count, 42)
        XCTAssertTrue(grid.days.allSatisfy { calendar.startOfDay(for: $0) == $0 })
        let event = AgendaItem(title: "", start: grid.month, end: date, allDay: true, color: .red, location: nil)
        XCTAssertTrue(event.occurs(on: grid.month, calendar: calendar))
        XCTAssertFalse(event.occurs(on: date, calendar: calendar))
    }

    func testAgendaPreferenceSurvivesUpgradeAndOptOut() throws {
        let data = Data(#"{"enabledCategories":["arcade","tools","tools"]}"#.utf8)
        var prefs = try JSONDecoder().decode(AxolotlPreferences.self, from: data)
        XCTAssertEqual(prefs.enabledCategories, [.arcade, .media, .today, .books, .tools])
        prefs.enabledCategories.removeAll { $0 == .today || $0 == .books }
        prefs.gesturesEnabled = false
        XCTAssertEqual(try JSONDecoder().decode(AxolotlPreferences.self, from: JSONEncoder().encode(prefs)), prefs)
    }

    private func event(_ start: TimeInterval, _ end: TimeInterval) -> AgendaItem {
        AgendaItem(title: "", start: Date(timeIntervalSince1970: start), end: Date(timeIntervalSince1970: end),
                   allDay: false, color: .blue, location: nil)
    }

    func testPlanningMergesConflictsAndIgnoresAvailableEvents() {
        let span = DateInterval(start: Date(timeIntervalSince1970: 0), duration: 14400)
        let first = event(1800, 3600)
        let overlap = event(3000, 7200)
        let adjacent = event(7200, 9000)
        var optional = event(9100, 12000)
        optional.busy = false
        XCTAssertTrue(first.conflicts(with: overlap))
        XCTAssertFalse(overlap.conflicts(with: adjacent))
        XCTAssertFalse(first.conflicts(with: first))
        let gaps = DayPlanner.freeTime(in: span, events: [optional, adjacent, overlap, first])
        XCTAssertEqual(gaps.map(\.duration), [1800, 5400])
        XCTAssertTrue(DayPlanner.freeTime(in: span, events: [event(-60, 17000)]).isEmpty)
    }

    func testLiveMeetingSwitchesAtPreviewBoundaryAndExpires() {
        let a = event(1000, 2500), b = event(2600, 3200)
        let list = [b, a]
        XCTAssertEqual(DayPlanner.upcoming(list, now: Date(timeIntervalSince1970: 1299))?.id, a.id)
        XCTAssertNil(DayPlanner.upcoming(list, now: Date(timeIntervalSince1970: 1300)))
        XCTAssertNil(DayPlanner.upcoming([event(50, 80)], now: Date(timeIntervalSince1970: 80)))
        XCTAssertNil(DayPlanner.previewInterval(for: event(0, 0)))
        XCTAssertNil(DayPlanner.upcoming(list, now: Date(timeIntervalSince1970: 99)))
        XCTAssertEqual(DayPlanner.upcoming(list, now: Date(timeIntervalSince1970: 100))?.id, a.id)
        XCTAssertEqual(DayPlanner.upcoming(list, now: Date(timeIntervalSince1970: 1700))?.id, b.id)
        XCTAssertNil(DayPlanner.upcoming(list, now: Date(timeIntervalSince1970: 3200)))
    }

    func testMeetingDestinations() {
        XCTAssertEqual(AgendaItem.meetingLink(in: "https://meet.google.com/abc-defg-hij")?.host, "meet.google.com")
        XCTAssertEqual(AgendaItem.meetingLink(in: "Join https://us02web.zoom.us/j/123")?.host, "us02web.zoom.us")
        XCTAssertNil(AgendaItem.meetingLink(in: "https://meet.google.com.example.org/test"))
        XCTAssertNil(AgendaItem.meetingLink(in: "http://meet.google.com/abc"))
        XCTAssertNil(AgendaItem.meetingLink(in: "https://notzoom.us/j/123"))
    }
}
