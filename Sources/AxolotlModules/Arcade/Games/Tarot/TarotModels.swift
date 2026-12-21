import AppKit
import AxolotlKit
import SwiftUI

public struct TarotCardMeaning: Codable, Sendable {
    public let name: String
    public let upright: String
    public let reversed: String
    public let love: String?
    public let love_reversed: String?
    public let career: String?
    public let career_reversed: String?
    public let spiritual: String?
    public let spiritual_reversed: String?
}

public enum TarotReadingMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case single
    case three
    case five

    public var id: String { rawValue }
    public var key: String { "tarot_mode_\(self == .single ? "one" : rawValue)" }
    public var tipKey: String { "tarot_mode_\(self == .single ? "one" : rawValue)_tip" }
    public var count: Int { self == .single ? 1 : (self == .three ? 3 : 5) }

    public var positions: [String] {
        switch self {
        case .single: ["tarot_one_card_label"]
        case .three: ["tarot_past", "tarot_present", "tarot_future"]
        case .five: ["tarot_past", "tarot_present", "tarot_future", "tarot_challenge", "tarot_advice"]
        }
    }
}

public struct TarotReadingCard: Codable, Identifiable, Sendable {
    public var id: UUID
    public let imageID: String
    public let meaning: TarotCardMeaning
    public let isReversed: Bool
    public let position: String

    public init(id: UUID = UUID(), imageID: String, meaning: TarotCardMeaning, isReversed: Bool, position: String) {
        self.id = id
        self.imageID = imageID
        self.meaning = meaning
        self.isReversed = isReversed
        self.position = position
    }
}

public struct TarotReadingRecord: Codable, Identifiable, Sendable {
    public var id: UUID
    public let date: Date
    public let language: String
    public let mode: TarotReadingMode
    public let question: String
    public let cards: [TarotReadingCard]

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        language: String,
        mode: TarotReadingMode,
        question: String,
        cards: [TarotReadingCard]
    ) {
        self.id = id
        self.date = date
        self.language = language
        self.mode = mode
        self.question = question
        self.cards = cards
    }
}

public enum TarotCardCatalogLoader {
    public static func load(_ language: AppLanguage) -> [String: TarotCardMeaning] {
        let fileName = "tarot-cards-\(language.rawValue)"
        let url = AxolotlResources.modules?.url(
            forResource: fileName,
            withExtension: "json",
            subdirectory: "Resources"
        ) ?? AxolotlResources.modules?.url(forResource: fileName, withExtension: "json")
        guard let url,
              let data = try? Data(contentsOf: url),
              let cards = try? JSONDecoder().decode([String: TarotCardMeaning].self, from: data) else {
            return [:]
        }
        return cards
    }
}

@MainActor
public final class TarotArtCache {
    public static let shared = TarotArtCache()
    private let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 24
        return c
    }()

    private init() {}

    public func image(named name: String) -> NSImage? {
        let key = name as NSString
        if let existing = cache.object(forKey: key) {
            return existing
        }
        let url = AxolotlResources.modules?.url(
            forResource: name,
            withExtension: "png",
            subdirectory: "Resources/CardArt"
        ) ?? AxolotlResources.modules?.url(
            forResource: name,
            withExtension: "png",
            subdirectory: "CardArt"
        )
        guard let url,
              let loaded = NSImage(contentsOf: url) else {
            return nil
        }
        cache.setObject(loaded, forKey: key)
        return loaded
    }

    public func evictAll() {
        cache.removeAllObjects()
    }
}

public struct TarotCardImageView: View {
    public let imageName: String

    public init(imageName: String) {
        self.imageName = imageName
    }

    public var body: some View {
        Group {
            if let image = TarotArtCache.shared.image(named: imageName) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(red: 0.25, green: 0.20, blue: 0.16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color(red: 0.78, green: 0.61, blue: 0.34), lineWidth: 1)
                    )
            }
        }
        .aspectRatio(300.0 / 527.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

public struct TarotFlippingCardView: View {
    public let imageID: String
    public let reversed: Bool
    public let isFaceUp: Bool

    public init(imageID: String, reversed: Bool, isFaceUp: Bool) {
        self.imageID = imageID
        self.reversed = reversed
        self.isFaceUp = isFaceUp
    }

    public var body: some View {
        ZStack {
            TarotCardImageView(imageName: "CardBacks")
                .opacity(isFaceUp ? 0 : 1)
                .rotation3DEffect(.degrees(isFaceUp ? -90 : 0), axis: (x: 0, y: 1, z: 0))
            TarotCardImageView(imageName: imageID)
                .rotationEffect(.degrees(reversed ? 180 : 0))
                .overlay(
                    TarotCardImageView(imageName: "cardBorder")
                        .rotationEffect(.degrees(reversed ? 180 : 0))
                )
                .opacity(isFaceUp ? 1 : 0)
                .rotation3DEffect(.degrees(isFaceUp ? 0 : 90), axis: (x: 0, y: 1, z: 0))
        }
        .animation(.easeInOut(duration: 0.52), value: isFaceUp)
        .accessibilityElement(children: .ignore)
    }
}
