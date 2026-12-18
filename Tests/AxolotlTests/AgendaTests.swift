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
        XCTAssertEqual(prefs.enabledCategories, [.arcade, .media, .today, .tools])
        prefs.enabledCategories.removeAll { $0 == .today }
        prefs.gesturesEnabled = false
        XCTAssertEqual(try JSONDecoder().decode(AxolotlPreferences.self, from: JSONEncoder().encode(prefs)), prefs)
    }
}
