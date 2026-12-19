import AxolotlModules
import AppKit
import Combine
import EventKit

@MainActor
final class UpcomingStore: ObservableObject {
    @Published private(set) var item: AgendaItem?
    @Published var visible = !UserDefaults.standard.bool(forKey: "agenda.hide") {
        didSet {
            UserDefaults.standard.set(!visible, forKey: "agenda.hide")
            reload()
        }
    }
    @Published var titles = UserDefaults.standard.bool(forKey: "agenda.titles") {
        didSet { UserDefaults.standard.set(titles, forKey: "agenda.titles") }
    }
    var enabled = false { didSet { reload() } }
    let reader = AgendaReader()
    private var timer: Timer?
    private var pending: Task<Void, Never>?
    private var observers = Set<AnyCancellable>()

    init() {
        let center = NotificationCenter.default
        center.publisher(for: .EKEventStoreChanged)
            .merge(with: center.publisher(for: .NSCalendarDayChanged),
                   center.publisher(for: .NSSystemClockDidChange),
                   center.publisher(for: .NSSystemTimeZoneDidChange),
                   NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification))
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.reload() }.store(in: &observers)
    }

    func reload() {
        timer?.invalidate()
        pending?.cancel()
        guard visible, enabled, EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            if item != nil { item = nil }
            return
        }
        let now = Date()
        pending = Task { [weak self, reader] in
            let events = await reader.events(from: now, to: now.addingTimeInterval(86400))
            guard let self, !Task.isCancelled else { return }
            let instant = Date()
            self.item = DayPlanner.upcoming(events, now: instant)
            let boundaries = events.flatMap { event -> [Date] in
                guard let interval = DayPlanner.previewInterval(for: event) else { return [] }
                return [interval.start, event.start, interval.end]
            }
            if let change = boundaries.filter({ $0 > instant }).min() {
                let update = Timer(fire: change.addingTimeInterval(0.1), interval: 0, repeats: false) { [weak self] _ in
                    Task { @MainActor in self?.reload() }
                }
                self.timer = update
                RunLoop.main.add(update, forMode: .common)
            }
        }
    }

    deinit { timer?.invalidate(); pending?.cancel() }
}
