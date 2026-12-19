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
    public var meeting: URL?
    public var busy = true

    public func conflicts(with other: AgendaItem) -> Bool {
        id != other.id && !allDay && !other.allDay && busy && other.busy
            && start < other.end && end > other.start
    }

    public static func meetingLink(in text: String) -> URL? {
        let range = NSRange(text.startIndex..., in: text)
        let allowed = ["meet.google.com", "zoom.us", "zoom.com", "teams.microsoft.com", "teams.live.com",
                       "teams.cloud.microsoft", "webex.com", "whereby.com", "facetime.apple.com"]
        for match in detector?.matches(in: text, range: range) ?? [] {
            guard let url = match.url, url.scheme == "https", url.user == nil, url.password == nil,
                  let host = url.host?.lowercased(), url.path.count > 1,
                  allowed.contains(where: { host == $0 || host.hasSuffix("." + $0) }) else { continue }
            return url
        }
        return nil
    }

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)


    public func occurs(on date: Date, calendar: Calendar) -> Bool {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return false }
        return start < day.end && (end > day.start || start == day.start)
    }
}

public enum DayPlanner {
    public static func freeTime(in span: DateInterval, events: [AgendaItem], minimum: TimeInterval = 1800) -> [DateInterval] {
        var time = span.start
        var gaps = [DateInterval]()
        for event in events.sorted(by: { $0.start < $1.start }) where event.busy && !event.allDay {
            guard event.start < span.end, event.end > time else { continue }
            if event.start.timeIntervalSince(time) >= minimum {
                gaps.append(DateInterval(start: time, end: event.start))
            }
            time = max(time, event.end)
        }
        if span.end.timeIntervalSince(time) >= minimum { gaps.append(DateInterval(start: time, end: span.end)) }
        return gaps
    }

    public static func previewInterval(for event: AgendaItem) -> DateInterval? {
        guard !event.allDay, event.end > event.start else { return nil }
        return DateInterval(start: event.start.addingTimeInterval(-900),
                            end: min(event.end, event.start.addingTimeInterval(300)))
    }

    public static func upcoming(_ items: [AgendaItem], now: Date) -> AgendaItem? {
        let timed = items.filter {
            guard let interval = previewInterval(for: $0) else { return false }
            return interval.start <= now && now < interval.end
        }.sorted { $0.start < $1.start }
        if let future = timed.first(where: { $0.start > now }) {
            return future
        }
        return timed.last { $0.start <= now }
    }
}

public struct ReminderItem: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let due: Date?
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
        return events(from: start, to: grid.end)
    }

    public func events(from start: Date, to end: Date) -> [AgendaItem] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).compactMap { event in
            guard event.status != .canceled, let start = event.startDate, let end = event.endDate else { return nil }
            guard event.attendees?.contains(where: { $0.isCurrentUser && $0.participantStatus == .declined }) != true else { return nil }
            let links = [event.url?.absoluteString, event.location, event.notes].compactMap { $0 }.joined(separator: " ")
            return AgendaItem(title: event.title ?? "", start: start, end: end, allDay: event.isAllDay,
                              color: event.calendar?.cgColor.map { Color(cgColor: $0) } ?? .blue, location: event.location,
                              meeting: AgendaItem.meetingLink(in: links), busy: event.availability != .free)
        }.sorted { $0.start < $1.start }
    }

    public func addEvent(title: String, start: Date, minutes: Int) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, (1...1440).contains(minutes),
              EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              let calendar = store.defaultCalendarForNewEvents, calendar.allowsContentModifications else { return false }
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = trimmed
        event.startDate = start
        event.endDate = start.addingTimeInterval(Double(minutes * 60))
        do { try store.save(event, span: .thisEvent); return true }
        catch { store.reset(); return false }
    }

    public func authorizeReminders() async -> Bool {
        (try? await store.requestFullAccessToReminders()) == true
    }

    public func reminders(day: DateInterval) async -> [ReminderItem] {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { return [] }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: day.start, ending: day.end, calendars: nil)
        return await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                let tasks = (reminders ?? []).compactMap { item -> ReminderItem? in
                    guard let components = item.dueDateComponents,
                          let due = (components.calendar ?? Calendar.current).date(from: components),
                          due >= day.start, due < day.end else { return nil }
                    return ReminderItem(id: item.calendarItemIdentifier, title: item.title ?? "",
                                        due: components.hour == nil ? nil : due)
                }
                continuation.resume(returning: tasks.sorted { ($0.due ?? day.start) < ($1.due ?? day.start) })
            }
        }
    }

    public func completeReminder(id: String) -> Bool {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess,
              let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else { return false }
        reminder.isCompleted = true
        do { try store.save(reminder, commit: true); return true }
        catch { store.reset(); return false }
    }
}
