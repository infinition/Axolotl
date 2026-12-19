import AxolotlKit
import AxolotlCore
import PDFKit
import SwiftUI

private final class ReadingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    var hideIfUnpinned: (() -> Bool)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53, hideIfUnpinned?() == true { return }
        super.sendEvent(event)
    }
}

@MainActor
final class DesktopReader: NSObject, NSWindowDelegate {
    private var panel: ReadingPanel?
    private var localClick: Any?
    private var outsideClick: Any?
    private var hidden = false
    var notchBottom: ((NSScreen) -> CGFloat)?

    private func watchClicks() {
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        localClick = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            guard let window = self?.panel, event.window !== window, !(event.window is KeyableNotchPanel)
            else { return event }
            _ = window.hideIfUnpinned?()
            return event
        }
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
            _ = self?.panel?.hideIfUnpinned?()
        }
    }

    private func stopWatching() {
        if let localClick { NSEvent.removeMonitor(localClick); self.localClick = nil }
        if let outsideClick { NSEvent.removeMonitor(outsideClick); self.outsideClick = nil }
    }

    func restore() {
        guard hidden, let panel else { return }
        hidden = false
        panel.orderFrontRegardless()
        watchClicks()
    }

    deinit {
        if let localClick { NSEvent.removeMonitor(localClick) }
        if let outsideClick { NSEvent.removeMonitor(outsideClick) }
    }


    func show(_ document: PDFDocument, title: String, page: Int, catalog: LocalizationCatalog,
              progress: @escaping (Int) -> Void) {
        panel?.close()
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 900, height: 700)
        let size = CGSize(width: min(990, screen.width * 0.88), height: min(800, screen.height * 0.92))
        let window = ReadingPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .resizable],
                                  backing: .buffered, defer: false)
        window.minSize = NSSize(width: min(420, size.width), height: min(320, size.height))
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.isMovableByWindowBackground = true
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.title = title
        window.delegate = self
        let state = ReadingState(document: document, initial: page, progress: progress)
        state.panel = window
        state.notchBottom = notchBottom
        window.hideIfUnpinned = { [weak self, weak state] in
            guard let self, let state, !state.pinned, let panel = self.panel, panel.isVisible else { return false }
            self.hidden = true
            panel.orderOut(nil)
            self.stopWatching()
            return true
        }
        let view = ReaderPane(state: state, title: title, catalog: catalog)
        window.contentView = NSHostingView(rootView: view)
        panel = window
        hidden = false
        watchClicks()
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        state.display()
    }

    func windowWillClose(_ notification: Notification) {
        stopWatching()
        hidden = false
        panel?.contentView = nil
        panel = nil
    }
}

@MainActor
private final class ReadingState: ObservableObject {
    weak var panel: NSPanel?
    let pdf = PDFView()
    let document: PDFDocument
    let progress: (Int) -> Void
    @Published var index: Int
    @Published var pinned = false
    @Published var spread = !UserDefaults.standard.bool(forKey: "books.single")
    @Published var opacity = 1.0
    @Published var previousFrame: CGRect?
    var notchBottom: ((NSScreen) -> CGFloat)?

    func toggleHeight() {
        guard let panel else { return }
        if let old = previousFrame {
            previousFrame = nil
            panel.setFrame(old, display: true)
            pdf.autoScales = true
        } else {
            previousFrame = panel.frame
            fitHeight()
        }
    }

    func fitHeight() {
        guard previousFrame != nil, let panel, let screen = panel.screen ?? NSScreen.main,
              let page = pdf.currentPage ?? document.page(at: index) else { return }
        let bounds = page.bounds(for: .cropBox)
        let metrics = NotchScreenMetrics.detect(for: screen)
        let bottom = notchBottom?(screen) ?? (screen.frame.maxY - metrics.topInset - metrics.closedHeight)
        let frame = ReaderGeometry.maximized(visible: screen.visibleFrame, notchBottom: bottom,
            pageAspect: bounds.width / max(1, bounds.height), spread: spread, center: panel.frame.midX,
            minimumWidth: panel.minSize.width)
        panel.setFrame(frame, display: true)
        pdf.autoScales = true
    }

    init(document: PDFDocument, initial: Int, progress: @escaping (Int) -> Void) {
        self.document = document
        self.progress = progress
        index = max(0, min(document.pageCount - 1, initial))
        pdf.backgroundColor = .clear
        pdf.displaysAsBook = true
        pdf.displaysPageBreaks = true
        pdf.pageBreakMargins = NSEdgeInsets(top: 0, left: 1, bottom: 0, right: 1)
        pdf.displayMode = spread ? .twoUp : .singlePage
        pdf.document = document
    }

    func display() {
        let target = index
        pdf.displayMode = spread ? .twoUp : .singlePage
        pdf.autoScales = true
        jump(target)
        fitHeight()
    }

    func jump(_ page: Int) {
        guard let target = document.page(at: page) else { return }
        pdf.go(to: target)
        update()
    }

    func update() {
        guard let page = pdf.currentPage else { return }
        let number = document.index(for: page)
        guard number < document.pageCount else { return }
        index = number
        progress(number)
    }
}

private struct BookPages: NSViewRepresentable {
    let pdf: PDFView
    func makeNSView(context: Context) -> PDFView { pdf }
    func updateNSView(_ nsView: PDFView, context: Context) {}
}

private struct ReaderPane: View {
    @AppStorage("appearance.rgb") private var accent: Int?
    @ObservedObject var state: ReadingState
    let title: String
    let catalog: LocalizationCatalog

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                button("xmark.circle.fill", "book_close") { state.panel?.close() }.keyboardShortcut("w")
                Text(title).lineLimit(1).font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 0)
                button(state.previousFrame == nil ? "arrow.up.and.down" : "arrow.down.right.and.arrow.up.left",
                       state.previousFrame == nil ? "book_height" : "book_restore") { state.toggleHeight() }
                button("minus.magnifyingglass", "book_zoom_out") { state.pdf.zoomOut(nil) }
                button("arrow.up.left.and.arrow.down.right", "book_fit") { state.pdf.autoScales = true }
                button("plus.magnifyingglass", "book_zoom_in") { state.pdf.zoomIn(nil) }
                button(state.spread ? "book.fill" : "doc.fill", "book_spread") {
                    state.spread.toggle()
                    UserDefaults.standard.set(!state.spread, forKey: "books.single")
                    state.display()
                }
                button(state.pinned ? "pin.fill" : "pin", "book_pin") {
                    state.pinned.toggle()
                    state.panel?.level = state.pinned ? .floating : .normal
                }
            }.padding(.horizontal, 15).frame(maxWidth: 620, minHeight: 36).background(.black.opacity(0.86), in: Capsule())
            BookPages(pdf: state.pdf)
                .opacity(state.opacity)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
                .onReceive(NotificationCenter.default.publisher(for: .PDFViewPageChanged, object: state.pdf)) { _ in
                    state.update()
                }
            HStack(spacing: 10) {
                button("chevron.left", "book_back") { state.pdf.goToPreviousPage(nil) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Text("\((state.index + 1).formatted()) / \(state.document.pageCount.formatted())")
                    .font(.system(size: 11, design: .monospaced)).fixedSize()
                Slider(value: Binding(get: { Double(state.index) }, set: { state.jump(Int($0)) }),
                       in: 0...Double(max(1, state.document.pageCount - 1)), step: 1)
                    .disabled(state.document.pageCount < 2).accessibilityLabel(catalog.text("book_page"))
                button("chevron.right", "book_next") { state.pdf.goToNextPage(nil) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                Image(systemName: "circle.lefthalf.filled")
                Slider(value: $state.opacity, in: 0.35...1).frame(width: 64)
                    .help(catalog.text("book_opacity")).accessibilityLabel(catalog.text("book_opacity"))
            }
            .controlSize(.small).padding(.horizontal, 15).frame(maxWidth: 520, minHeight: 36)
            .background(.black.opacity(0.86), in: Capsule())
        }
        .padding(8).foregroundStyle(.white).tint(accent.map { AccentColor(rgb: $0).color() } ?? .pink)
        .environment(\.locale, catalog.language.locale)
    }

    private func button(_ icon: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).frame(width: 22, height: 24) }
            .buttonStyle(.plain).help(catalog.text(key)).accessibilityLabel(catalog.text(key))
    }
}
