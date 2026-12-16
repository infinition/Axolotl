import AppKit
import SwiftUI

public enum DesktopStageLayer: Sendable {
    case desktopInteractive
    case floatingInteractive
    case ambientClickThrough
}

@MainActor
public final class DesktopStageController {
    public static let shared = DesktopStageController()

    private var panels: [String: NSPanel] = [:]

    private init() {}

    public func show<Content: View>(
        id: String,
        size: CGSize,
        layer: DesktopStageLayer,
        verticalRatio: CGFloat = 0.13,
        content: Content
    ) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let clampedWidth = min(screen.frame.width - 40, size.width)
        let clampedHeight = min(screen.frame.height - 100, size.height)
        let origin = CGPoint(
            x: screen.frame.midX - clampedWidth / 2,
            y: screen.frame.minY + max(40, screen.frame.height * verticalRatio)
        )
        let frame = CGRect(origin: origin, size: CGSize(width: clampedWidth, height: clampedHeight))
        let panel = panels[id] ?? NSPanel(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        panels[id] = panel

        panel.setFrame(frame, display: true)
        switch layer {
        case .desktopInteractive:
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            panel.ignoresMouseEvents = false
        case .floatingInteractive:
            panel.level = .floating
            panel.ignoresMouseEvents = false
        case .ambientClickThrough:
            panel.level = .floating
            panel.ignoresMouseEvents = true
        }
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: content)
        panel.orderFrontRegardless()
    }

    public func hide(id: String) {
        panels[id]?.orderOut(nil)
    }

    public func isVisible(id: String) -> Bool {
        panels[id]?.isVisible ?? false
    }

    public func release(id: String) {
        panels[id]?.orderOut(nil)
        panels[id]?.contentView = nil
        panels.removeValue(forKey: id)
    }
}
