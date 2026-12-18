import AxolotlCore
import AxolotlKit
import Foundation

private struct TarotSavePayload: Codable {
    var mode: TarotReadingMode
    var question: String
    var history: [TarotReadingRecord]
}

private struct LegacyTarotSavePayload: Codable {
    var language: String?
    var mode: TarotReadingMode?
    var question: String?
    var history: [TarotReadingRecord]?
}

@MainActor
public final class TarotSession: ObservableObject {
    public static let stageID = "axolotl.game.tarot"

    @Published public var mode: TarotReadingMode
    @Published public var question: String
    @Published public var cards: [TarotReadingCard] = []
    @Published public var history: [TarotReadingRecord]
    @Published public var selectedCardIndex = 0
    @Published public var revealedCardIDs = Set<UUID>()
    @Published public var isShowingHistory = false
    @Published public var currentQuestion = ""
    @Published public private(set) var cardMeanings: [String: TarotCardMeaning]

    private var language: AppLanguage
    private let saveURL: URL
    private let legacyURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/TarotDesk/tarot-data.json")

    public init(language: AppLanguage, saveURL: URL? = nil) {
        self.saveURL = saveURL ?? AxolotlStorage.fileURL(named: "tarot-history.json")
        self.language = language
        self.cardMeanings = TarotCardCatalogLoader.load(language)

        if let saved = AxolotlStorage.load(TarotSavePayload.self, from: self.saveURL) {
            self.mode = saved.mode
            self.question = saved.question
            self.history = saved.history
        } else if saveURL == nil, let legacy = AxolotlStorage.load(LegacyTarotSavePayload.self, from: legacyURL) {
            self.mode = legacy.mode ?? .three
            self.question = legacy.question ?? ""
            self.history = legacy.history ?? []
        } else {
            self.mode = .three
            self.question = ""
            self.history = []
        }
    }

    public func syncLanguage(_ newLanguage: AppLanguage) {
        guard newLanguage != language else { return }
        language = newLanguage
        cardMeanings = TarotCardCatalogLoader.load(newLanguage)
        cards = cards.map { card in
            TarotReadingCard(
                id: card.id,
                imageID: card.imageID,
                meaning: cardMeanings[card.imageID] ?? card.meaning,
                isReversed: card.isReversed,
                position: normalizedPositionKey(card.position)
            )
        }
    }

    public var spreadMode: TarotReadingMode {
        TarotReadingMode.allCases.first { $0.count == cards.count } ?? mode
    }

    public func selectMode(_ mode: TarotReadingMode) {
        self.mode = mode
        persist()
    }

    public func updateQuestion(_ value: String) {
        question = value
        persist()
    }

    public func draw() {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, cardMeanings.count >= mode.count else { return }
        let keys = Array(cardMeanings.keys).shuffled().prefix(mode.count)
        cards = zip(keys, mode.positions).compactMap { key, position in
            guard let meaning = cardMeanings[key] else { return nil }
            return TarotReadingCard(imageID: key, meaning: meaning, isReversed: Bool.random(), position: position)
        }
        selectedCardIndex = 0
        revealedCardIDs = []
        currentQuestion = trimmed
        question = ""
        history.insert(
            TarotReadingRecord(language: language.rawValue, mode: mode, question: trimmed, cards: cards),
            at: 0
        )
        if history.count > 500 {
            history = Array(history.prefix(500))
        }
        persist()
    }

    public func reveal(_ index: Int) {
        guard cards.indices.contains(index) else { return }
        selectedCardIndex = index
        let id = cards[index].id
        if revealedCardIDs.contains(id) {
            revealedCardIDs.remove(id)
        } else {
            revealedCardIDs.insert(id)
        }
    }

    public func selectCard(_ index: Int) {
        guard cards.indices.contains(index) else { return }
        selectedCardIndex = index
    }

    public func restore(_ record: TarotReadingRecord) {
        mode = record.mode
        question = ""
        currentQuestion = record.question
        cards = record.cards.map { card in
            TarotReadingCard(
                id: card.id,
                imageID: card.imageID,
                meaning: cardMeanings[card.imageID] ?? card.meaning,
                isReversed: card.isReversed,
                position: normalizedPositionKey(card.position)
            )
        }
        selectedCardIndex = 0
        revealedCardIDs = Set(cards.map(\.id))
        isShowingHistory = false
        persist()
    }

    public func clearReading() {
        cards = []
        revealedCardIDs = []
        selectedCardIndex = 0
        currentQuestion = ""
        DesktopStageController.shared.hide(id: Self.stageID)
    }

    public func showDesktopSpread(catalog: LocalizationCatalog) {
        guard !cards.isEmpty else { return }
        let size: CGSize = switch spreadMode {
        case .single: CGSize(width: 190, height: 300)
        case .three: CGSize(width: 650, height: 300)
        case .five: CGSize(width: 680, height: 600)
        }
        DesktopStageController.shared.show(
            id: Self.stageID,
            size: size,
            layer: .floatingInteractive,
            verticalRatio: 0.13,
            content: TarotDesktopSpreadView(session: self, catalog: catalog)
        )
    }

    public func normalizedPositionKey(_ raw: String) -> String {
        raw.hasPrefix("tarot_") ? raw : "tarot_\(raw)"
    }

    private func persist() {
        AxolotlStorage.save(TarotSavePayload(mode: mode, question: question, history: history), to: saveURL)
    }
}
