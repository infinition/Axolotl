import AppKit
import AxolotlCore
import AxolotlKit
import AxolotlModules
import SwiftUI
import UniformTypeIdentifiers

public struct NotchRootView: View {
    @ObservedObject public var coordinator: AxolotlCoordinator
    @ObservedObject public var display: NotchDisplayState
    @State private var isDropHovering = false

    private var transparentWhenCollapsed: Bool {
        effectiveState == .collapsed && !display.metrics.hasHardwareNotch && coordinator.transparentWhenCollapsed
    }

    private var palette: AxolotlPalette {
        coordinator.preferences.theme.palette.customized(coordinator.accent)
    }

    private var effectiveState: NotchExpansionState {
        coordinator.expansionState(for: display.id)
    }

    private var contentSize: CGSize {
        coordinator.contentSize(for: display.metrics, state: effectiveState)
    }

    private var isExpanded: Bool {
        effectiveState == .expanded
    }

    private var liquidShape: NotchLiquidShape {
        let earRadius: CGFloat = switch effectiveState {
        case .collapsed: 10
        case .peeking: 14
        case .expanded: 20
        }
        let cornerRadius: CGFloat = switch effectiveState {
        case .collapsed: 12
        case .peeking: 16
        case .expanded: 26
        }
        return NotchLiquidShape(
            topEarRadius: earRadius,
            bottomCornerRadius: cornerRadius,
            dropletSag: coordinator.preferences.enableLiquidElasticity ? (isDropHovering ? 11 : coordinator.dropletSag) : 0,
            horizontalSkew: coordinator.preferences.enableLiquidElasticity ? coordinator.swipeSkew : 0,
            isAttachedToTop: display.metrics.topInset == 0
        )
    }

    private var rimShape: NotchLiquidRimShape {
        NotchLiquidRimShape(base: liquidShape)
    }

    public var body: some View {
        ZStack(alignment: .top) {
            Color.clear

            let design = coordinator.designSize(for: display.metrics, state: effectiveState)
            notchContainer
                .frame(width: design.width, height: design.height, alignment: .top)
                .scaleEffect(contentSize.width / max(1, design.width), anchor: .top)
                .frame(width: contentSize.width, height: contentSize.height, alignment: .top)
                .background {
                    if !isExpanded && !coordinator.discreet && coordinator.media.playing && coordinator.media.captionCount > 0 {
                        let top = display.metrics.closedHeight
                        let bottom = top + CGFloat(coordinator.media.captionCount * 18) + 2
                        notchSurface.mask(alignment: .top) {
                            VStack(spacing: 0) {
                                Color.white.frame(height: top)
                                Color.white.opacity(coordinator.media.backdrop).frame(height: bottom - top)
                                Color.white.opacity(coordinator.hasCompactStatus || coordinator.upcoming.item != nil ? 1 : coordinator.media.backdrop)
                            }
                        }
                    } else { notchSurface }
                }
                .clipShape(liquidShape)
                .overlay(
                    rimShape
                        .stroke(
                            isDropHovering
                                ? palette.secondaryAccent.opacity(0.90)
                                : ((transparentWhenCollapsed || (effectiveState == .collapsed && display.metrics.hasHardwareNotch)) ? .clear : palette.border),
                            style: StrokeStyle(lineWidth: isDropHovering ? 1.6 : 0.85, lineCap: .round, lineJoin: .round)
                        )
                )
                .overlay(
                    NotchHaloOverlay(
                        shape: liquidShape,
                        pulseKind: isDropHovering ? .drop : coordinator.haloKind,
                        pulseToken: coordinator.haloToken,
                        isEnabled: coordinator.preferences.enableHalo,
                        accentColor: palette.accent
                    )
                )
                .shadow(
                    color: .black.opacity(isExpanded ? 0.52 : (effectiveState == .peeking ? 0.28 : 0)),
                    radius: isExpanded ? 24 : 8,
                    y: isExpanded ? 12 : 4
                )
                .padding(.top, display.metrics.topInset)
                .onDrop(of: [UTType.fileURL], isTargeted: $isDropHovering) { providers in
                    handleDirectNotchDrop(providers)
                }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .tint(palette.accent)
        .environment(\.locale, coordinator.catalog.language.locale)
        .animation(.spring(response: 0.40, dampingFraction: 0.78), value: effectiveState)
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: coordinator.activeGameID)
        .onChange(of: isDropHovering) { _, targeted in
            if targeted && coordinator.visibleCategories.contains(.shelf) {
                coordinator.expand(to: .shelf, on: display.id)
                coordinator.pulse(.drop)
            }
        }
    }

    @ViewBuilder
    private var notchSurface: some View {
        if transparentWhenCollapsed {
            Color.clear
        } else if coordinator.preferences.theme == .liquidGlass {
            glassSurface
        } else if coordinator.preferences.theme == .obsidian {
            liquidShape.fill(Color.black)
        } else {
            liquidShape.fill(palette.surface)
        }
    }

    private var glassSurface: some View {
        liquidShape
            .fill(.ultraThinMaterial)
            .overlay(liquidShape.fill(Color.black.opacity(0.74)))
    }

    private var notchContainer: some View {
        ZStack(alignment: .top) {
            if !isExpanded {
                VStack(spacing: 0) {
                    collapsedOrPeekingContent.frame(height: display.metrics.closedHeight)
                    if coordinator.showTrack {
                        Button { coordinator.expand(to: .media, on: display.id) } label: {
                            HStack(spacing: 6) {
                                Text(coordinator.media.title).foregroundStyle(palette.foreground)
                                if !coordinator.media.artist.isEmpty {
                                    Text(coordinator.media.artist).foregroundStyle(palette.muted)
                                }
                            }.lineLimit(1).padding(.horizontal, 18)
                        }.buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).frame(height: 22)
                    }
                    if !coordinator.discreet && coordinator.media.playing && coordinator.media.captionCount > 0 {
                        CaptionView(media: coordinator.media)
                    }
                    if effectiveState == .peeking && !coordinator.discreet && coordinator.media.hasTrack {
                        HStack(spacing: 12) {
                            Button { coordinator.expand(to: .media, on: display.id) } label: {
                                Label(coordinator.media.systemName.isEmpty ? coordinator.catalog.text("media_" + coordinator.media.source.rawValue) : coordinator.media.systemName, systemImage: "waveform")
                            }
                            if let other = coordinator.media.alternative {
                                Button(other) { coordinator.media.connect(.system) }
                            }
                            if coordinator.visibleCategories.contains(.tools) {
                                directTool(.shortcuts, icon: "bolt.horizontal.fill", key: "tools_shortcuts")
                                directTool(.terminal, icon: "terminal", key: "tools_terminal")
                            }
                        }.font(.caption).buttonStyle(.plain).foregroundStyle(palette.accent).frame(height: 22)
                    }
                    if coordinator.hasCompactStatus { compactStatus.frame(height: 22) }
                    if !coordinator.discreet, let event = coordinator.upcoming.item {
                        meetingRow(event).frame(height: 22)
                    }
                }
                .transition(.opacity)
            }

            // Expanded content stays fixed-width and glides smoothly out of the notch
            if isExpanded {
                expandedContent
                    .frame(width: coordinator.designSize(for: display.metrics, state: .expanded).width, alignment: .top)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private var friend: some View {
        NotchFriend(awake: effectiveState != .collapsed, music: coordinator.media.playing,
                    waiting: needsAttention, pulse: coordinator.haloKind, token: coordinator.haloToken, accent: coordinator.accent)
            .frame(width: 42, height: 27)
            .accessibilityLabel(coordinator.catalog.text("app_name"))
    }

    private var needsAttention: Bool {
        !coordinator.discreet && coordinator.visibleCategories.contains(.tools) && coordinator.agents.priority?.state == .waiting
    }

    private var collapsedOrPeekingContent: some View {
        HStack(spacing: 4) {
            if coordinator.friendVisible { friend }
            if coordinator.media.hasTrack {
                Button { coordinator.expand(to: .media, on: display.id) } label: {
                    if coordinator.discreet { Image(systemName: "music.note") }
                    else { CoverView(media: coordinator.media, size: min(display.metrics.closedHeight - 5, 28)) }
                }
            } else if let notice = coordinator.visibleNotice {
                Image(systemName: notice.symbol).foregroundStyle(palette.secondaryAccent)
            } else if coordinator.activity.hasBadge {
                Image(systemName: coordinator.activity.symbol).foregroundStyle(palette.secondaryAccent)
            } else if coordinator.activeGameID != nil {
                Image(systemName: "gamecontroller.fill").foregroundStyle(palette.accent)
            }
            Spacer(minLength: 0)
            if !display.metrics.hasHardwareNotch {
                Text(!coordinator.discreet && coordinator.media.hasTrack ? coordinator.media.title : coordinator.catalog.text("app_name"))
                    .lineLimit(1).frame(maxWidth: 140)
                Spacer(minLength: 0)
            }
            if coordinator.media.hasTrack {
                CompactPlayback(media: coordinator.media, palette: palette, catalog: coordinator.catalog)
            } else if coordinator.activity.end != nil || coordinator.activity.paused != nil || coordinator.activity.done {
                timerLink
            } else if !coordinator.shelfStore.items.isEmpty {
                Label(coordinator.shelfStore.items.count.formatted(), systemImage: "tray.full.fill")
            } else if coordinator.visibleCategories.contains(.tools) {
                HStack(spacing: 3) {
                    directTool(.shortcuts, icon: "bolt.horizontal.fill", key: "tools_shortcuts")
                    directTool(.terminal, icon: "terminal", key: "tools_terminal")
                    if let battery = coordinator.activity.battery {
                        Text(coordinator.catalog.format("power_level", battery)).monospacedDigit()
                    }
                }
            } else if coordinator.activity.hasBadge {
                ActivityLabel(activity: coordinator.activity, catalog: coordinator.catalog).frame(width: 50)
            } else if effectiveState == .peeking {
                Image(systemName: "chevron.down")
            }
        }
        .font(.system(size: 10, weight: .semibold, design: .rounded))
        .foregroundStyle(palette.foreground)
        .buttonStyle(.plain)
        .padding(.horizontal, 15)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            coordinator.expand(to: coordinator.activeCategory, on: display.id)
        }
    }

    private var timerLink: some View {
        Button { coordinator.expand(to: .today, on: display.id) } label: {
            ActivityLabel(activity: coordinator.activity, catalog: coordinator.catalog).frame(width: 54)
        }
    }

    private var compactStatus: some View {
        HStack(spacing: 12) {
            if let notice = coordinator.visibleNotice {
                if notice.key == "agent_waiting" {
                    Button { coordinator.openTool(.agents, displayID: display.id) } label: {
                        Label(coordinator.catalog.text(notice.key), systemImage: notice.symbol).foregroundStyle(.orange)
                    }
                } else {
                    Label(coordinator.catalog.text(notice.key), systemImage: notice.symbol)
                }
                if let level = notice.percent {
                    ProgressView(value: Double(level), total: 100).controlSize(.small)
                        .tint(palette.secondaryAccent).frame(width: 56)
                    Text(coordinator.catalog.format("power_level", level))
                }
            }
            if !coordinator.discreet, let banner = coordinator.system.banner {
                bannerButton(banner)
            }
            if !coordinator.discreet {
                ForEach(coordinator.system.unread.keys.sorted().filter { $0 != coordinator.system.banner?.appID }.prefix(3), id: \.self) { id in
                    Button { openApp(id) } label: {
                        HStack(spacing: 3) {
                            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 16, height: 16)
                            } else { Image(systemName: "bell.badge.fill") }
                            Text(coordinator.system.unread[id] ?? "")
                        }
                    }
                }
            }
            if coordinator.media.hasTrack && (coordinator.activity.end != nil || coordinator.activity.paused != nil || coordinator.activity.done) {
                timerLink
            }
        }
        .buttonStyle(.plain).foregroundStyle(palette.secondaryAccent)
        .font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
        .padding(.horizontal, 15)
    }

    private func meetingRow(_ event: AgendaItem) -> some View {
        HStack(spacing: 9) {
            Button { coordinator.expand(to: .today, on: display.id) } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar").foregroundStyle(event.color)
                    Text(!coordinator.discreet && coordinator.upcoming.titles ? event.title : coordinator.catalog.text("cal_meeting"))
                        .lineLimit(1)
                    if event.start > Date() {
                        Text(event.start, style: .relative).foregroundStyle(palette.accent).fixedSize()
                    } else { Text(coordinator.catalog.text("cal_current")).foregroundStyle(palette.accent) }
                }
            }
            if let url = event.meeting {
                Button { NSWorkspace.shared.open(url) } label: {
                    Label(coordinator.catalog.text("cal_join"), systemImage: "video.fill").foregroundStyle(palette.secondaryAccent)
                }.help(url.host ?? "")
            }
        }
        .padding(.horizontal, 16)
        .font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.foreground)
        .buttonStyle(.plain)
    }

    private func bannerButton(_ banner: BannerKind) -> some View {
        Button { openApp(banner.appID) } label: {
            Label(coordinator.catalog.text(banner.key), systemImage: banner.symbol)
                .font(.system(size: 11, weight: .semibold)).lineLimit(1)
                .foregroundStyle(palette.secondaryAccent)
        }.buttonStyle(.plain)
    }

    private func openApp(_ id: String) {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id), NSWorkspace.shared.open(url) {
            coordinator.system.acknowledge(id)
        }
    }

    private func directTool(_ tab: ActiveToolTab, icon: String, key: String) -> some View {
        let active = isExpanded && coordinator.activeCategory == .tools && coordinator.toolTab == tab
        return Button { coordinator.openTool(tab, displayID: display.id) } label: {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(active ? .black : palette.secondaryAccent)
                .frame(width: isExpanded ? 26 : 22, height: isExpanded ? 25 : min(22, display.metrics.closedHeight - 3))
                .background(active ? palette.secondaryAccent : palette.elevated, in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain).help(coordinator.catalog.text(key)).accessibilityLabel(coordinator.catalog.text(key))
    }

    private var quickMenu: some View {
        Menu {
            Toggle(coordinator.catalog.text("discreet"), isOn: $coordinator.discreet)
            if coordinator.visibleCategories.contains(.tools) {
                Button(coordinator.catalog.text("tools_shortcuts")) { coordinator.openTool(.shortcuts, displayID: display.id) }
                Button(coordinator.catalog.text("tools_agents")) { coordinator.openTool(.agents, displayID: display.id) }
                Button(coordinator.catalog.text("tools_terminal")) { coordinator.openTool(.terminal, displayID: display.id) }
                Button(coordinator.catalog.text("color_pick_button")) {
                    coordinator.colorStore.sample { coordinator.pulse(.success) }
                }
                ForEach(coordinator.discreet ? [] : coordinator.shortcutsStore.quickActions, id: \.self) { name in
                    Button(name) { coordinator.runFavorite(name) }
                }
            }
            if coordinator.visibleCategories.contains(.media) {
                Button(coordinator.catalog.text("media_open")) {
                    coordinator.media.pick(catalog: coordinator.catalog)
                    if coordinator.media.hasVideo { coordinator.collapse(force: true) }
                    else if coordinator.media.hasTrack { coordinator.selectCategory(.media) }
                }
            }
            if coordinator.visibleCategories.contains(.today) {
                Button(coordinator.catalog.format("focus_min", 25)) {
                    coordinator.activity.schedule(Date().addingTimeInterval(1500))
                }
            }
            Divider()
            ForEach(coordinator.discreet ? [] : SystemIndicators.apps, id: \.self) { id in
                if let value = coordinator.system.unread[id], let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                    Button(FileManager.default.displayName(atPath: url.path) + " · " + value) { openApp(id) }
                }
            }
            Button(coordinator.catalog.text("menu_settings")) { coordinator.selectCategory(.settings) }
        } label: {
            Image(systemName: needsAttention ? "exclamationmark.circle.fill" : "ellipsis.circle.fill")
                .foregroundStyle(needsAttention ? Color.orange : palette.secondaryAccent)
                .frame(width: 25, height: 25).background(palette.elevated, in: Circle())
        }
        .menuIndicator(.hidden).menuStyle(.borderlessButton).fixedSize()
        .help(coordinator.catalog.text("quick_actions"))
    }

    private var expandedContent: some View {
        VStack(spacing: 0) {
            // Non-interactive live flank info hugging the physical camera cutout
            if display.metrics.hasHardwareNotch {
                hardwareNotchFlankInfo
                    .frame(height: display.metrics.closedHeight + 4)
                    .padding(.horizontal, 26)
            }

            if !display.metrics.hasHardwareNotch, !coordinator.discreet, let banner = coordinator.system.banner {
                bannerButton(banner).padding(.top, 5)
            } else if !display.metrics.hasHardwareNotch, let notice = coordinator.visibleNotice {
                HStack {
                    Image(systemName: notice.symbol)
                    Text(coordinator.catalog.text(notice.key))
                    if let level = notice.percent { Text(coordinator.catalog.format("power_level", level)) }
                }.font(.caption).foregroundStyle(palette.secondaryAccent).padding(.top, 5)
            }
            headerNavigationBar
                .padding(.horizontal, 26)
                .padding(.top, display.metrics.hasHardwareNotch ? 2 : 12)
                .padding(.bottom, 10)

            if coordinator.expandedPlayback {
                HStack(spacing: 12) {
                    Button { coordinator.selectCategory(.media) } label: {
                        HStack(spacing: 10) {
                            CoverView(media: coordinator.media, size: 46)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(coordinator.media.title).font(.system(size: 13, weight: .semibold))
                                if !coordinator.media.artist.isEmpty {
                                    Text(coordinator.media.artist).font(.caption).foregroundStyle(palette.muted)
                                }
                            }.lineLimit(1)
                            Spacer(minLength: 0)
                        }.contentShape(Rectangle())
                    }
                    CompactPlayback(media: coordinator.media, palette: palette, catalog: coordinator.catalog)
                }
                .buttonStyle(.plain).foregroundStyle(palette.foreground)
                .padding(.horizontal, 26).frame(height: 56, alignment: .top)
            }

            if !coordinator.quickFavorites.isEmpty {
                HStack(spacing: 6) {
                    ForEach(coordinator.quickFavorites, id: \.self) { name in
                        Button { coordinator.runFavorite(name) } label: {
                            Label(name, systemImage: coordinator.shortcutsStore.pinned.contains(name) ? "pin.fill" : "bolt.fill")
                                .lineLimit(1).font(.system(size: 11, weight: .medium))
                                .foregroundStyle(palette.secondaryAccent)
                                .padding(.horizontal, 9).frame(height: 23)
                                .background(palette.elevated, in: Capsule())
                        }.buttonStyle(.plain).help(name)
                    }
                    Spacer(minLength: 0)
                }.padding(.horizontal, 26).frame(height: 31, alignment: .top)
            }

            // Active module content with smooth horizontal slide on category swipe
            ZStack {
                activeModuleView
                    .id(coordinator.activeCategory)
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: coordinator.categorySlideEdge).combined(with: .opacity),
                            removal: .move(edge: coordinator.categorySlideEdge == .trailing ? .leading : .trailing).combined(with: .opacity)
                        )
                    )
            }
            .clipped()
            .padding(.horizontal, 26)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(.spring(response: 0.32, dampingFraction: 0.84), value: coordinator.activeCategory)
        }
    }

    private var hardwareNotchFlankInfo: some View {
        let cameraZoneWidth = display.metrics.closedWidth + 24
        return HStack(spacing: 0) {

            HStack(spacing: 6) {
                if coordinator.friendVisible { friend }
                if !coordinator.discreet, let banner = coordinator.system.banner {
                    bannerButton(banner)
                } else if !coordinator.discreet, let id = coordinator.system.firstUnread, coordinator.visibleNotice == nil {
                    Button { openApp(id) } label: {
                        Label(coordinator.system.unread[id] ?? "", systemImage: "bell.badge.fill")
                    }.buttonStyle(.plain).foregroundStyle(palette.accent)
                } else if let notice = coordinator.visibleNotice {
                    Image(systemName: notice.symbol).foregroundStyle(palette.secondaryAccent)
                    Text(coordinator.catalog.text(notice.key)).font(.caption).foregroundStyle(palette.foreground)
                }
                if coordinator.visibleNotice == nil, coordinator.system.banner == nil, coordinator.system.firstUnread == nil, !coordinator.discreet, let status = leftFlankStatusText {
                    Text(status)
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.secondaryAccent)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Reserved physical camera zone
            Color.clear
                .frame(width: cameraZoneWidth)


            HStack(spacing: 6) {
                Spacer(minLength: 0)
                if let level = coordinator.visibleNotice?.percent {
                    Text(coordinator.catalog.format("power_level", level)).foregroundStyle(palette.secondaryAccent).font(.caption)
                }
                if coordinator.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(palette.secondaryAccent)
                }
                TimelineView(.everyMinute) { tick in Text(tick.date, style: .time) }
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var leftFlankStatusText: String? {
        if let activeGameID = coordinator.activeGameID,
           let game = ArcadeCatalog.games.first(where: { $0.id == activeGameID }) {
            return coordinator.catalog.text(game.titleKey)
        }
        let fileCount = coordinator.shelfStore.items.count
        if fileCount > 0 {
            return coordinator.catalog.plural(count: fileCount, oneKey: "status_files_one", otherKey: "status_files_other")
        }
        return nil
    }

    private var headerNavigationBar: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                if coordinator.friendVisible && !display.metrics.hasHardwareNotch { friend }
                ForEach(coordinator.visibleCategories) { category in
                    let selected = coordinator.activeCategory == category
                    Button {
                        coordinator.selectCategory(category)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: category.systemImage)
                                .font(.system(size: 10, weight: .semibold))
                            if selected {
                                Text(coordinator.catalog.text(category.titleKey))
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                            }
                        }
                        .foregroundStyle(selected ? palette.onAccent : palette.foreground.opacity(0.84))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5.5)
                        .background(selected ? palette.accentFill : palette.elevated, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(coordinator.catalog.text(category.titleKey))
                    .help(coordinator.catalog.text(category.titleKey))
                }
            }

            Spacer(minLength: 2)
            if coordinator.visibleCategories.contains(.tools) {
                directTool(.shortcuts, icon: "bolt.horizontal.fill", key: "tools_shortcuts")
                directTool(.terminal, icon: "terminal", key: "tools_terminal")
                directTool(.camera, icon: "camera.fill", key: "tools_camera")
            }
            HStack(spacing: 6) {
                quickMenu
                Button {
                    coordinator.toggleLanguage()
                } label: {
                    Text(coordinator.catalog.text("locale_switch"))
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.foreground.opacity(0.9))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(palette.elevated, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    coordinator.togglePin()
                } label: {
                    Image(systemName: coordinator.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(coordinator.isPinned ? .black : palette.foreground.opacity(0.84))
                        .frame(width: 25, height: 25)
                        .background(coordinator.isPinned ? palette.secondaryAccent : palette.elevated, in: Circle())
                }
                .buttonStyle(.plain)
                .help(coordinator.catalog.text(coordinator.isPinned ? "unpin_tooltip" : "pin_tooltip"))

                Button {
                    coordinator.collapse(force: true)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(palette.muted)
                        .frame(width: 25, height: 25)
                        .background(palette.elevated, in: Circle())
                }
                .buttonStyle(.plain)
                .help(coordinator.catalog.text("close_tooltip"))
            }
        }
    }

    @ViewBuilder
    private var activeModuleView: some View {
        switch coordinator.activeCategory {
        case .arcade:
            ArcadeHubView(
                selectedIndex: $coordinator.selectedGameIndex,
                activeGameID: Binding(
                    get: { coordinator.activeGameID },
                    set: { coordinator.setActiveGame($0) }
                ),
                tarotSession: coordinator.tarotSession,
                hangmanSession: coordinator.hangmanSession,
                nearby: coordinator.nearby,
                checkersSession: coordinator.checkersSession,
                battleshipSession: coordinator.battleshipSession,
                catalog: coordinator.catalog,
                palette: palette,
                soundEnabled: Binding(
                    get: { coordinator.preferences.gameSoundsEnabled },
                    set: { coordinator.setGameSoundsEnabled($0) }
                ),
                fold: { coordinator.collapse(force: true) },
                onPulse: { coordinator.pulse($0) }
            )
        case .media:
            PlayerView(media: coordinator.media, catalog: coordinator.catalog, palette: palette) {
                coordinator.collapse(force: true)
            }
        case .today:
            TodayView(activity: coordinator.activity, upcoming: coordinator.upcoming, catalog: coordinator.catalog, palette: palette)
        case .books:
            LibraryPane(library: coordinator.library, catalog: coordinator.catalog, palette: palette) {
                coordinator.collapse(force: true)
            }
        case .shelf:
            ShelfView(
                store: coordinator.shelfStore,
                catalog: coordinator.catalog,
                palette: palette,
                onFilesDropped: { coordinator.pulse(.drop) },
                onPlay: coordinator.visibleCategories.contains(.media) ? { url in
                    coordinator.media.open([url], catalog: coordinator.catalog)
                    if coordinator.media.hasVideo { coordinator.collapse(force: true) }
                    else { coordinator.selectCategory(.media) }
                } : nil
            )
        case .tools:
            ToolsHubView(
                selectedTab: $coordinator.toolTab,
                terminal: { AnyView(TerminalPane(workspace: coordinator.terminal, catalog: coordinator.catalog, palette: palette)) },
                camera: { AnyView(MirrorPane(catalog: coordinator.catalog, palette: palette)) },
                agents: coordinator.agents,
                clips: coordinator.clips,
                colorStore: coordinator.colorStore,
                shortcutsStore: coordinator.shortcutsStore,
                catalog: coordinator.catalog,
                palette: palette,
                onPulse: { coordinator.pulse($0) }
            )
        case .settings:
            SettingsView(coordinator: coordinator, palette: palette)
        }
    }

    private func handleDirectNotchDrop(_ providers: [NSItemProvider]) -> Bool {
        guard coordinator.visibleCategories.contains(.shelf) else { return false }
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                let url: URL?
                if let raw = data as? Data {
                    url = URL(dataRepresentation: raw, relativeTo: nil)
                } else if let direct = data as? URL {
                    url = direct
                } else {
                    url = nil
                }
                guard let url else { return }
                Task { @MainActor in
                    if coordinator.shelfStore.add(urls: [url]) > 0 {
                        coordinator.expand(to: .shelf, on: display.id)
                        coordinator.pulse(.drop)
                    }
                }
            }
        }
        return accepted
    }
}
