import AppKit

enum BannerKind: Equatable, Sendable {
    case message, call
    var key: String { self == .call ? "banner_call" : "banner_message" }
    var symbol: String { self == .call ? "phone.fill" : "message.fill" }
    var appID: String { self == .call ? "com.apple.FaceTime" : "com.apple.MobileSMS" }
}

// Only inspect visible Notification Center banners. Never keep senders or message bodies.
@MainActor
final class BannerObserver {
    private var observer: AXObserver?
    private var inspectTask: Task<Void, Never>?
    private var pid: pid_t?
    private var lastBanner: CFHashCode?
    var onBanner: ((BannerKind) -> Void)?

    deinit {
        inspectTask?.cancel()
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
    }

    func attach(enabled: Bool) {
        let target = enabled ? NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.notificationcenterui").first?.processIdentifier : nil
        guard target != pid || observer == nil else { return }
        inspectTask?.cancel()
        inspectTask = nil
        lastBanner = nil
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        pid = nil
        guard let target else { return }
        var result: AXObserver?
        AXObserverCreate(target, { _, _, _, context in
            guard let context else { return }
            let owner = Unmanaged<BannerObserver>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { owner.schedule() }
        }, &result)
        guard let result else { return }
        let root = AXUIElementCreateApplication(target)
        AXUIElementSetMessagingTimeout(root, 0.1)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let events = [kAXWindowCreatedNotification, kAXCreatedNotification, kAXLayoutChangedNotification]
        let registered = events.map { AXObserverAddNotification(result, root, $0 as CFString, context) }
        guard registered.contains(.success) else { return }
        observer = result
        pid = target
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(result), .commonModes)
    }

    private func schedule() {
        guard let pid, inspectTask == nil else { return }
        inspectTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            let match = await Task.detached(priority: .utility) { Self.inspect(pid) }.value
            guard !Task.isCancelled, let self else { return }
            inspectTask = nil
            guard let match else { lastBanner = nil; return }
            if lastBanner != match.1 {
                lastBanner = match.1
                onBanner?(match.0)
            }
        }
    }

    private nonisolated static func inspect(_ pid: pid_t) -> (BannerKind, CFHashCode)? {
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.12)
        let deadline = ProcessInfo.processInfo.systemUptime + 0.65
        func value<T>(_ element: AXUIElement, _ key: String) -> T? {
            guard ProcessInfo.processInfo.systemUptime < deadline else { return nil }
            var raw: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, key as CFString, &raw) == .success else { return nil }
            return raw as? T
        }
        guard let windows: [AXUIElement] = value(root, kAXWindowsAttribute) else { return nil }
        var budget = 60
        var message: CFHashCode?
        var call: CFHashCode?
        func examine(_ node: AXUIElement, depth: Int, insideBanner: Bool) -> Bool {
            guard budget > 0, depth < 10 else { return false }
            budget -= 1
            let role: String = value(node, kAXRoleAttribute) ?? ""
            let subrole: String = value(node, kAXSubroleAttribute) ?? ""
            let identifier: String = value(node, kAXIdentifierAttribute) ?? ""
            let banner = insideBanner || role.lowercased().contains("banner") || subrole.lowercased().contains("banner") || identifier.lowercased().contains("banner")
            if banner {
                for key in [kAXIdentifierAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute] {
                    guard let text: String = value(node, key) else { continue }
                    let name = text.prefix(90).lowercased()
                    if name.hasPrefix("facetime") || name.contains("com.apple.facetime") ||
                        name.hasPrefix("incoming call") || name.hasPrefix("appel entrant") { call = CFHash(node); return true }
                    if name == "messages" || name.hasPrefix("messages,") || name.hasPrefix("messages:") ||
                        name.contains("com.apple.mobilesms") || name == "imessage" { message = CFHash(node) }
                }
            }
            let children: [AXUIElement] = value(node, kAXChildrenAttribute) ?? []
            for child in children.prefix(20) where examine(child, depth: depth + 1, insideBanner: banner) { return true }
            return false
        }
        for window in windows.prefix(6) where examine(window, depth: 0, insideBanner: false) { return (.call, call ?? CFHash(window)) }
        return message.map { (.message, $0) }
    }
}
