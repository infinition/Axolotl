import AppKit
import AxolotlKit
import Foundation

public struct ShelfFileItem: Identifiable, Equatable {
    public let id: UUID
    public let url: URL
    public let name: String
    public let byteSize: Int64?

    public init(id: UUID = UUID(), url: URL) {
        self.id = id
        self.url = url
        self.name = url.lastPathComponent
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        self.byteSize = values?.fileSize.map { Int64($0) }
    }

    public var formattedSize: String {
        guard let byteSize else { return "" }
        return ByteCountFormatter.string(fromByteCount: byteSize, countStyle: .file)
    }
}

@MainActor
public final class ShelfStore: ObservableObject {
    @Published public private(set) var items: [ShelfFileItem] = []

    public init() {}

    @discardableResult
    public func add(urls: [URL]) -> Int {
        var added = 0
        for url in urls where url.isFileURL {
            if !items.contains(where: { $0.url == url }) {
                items.insert(ShelfFileItem(url: url), at: 0)
                added += 1
            }
        }
        return added
    }

    public func remove(_ item: ShelfFileItem) {
        items.removeAll { $0.id == item.id }
    }

    public func clear() {
        items.removeAll()
    }

    public func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        if panel.runModal() == .OK {
            _ = add(urls: panel.urls)
        }
    }

    public func revealInFinder(_ item: ShelfFileItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    public func shareViaAirDrop(urls: [URL]? = nil) {
        let targets = urls ?? items.map(\.url)
        guard !targets.isEmpty,
              let service = NSSharingService(named: .sendViaAirDrop) else { return }
        service.perform(withItems: targets)
    }
}
