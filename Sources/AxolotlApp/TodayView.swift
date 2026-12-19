import AxolotlKit
import AxolotlModules
import EventKit
import SwiftUI

struct TodayView: View {
    @ObservedObject var activity: LiveActivityStore
    @ObservedObject var upcoming: UpcomingStore
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    @State private var date = Date()
    private var reader: AgendaReader { upcoming.reader }
    @State private var events: [AgendaItem] = []
    @State private var access = EKEventStore.authorizationStatus(for: .event)
    @State private var revision = 0

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = catalog.language.locale
        return calendar
    }

    var body: some View {
        let grid = MonthGrid(date: date, calendar: calendar)
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                monthView(grid).frame(width: 247)
                agenda
            }
            timer
        }
        .font(.system(size: 11, weight: .medium, design: .rounded))
        .foregroundStyle(palette.foreground)
        .buttonStyle(.plain)
        .task(id: [grid.days.first?.description ?? "", String(revision)]) {
            access = EKEventStore.authorizationStatus(for: .event)
            guard access == .fullAccess else { events = []; return }
            let result = await reader.events(grid: grid)
            if !Task.isCancelled { events = result }
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in revision += 1 }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in revision += 1 }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            if calendar.isDateInYesterday(date) { date = Date() }
            revision += 1
        }
    }

    private func monthView(_ grid: MonthGrid) -> some View {
        VStack(spacing: 7) {
            HStack {
                Text(date, format: .dateTime.month(.wide).year()).font(.headline)
                Spacer()
                Button(catalog.text("cal_today")) { date = Date() }.foregroundStyle(palette.accent)
                ForEach([-1, 1], id: \.self) { delta in
                    Button {
                        date = calendar.date(byAdding: .month, value: delta, to: date) ?? date
                    } label: {
                        Image(systemName: delta < 0 ? "chevron.left" : "chevron.right")
                            .frame(width: 22, height: 22).background(palette.elevated, in: Circle())
                    }
                    .help(catalog.text(delta < 0 ? "cal_prev" : "cal_next"))
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 3) {
                ForEach(grid.weekdays.indices, id: \.self) { i in
                    Text(grid.weekdays[i]).foregroundStyle(palette.muted)
                }
                ForEach(grid.days, id: \.self) { day in
                    let selected = calendar.isDate(day, inSameDayAs: date)
                    let current = calendar.isDate(day, equalTo: date, toGranularity: .month)
                    Button { date = day } label: {
                        Text(day, format: .dateTime.day())
                            .foregroundStyle(selected ? .black : (current ? palette.foreground : palette.muted.opacity(0.6)))
                            .frame(width: 30, height: 27)
                            .background(selected ? palette.accent : .clear, in: RoundedRectangle(cornerRadius: 9))
                            .overlay {
                                if calendar.isDateInToday(day) {
                                    RoundedRectangle(cornerRadius: 9).stroke(palette.accent)
                                }
                            }
                            .overlay(alignment: .bottom) {
                                if events.contains(where: { $0.occurs(on: day, calendar: calendar) }) {
                                    Circle().fill(selected ? .black : palette.secondaryAccent).frame(width: 4).padding(.bottom, 2)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                }
            }
        }
    }

    private var agenda: some View {
        let items = events.filter { $0.occurs(on: date, calendar: calendar) }
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(date, format: .dateTime.weekday(.wide).day().month()).font(.headline)
                Spacer()
                Button {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
                        NSWorkspace.shared.open(url)
                    }
                } label: { Image(systemName: "arrow.up.forward.app").font(.title3) }
                .help(catalog.text("cal_open"))
            }
            if access != .fullAccess {
                Button {
                    if access == .notDetermined || access == .writeOnly {
                        Task { _ = await reader.authorize(); revision += 1 }
                    } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    Label(catalog.text(access == .denied || access == .restricted ? "cal_permission" : "cal_connect"),
                          systemImage: "calendar.badge.plus")
                        .foregroundStyle(palette.secondaryAccent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else if items.isEmpty {
                Label(catalog.text("cal_empty"), systemImage: "calendar")
                    .foregroundStyle(palette.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(items) { event in
                            HStack {
                                Capsule().fill(event.color).frame(width: 3)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(event.title).lineLimit(2)
                                    if event.allDay { Text(catalog.text("cal_all")) }
                                    else {
                                        HStack {
                                            Text(event.start, style: .time)
                                            Image(systemName: "arrow.right")
                                            Text(event.end, style: .time)
                                        }.foregroundStyle(palette.muted)
                                    }
                                    if let location = event.location {
                                        Text(location).lineLimit(1).foregroundStyle(palette.secondaryAccent)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.elevated, in: RoundedRectangle(cornerRadius: 16))
    }

    private var timer: some View {
        HStack(spacing: 12) {
            Label(catalog.text("focus"), systemImage: "timer")
            if activity.end != nil || activity.paused != nil || activity.done {
                ActivityLabel(activity: activity, catalog: catalog).frame(width: 55)
                if !activity.done {
                    Button(catalog.text(activity.paused == nil ? "focus_pause" : "focus_resume")) { activity.togglePause() }
                }
                Button(catalog.text("focus_stop")) { activity.stop() }.foregroundStyle(palette.accent)
            } else {
                ForEach([1, 5, 15, 25, 50], id: \.self) { minutes in
                    Button { activity.schedule(Date().addingTimeInterval(Double(minutes * 60))) } label: {
                        Text(catalog.format("focus_min", minutes)).padding(7).background(palette.elevated, in: Capsule())
                    }
                }
            }
            Spacer()
            if let battery = activity.battery {
                Label(catalog.format("power_level", battery), systemImage: activity.plugged ? "bolt.fill" : "battery.75percent")
                    .foregroundStyle(palette.secondaryAccent)
            }
        }
        .padding(9)
        .background(palette.elevated, in: RoundedRectangle(cornerRadius: 13))
    }
}
