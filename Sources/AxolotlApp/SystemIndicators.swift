import AppKit
import AudioToolbox
import CoreAudio
import Combine
import AxolotlKit
import AxolotlCore

struct NotchNotice: Equatable {
    let symbol: String
    let key: String
    var percent: Int?
}

@MainActor
final class SystemIndicators: ObservableObject {
    @Published private(set) var notice: NotchNotice?
    @Published private(set) var unread = [String: String]()
    @Published private(set) var needsAccess = false
    @Published var soundHUD = !UserDefaults.standard.bool(forKey: "hud.off") {
        didSet {
            UserDefaults.standard.set(!soundHUD, forKey: "hud.off")
            updateHardware()
        }
    }
    @Published var badges = UserDefaults.standard.bool(forKey: "badges.enabled") {
        didSet {
            UserDefaults.standard.set(badges, forKey: "badges.enabled")
            refreshDock(prompt: badges)
        }
    }

    @Published private(set) var banner: BannerKind?
    @Published var banners = UserDefaults.standard.bool(forKey: "banners.enabled") {
        didSet {
            UserDefaults.standard.set(banners, forKey: "banners.enabled")
            if !banners { banner = nil; clearBanner?.cancel() }
            refreshDock(prompt: banners)
        }
    }
    private var badgesSeen = BadgeTracker()
    private var lastBadgeApp: String?
    private let relay = BannerObserver()
    private var clearBanner: Task<Void, Never>?

    private var dismiss: Task<Void, Never>?
    private var keyMonitor: Any?
    private var localMonitor: Any?
    private var subscriptions = Set<AnyCancellable>()
    private var listeners = [(AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)]()
    private var dockObserver: AXObserver?
    private var dockTask: Task<Void, Never>?
    private var volumeTask: Task<Void, Never>?
    static let apps = ["com.apple.MobileSMS", "com.apple.mail", "com.apple.FaceTime", "com.tinyspeck.slackmacgap",
                       "net.whatsapp.WhatsApp", "com.microsoft.teams2", "com.hnc.Discord"]
    var firstUnread: String? { Self.apps.first { unread[$0] != nil } }

    func start() {
        relay.onBanner = { [weak self] kind in
            guard let self, self.banners, self.banner != kind,
                  NSWorkspace.shared.frontmostApplication?.bundleIdentifier != kind.appID else { return }
            self.banner = kind
            self.clearBanner?.cancel()
            self.clearBanner = Task { [weak self] in
                try? await Task.sleep(for: .seconds(kind == .call ? 10 : 5))
                if !Task.isCancelled { self?.banner = nil }
            }
        }
        updateHardware()
        refreshDock()
        let center = NSWorkspace.shared.notificationCenter
        center.publisher(for: NSWorkspace.didLaunchApplicationNotification)
            .merge(with: center.publisher(for: NSWorkspace.didTerminateApplicationNotification),
                   center.publisher(for: NSWorkspace.didWakeNotification))
            .debounce(for: .seconds(1), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.refreshDock() }.store(in: &subscriptions)
        center.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] note in
                guard let self else { return }
                if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                   let id = app.bundleIdentifier, Self.apps.contains(id) {
                    self.acknowledge(id)
                    if self.badges { self.scheduleDockRefresh() }
                }
                if self.needsAccess && AXIsProcessTrusted() { self.refreshDock() }
            }.store(in: &subscriptions)
    }

    func acknowledge(_ id: String) {
        badgesSeen.acknowledge(id)
        if unread[id] != nil { unread[id] = nil }
        if banner?.appID == id { clearBanner?.cancel(); banner = nil }
        if lastBadgeApp == id, notice?.key == "badge_new" { dismiss?.cancel(); notice = nil }
    }

    func show(_ notice: NotchNotice) {
        dismiss?.cancel()
        self.notice = notice
        dismiss = Task { [weak self] in
            try? await Task.sleep(for: .seconds(notice.key == "agent_waiting" ? 6 : 2))
            if !Task.isCancelled { self?.notice = nil }
        }
    }

    private func updateHardware() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor); self.keyMonitor = nil }
        if let localMonitor { NSEvent.removeMonitor(localMonitor); self.localMonitor = nil }
        for (device, address, block) in listeners {
            var address = address
            AudioObjectRemovePropertyListenerBlock(device, &address, .main, block)
        }
        listeners.removeAll()
        guard soundHUD else { return }
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .systemDefined) { [weak self] event in
            self?.mediaKey(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .systemDefined) { [weak self] event in
            self?.mediaKey(event)
            return event
        }
        listen(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal) { [weak self] in
            self?.updateHardware()
        }
        guard let device = outputDevice else { return }
        for property in [kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyMute, kAudioHardwareServiceDeviceProperty_VirtualMainVolume] {
            listen(device, property, kAudioDevicePropertyScopeOutput) { [weak self] in self?.volumeChanged() }
        }
    }

    private func mediaKey(_ event: NSEvent) {
        guard event.subtype.rawValue == 8, (event.data1 >> 8) & 255 == 10 else { return }
        let key = (event.data1 >> 16) & 65535
        switch key {
        case 0, 1, 7: volumeChanged()
        case 2, 3: show(NotchNotice(symbol: key == 2 ? "sun.max.fill" : "sun.min.fill",
                                     key: key == 2 ? "brighter" : "dimmer"))
        default: break
        }
    }

    private func listen(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope, action: @escaping () -> Void) {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(device, &address) else { return }
        let callback: AudioObjectPropertyListenerBlock = { _, _ in action() }
        if AudioObjectAddPropertyListenerBlock(device, &address, .main, callback) == noErr {
            listeners.append((device, address, callback))
        }
    }

    private func read<T>(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector,
                         _ scope: AudioObjectPropertyScope, into value: inout T) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, pointer) == noErr
        }
    }

    private var outputDevice: AudioObjectID? {
        var device = AudioObjectID(0)
        return read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice,
                    kAudioObjectPropertyScopeGlobal, into: &device) && device != 0 ? device : nil
    }

    private func volumeChanged() {
        volumeTask?.cancel()
        volumeTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled, let self, self.soundHUD, let device = self.outputDevice else { return }
            var volume: Float32 = 0
            var muted: UInt32 = 0
            let scope = kAudioDevicePropertyScopeOutput
            _ = self.read(device, kAudioDevicePropertyMute, scope, into: &muted)
            let supported = self.read(device, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope, into: &volume)
                || self.read(device, kAudioDevicePropertyVolumeScalar, scope, into: &volume)
            guard volume.isFinite else { return }
            let level = muted != 0 ? 0 : Int((max(0, min(1, volume)) * 100).rounded())
            self.show(NotchNotice(symbol: muted != 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                                  key: muted != 0 ? "muted" : "volume", percent: supported ? level : nil))
        }
    }

    // Only Dock application entries and their badge labels are queried.
    private func attribute<T>(_ element: AXUIElement, _ key: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value as? T
    }

    func refreshDock(prompt: Bool = false) {
        if let dockObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(dockObserver), .commonModes)
            self.dockObserver = nil
        }
        guard badges || banners else {
            relay.attach(enabled: false)
            unread = [:]; needsAccess = false
            return
        }
        let options = ["AXTrustedCheckOptionPrompt": prompt] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        relay.attach(enabled: trusted && banners)
        needsAccess = !trusted
        guard trusted && badges else { unread = [:]; return }
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return }
        let root = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.1)
        guard let children: [AXUIElement] = attribute(root, kAXChildrenAttribute),
              let list = children.first(where: { (attribute($0, kAXRoleAttribute) as String?) == kAXListRole }),
              let items: [AXUIElement] = attribute(list, kAXChildrenAttribute) else { return }
        var observer: AXObserver?
        AXObserverCreate(dock.processIdentifier, { _, _, _, context in
            guard let context else { return }
            let store = Unmanaged<SystemIndicators>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in store.scheduleDockRefresh() }
        }, &observer)
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let observer {
            dockObserver = observer
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            AXObserverAddNotification(observer, list, kAXCreatedNotification as CFString, context)
        }
        var values = [String: String]()
        let paths = Dictionary(uniqueKeysWithValues: Self.apps.compactMap { id in
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { ($0.standardizedFileURL.path, id) }
        })
        for item in items {
            guard let url: URL = attribute(item, kAXURLAttribute), let id = paths[url.standardizedFileURL.path] else { continue }
            if let observer {
                AXObserverAddNotification(observer, item, "AXStatusLabelChanged" as CFString, context)
                AXObserverAddNotification(observer, item, kAXValueChangedNotification as CFString, context)
            }
            if let badge: String = attribute(item, "AXStatusLabel"), !badge.isEmpty, badge != "0" {
                let digits = badge.filter(\.isNumber)
                values[id] = digits.isEmpty ? "•" : String(digits.prefix(4))
            }
        }
        let visible = badgesSeen.visible(values, active: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        if visible != unread {
            if let app = Self.apps.first(where: { id in
                guard let value = visible[id] else { return false }
                guard let previous = unread[id] else { return true }
                return (Int(value) ?? 0) > (Int(previous) ?? 0)
            }) {
                lastBadgeApp = app
                show(NotchNotice(symbol: "bubble.left.fill", key: "badge_new"))
            } else if let lastBadgeApp, visible[lastBadgeApp] == nil, notice?.key == "badge_new" {
                dismiss?.cancel()
                notice = nil
            }
            unread = visible
        }
    }

    private func scheduleDockRefresh() {
        dockTask?.cancel()
        dockTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { self?.refreshDock() }
        }
    }
}
