import AppKit
import Combine
import AxolotlCore
import AxolotlKit
import AxolotlModules
import SwiftUI

@MainActor
public final class AxolotlCoordinator: ObservableObject {
    public static let standardExpandedWidth: CGFloat = 564

    @Published public var preferences: AxolotlPreferences
    @Published public private(set) var catalog: LocalizationCatalog
    @Published public var expansionState: NotchExpansionState = .collapsed {
        didSet {
            if oldValue != .expanded, expansionState == .expanded, !discreet, visibleCategories.contains(.books) {
                library.reader.restore()
            }
        }
    }
    @Published public var activeCategory: AxolotlCategory = .arcade
    @Published public var categorySlideEdge: Edge = .trailing
    @Published public var isPinned: Bool = false
    @Published public var selectedGameIndex: Int = 0
    @Published public var activeGameID: String? = nil

    @Published public private(set) var metrics: NotchScreenMetrics = NotchScreenMetrics.detect()
    @Published public private(set) var displays: [NotchDisplayState] = []
    @Published public private(set) var hoverDisplayID: String?
    @Published public private(set) var expandedDisplayID: String?
    @Published public var haloKind: HaloPulseKind = .idle
    @Published public var haloToken: UUID = UUID()
    @Published public var dropletSag: CGFloat = 0
    @Published public var swipeSkew: CGFloat = 0

    let library = BookLibrary()
    @Published var accent = (UserDefaults.standard.object(forKey: "appearance.rgb") as? Int).map(AccentColor.init(rgb:)) {
        didSet { UserDefaults.standard.set(accent?.rgb, forKey: "appearance.rgb") }
    }

    let nearby = NearbyMatch()
    let terminal = TerminalWorkspace()
    @Published var toolTab = ActiveToolTab.shortcuts {
        didSet {
            if oldValue != toolTab { syncWindowGeometry() }
        }
    }
    private let weather = WeatherLayer()
    @Published var widgetWeather = UserDefaults.standard.bool(forKey: "weather.widgets") {
        didSet {
            UserDefaults.standard.set(widgetWeather, forKey: "weather.widgets")
            weather.display(effect, widgets: widgetWeather)
        }
    }
    @Published var effect: WeatherEffect = .off {
        didSet { weather.display(effect, widgets: widgetWeather) }
    }
    let system = SystemIndicators()
    @Published var friendVisible = !UserDefaults.standard.bool(forKey: "friend.hidden") {
        didSet {
            UserDefaults.standard.set(!friendVisible, forKey: "friend.hidden")
            syncWindowGeometry()
        }
    }
    let clips = ClipboardHistory()
    let agents = AgentActivity()
    let upcoming = UpcomingStore()
    let media = MediaStore()
    let activity = LiveActivityStore()
    private var observations = Set<AnyCancellable>()
    public let shelfStore = ShelfStore()
    public let colorStore = ColorPickerStore()
    public let shortcutsStore = ShortcutsStore()

    private var _tarotSession: TarotSession?
    private var _hangmanSession: HangmanSession?
    private var _checkersSession: CheckersSession?
    private var _battleshipSession: BattleshipSession?
    private var pinStateBeforeGame: Bool?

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

    public var checkersSession: CheckersSession {
        if let existing = _checkersSession {
            return existing
        }
        let created = CheckersSession()
        _checkersSession = created
        return created
    }

    public var battleshipSession: BattleshipSession {
        if let existing = _battleshipSession {
            return existing
        }
        let created = BattleshipSession()
        _battleshipSession = created
        return created
    }

    private let prefsURL = AxolotlStorage.fileURL(named: "preferences.json")
    private let windowController = NotchWindowController()
    private let gestureMonitor = NotchGestureMonitor()
    private var displayStates: [String: NotchDisplayState] = [:]
    private var spaceObserver: NSObjectProtocol?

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

    @Published var transparentWhenCollapsed = UserDefaults.standard.bool(forKey: "appearance.transparentWhenCollapsed") {
        didSet { UserDefaults.standard.set(transparentWhenCollapsed, forKey: "appearance.transparentWhenCollapsed") }
    }

    @Published var discreet = UserDefaults.standard.bool(forKey: "appearance.discreet") {
        didSet {
            UserDefaults.standard.set(discreet, forKey: "appearance.discreet")
            clips.suspended = discreet || !visibleCategories.contains(.tools)
            if discreet { DesktopPet.shared.stop(); collapse(force: true) }
            syncWindowGeometry()
        }
    }

    var quickFavorites: [String] {
        guard !discreet, visibleCategories.contains(.tools), activeCategory != .tools else { return [] }
        return Array(shortcutsStore.quickActions.prefix(4))
    }

    func runFavorite(_ name: String) {
        shortcutsStore.run(name, catalog: catalog) { [weak self] ok in
            self?.system.show(NotchNotice(symbol: "bolt.fill", key: ok ? "shortcut_ok" : "shortcut_error"))
        }
    }

    var expandedPlayback: Bool {
        !discreet && media.hasTrack && activeCategory != .media && visibleCategories.contains(.media)
    }

    var showTrack: Bool {
        !discreet && media.hasTrack && media.showTrack && (!media.playing || media.captionCount == 0)
    }

    var visibleNotice: NotchNotice? {
        guard let notice = system.notice, !discreet || notice.percent != nil else { return nil }
        return notice
    }

    var hasCompactStatus: Bool {
        visibleNotice != nil || (!discreet && (system.banner != nil || system.firstUnread != nil)) ||
            (media.hasTrack && (activity.end != nil || activity.paused != nil || activity.done))
    }

    public func contentSize(for metrics: NotchScreenMetrics, state: NotchExpansionState? = nil) -> CGSize {
        let design = designSize(for: metrics, state: state)
        return metrics.fittedSize(design)
    }

    func designSize(for metrics: NotchScreenMetrics, state: NotchExpansionState? = nil) -> CGSize {
        let effective = state ?? expansionState
        let notchBand: CGFloat = metrics.hasHardwareNotch ? metrics.closedHeight : 0
        switch effective {
        case .collapsed, .peeking:
            let captions = !discreet && media.playing ? media.captionCount : 0
            let hoverRow = effective == .peeking && !discreet && media.hasTrack ? 1 : 0
            let rows = CGFloat(hoverRow + (hasCompactStatus ? 1 : 0) + (showTrack ? 1 : 0) + (discreet || upcoming.item == nil ? 0 : 1))
            let padding = rows > 0 || captions > 0 ? 6.0 : 0.0
            let extraHeight = rows * 22 + CGFloat(captions * 18) + padding
            let sideSpace: CGFloat = media.hasTrack || visibleCategories.contains(.tools) ? 202 : (friendVisible || system.notice != nil || activity.hasBadge || hasCompactStatus ? 166 : 0)
            let peek: CGFloat = effective == .peeking ? 8 : 0
            return CGSize(width: max(extraHeight > 0 ? 414 : 0, metrics.closedWidth + sideSpace) + peek,
                          height: metrics.closedHeight + extraHeight + peek)
        case .expanded:
            let topClearance = notchBand + 6 + (quickFavorites.isEmpty ? 0 : 31) + (expandedPlayback ? 56 : 0)
            let width = Self.standardExpandedWidth
            switch activeCategory {
            case .arcade:
                if let activeGameID,
                   let descriptor = ArcadeCatalog.games.first(where: { $0.id == activeGameID }) {
                    return CGSize(
                        width: width,
                        height: descriptor.preferredExpandedSize.height + topClearance
                    )
                }
                return CGSize(width: width, height: 417 + topClearance)
            case .media:
                return CGSize(width: width, height: 441 + topClearance)
            case .settings:
                return CGSize(width: width, height: 463 + topClearance)
            case .today:
                return CGSize(width: width, height: 422 + topClearance)
            case .tools:
                if toolTab == .terminal { return CGSize(width: 660, height: 510 + topClearance) }
                if toolTab == .camera { return CGSize(width: width, height: 435 + topClearance) }
                return CGSize(width: width, height: 360 + topClearance)
            case .books:
                return CGSize(width: 638, height: 478 + topClearance)
            case .shelf:
                return CGSize(width: width, height: 282 + topClearance)
            }
        }
    }

    public var currentContentSize: CGSize {
        contentSize(for: metrics, state: expansionState)
    }

    public func expansionState(for displayID: String) -> NotchExpansionState {
        switch expansionState {
        case .collapsed:
            return .collapsed
        case .peeking:
            return displayID == hoverDisplayID ? .peeking : .collapsed
        case .expanded:
            return displayID == expandedDisplayID ? .expanded : .collapsed
        }
    }

    private func upsertDisplayState(for info: NotchDisplayInfo) -> NotchDisplayState {
        if let existing = displayStates[info.id] {
            if existing.metrics != info.metrics {
                existing.metrics = info.metrics
            }
            return existing
        }
        let state = NotchDisplayState(id: info.id, metrics: info.metrics)
        displayStates[info.id] = state
        return state
    }

    private func preferredMetrics(from infos: [NotchDisplayInfo]) -> NotchScreenMetrics {
        if let notched = infos.first(where: { $0.metrics.hasHardwareNotch }) {
            return notched.metrics
        }
        if let mouseID = windowController.displayID(underCursor: NSEvent.mouseLocation),
           let hovered = infos.first(where: { $0.id == mouseID }) {
            return hovered.metrics
        }
        return infos.first?.metrics ?? NotchScreenMetrics.detect()
    }

    private func handleDisplaysChanged(_ infos: [NotchDisplayInfo]) {
        let incoming = Set(infos.map(\.id))
        let stale = displayStates.keys.filter { !incoming.contains($0) }
        for id in stale {
            displayStates.removeValue(forKey: id)
        }
        displays = infos.map { upsertDisplayState(for: $0) }
        if let expandedDisplayID, !incoming.contains(expandedDisplayID) {
            self.expandedDisplayID = nil
            hoverDisplayID = nil
            if expansionState != .collapsed {
                collapse(force: true)
            }
        }
        if let hoverDisplayID, !incoming.contains(hoverDisplayID) {
            self.hoverDisplayID = nil
        }
        metrics = preferredMetrics(from: infos)
        syncWindowGeometry()
    }

    private func resolveDisplayID(_ explicit: String?) -> String? {
        if let explicit, displayStates[explicit] != nil {
            return explicit
        }
        if let hoverDisplayID, displayStates[hoverDisplayID] != nil {
            return hoverDisplayID
        }
        if let expandedDisplayID, displayStates[expandedDisplayID] != nil {
            return expandedDisplayID
        }
        if let mouseID = windowController.displayID(underCursor: NSEvent.mouseLocation),
           displayStates[mouseID] != nil {
            return mouseID
        }
        if let notched = displays.first(where: { $0.metrics.hasHardwareNotch }) {
            return notched.id
        }
        return displays.first?.id
    }

    public func start() {
        library.reader.notchBottom = { [weak self] screen in
            let metrics = NotchScreenMetrics.detect(for: screen)
            let height = self?.contentSize(for: metrics, state: .collapsed).height ?? metrics.closedHeight
            return screen.frame.maxY - metrics.topInset - height
        }
        shortcutsStore.track(NSWorkspace.shared.frontmostApplication)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] event in
                self?.shortcutsStore.track(event.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
            }.store(in: &observations)
        Publishers.CombineLatest3(shortcutsStore.$favorites, shortcutsStore.$pins, shortcutsStore.$context)
            .dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in
            if self?.expansionState == .expanded { self?.syncWindowGeometry() }
            self?.objectWillChange.send()
        }.store(in: &observations)
        activity.start()
        system.start()
        upcoming.enabled = visibleCategories.contains(.today)
        clips.suspended = discreet || !visibleCategories.contains(.tools)
        media.detectionEnabled = visibleCategories.contains(.media)
        upcoming.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            self?.objectWillChange.send()
            self?.syncCompactWindows()
        }.store(in: &observations)
        system.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            self?.objectWillChange.send()
            self?.syncCompactWindows()
        }.store(in: &observations)
        activity.$done.filter { $0 }.sink { [weak self] _ in
            self?.system.show(NotchNotice(symbol: "timer", key: "focus_done"))
            self?.pulse(.success)
        }.store(in: &observations)
        activity.$plugged.dropFirst().sink { [weak self] connected in
            self?.system.show(NotchNotice(symbol: connected ? "bolt.fill" : "battery.50percent", key: connected ? "ac_on" : "ac_off"))
        }.store(in: &observations)
        agents.onSignal = { [weak self] state in
            guard let self, self.visibleCategories.contains(.tools), !self.discreet else { return }
            self.system.show(NotchNotice(symbol: "cpu", key: "agent_" + state.rawValue))
            self.pulse(state == .waiting ? .alert : state == .done ? .success : .hover)
        }
        media.$title.map { !$0.isEmpty }.removeDuplicates().dropFirst()
            .receive(on: RunLoop.main).sink { [weak self] _ in
                guard let self, self.expansionState == .expanded else { return }
                self.syncWindowGeometry()
            }.store(in: &observations)
        activity.objectWillChange.merge(with: shelfStore.objectWillChange, media.objectWillChange, agents.objectWillChange)
            .throttle(for: .milliseconds(50), scheduler: RunLoop.main, latest: true)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
                self?.syncCompactWindows()
            }.store(in: &observations)
        windowController.onDisplaysChanged = { [weak self] infos in
            self?.handleDisplaysChanged(infos)
        }
        windowController.onPointerZoneChanged = { [weak self] zone, displayID in
            self?.handlePointerZoneChanged(zone, displayID: displayID)
        }
        windowController.onExternalDragNearNotch = { [weak self] displayID in
            self?.wakeForExternalDrop(on: displayID)
        }
        windowController.onOutsideClick = { [weak self] in
            guard let self else { return }
            if !self.isPinned && self.expansionState != .collapsed {
                self.collapse()
            }
        }

        windowController.install { [weak self] info in
            guard let self else { return AnyView(EmptyView()) }
            let state = self.upsertDisplayState(for: info)
            return AnyView(NotchRootView(coordinator: self, display: state))
        }

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleActiveSpaceChanged()
            }
        }

        gestureMonitor.isPanelUnderCursor = { [weak self] in
            guard let self, self.preferences.gesturesEnabled else { return false }
            return self.windowController.isCursorInsideActivePanel(extraMargin: 0)
        }
        gestureMonitor.allowVertical = { [weak self] in
            guard let self else { return false }
            return self.expansionState != .expanded || self.pointerInHeader
        }
        gestureMonitor.allowHorizontal = { [weak self] in
            guard let self else { return false }
            return (self.activeCategory == .arcade && self.activeGameID == nil) || self.pointerInHeader
        }
        gestureMonitor.onSwipeDragDelta = { [weak self] delta in
            guard let self, self.preferences.enableLiquidElasticity else { return }
            withAnimation(.interactiveSpring(response: 0.16, dampingFraction: 0.72)) {
                self.swipeSkew = delta
            }
        }
        gestureMonitor.onSwipe = { [weak self] direction in
            self?.handleSwipe(direction)
        }
        gestureMonitor.onEscape = { [weak self] in
            guard let self, self.expansionState == .expanded, NSApp.keyWindow is KeyableNotchPanel else { return false }
            if self.activeCategory == .tools && self.toolTab == .terminal { return false }
            self.collapse(force: true)
            return true
        }
        gestureMonitor.start()
        syncWindowGeometry()
    }

    private var pointerInHeader: Bool {
        guard let id = expandedDisplayID, let metrics = displayStates[id]?.metrics else { return false }
        let top = metrics.topInset + (metrics.hasHardwareNotch ? metrics.closedHeight : 0)
        return metrics.screenFrame.maxY - NSEvent.mouseLocation.y <= top + 46
    }

    func openTool(_ tool: ActiveToolTab, displayID: String? = nil) {
        guard visibleCategories.contains(.tools) else { return }
        toolTab = tool
        expand(to: .tools, on: displayID)
        if tool == .shortcuts { syncWindowGeometry(focusShortcuts: true) }
    }

    public func toggleExpanded() {
        if expansionState == .expanded {
            collapse(force: true)
        } else {
            expand(to: activeCategory)
        }
    }

    public func expand(to category: AxolotlCategory? = nil, on displayID: String? = nil) {
        hoverOpenTask?.cancel()
        hoverCloseTask?.cancel()
        if expansionState != .expanded && (system.badges || system.banners) { system.refreshDock() }
        if let category, visibleCategories.contains(category) {
            if category != .arcade && activeGameID != nil { setActiveGame(nil) }
            activeCategory = category
        }
        expandedDisplayID = resolveDisplayID(displayID)
        triggerLiquidBounce(sag: 8)
        withAnimation(.spring(response: 0.40, dampingFraction: 0.78)) {
            expansionState = .expanded
        }
        pulse(.switchCategory)
        syncWindowGeometry()
    }

    public func peek() {
        guard expansionState == .collapsed else { return }
        triggerLiquidBounce(sag: 4)
        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
            expansionState = .peeking
        }
        pulse(.hover)
        syncWindowGeometry()
    }

    public func collapse(force: Bool = false) {
        hoverOpenTask?.cancel()
        hoverCloseTask?.cancel()
        if !force && (NSApp.modalWindow != nil || NSColorPanel.sharedColorPanelExists && NSColorPanel.shared.isVisible || NSApp.windows.contains(where: { $0 is NSOpenPanel && $0.isVisible })) { return }
        if isPinned && !force { return }
        if !force && windowController.isCursorInsidePanel() { return }
        if force {
            isPinned = false
            pinStateBeforeGame = nil
        }
        expandedDisplayID = nil
        if toolTab == .camera { toolTab = .shortcuts }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
            expansionState = .collapsed
            swipeSkew = 0
            dropletSag = 0
        }
        syncWindowGeometry()
    }

    public func handlePointerZoneChanged(_ zone: PointerNotchZone, displayID: String?) {
        hoverOpenTask?.cancel()
        hoverCloseTask?.cancel()

        switch zone {
        case .approaching:
            guard preferences.openOnHover else { return }
            if let displayID {
                hoverDisplayID = displayID
            }
            if expansionState == .collapsed {
                peek()
            }
        case .insideNotch:
            guard preferences.openOnHover else { return }
            if let displayID {
                hoverDisplayID = displayID
            }
            if expansionState != .expanded || expandedDisplayID != displayID {
                let target = displayID
                let task = DispatchWorkItem { [weak self] in
                    guard let self, let target else { return }
                    if self.windowController.currentPointerZone(for: target) == .insideNotch {
                        guard !self.discreet, DesktopPet.shared.mode != "hunter", self.activeCategory != .tools || ![.terminal, .clipboard, .agents].contains(self.toolTab) else { return }
                        self.expand(to: self.activeCategory, on: target)
                    }
                }
                hoverOpenTask = task
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: task)
            }
        case .outside:
            hoverDisplayID = nil
            if expansionState == .peeking {
                collapse(force: true)
                return
            }
            guard !isPinned, expansionState == .expanded else { return }
            let task = DispatchWorkItem { [weak self] in
                guard let self else { return }
                if !self.isPinned && !self.windowController.isCursorInsidePanel() {
                    self.collapse()
                }
            }
            hoverCloseTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: task)
        }
    }

    public func selectCategory(_ category: AxolotlCategory, slideEdge: Edge? = nil) {
        guard visibleCategories.contains(category) else { return }
        if activeCategory != category {
            if let slideEdge {
                categorySlideEdge = slideEdge
            } else if let oldIdx = visibleCategories.firstIndex(of: activeCategory),
                      let newIdx = visibleCategories.firstIndex(of: category) {
                categorySlideEdge = newIdx >= oldIdx ? .trailing : .leading
            }
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                activeCategory = category
                if category != .arcade && activeGameID != nil {
                    setActiveGame(nil)
                }
            }
            triggerLiquidBounce(sag: 4)
            pulse(.switchCategory)
        }
        if expansionState != .expanded {
            expandedDisplayID = resolveDisplayID(nil)
            withAnimation(.spring(response: 0.40, dampingFraction: 0.78)) {
                expansionState = .expanded
            }
        }
        syncWindowGeometry()
    }

    public func setActiveGame(_ gameID: String?) {
        let previous = activeGameID
        if gameID != nil && previous == nil {
            // Auto-pin when entering a game so gameplay never collapses
            pinStateBeforeGame = isPinned
            isPinned = true
        } else if gameID == nil && previous != nil {
            if let restored = pinStateBeforeGame {
                isPinned = restored
                pinStateBeforeGame = nil
            }
        }

        withAnimation(.spring(response: 0.38, dampingFraction: 0.80)) {
            activeGameID = gameID
        }
        if previous == "tarot" && gameID == nil && (_tarotSession?.cards.isEmpty ?? true) {
            TarotArtCache.shared.evictAll()
        }
        syncWindowGeometry()
    }

    public func togglePin() {
        isPinned.toggle()
        pinStateBeforeGame = nil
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

    public func setGameSoundsEnabled(_ enabled: Bool) {
        preferences.gameSoundsEnabled = enabled
        persistPreferences()
    }

    public func toggleCategoryEnabled(_ category: AxolotlCategory) {
        guard category.isOptional else { return }
        if preferences.enabledCategories.contains(category) {
            if category == .arcade { DesktopPet.shared.stop() }
            if category == .media { media.stop() }
            if category == .arcade { nearby.leave() }
            if category == .today { activity.stop() }
            preferences.enabledCategories.removeAll { $0 == category }
            if activeCategory == category {
                activeCategory = visibleCategories.first ?? .settings
            }
        } else {
            preferences.enabledCategories.insert(category, at: 0)
        }
        upcoming.enabled = visibleCategories.contains(.today)
        clips.suspended = discreet || !visibleCategories.contains(.tools)
        media.detectionEnabled = visibleCategories.contains(.media)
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

    private func syncCompactWindows() {
        for (id, state) in displayStates where expansionState(for: id) != .expanded {
            let mode = expansionState(for: id)
            windowController.updatePanel(displayID: id, contentSize: contentSize(for: state.metrics, state: mode),
                                         state: mode, requestKeyFocus: false)
        }
    }

    public func syncWindowGeometry(focusShortcuts: Bool = false) {
        for (id, state) in displayStates {
            let effective = expansionState(for: id)
            let size = contentSize(for: state.metrics, state: effective)
            let needsKeyboard = effective == .expanded && (
                (activeCategory == .arcade && ["hangman", "pearls", "cenote", "rhythm", "checkers", "battleship"].contains(activeGameID ?? "")) ||
                (activeCategory == .tools && (toolTab == .terminal || toolTab == .clipboard || focusShortcuts))
            )
            windowController.updatePanel(
                displayID: id,
                contentSize: size,
                state: effective,
                requestKeyFocus: needsKeyboard
            )
        }
    }

    private func handleActiveSpaceChanged() {
        windowController.resetPointerTracking()
        hoverDisplayID = nil
        if expansionState != .collapsed && !isPinned {
            collapse(force: true)
        }
    }

    private func wakeForExternalDrop(on displayID: String) {
        guard preferences.enabledCategories.contains(.shelf) else { return }
        activeCategory = .shelf
        if activeGameID != nil {
            setActiveGame(nil)
        }
        expandedDisplayID = resolveDisplayID(displayID)
        if let expandedDisplayID {
            hoverDisplayID = expandedDisplayID
        }
        triggerLiquidBounce(sag: 11)
        withAnimation(.spring(response: 0.36, dampingFraction: 0.74)) {
            expansionState = .expanded
        }
        pulse(.drop)
        syncWindowGeometry()
    }

    private func handleSwipe(_ direction: NotchSwipeDirection) {
        switch direction {
        case .down:
            if expansionState != .expanded {
                expand(to: activeCategory, on: windowController.displayID(underCursor: NSEvent.mouseLocation))
            }
        case .up:
            collapse(force: true)
        case .left, .right:
            guard expansionState == .expanded else { return }
            let delta = direction == .left ? 1 : -1

            if activeCategory == .arcade && activeGameID == nil {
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
            selectCategory(categories[nextIdx], slideEdge: delta > 0 ? .trailing : .leading)
        }
    }

    private func triggerLiquidBounce(sag: CGFloat) {
        guard preferences.enableLiquidElasticity else { return }
        sagResetTask?.cancel()
        withAnimation(.spring(response: 0.22, dampingFraction: 0.56)) {
            dropletSag = sag
        }
        let reset = DispatchWorkItem { [weak self] in
            withAnimation(.spring(response: 0.38, dampingFraction: 0.70)) {
                self?.dropletSag = 0
            }
        }
        sagResetTask = reset
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: reset)
    }
}
