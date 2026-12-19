import AxolotlKit
import SwiftUI

public enum ActiveToolTab: String, CaseIterable, Identifiable {
    case colorPicker
    case shortcuts
    case camera
    case terminal
    case agents
    case clipboard

    public var id: String { rawValue }
}

public struct ToolsHubView: View {
    @ObservedObject public var colorStore: ColorPickerStore
    @ObservedObject public var shortcutsStore: ShortcutsStore
    public let catalog: LocalizationCatalog
    public let palette: AxolotlPalette
    public let onPulse: (HaloPulseKind) -> Void

    private let terminal: () -> AnyView
    private let camera: () -> AnyView
    @FocusState private var searching: Bool
    @Binding var selectedTab: ActiveToolTab
    let clips: ClipboardHistory
    @ObservedObject var agents: AgentActivity

    public init(
        selectedTab: Binding<ActiveToolTab>,
        terminal: @escaping () -> AnyView,
        camera: @escaping () -> AnyView,
        agents: AgentActivity,
        clips: ClipboardHistory,
        colorStore: ColorPickerStore,
        shortcutsStore: ShortcutsStore,
        catalog: LocalizationCatalog,
        palette: AxolotlPalette,
        onPulse: @escaping (HaloPulseKind) -> Void
    ) {
        self.terminal = terminal
        self.camera = camera
        self._selectedTab = selectedTab
        self.agents = agents
        self.clips = clips
        self.colorStore = colorStore
        self.shortcutsStore = shortcutsStore
        self.catalog = catalog
        self.palette = palette
        self.onPulse = onPulse
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                toolPill(
                    title: catalog.text("tools_color_picker"),
                    icon: "eyedropper.halffull",
                    tab: .colorPicker
                )
                toolPill(
                    title: catalog.text("tools_shortcuts"),
                    icon: "bolt.horizontal.fill",
                    tab: .shortcuts
                )
                toolPill(title: catalog.text("tools_terminal"), icon: "terminal", tab: .terminal)
                toolPill(title: catalog.text("tools_camera"), icon: "camera", tab: .camera)
                toolPill(title: catalog.text("tools_clipboard"), icon: "clipboard", tab: .clipboard)
                toolPill(title: catalog.text("tools_agents"), icon: "cpu", tab: .agents)
                Spacer()
            }

            switch selectedTab {
            case .colorPicker: colorPickerBody
            case .shortcuts:
                shortcutsBody
                Text(shortcutsStore.context.map { catalog.format("shortcut_context", $0.name) } ?? catalog.text("shortcut_pin_hint"))
                    .font(.caption).foregroundStyle(palette.muted)
            case .terminal: terminal()
            case .camera: camera()
            case .clipboard: ClipboardPane(store: clips, catalog: catalog, palette: palette)
            case .agents: AgentsView(store: agents, catalog: catalog, palette: palette)
            }

            HStack {
                if let notice = colorStore.copiedNotice, selectedTab == .colorPicker {
                    Text("\(catalog.text("color_copied")): \(notice)")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.secondaryAccent)
                        .lineLimit(1)
                } else if let status = shortcutsStore.statusMessage, selectedTab == .shortcuts {
                    Text(status)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(palette.secondaryAccent)
                        .lineLimit(1)
                }
            }

        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func toolPill(title: String, icon: String, tab: ActiveToolTab) -> some View {
        Button {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                selectedTab = tab
            }
            if tab == .shortcuts {
                shortcutsStore.loadIfNeeded()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                if selectedTab == tab || tab != .clipboard && tab != .camera { Text(title).lineLimit(1) }
            }.help(title).accessibilityLabel(title)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(selectedTab == tab ? palette.onAccent : palette.foreground.opacity(0.85))
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(selectedTab == tab ? palette.accentFill : palette.elevated, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var colorPickerBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    colorStore.sample {
                        onPulse(.success)
                    }
                } label: {
                    Label(catalog.text("color_pick_button"), systemImage: "eyedropper")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(palette.secondaryAccent, in: Capsule())
                }
                .buttonStyle(.plain)

                if let latest = colorStore.history.first {
                    HStack(spacing: 5) {
                        copyFormatChip(catalog.text("color_format_hex"), value: latest.hexString)
                        copyFormatChip(catalog.text("color_format_rgb"), value: latest.rgbString)
                        copyFormatChip(catalog.text("color_format_swift"), value: latest.swiftUIString)
                    }
                }

                Spacer()

                if !colorStore.history.isEmpty {
                    Button {
                        colorStore.clear()
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10))
                            .foregroundStyle(palette.muted)
                    }
                    .buttonStyle(.plain)
                    .help(catalog.text("color_clear_history"))
                }
            }

            if colorStore.history.isEmpty {
                Text(catalog.text("color_empty"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                if colorStore.history.count >= 2 {
                    let first = colorStore.history[0], second = colorStore.history[1]
                    let ratio = first.contrast(with: second)
                    HStack {
                        Text(catalog.text("color_sample"))
                            .foregroundStyle(first.color)
                            .padding(12)
                            .background(second.color, in: RoundedRectangle(cornerRadius: 9))
                        Text(catalog.format("color_contrast", ratio))
                            .foregroundStyle(palette.foreground)
                        Spacer()
                        Label(catalog.text("color_normal"), systemImage: ratio >= 4.5 ? "checkmark.circle" : "xmark.circle")
                            .foregroundStyle(ratio >= 4.5 ? palette.secondaryAccent : palette.accent)
                    }
                    .font(.system(size: 12, weight: .semibold))
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(colorStore.history) { sample in
                            Button {
                                colorStore.copy(sample.hexString)
                                onPulse(.hover)
                            } label: {
                                VStack(spacing: 5) {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(sample.color)
                                        .frame(width: 44, height: 34)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(.white.opacity(0.24), lineWidth: 1)
                                        )
                                    Text(sample.hexString)
                                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(palette.foreground)
                                }
                                .padding(6)
                                .background(palette.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func copyFormatChip(_ label: String, value: String) -> some View {
        Button {
            colorStore.copy(value)
            onPulse(.hover)
        } label: {
            Text(label)
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.foreground)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(palette.elevated, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var shortcutsBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.muted)
                    TextField(catalog.text("shortcuts_search_placeholder"), text: $shortcutsStore.searchText)
                        .focused($searching)
                        .onSubmit {
                            guard let name = shortcutsStore.filteredShortcuts.first else { return }
                            shortcutsStore.run(name, catalog: catalog) { onPulse($0 ? .success : .alert) }
                        }
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.foreground)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(palette.elevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                Button {
                    shortcutsStore.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.foreground)
                        .frame(width: 24, height: 24)
                        .background(palette.elevated, in: Circle())
                }
                .buttonStyle(.plain)
                .help(catalog.text("shortcuts_refresh"))
            }

            if shortcutsStore.isLoading {
                Text(catalog.text("shortcuts_loading"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if shortcutsStore.filteredShortcuts.isEmpty {
                Text(catalog.text("shortcuts_empty"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 151), spacing: 7)], spacing: 7) {
                        ForEach(shortcutsStore.filteredShortcuts, id: \.self) { name in
                            HStack(spacing: 5) {
                                Button {
                                    shortcutsStore.run(name, catalog: catalog) { onPulse($0 ? .success : .alert) }
                                } label: {
                                    Label(name, systemImage: "play.fill")
                                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .disabled(shortcutsStore.running)
                                .help(name)
                                if let context = shortcutsStore.context {
                                    let pinned = shortcutsStore.pinned.contains(name)
                                    Button { shortcutsStore.togglePin(name) } label: {
                                        Image(systemName: pinned ? "pin.fill" : "pin")
                                            .foregroundStyle(pinned ? palette.secondaryAccent : palette.muted)
                                            .frame(width: 19, height: 20)
                                    }.help(catalog.format(pinned ? "shortcut_unlink" : "shortcut_link", context.name))
                                }
                                Button { shortcutsStore.toggleFavorite(name) } label: {
                                    Image(systemName: shortcutsStore.favorites.contains(name) ? "star.fill" : "star")
                                        .foregroundStyle(shortcutsStore.favorites.contains(name) ? palette.accent : palette.muted)
                                        .frame(width: 19, height: 20)
                                }
                                .help(catalog.text(shortcutsStore.favorites.contains(name) ? "unfavorite" : "favorite"))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(palette.foreground)
                            .font(.system(size: 11, weight: .medium))
                            .padding(8)
                            .background(palette.elevated, in: RoundedRectangle(cornerRadius: 9))
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear {
            shortcutsStore.loadIfNeeded()
            searching = true
        }
    }
}
