import AppKit
import AxolotlCore
import AxolotlKit
import AxolotlModules
import SwiftUI
import UniformTypeIdentifiers

public struct NotchRootView: View {
    @ObservedObject public var coordinator: AxolotlCoordinator
    @State private var isDropHovering = false

    private var palette: AxolotlPalette {
        coordinator.preferences.theme.palette
    }

    private var contentSize: CGSize {
        coordinator.currentContentSize
    }

    private var liquidShape: NotchLiquidShape {
        NotchLiquidShape(
            topEarRadius: coordinator.expansionState == .collapsed ? 10 : 16,
            bottomCornerRadius: coordinator.expansionState == .collapsed ? 14 : 24,
            dropletSag: coordinator.preferences.enableLiquidElasticity ? (isDropHovering ? 10 : coordinator.dropletSag) : 0,
            horizontalSkew: coordinator.preferences.enableLiquidElasticity ? coordinator.swipeSkew : 0,
            isAttachedToTop: coordinator.metrics.hasHardwareNotch
        )
    }

    public var body: some View {
        ZStack(alignment: .top) {
            Color.clear

            VStack(spacing: 0) {
                notchBody
                    .frame(width: contentSize.width, height: contentSize.height, alignment: .top)
                    .background(notchSurface)
                    .clipShape(liquidShape)
                    .overlay(
                        liquidShape
                            .stroke(isDropHovering ? palette.secondaryAccent.opacity(0.85) : palette.border, lineWidth: isDropHovering ? 1.5 : 0.9)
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
                        color: .black.opacity(coordinator.expansionState == .collapsed ? 0.25 : 0.45),
                        radius: coordinator.expansionState == .collapsed ? 6 : 20,
                        y: coordinator.expansionState == .collapsed ? 2 : 10
                    )
                    .padding(.top, coordinator.metrics.topInset)
                    .onHover { hovering in
                        coordinator.handleHoverChanged(hovering)
                    }
                    .onTapGesture {
                        if coordinator.expansionState != .expanded {
                            coordinator.expand(to: coordinator.activeCategory)
                        }
                    }
                    .onDrop(of: [UTType.fileURL], isTargeted: $isDropHovering) { providers in
                        handleDirectNotchDrop(providers)
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.36, dampingFraction: 0.76), value: coordinator.expansionState)
        .animation(.spring(response: 0.34, dampingFraction: 0.80), value: coordinator.activeCategory)
        .animation(.spring(response: 0.34, dampingFraction: 0.80), value: coordinator.activeGameID)
        .onChange(of: isDropHovering) { _, targeted in
            if targeted {
                coordinator.expand(to: .shelf)
                coordinator.pulse(.drop)
            }
        }
    }

    @ViewBuilder
    private var notchSurface: some View {
        if coordinator.preferences.theme == .liquidGlass {
            if #available(macOS 26.0, *) {
                liquidShape
                    .fill(.clear)
                    .glassEffect(.regular.tint(palette.surface.opacity(0.76)), in: liquidShape)
            } else {
                liquidShape
                    .fill(.ultraThinMaterial)
                    .overlay(liquidShape.fill(palette.surface.opacity(0.74)))
            }
        } else {
            liquidShape.fill(palette.surface.opacity(0.97))
        }
    }

    @ViewBuilder
    private var notchBody: some View {
        switch coordinator.expansionState {
        case .collapsed:
            collapsedContent
        case .peeking:
            peekingContent
        case .expanded:
            expandedContent
        }
    }

    private var collapsedContent: some View {
        HStack(spacing: 6) {
            if !coordinator.shelfStore.items.isEmpty {
                Image(systemName: "tray.full.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(palette.secondaryAccent)
            } else if coordinator.activeGameID != nil {
                Image(systemName: "gamecontroller.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(palette.accent)
            }
            Spacer(minLength: 0)
            if !coordinator.metrics.hasHardwareNotch {
                Circle()
                    .fill(palette.accent.opacity(0.8))
                    .frame(width: 6, height: 6)
                Text(coordinator.catalog.text("app_name"))
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.foreground.opacity(0.85))
                Spacer(minLength: 0)
            }
            if !coordinator.shelfStore.items.isEmpty {
                Text("\(coordinator.shelfStore.items.count)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.foreground)
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var peekingContent: some View {
        HStack(spacing: 8) {
            ForEach(coordinator.visibleCategories) { category in
                Button {
                    coordinator.expand(to: category)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: category.systemImage)
                            .font(.system(size: 10, weight: .semibold))
                        Text(coordinator.catalog.text(category.titleKey))
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(coordinator.activeCategory == category ? .black : palette.foreground.opacity(0.85))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        coordinator.activeCategory == category ? palette.accent : palette.elevated,
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, coordinator.metrics.hasHardwareNotch ? 16 : 6)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var expandedContent: some View {
        VStack(spacing: 10) {
            topNavigationBar
            activeModuleView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 20)
        .padding(.top, coordinator.metrics.hasHardwareNotch ? max(coordinator.metrics.closedHeight - 4, 24) : 12)
        .padding(.bottom, 14)
    }

    private var topNavigationBar: some View {
        HStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(coordinator.visibleCategories) { category in
                    Button {
                        coordinator.selectCategory(category)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: category.systemImage)
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(coordinator.catalog.text(category.titleKey))
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(coordinator.activeCategory == category ? .black : palette.foreground.opacity(0.82))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            coordinator.activeCategory == category ? palette.accent : palette.elevated,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 6)

            Button {
                coordinator.toggleLanguage()
            } label: {
                Text(coordinator.catalog.text("locale_switch"))
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.foreground.opacity(0.88))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(palette.elevated, in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                coordinator.togglePin()
            } label: {
                Image(systemName: coordinator.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(coordinator.isPinned ? .black : palette.foreground.opacity(0.8))
                    .frame(width: 23, height: 23)
                    .background(coordinator.isPinned ? palette.secondaryAccent : palette.elevated, in: Circle())
            }
            .buttonStyle(.plain)
            .help(coordinator.catalog.text(coordinator.isPinned ? "unpin_tooltip" : "pin_tooltip"))

            Button {
                coordinator.collapse(force: true)
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(palette.muted)
                    .frame(width: 23, height: 23)
                    .background(palette.elevated, in: Circle())
            }
            .buttonStyle(.plain)
            .help(coordinator.catalog.text("close_tooltip"))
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
                catalog: coordinator.catalog,
                palette: palette,
                onPulse: { coordinator.pulse($0) }
            )
        case .shelf:
            ShelfView(
                store: coordinator.shelfStore,
                catalog: coordinator.catalog,
                palette: palette,
                onFilesDropped: { coordinator.pulse(.drop) }
            )
        case .tools:
            ToolsHubView(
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
                        coordinator.expand(to: .shelf)
                        coordinator.pulse(.drop)
                    }
                }
            }
        }
        return accepted
    }
}
