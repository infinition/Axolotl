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

    private var isExpanded: Bool {
        coordinator.expansionState == .expanded
    }

    private var liquidShape: NotchLiquidShape {
        NotchLiquidShape(
            topEarRadius: coordinator.expansionState == .collapsed ? 10 : 18,
            bottomCornerRadius: coordinator.expansionState == .collapsed ? 12 : 24,
            dropletSag: coordinator.preferences.enableLiquidElasticity ? (isDropHovering ? 10 : coordinator.dropletSag) : 0,
            horizontalSkew: coordinator.preferences.enableLiquidElasticity ? coordinator.swipeSkew : 0,
            isAttachedToTop: coordinator.metrics.hasHardwareNotch
        )
    }

    private var rimShape: NotchLiquidRimShape {
        NotchLiquidRimShape(base: liquidShape)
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
                        rimShape
                            .stroke(
                                isDropHovering
                                    ? palette.secondaryAccent.opacity(0.88)
                                    : (coordinator.expansionState == .collapsed && coordinator.metrics.hasHardwareNotch ? .clear : palette.border),
                                style: StrokeStyle(lineWidth: isDropHovering ? 1.5 : 0.8, lineCap: .round, lineJoin: .round)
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
                        color: .black.opacity(coordinator.expansionState == .collapsed ? 0 : 0.48),
                        radius: coordinator.expansionState == .collapsed ? 0 : 22,
                        y: coordinator.expansionState == .collapsed ? 0 : 10
                    )
                    .padding(.top, coordinator.metrics.topInset)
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
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: coordinator.expansionState)
        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: coordinator.activeCategory)
        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: coordinator.activeGameID)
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
                    .glassEffect(.regular.tint(Color.black.opacity(0.72)), in: liquidShape)
            } else {
                liquidShape
                    .fill(.ultraThinMaterial)
                    .overlay(liquidShape.fill(Color.black.opacity(0.78)))
            }
        } else if coordinator.preferences.theme == .obsidian {
            liquidShape.fill(Color.black)
        } else {
            liquidShape.fill(palette.surface)
        }
    }

    private var notchBody: some View {
        ZStack(alignment: .top) {
            if coordinator.expansionState == .collapsed {
                collapsedContent
                    .transition(.opacity)
            } else {
                expandedContent
                    .frame(width: max(contentSize.width, 540), height: contentSize.height, alignment: .top)
                    .scaleEffect(isExpanded ? 1.0 : 0.94, anchor: .top)
                    .opacity(isExpanded ? 1.0 : 0.0)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.94, anchor: .top)),
                            removal: .opacity
                        )
                    )
            }
        }
        .animation(.easeOut(duration: 0.22), value: isExpanded)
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
                    .fill(palette.accent.opacity(0.85))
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

    private var expandedContent: some View {
        VStack(spacing: 0) {
            if coordinator.metrics.hasHardwareNotch {
                hardwareNotchTopFlanks
                    .frame(height: coordinator.metrics.closedHeight)
                    .padding(.horizontal, 26)
            }

            categoryRibbonBar
                .padding(.horizontal, 26)
                .padding(.top, coordinator.metrics.hasHardwareNotch ? 6 : 12)
                .padding(.bottom, 10)

            activeModuleView
                .padding(.horizontal, 26)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private var hardwareNotchTopFlanks: some View {
        let cameraZoneWidth = coordinator.metrics.closedWidth + 24
        return HStack(spacing: 0) {
            // Left flank strictly outside the hardware camera cutout
            HStack(spacing: 6) {
                Circle()
                    .fill(palette.accent)
                    .frame(width: 6, height: 6)
                Text(coordinator.catalog.text("app_name"))
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.foreground.opacity(0.9))
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Reserved physical camera zone: nothing is ever drawn here
            Color.clear
                .frame(width: cameraZoneWidth)

            // Right flank strictly outside the hardware camera cutout
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                utilityControls
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var categoryRibbonBar: some View {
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
                            Text(coordinator.catalog.text(category.titleKey))
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                        }
                        .foregroundStyle(selected ? .black : palette.foreground.opacity(0.82))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(selected ? palette.accent : palette.elevated, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 8)

            if coordinator.metrics.hasHardwareNotch {
                Text(coordinator.catalog.text("swipe_hint"))
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.muted.opacity(0.75))
            } else {
                utilityControls
            }
        }
    }

    private var utilityControls: some View {
        HStack(spacing: 6) {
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
                    .foregroundStyle(coordinator.isPinned ? .black : palette.foreground.opacity(0.82))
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
