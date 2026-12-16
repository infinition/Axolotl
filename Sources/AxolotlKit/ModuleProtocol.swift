import CoreGraphics
import Foundation

public enum AxolotlCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case arcade
    case shelf
    case tools
    case settings

    public var id: String { rawValue }

    public var titleKey: String {
        "cat_\(rawValue)"
    }

    public var systemImage: String {
        switch self {
        case .arcade: "gamecontroller.fill"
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
    public var enabledCategories: [AxolotlCategory]

    public init(
        language: AppLanguage = .fr,
        theme: AxolotlTheme = .obsidian,
        enableHalo: Bool = true,
        enableLiquidElasticity: Bool = true,
        openOnHover: Bool = true,
        enabledCategories: [AxolotlCategory] = [.arcade, .shelf, .tools, .settings]
    ) {
        self.language = language
        self.theme = theme
        self.enableHalo = enableHalo
        self.enableLiquidElasticity = enableLiquidElasticity
        self.openOnHover = openOnHover
        self.enabledCategories = enabledCategories
    }
}
