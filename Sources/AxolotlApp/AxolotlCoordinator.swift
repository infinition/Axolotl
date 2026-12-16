import AppKit
import AxolotlCore
import AxolotlKit
import AxolotlModules
import SwiftUI

@MainActor
public final class AxolotlCoordinator: ObservableObject {
    @Published public var preferences: AxolotlPreferences
    @Published public private(set) var catalog: LocalizationCatalog
    @Published public var expansionState: NotchExpansionState = .collapsed
    @Published public var activeCategory: AxolotlCategory = .arcade
    @Published public var isPinned: Bool = false
    @Published public var selectedGameIndex: Int = 0
    @Published public var activeGameID: String? = nil

    @Published public private(set) var metrics: NotchScreenMetrics = NotchScreenMetrics.detect()
    @Published public var haloKind: HaloPulseKind = .idle
    @Published public var haloToken: UUID = UUID()
    @Published public var dropletSag: CGFloat = 0
    @Published public var swipeSkew: CGFloat = 0

    public let shelfStore = ShelfStore()
    public let colorStore = ColorPickerStore()
    public let shortcutsStore = ShortcutsStore()

    private var _tarotSession: TarotSession?
    private var _hangmanSession: HangmanSession?

    public var tarotSession: TarotSession {
        if let existing = _tarotSession {
            existing.syncLanguage(preferences.language)
            return existing
        }
        let created = TarotSession(language: preferences.language)
        _tarotSession = created
        return created
    }

    public var hangmanSession: HangmanSession {
        if let existing = _hangmanSession {
            existing.syncLanguage(preferences.language)
            return existing
        }
        let created = HangmanSession(language: preferences.language)
        _hangmanSession = created
        return created
    }

    private let prefsURL = AxolotlStorage.fileURL(named: "preferences.json")
    private let windowController = NotchWindowController()
    private let gestureMonitor = NotchGestureMonitor()

    private var hoverOpenTask: DispatchWorkItem?
    private var hoverCloseTask: DispatchWorkItem?
    private var sagResetTask: DispatchWorkItem?

    public init() {
        let loaded = AxolotlStorage.load(AxolotlPreferences.self, from: prefsURL) ?? AxolotlPreferences()
        self.preferences = loaded
        self.catalog = LocalizationCatalog.load(loaded.language)
        self.activeCategory = loaded.enabledCategories.first ?? .settings
    }

    public var visibleCategories: [AxolotlCategory] {
        var list = preferences.enabledCategories
        if !list.contains(.settings) {
            list.append(.settings)
        }
        return list
    }

    public var currentContentSize: CGSize {
        let notchBand: CGFloat = metrics.hasHardwareNotch ? metrics.closedHeight : 0
        switch expansionState {
        case .collapsed:
            let hasLiveBadge = !shelfStore.items.isEmpty || activeGameID != nil
            let extraWidth: CGFloat = hasLiveBadge ? 64 : 0
            return CGSize(
                width: metrics.closedWidth + extraWidth,
                height: metrics.closedHeight
            )
        case .peeking:
            return CGSize(
                width: max(metrics.closedWidth + 240, 440),
                height: max(notchBand + 46, 66)
            )
        case .expanded:
            let extraTop = notchBand + 8
            switch activeCategory {
            case .arcade:
                if let activeGameID,
                   let descriptor = ArcadeCatalog.games.first(where: { $0.id == activeGameID }) {
                    return CGSize(
                        width: max(descriptor.preferredExpandedSize.width, 560),
                        height: descriptor.preferredExpandedSize.height + extraTop
                    )
                }
                return CGSize(width: 560, height: 274 + extraTop)
            case .shelf:
                return CGSize(width: 540, height: 224 + extraTop)
            case .tools:
                return CGSize(width: 540, height: 244 + extraTop)
            case .settings:
                return CGSize(width: 540, height: 268 + extraTop)
            }
        }
    }

    public func start() {
        metrics = NotchScreenMetrics.detect()

        windowController.onPointerPresenceChanged = { [weak self] inside in
            self?.handlePointerPresenceChanged(inside)
        }
        windowController.onExternalDragNearNotch = { [weak self] in
            self?.wakeForExternalDrop()
        }
        windowController.onOutsideClick = { [weak self] in
            guard let self else { return }
            if !self.isPinned && self.expansionState != .collapsed {
                self.collapse()
            }
        }
        windowController.onScreenMetricsChanged = { [weak self] newMetrics in
            guard let self else { return }
            self.metrics = newMetrics
            self.syncWindowGeometry()
        }

        windowController.install(rootView: NotchRootView(coordinator: self))

        gestureMonitor.isPanelUnderCursor = { [weak self] in
            self?.windowController.isCursorInsidePanel() ?? false
        }
        gestureMonitor.onSwipeDragDelta = { [weak self] delta in
            guard let self, self.preferences.enableLiquidElasticity else { return }
            withAnimation(.interactiveSpring(response: 0.18, dampingFraction: 0.72)) {
                self.swipeSkew = delta
            }
        }
        gestureMonitor.onSwipe = { [weak self] direction in
            self?.handleSwipe(direction)
        }
        gestureMonitor.onEscape = { [weak self] in
            self?.collapse(force: true)
        }
        gestureMonitor.start()
        syncWindowGeometry()

        // Smooth welcome expand briefly on launch so the user confirms Axolotl is active
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.expand(to: .arcade)
        }
    }

    public func toggleExpanded() {
        if expansionState == .expanded {
            collapse(force: true)
        } else {
            expand(to: activeCategory)
        }
    }

    public func expand(to category: AxolotlCategory? = nil) {
        hoverOpenTask?.cancel()
        hoverCloseTask?.cancel()
        if let category, visibleCategories.contains(category) {
            activeCategory = category
        }
        triggerLiquidBounce(sag: 7)
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            expansionState = .expanded
        }
        pulse(.switchCategory)
        syncWindowGeometry()
    }

    public func peek() {
        guard expansionState == .collapsed else { return }
        triggerLiquidBounce(sag: 4)
        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
            expansionState = .peeking
        }
        pulse(.hover)
        syncWindowGeometry()
    }

    public func collapse(force: Bool = false) {
        hoverOpenTask?.cancel()
        hoverCloseTask?.cancel()
        if isPinned && !force { return }
        if !force && windowController.isCursorInsidePanel() { return }
        if force { isPinned = false }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
            expansionState = .collapsed
            swipeSkew = 0
            dropletSag = 0
        }
        syncWindowGeometry()
    }

    public func handlePointerPresenceChanged(_ inside: Bool) {
        hoverOpenTask?.cancel()
        hoverCloseTask?.cancel()

        if inside {
            guard preferences.openOnHover else { return }
            if expansionState == .collapsed {
                let task = DispatchWorkItem { [weak self] in
                    guard let self, self.windowController.isCursorInApproachZone() else { return }
                    self.expand(to: self.activeCategory)
                }
                hoverOpenTask = task
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14, execute: task)
            }
        } else {
            guard !isPinned, expansionState != .collapsed else { return }
            let task = DispatchWorkItem { [weak self] in
                guard let self else { return }
                if !self.isPinned && !self.windowController.isCursorInsidePanel() {
                    self.collapse()
                }
            }
            hoverCloseTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: task)
        }
    }

    public func selectCategory(_ category: AxolotlCategory) {
        guard visibleCategories.contains(category) else { return }
        if activeCategory != category {
            activeCategory = category
            if category != .arcade {
                activeGameID = nil
            }
            triggerLiquidBounce(sag: 5)
            pulse(.switchCategory)
        }
        if expansionState != .expanded {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.76)) {
                expansionState = .expanded
            }
        }
        syncWindowGeometry()
    }

    public func setActiveGame(_ gameID: String?) {
        let previous = activeGameID
        withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
            activeGameID = gameID
        }
        if previous == "tarot" && gameID == nil && (_tarotSession?.cards.isEmpty ?? true) {
            TarotArtCache.shared.evictAll()
        }
        syncWindowGeometry()
    }

    public func togglePin() {
        isPinned.toggle()
        if isPinned && expansionState != .expanded {
            expand(to: activeCategory)
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    public func toggleLanguage() {
        preferences.language = preferences.language.toggled
        catalog = LocalizationCatalog.load(preferences.language)
        _tarotSession?.syncLanguage(preferences.language)
        _hangmanSession?.syncLanguage(preferences.language)
        persistPreferences()
        pulse(.hover)
    }

    public func updateTheme(_ theme: AxolotlTheme) {
        preferences.theme = theme
        persistPreferences()
        pulse(.switchCategory)
    }

    public func toggleCategoryEnabled(_ category: AxolotlCategory) {
        guard category.isOptional else { return }
        if preferences.enabledCategories.contains(category) {
            preferences.enabledCategories.removeAll { $0 == category }
            if activeCategory == category {
                activeCategory = visibleCategories.first ?? .settings
            }
        } else {
            preferences.enabledCategories.insert(category, at: 0)
        }
        persistPreferences()
        syncWindowGeometry()
    }

    public func persistPreferences() {
        AxolotlStorage.save(preferences, to: prefsURL)
    }

    public func pulse(_ kind: HaloPulseKind) {
        guard preferences.enableHalo else { return }
        haloKind = kind
        haloToken = UUID()
    }

    public func syncWindowGeometry() {
        let needsKeyboard = expansionState == .expanded && (activeCategory == .arcade || activeCategory == .tools)
        windowController.updateWindowFrame(
            for: currentContentSize,
            state: expansionState,
            requestKeyFocus: needsKeyboard
        )
    }

    private func wakeForExternalDrop() {
        if !preferences.enabledCategories.contains(.shelf) {
            preferences.enabledCategories.append(.shelf)
        }
        activeCategory = .shelf
        activeGameID = nil
        triggerLiquidBounce(sag: 11)
        withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
            expansionState = .expanded
        }
        pulse(.drop)
        syncWindowGeometry()
    }

    private func handleSwipe(_ direction: NotchSwipeDirection) {
        switch direction {
        case .down:
            if expansionState == .collapsed {
                peek()
            } else if expansionState == .peeking {
                expand(to: activeCategory)
            }
        case .up:
            collapse(force: true)
        case .left, .right:
            guard expansionState != .collapsed else { return }
            let delta = direction == .left ? 1 : -1

            if expansionState == .expanded && activeCategory == .arcade && activeGameID == nil {
                let candidate = selectedGameIndex + delta
                if ArcadeCatalog.games.indices.contains(candidate) {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        selectedGameIndex = candidate
                    }
                    triggerLiquidBounce(sag: 4)
                    pulse(.hover)
                    return
                }
            }

            let categories = visibleCategories
            guard let currentIdx = categories.firstIndex(of: activeCategory), !categories.isEmpty else { return }
            let nextIdx = (currentIdx + delta + categories.count) % categories.count
            selectCategory(categories[nextIdx])
        }
    }

    private func triggerLiquidBounce(sag: CGFloat) {
        guard preferences.enableLiquidElasticity else { return }
        sagResetTask?.cancel()
        withAnimation(.spring(response: 0.22, dampingFraction: 0.55)) {
            dropletSag = sag
        }
        let reset = DispatchWorkItem { [weak self] in
            withAnimation(.spring(response: 0.38, dampingFraction: 0.68)) {
                self?.dropletSag = 0
            }
        }
        sagResetTask = reset
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: reset)
    }
}
