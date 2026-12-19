import AppKit
import AxolotlKit
import Foundation

@MainActor
public final class ShortcutsStore: ObservableObject {
    @Published public private(set) var shortcuts: [String] = []
    @Published public private(set) var isLoading = false
    @Published public var searchText = ""
    @Published public private(set) var statusMessage: String?

    @Published public private(set) var running = false
    @Published public private(set) var favorites = Set(UserDefaults.standard.stringArray(forKey: "favorites.shortcuts") ?? [])
    public struct Context: Equatable {
        public let id: String
        public let name: String
    }

    @Published public private(set) var context: Context?
    @Published public private(set) var pins = UserDefaults.standard.dictionary(forKey: "shortcuts.appPins") as? [String: [String]] ?? [:]
    private var runID = UUID()

    public var pinned: [String] { context.flatMap { pins[$0.id] } ?? [] }
    public var quickActions: [String] {
        Self.prioritize(Array(favorites.union(pinned)).sorted(), pinned: pinned, favorites: favorites)
    }

    public nonisolated static func prioritize(_ names: [String], pinned: [String], favorites: Set<String>) -> [String] {
        let available = Set(names)
        let first = Set(pinned)
        let rest = names.filter { !first.contains($0) }
        return pinned.filter { available.contains($0) } + rest.filter { favorites.contains($0) } + rest.filter { !favorites.contains($0) }
    }

    public func track(_ app: NSRunningApplication?) {
        guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              app.activationPolicy == .regular, let id = app.bundleIdentifier, let name = app.localizedName,
              context?.id != id else { return }
        context = Context(id: id, name: name)
    }

    public func togglePin(_ name: String) {
        guard let context else { return }
        var entries = pinned
        if entries.contains(name) { entries.removeAll { $0 == name } }
        else { entries.insert(name, at: 0) }
        pins[context.id] = entries.isEmpty ? nil : entries
        UserDefaults.standard.set(pins, forKey: "shortcuts.appPins")
    }

    public func toggleFavorite(_ name: String) {
        if !favorites.insert(name).inserted { favorites.remove(name) }
        UserDefaults.standard.set(Array(favorites), forKey: "favorites.shortcuts")
    }

    private var hasLoadedOnce = false

    public init() {}

    public var filteredShortcuts: [String] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let items = shortcuts.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
        return Self.prioritize(items, pinned: pinned, favorites: favorites)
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
        guard !running else { return }
        running = true
        let token = UUID()
        runID = token
        statusMessage = catalog.format("shortcuts_running", name)
        Task { @MainActor [weak self] in
            let ok = await Task.detached(priority: .userInitiated) {
                Self.executeShortcut(named: name)
            }.value
            guard let self else { return }
            self.running = false
            self.statusMessage = ok
                ? catalog.format("shortcuts_done", name)
                : catalog.format("shortcuts_failed", name)
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            onComplete(ok)
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if self.runID == token { self.statusMessage = nil }
        }
    }

    private nonisolated static func fetchShortcutNames() -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["list"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let output = String(data: data, encoding: .utf8) else { return [] }
            return Set(output
                .split(whereSeparator: \.isNewline)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }).sorted()
        } catch {
            return []
        }
    }

    private nonisolated static func executeShortcut(named name: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["run", name]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }
}
