import AppKit
import AxolotlKit
import SwiftUI
import UniformTypeIdentifiers

public struct ShelfView: View {
    @ObservedObject public var store: ShelfStore
    public let catalog: LocalizationCatalog
    public let palette: AxolotlPalette
    public let onPlay: ((URL) -> Void)?
    public let onFilesDropped: () -> Void

    @State private var isDropTargeted = false

    public init(
        store: ShelfStore,
        catalog: LocalizationCatalog,
        palette: AxolotlPalette,
        onFilesDropped: @escaping () -> Void,
        onPlay: ((URL) -> Void)? = nil
    ) {
        self.onPlay = onPlay
        self.store = store
        self.catalog = catalog
        self.palette = palette
        self.onFilesDropped = onFilesDropped
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(catalog.text("shelf_title"))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.foreground)
                    Text(catalog.text(store.items.isEmpty ? "shelf_subtitle" : "shelf_drag_out_hint"))
                        .font(.system(size: 10))
                        .foregroundStyle(palette.muted)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    store.pickFiles()
                } label: {
                    Label(catalog.text("shelf_add_files"), systemImage: "plus")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(palette.elevated, in: Capsule())
                }
                .buttonStyle(.plain)

                if !store.items.isEmpty {
                    ConversionMenu(store: store, catalog: catalog)
                    Button {
                        store.shareViaAirDrop()
                    } label: {
                        Label(catalog.text("shelf_airdrop"), systemImage: "dot.radiowaves.left.and.right")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(palette.secondaryAccent, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            store.clear()
                        }
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(palette.muted)
                            .frame(width: 24, height: 24)
                            .background(palette.elevated, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(catalog.text("shelf_clear"))
                }
            }

            if store.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: isDropTargeted ? "arrow.down.circle.fill" : "tray.and.arrow.down")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(isDropTargeted ? palette.secondaryAccent : palette.accent)
                        .scaleEffect(isDropTargeted ? 1.12 : 1.0)
                        .animation(.spring(response: 0.28, dampingFraction: 0.65), value: isDropTargeted)
                    Text(catalog.text(isDropTargeted ? "status_drop_here" : "shelf_empty_title"))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.foreground)
                    Text(catalog.text("shelf_empty_hint"))
                        .font(.system(size: 10))
                        .foregroundStyle(palette.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            isDropTargeted ? palette.secondaryAccent : palette.border,
                            style: StrokeStyle(lineWidth: isDropTargeted ? 1.8 : 1, dash: [5, 4])
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isDropTargeted ? palette.secondaryAccent.opacity(0.12) : palette.elevated.opacity(0.5))
                        )
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(store.items) { item in
                            ShelfItemCard(
                                item: item,
                                catalog: catalog,
                                palette: palette,
                                onPlay: onPlay,
                                onAirDrop: { store.shareViaAirDrop(urls: [item.url]) },
                                onReveal: { store.revealInFinder(item) },
                                onRemove: {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                        store.remove(item)
                                    }
                                }
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                let url: URL?
                if let raw = data as? Data {
                    url = URL(dataRepresentation: raw, relativeTo: nil)
                } else if let direct = data as? URL {
                    url = direct
                } else if let str = data as? String {
                    url = URL(string: str)
                } else {
                    url = nil
                }
                guard let url else { return }
                Task { @MainActor in
                    if store.add(urls: [url]) > 0 {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        onFilesDropped()
                    }
                }
            }
        }
        return accepted
    }
}

private struct ShelfItemCard: View {
    let item: ShelfFileItem
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    let onPlay: ((URL) -> Void)?
    let onAirDrop: () -> Void
    let onReveal: () -> Void
    let onRemove: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 44, height: 44)
                    .padding(.top, 4)

                if let onPlay, let type = UTType(filenameExtension: item.url.pathExtension),
                   type.conforms(to: .audio) || type.conforms(to: .movie) {
                    Button { onPlay(item.url) } label: {
                        Image(systemName: type.conforms(to: .movie) ? "pip.enter" : "play.fill")
                            .padding(6).background(.black.opacity(0.82), in: Circle()).foregroundStyle(.white)
                    }.buttonStyle(.plain).help(catalog.text(type.conforms(to: .movie) ? "media_pip" : "media_toggle"))
                    .offset(x: -22, y: 18)
                }
                if isHovered {
                    Button(action: onRemove) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.muted)
                    }
                    .buttonStyle(.plain)
                    .help(catalog.text("shelf_remove"))
                }
            }
            .frame(maxWidth: .infinity)

            Text(item.name)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.foreground)
                .lineLimit(2)
                .multilineTextAlignment(.center)

            if !item.formattedSize.isEmpty {
                Text(item.formattedSize)
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(palette.muted)
            }
        }
        .padding(9)
        .frame(width: 96, height: 112)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isHovered ? palette.elevated.opacity(1.4) : palette.elevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(isHovered ? palette.accent.opacity(0.6) : palette.border, lineWidth: 1)
                )
        )
        .scaleEffect(isHovered ? 1.03 : 1.0)
        .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isHovered)
        .onHover { isHovered = $0 }
        .onDrag {
            NSItemProvider(contentsOf: item.url) ?? NSItemProvider()
        }
        .contextMenu {
            Button(catalog.text("shelf_airdrop"), action: onAirDrop)
            Button(catalog.text("shelf_reveal"), action: onReveal)
            Divider()
            Button(catalog.text("shelf_remove"), role: .destructive, action: onRemove)
        }
    }
}
