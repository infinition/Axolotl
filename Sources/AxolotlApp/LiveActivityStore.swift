import AppKit
import AxolotlKit
import IOKit.ps
import SwiftUI

@MainActor
final class LiveActivityStore: ObservableObject {
    @Published private(set) var end: Date?
    @Published private(set) var paused: TimeInterval?
    @Published private(set) var done = false
    @Published private(set) var battery: Int?
    @Published private(set) var plugged = false
    private var alarm: Timer?
    private var powerSource: CFRunLoopSource?
    private let defaults = UserDefaults.standard

    var hasBadge: Bool { end != nil || done || paused != nil || battery != nil }
    var symbol: String {
        if done { return "checkmark.circle.fill" }
        if paused != nil { return "pause.circle" }
        if end != nil { return "timer" }
        if plugged { return "battery.100percent.bolt" }
        let level = ((battery ?? 0) + 12) / 25 * 25
        return "battery.\(level)percent"
    }

    func start() {
        if let date = defaults.object(forKey: "timer.end") as? Date {
            schedule(date)
        } else if let remaining = defaults.object(forKey: "timer.paused") as? Double {
            paused = remaining
        }
        readPower()
        powerSource = IOPSNotificationCreateRunLoopSource({ pointer in
            guard let pointer else { return }
            let store = Unmanaged<LiveActivityStore>.fromOpaque(pointer).takeUnretainedValue()
            Task { @MainActor in store.readPower() }
        }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
        if let powerSource { CFRunLoopAddSource(CFRunLoopGetMain(), powerSource, .commonModes) }
    }

    private func readPower() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for item in list {
            guard let data = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
                  data[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = data[kIOPSCurrentCapacityKey] as? Int,
                  let max = data[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            let percent = current * 100 / max
            let external = data[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            if battery != percent { battery = percent }
            if plugged != external { plugged = external }
            return
        }
        if battery != nil { battery = nil }
    }

    func schedule(_ date: Date) {
        stop()
        end = date
        defaults.set(date, forKey: "timer.end")
        let timer = Timer(fire: date, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.end == date else { return }
                self.stop()
                self.done = true
                NSSound(named: "Glass")?.play()
            }
        }
        alarm = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func togglePause() {
        if let end {
            let seconds = max(1, end.timeIntervalSinceNow)
            stop()
            paused = seconds
            defaults.set(seconds, forKey: "timer.paused")
        } else if let paused {
            schedule(Date().addingTimeInterval(paused))
        }
    }

    func stop() {
        alarm?.invalidate()
        alarm = nil
        end = nil
        paused = nil
        done = false
        defaults.removeObject(forKey: "timer.end")
        defaults.removeObject(forKey: "timer.paused")
    }

    deinit {
        alarm?.invalidate()
        if let powerSource { CFRunLoopSourceInvalidate(powerSource) }
    }
}

struct ActivityLabel: View {
    @ObservedObject var activity: LiveActivityStore
    let catalog: LocalizationCatalog

    var body: some View {
        Group {
            if let end = activity.end {
                Text(timerInterval: min(Date(), end)...end, countsDown: true)
            } else if let paused = activity.paused {
                Text(Duration.seconds(paused.rounded(.up)).formatted(.time(pattern: .minuteSecond)))
            } else if activity.done {
                Text(catalog.text("focus_done"))
            } else if let level = activity.battery {
                Text(catalog.format("power_level", level))
            }
        }
        .font(.system(size: 11, weight: .semibold, design: .monospaced))
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}
