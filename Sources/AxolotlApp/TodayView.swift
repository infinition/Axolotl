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
    private enum Section: String, CaseIterable { case events, gaps, reminders }
    @State private var section = Section.events
    @State private var reminders = [ReminderItem]()
    @State private var reminderAccess = EKEventStore.authorizationStatus(for: .reminder)
    @State private var creating = false
    @State private var title = ""
    @State private var start = Date()
    @State private var minutes = 30
    @State private var saving = false
    @State private var failed = false
    @State private var daysWithEvents = Set<Date>()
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
            guard access == .fullAccess else {
                events = []
                daysWithEvents = []
                return
            }
            let result = await reader.events(grid: grid)
            guard !Task.isCancelled else { return }
            events = result
            daysWithEvents = Set(grid.days.filter { day in
                result.contains { $0.occurs(on: day, calendar: calendar) }
            })
        }
        .task(id: [date.description, section.rawValue, String(revision)]) {
            reminders = []
            reminderAccess = EKEventStore.authorizationStatus(for: .reminder)
            guard section == .reminders, reminderAccess == .fullAccess,
                  let day = calendar.dateInterval(of: .day, for: date) else { return }
            let results = await reader.reminders(day: day)
            if !Task.isCancelled { reminders = results }
        }
        .onChange(of: date) {
            failed = false
            if creating {
                start = calendar.date(bySettingHour: calendar.component(.hour, from: start),
                                      minute: calendar.component(.minute, from: start), second: 0, of: date) ?? date
            }
        }
        .onAppear { upcoming.reload() }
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
            // Keep the 42 cells and their markers in the same animated layout.
            Grid(horizontalSpacing: 4, verticalSpacing: 3) {
                GridRow {
                    ForEach(grid.weekdays.indices, id: \.self) { i in
                        Text(grid.weekdays[i]).foregroundStyle(palette.muted)
                    }
                }
                ForEach(0..<6, id: \.self) { week in
                    GridRow {
                        ForEach(0..<7, id: \.self) { column in
                            let index = 7 * week + column
                            if grid.days.indices.contains(index) {
                                dayButton(grid.days[index])
                            }
                        }
                    }
                }
            }
            .geometryGroup()
        }
    }

    private func dayButton(_ day: Date) -> some View {
        let selected = calendar.isDate(day, inSameDayAs: date)
        let current = calendar.isDate(day, equalTo: date, toGranularity: .month)
        return Button { date = day } label: {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 9).fill(selected ? palette.accentFill : .clear)
                RoundedRectangle(cornerRadius: 9).stroke(palette.accent)
                    .opacity(calendar.isDateInToday(day) ? 1 : 0)
                Text(day, format: .dateTime.day())
                    .foregroundStyle(selected ? palette.onAccent : (current ? palette.foreground : palette.muted.opacity(0.6)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Circle().fill(selected ? palette.onAccent : palette.secondaryAccent)
                    .frame(width: 4, height: 4).padding(.bottom, 2)
                    .opacity(daysWithEvents.contains(day) ? 1 : 0)
            }
            .frame(width: 30, height: 31)
            .geometryGroup()
            .contentShape(Rectangle())
        }
    }

    private var dayItems: [AgendaItem] {
        events.filter { $0.occurs(on: date, calendar: calendar) }
    }

    private var agenda: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(date, format: .dateTime.weekday(.abbreviated).day().month())
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                if access == .fullAccess && !creating {
                    Button { beginEvent() } label: { Image(systemName: "plus.circle.fill").font(.title3) }
                        .help(catalog.text("cal_new")).foregroundStyle(palette.accent)
                }
                Button {
                    let app = section == .reminders ? "com.apple.reminders" : "com.apple.iCal"
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) {
                        NSWorkspace.shared.open(url)
                    }
                } label: { Image(systemName: "arrow.up.forward.app").font(.title3) }
                .help(catalog.text(section == .reminders ? "cal_reminders" : "cal_open"))
            }
            if creating {
                editor
            } else {
                HStack(spacing: 3) {
                    ForEach(Section.allCases, id: \.self) { tab in
                        Button {
                            failed = false
                            section = tab
                        } label: {
                            Text(catalog.text("cal_" + tab.rawValue))
                                .font(.system(size: 10, weight: .semibold)).lineLimit(1)
                                .foregroundStyle(section == tab ? .black : palette.muted)
                                .padding(.horizontal, 6).padding(.vertical, 5)
                                .background(section == tab ? palette.secondaryAccent : palette.elevated, in: Capsule())
                        }
                    }
                }
                if section == .reminders {
                    if reminderAccess == .fullAccess { tasks } else { connect(reminders: true) }
                } else if access != .fullAccess {
                    connect(reminders: false)
                } else if section == .gaps {
                    gaps
                } else {
                    eventList
                }
            }
            if failed { Text(catalog.text("cal_error")).foregroundStyle(palette.accent) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.elevated, in: RoundedRectangle(cornerRadius: 16))
    }

    private func connect(reminders: Bool) -> some View {
        let status = reminders ? reminderAccess : access
        let blocked = status == .denied || status == .restricted
        return Button {
            if blocked {
                let key = reminders ? "Privacy_Reminders" : "Privacy_Calendars"
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + key) {
                    NSWorkspace.shared.open(url)
                }
            } else {
                Task {
                    if reminders { _ = await reader.authorizeReminders() }
                    else { _ = await reader.authorize(); upcoming.reload() }
                    revision += 1
                }
            }
        } label: {
            Label(catalog.text(blocked ? "cal_permission" : (reminders ? "cal_connect_reminders" : "cal_connect")),
                  systemImage: reminders ? "checklist" : "calendar.badge.plus")
                .foregroundStyle(palette.secondaryAccent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private var eventList: some View {
        let items = dayItems
        if items.isEmpty {
            Label(catalog.text("cal_empty"), systemImage: "calendar")
                .foregroundStyle(palette.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(items) { event in
                            HStack {
                                Capsule().fill(event.color).frame(width: 3)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(event.title).lineLimit(2).help(event.title)
                                    if event.allDay { Text(catalog.text("cal_all")) }
                                    else {
                                        HStack(spacing: 4) {
                                            Text(event.start, style: .time)
                                            Image(systemName: "arrow.right")
                                            Text(event.end, style: .time)
                                            if items.contains(where: { event.conflicts(with: $0) }) {
                                                Text(catalog.text("cal_conflict")).foregroundStyle(.orange)
                                            }
                                        }.foregroundStyle(palette.muted)
                                    }
                                    if let url = event.meeting {
                                        Button { NSWorkspace.shared.open(url) } label: {
                                            Label(catalog.text("cal_join"), systemImage: "video.fill")
                                                .foregroundStyle(palette.secondaryAccent)
                                        }.help(url.host ?? "")
                                    } else if let location = event.location {
                                        Text(location).lineLimit(1).foregroundStyle(palette.secondaryAccent)
                                    }
                                }
                            }.id(event.id)
                        }
                    }
                }
                .onChange(of: items.map(\.id), initial: true) {
                    if calendar.isDateInToday(date), let item = items.first(where: { !$0.allDay && $0.end > Date() }) {
                        reader.scrollTo(item.id, anchor: .top)
                    }
                }
            }
        }
    }

    private var gaps: some View {
        let morning = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
        let evening = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: date) ?? date
        let available = calendar.isDateInToday(date) ? min(evening, max(morning, Date())) : morning
        let span = DateInterval(start: available, end: max(available, evening))
        let free = DayPlanner.freeTime(in: span, events: dayItems)
        return ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                Text(catalog.text("cal_free_hint")).foregroundStyle(palette.muted)
                if free.isEmpty { Text(catalog.text("cal_no_free")) }
                ForEach(free, id: \.start) { interval in
                    Button { beginEvent(interval.start) } label: {
                        HStack {
                            Text(interval.start, style: .time)
                            Image(systemName: "arrow.right")
                            Text(interval.end, style: .time)
                            Spacer()
                            Image(systemName: "plus.circle.fill").foregroundStyle(palette.secondaryAccent)
                        }.padding(9).background(palette.elevated, in: RoundedRectangle(cornerRadius: 9))
                    }
                }
            }
        }
    }

    private var tasks: some View {
        ScrollView {
            if reminders.isEmpty { Text(catalog.text("cal_no_reminders")).foregroundStyle(palette.muted) }
            ForEach(reminders) { reminder in
                HStack {
                    Button {
                        saving = true
                        Task {
                            failed = !(await reader.completeReminder(id: reminder.id))
                            saving = false
                            revision += 1
                        }
                    } label: {
                        Image(systemName: "circle").font(.title3).foregroundStyle(palette.secondaryAccent)
                    }.help(catalog.text("cal_done")).disabled(saving)
                    Text(reminder.title).lineLimit(3)
                    Spacer()
                    if let due = reminder.due { Text(due, style: .time).foregroundStyle(palette.muted) }
                }.padding(.vertical, 3)
            }
        }
    }

    private func beginEvent(_ selected: Date? = nil) {
        let base = selected ?? date
        let target = calendar.isDateInToday(base) || selected != nil ? base :
            (calendar.date(bySettingHour: 9, minute: 0, second: 0, of: base) ?? base)
        start = Date(timeIntervalSince1970: ceil(target.timeIntervalSince1970 / 60) * 60)
        minutes = 30
        title = ""
        failed = false
        creating = true
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField(catalog.text("cal_new"), text: $title)
                .textFieldStyle(.plain).padding(8).background(palette.elevated, in: RoundedRectangle(cornerRadius: 7))
            DatePicker(catalog.text("cal_start"), selection: $start, displayedComponents: [.hourAndMinute])
                .datePickerStyle(.field).controlSize(.small)
            HStack {
                ForEach([15, 30, 60], id: \.self) { duration in
                    Button { minutes = duration } label: {
                        Text(catalog.format("focus_min", duration))
                            .foregroundStyle(minutes == duration ? .black : palette.foreground)
                            .padding(6).background(minutes == duration ? palette.secondaryAccent : palette.elevated, in: Capsule())
                    }
                }
            }
            Text(catalog.text("cal_calendar")).foregroundStyle(palette.muted)
            if events.contains(where: { $0.busy && !$0.allDay && $0.start < start.addingTimeInterval(Double(minutes * 60)) && $0.end > start }) {
                Label(catalog.text("cal_conflict"), systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            HStack {
                Button(catalog.text("cal_cancel")) { creating = false; failed = false }
                Spacer()
                Button {
                    saving = true
                    Task {
                        failed = !(await reader.addEvent(title: title, start: start, minutes: minutes))
                        saving = false
                        if !failed {
                            creating = false
                            date = start
                            section = .events
                            revision += 1
                            upcoming.reload()
                        }
                    }
                } label: {
                    Text(catalog.text("cal_save"))
                        .foregroundStyle(palette.onAccent).padding(7).background(palette.accentFill, in: Capsule())
                }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.disabled(saving).colorScheme(.dark)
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
