import AxolotlKit
import Foundation

public struct HangmanWordEntry: Equatable, Sendable {
    public let word: String
    public let categoryKey: String

    public init(word: String, categoryKey: String) {
        self.word = word
        self.categoryKey = categoryKey
    }
}

public enum HangmanStatus: Equatable, Sendable {
    case playing
    case won
    case lost
}

public struct HangmanScoreSave: Codable, Equatable, Sendable {
    public var streak: Int
    public var bestStreak: Int

    public init(streak: Int = 0, bestStreak: Int = 0) {
        self.streak = streak
        self.bestStreak = bestStreak
    }
}

public struct HangmanEngine: Sendable {
    public static let maxMistakes = 6

    public let spelling: String
    public private(set) var targetWord: String
    public private(set) var categoryKey: String
    public private(set) var guessedLetters: Set<Character> = []
    public private(set) var mistakes: Int = 0

    public init(entry: HangmanWordEntry) {
        self.targetWord = Self.normalize(entry.word)
        let letters = entry.word.uppercased().filter { !Self.normalize(String($0)).isEmpty }
        spelling = letters.count == targetWord.count ? letters : targetWord
        self.categoryKey = entry.categoryKey
    }

    public static func normalize(_ raw: String) -> String {
        let folded = raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        return String(folded.uppercased().filter { $0 >= "A" && $0 <= "Z" })
    }

    public var status: HangmanStatus {
        if mistakes >= Self.maxMistakes {
            return .lost
        }
        let allRevealed = targetWord.allSatisfy { guessedLetters.contains($0) }
        return allRevealed ? .won : .playing
    }

    public var attemptsRemaining: Int {
        max(0, Self.maxMistakes - mistakes)
    }

    public var maskedLetters: [Character?] {
        zip(targetWord, spelling).map { char, display in
            (guessedLetters.contains(char) || status == .lost) ? display : nil
        }
    }

    @discardableResult
    public mutating func guess(_ letter: Character) -> Bool {
        guard status == .playing else { return false }
        let normalized = Self.normalize(String(letter))
        guard let char = normalized.first, !guessedLetters.contains(char) else { return false }
        guessedLetters.insert(char)
        if targetWord.contains(char) {
            return true
        } else {
            mistakes += 1
            return false
        }
    }

    public var hint: Character? {
        guard status == .playing else { return nil }
        return targetWord.filter { !guessedLetters.contains($0) }.randomElement()
    }

    private static func words(_ language: AppLanguage) -> [HangmanWordEntry] {
        let catalog = LocalizationCatalog.load(language)
        return ["nature", "tech", "space", "travel"].flatMap { category in
            catalog.text("hangman_words_\(category)").split(separator: " ").map {
                HangmanWordEntry(word: String($0), categoryKey: "hangman_cat_\(category)")
            }
        }
    }

    public static let frenchWords = words(.fr)
    public static let englishWords = words(.en)

    public static func randomWord(for language: AppLanguage, excluding previous: String = "") -> HangmanWordEntry {
        let bank = language == .fr ? frenchWords : englishWords
        return bank.filter { normalize($0.word) != previous }.randomElement() ?? bank[0]
    }
}

@MainActor
public final class HangmanSession: ObservableObject {
    @Published public private(set) var engine: HangmanEngine
    @Published public private(set) var score: HangmanScoreSave

    @Published public var usedHint = false
    private var language: AppLanguage
    private let saveURL = AxolotlStorage.fileURL(named: "hangman-score.json")

    public init(language: AppLanguage) {
        self.language = language
        self.engine = HangmanEngine(entry: HangmanEngine.randomWord(for: language))
        self.score = AxolotlStorage.load(HangmanScoreSave.self, from: saveURL) ?? HangmanScoreSave()
    }

    public func syncLanguage(_ newLanguage: AppLanguage) {
        guard newLanguage != language else { return }
        language = newLanguage
        if engine.guessedLetters.isEmpty {
            newRound()
        }
    }

    public func newRound() {
        usedHint = false
        engine = HangmanEngine(entry: HangmanEngine.randomWord(for: language, excluding: engine.targetWord))
    }

    @discardableResult
    public func submit(_ letter: Character) -> HangmanStatus {
        let previous = engine.status
        guard previous == .playing else { return previous }
        _ = engine.guess(letter)
        let current = engine.status
        if current == .won {
            score.streak += 1
            score.bestStreak = max(score.bestStreak, score.streak)
            AxolotlStorage.save(score, to: saveURL)
        } else if current == .lost {
            score.streak = 0
            AxolotlStorage.save(score, to: saveURL)
        }
        return current
    }
}
