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

    private var palette: AxolotlPalette {
        coordinator.preferences.theme.palette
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
            isAttachedToTop: display.metrics.hasHardwareNotch
        )
    }

    private var rimShape: NotchLiquidRimShape {
        NotchLiquidRimShape(base: liquidShape)
    }

    public var body: some View {
        ZStack(alignment: .top) {
            Color.clear

            notchContainer
                .frame(width: contentSize.width, height: contentSize.height, alignment: .top)
                .background(notchSurface)
                .clipShape(liquidShape)
                .overlay(
                    rimShape
                        .stroke(
                            isDropHovering
                                ? palette.secondaryAccent.opacity(0.90)
                                : (effectiveState == .collapsed && display.metrics.hasHardwareNotch ? .clear : palette.border),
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
        if coordinator.preferences.theme == .liquidGlass {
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
                    if effectiveState == .collapsed && coordinator.media.playing && coordinator.media.captionCount > 0 {
                        CaptionView(media: coordinator.media)
                    }
                }
                .transition(.opacity)
            }

            // Expanded content stays fixed-width and glides smoothly out of the notch
            if isExpanded {
                expandedContent
                    .frame(width: AxolotlCoordinator.standardExpandedWidth, alignment: .top)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private var collapsedOrPeekingContent: some View {
        HStack(spacing: 6) {
            if effectiveState == .peeking {
                Circle()
                    .fill(palette.accent)
                    .frame(width: 6, height: 6)
            } else if coordinator.media.hasTrack {
                CoverView(media: coordinator.media, size: 23)
                    .onTapGesture { coordinator.expand(to: .media, on: display.id) }
            } else if coordinator.activity.hasBadge {
                Image(systemName: coordinator.activity.symbol).foregroundStyle(palette.secondaryAccent)
            } else if !coordinator.shelfStore.items.isEmpty {
                Image(systemName: "tray.full.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(palette.secondaryAccent)
            } else if coordinator.activeGameID != nil {
                Image(systemName: "gamecontroller.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(palette.accent)
            }

            Spacer(minLength: 0)

            if !display.metrics.hasHardwareNotch {
                Text(coordinator.catalog.text("app_name"))
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.foreground.opacity(0.88))
                Spacer(minLength: 0)
            }

            if effectiveState == .peeking {
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(palette.accent.opacity(0.9))
            } else if coordinator.media.hasTrack && coordinator.activity.end == nil && !coordinator.activity.done {
                Button { coordinator.media.perform(.toggle) } label: {
                    Image(systemName: coordinator.media.playing ? "pause.fill" : "play.fill")
                        .foregroundStyle(palette.accent).frame(width: 28, height: 26)
                }.buttonStyle(.plain)
            } else if coordinator.activity.hasBadge {
                ActivityLabel(activity: coordinator.activity, catalog: coordinator.catalog)
                    .frame(width: 50)
            } else if !coordinator.shelfStore.items.isEmpty {
                Text("\(coordinator.shelfStore.items.count)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.foreground)
            }
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            coordinator.expand(to: coordinator.activeCategory, on: display.id)
        }
    }

    private var expandedContent: some View {
        VStack(spacing: 0) {
            // Non-interactive live flank info hugging the physical camera cutout
            if display.metrics.hasHardwareNotch {
                hardwareNotchFlankInfo
                    .frame(height: display.metrics.closedHeight + 4)
                    .padding(.horizontal, 26)
            }

            // Full interactive header cleanly below the hardware notch / menu bar
            headerNavigationBar
                .padding(.horizontal, 26)
                .padding(.top, display.metrics.hasHardwareNotch ? 2 : 12)
                .padding(.bottom, 10)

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
            // Left flank: brand mark + active live status
            HStack(spacing: 6) {
                Circle()
                    .fill(palette.accent)
                    .frame(width: 6, height: 6)
                Text(coordinator.catalog.text("app_name"))
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.foreground.opacity(0.92))
                if let status = leftFlankStatusText {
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

            // Right flank: passive live clock + pin indicator (reserved for future AI/media/weather telemetry)
            HStack(spacing: 6) {
                Spacer(minLength: 0)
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
        .allowsHitTesting(false)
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
                ForEach(coordinator.visibleCategories) { category in
                    let selected = coordinator.activeCategory == category
                    Button {
                        coordinator.selectCategory(category)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: category.systemImage)
                                .font(.system(size: 10, weight: .semibold))
                            if selected || (category != .settings && category != .shelf) {
                                Text(coordinator.catalog.text(category.titleKey))
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                            }
                        }
                        .foregroundStyle(selected ? .black : palette.foreground.opacity(0.84))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5.5)
                        .background(selected ? palette.accent : palette.elevated, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(coordinator.catalog.text(category.titleKey))
                }
            }

            Spacer(minLength: 2)

            HStack(spacing: 6) {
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
                checkersSession: coordinator.checkersSession,
                battleshipSession: coordinator.battleshipSession,
                catalog: coordinator.catalog,
                palette: palette,
                soundEnabled: Binding(
                    get: { coordinator.preferences.gameSoundsEnabled },
                    set: { coordinator.setGameSoundsEnabled($0) }
                ),
                onPulse: { coordinator.pulse($0) }
            )
        case .media:
            PlayerView(media: coordinator.media, catalog: coordinator.catalog, palette: palette) {
                coordinator.collapse(force: true)
            }
        case .today:
            TodayView(activity: coordinator.activity, catalog: coordinator.catalog, palette: palette)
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
                agents: coordinator.agents,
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
