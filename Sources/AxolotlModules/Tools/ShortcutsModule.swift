import AppKit
import AxolotlKit
import Foundation

@MainActor
public final class ShortcutsStore: ObservableObject {
    @Published public private(set) var shortcuts: [String] = []
    @Published public private(set) var isLoading = false
    @Published public var searchText = ""
    @Published public private(set) var statusMessage: String?

    private var hasLoadedOnce = false

    public init() {}

    public var filteredShortcuts: [String] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { return shortcuts }
        return shortcuts.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    public func loadIfNeeded() {
        guard !hasLoadedOnce else { return }
        refresh()
    }

    public func refresh() {
        guard !isLoading else { return }
        isLoading = true
        hasLoadedOnce = true
        Task.detached(priority: .userInitiated) {
            let names = Self.fetchShortcutNames()
            await MainActor.run {
                self.shortcuts = names
                self.isLoading = false
            }
        }
    }

    public func run(_ name: String, catalog: LocalizationCatalog, onComplete: @escaping @MainActor (Bool) -> Void) {
        statusMessage = catalog.format("shortcuts_running", name)
        Task { @MainActor [weak self] in
            let ok = await Task.detached(priority: .userInitiated) {
                Self.executeShortcut(named: name)
            }.value
            guard let self else { return }
            self.statusMessage = ok
                ? catalog.format("shortcuts_done", name)
                : catalog.format("shortcuts_failed", name)
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            onComplete(ok)
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            self.statusMessage = nil
        }
    }

    private nonisolated static func fetchShortcutNames() -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["list"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8) else { return [] }
            return output
                .split(whereSeparator: \.isNewline)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .sorted()
        } catch {
            return []
        }
    }

    private nonisolated static func executeShortcut(named name: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["run", name]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }
}
