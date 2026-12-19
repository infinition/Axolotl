import CoreGraphics
import Foundation

public enum AxolotlCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case arcade
    case media
    case today
    case shelf
    case books
    case tools
    case settings

    public var id: String { rawValue }

    public var titleKey: String {
        "cat_\(rawValue)"
    }

    public var systemImage: String {
        switch self {
        case .arcade: "gamecontroller.fill"
        case .media: "music.note"
        case .today: "calendar"
        case .books: "books.vertical.fill"
        case .shelf: "tray.and.arrow.down.fill"
        case .tools: "wand.and.stars"
        case .settings: "slider.horizontal.3"
        }
    }

    public var isOptional: Bool {
        self != .settings
    }
}

public enum MiniGameDisplayMode: String, Codable, Sendable {
    case inlineNotch
    case notchAndDesktop
    case notchAndBoard
}

public struct MiniGameDescriptor: Identifiable, Hashable, Sendable {
    public let id: String
    public let titleKey: String
    public let subtitleKey: String
    public let displayMode: MiniGameDisplayMode
    public let supportsNetwork: Bool
    public let isPlayable: Bool
    public let preferredExpandedSize: CGSize

    public init(
        id: String,
        titleKey: String,
        subtitleKey: String,
        displayMode: MiniGameDisplayMode,
        supportsNetwork: Bool,
        isPlayable: Bool,
        preferredExpandedSize: CGSize
    ) {
        self.id = id
        self.titleKey = titleKey
        self.subtitleKey = subtitleKey
        self.displayMode = displayMode
        self.supportsNetwork = supportsNetwork
        self.isPlayable = isPlayable
        self.preferredExpandedSize = preferredExpandedSize
    }
}

public struct TurnEnvelope: Codable, Sendable, Equatable {
    public let gameID: String
    public let matchID: UUID
    public let senderID: String
    public let sequence: Int
    public let payload: Data

    public init(gameID: String, matchID: UUID, senderID: String, sequence: Int, payload: Data) {
        self.gameID = gameID
        self.matchID = matchID
        self.senderID = senderID
        self.sequence = sequence
        self.payload = payload
    }
}

public protocol MultiplayerTransport: AnyObject, Sendable {
    func startDiscovery(serviceType: String)
    func stopDiscovery()
    func send(_ envelope: TurnEnvelope) async throws
}

public struct AxolotlPreferences: Codable, Equatable, Sendable {
    public var language: AppLanguage
    public var theme: AxolotlTheme
    public var enableHalo: Bool
    public var enableLiquidElasticity: Bool
    public var openOnHover: Bool
    public var libraryVersion = 1
    public var gesturesEnabled = true
    public var gameSoundsEnabled: Bool
    public var enabledCategories: [AxolotlCategory]

    public init(
        language: AppLanguage = .fr,
        theme: AxolotlTheme = .obsidian,
        enableHalo: Bool = true,
        enableLiquidElasticity: Bool = true,
        openOnHover: Bool = true,
        gameSoundsEnabled: Bool = true,
        enabledCategories: [AxolotlCategory] = [.arcade, .media, .today, .shelf, .books, .tools, .settings]
    ) {
        self.language = language
        self.theme = theme
        self.enableHalo = enableHalo
        self.enableLiquidElasticity = enableLiquidElasticity
        self.openOnHover = openOnHover
        self.gameSoundsEnabled = gameSoundsEnabled
        self.enabledCategories = enabledCategories
    }

    private enum CodingKeys: String, CodingKey {
        case language
        case theme
        case enableHalo
        case enableLiquidElasticity
        case openOnHover
        case libraryVersion
        case gesturesEnabled
        case gameSoundsEnabled
        case enabledCategories
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AxolotlPreferences()
        self.language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? defaults.language
        self.theme = try container.decodeIfPresent(AxolotlTheme.self, forKey: .theme) ?? defaults.theme
        self.enableHalo = try container.decodeIfPresent(Bool.self, forKey: .enableHalo) ?? defaults.enableHalo
        self.enableLiquidElasticity = try container.decodeIfPresent(Bool.self, forKey: .enableLiquidElasticity) ?? defaults.enableLiquidElasticity
        self.openOnHover = try container.decodeIfPresent(Bool.self, forKey: .openOnHover) ?? defaults.openOnHover
        self.gameSoundsEnabled = try container.decodeIfPresent(Bool.self, forKey: .gameSoundsEnabled) ?? defaults.gameSoundsEnabled
        self.gesturesEnabled = try container.decodeIfPresent(Bool.self, forKey: .gesturesEnabled) ?? true
        self.enabledCategories = try container.decodeIfPresent([AxolotlCategory].self, forKey: .enabledCategories) ?? defaults.enabledCategories
        if !container.contains(.gesturesEnabled), enabledCategories.contains(.tools), !enabledCategories.contains(.today) {
            enabledCategories.insert(.today, at: enabledCategories.firstIndex(of: .tools) ?? 0)
        }
        if !container.contains(.gesturesEnabled), enabledCategories.contains(.tools), !enabledCategories.contains(.media) {
            enabledCategories.insert(.media, at: enabledCategories.firstIndex(of: .today) ?? 0)
        }
        if !container.contains(.libraryVersion), enabledCategories.contains(.tools), !enabledCategories.contains(.books) {
            enabledCategories.insert(.books, at: enabledCategories.firstIndex(of: .tools) ?? 0)
        }
        var seen = Set<AxolotlCategory>()
        enabledCategories = enabledCategories.filter { seen.insert($0).inserted }
    }
}
