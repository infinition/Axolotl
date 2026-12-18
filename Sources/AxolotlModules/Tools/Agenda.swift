import Foundation
import EventKit
import SwiftUI

public struct MonthGrid {
    public let days: [Date]
    public let weekdays: [String]
    public let month: Date
    public let end: Date

    public init(date: Date, calendar: Calendar) {
        let start = calendar.dateInterval(of: .month, for: date)?.start ?? date
        let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        month = start
        days = (0..<42).compactMap { calendar.date(byAdding: .day, value: $0 - offset, to: start) }
        end = calendar.date(byAdding: .day, value: 42 - offset, to: start) ?? start
        weekdays = (0..<7).map { calendar.veryShortStandaloneWeekdaySymbols[($0 + calendar.firstWeekday - 1) % 7] }
    }
}

public struct AgendaItem: Identifiable {
    public let id = UUID()
    public let title: String
    public let start: Date
    public let end: Date
    public let allDay: Bool
    public let color: Color
    public let location: String?

    public func occurs(on date: Date, calendar: Calendar) -> Bool {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return false }
        return start < day.end && (end > day.start || start == day.start)
    }
}

public actor AgendaReader {
    private let store = EKEventStore()
    public init() {}

    public func authorize() async -> Bool {
        (try? await store.requestFullAccessToEvents()) == true
    }

    public func events(grid: MonthGrid) -> [AgendaItem] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              let start = grid.days.first else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: grid.end, calendars: nil)
        return store.events(matching: predicate).compactMap { event in
            guard event.status != .canceled, let start = event.startDate, let end = event.endDate else { return nil }
            return AgendaItem(title: event.title ?? "", start: start, end: end, allDay: event.isAllDay,
                              color: Color(cgColor: event.calendar.cgColor), location: event.location)
        }.sorted { $0.start < $1.start }
    }
}
