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

    public private(set) var targetWord: String
    public private(set) var categoryKey: String
    public private(set) var guessedLetters: Set<Character> = []
    public private(set) var mistakes: Int = 0

    public init(entry: HangmanWordEntry) {
        self.targetWord = Self.normalize(entry.word)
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
        targetWord.map { char in
            (guessedLetters.contains(char) || status == .lost) ? char : nil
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

    public static func randomWord(for language: AppLanguage) -> HangmanWordEntry {
        let bank = language == .fr ? frenchWords : englishWords
        return bank.randomElement() ?? HangmanWordEntry(word: "AXOLOTL", categoryKey: "hangman_cat_nature")
    }

    public static let frenchWords: [HangmanWordEntry] = [
        HangmanWordEntry(word: "AXOLOTL", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "SEQUOIA", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "CASCADE", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "GLACIER", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "VOLCAN", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "ORCHIDEE", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "HORIZON", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "TEMPETE", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "CLAVIER", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "RESEAU", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "NOYAU", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "SERVEUR", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "CAPTEUR", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "PIXEL", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "COMPILATEUR", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "NEBULEUSE", categoryKey: "hangman_cat_space"),
        HangmanWordEntry(word: "GALAXIE", categoryKey: "hangman_cat_space"),
        HangmanWordEntry(word: "ECLIPSE", categoryKey: "hangman_cat_space"),
        HangmanWordEntry(word: "ORBITE", categoryKey: "hangman_cat_space"),
        HangmanWordEntry(word: "COMETE", categoryKey: "hangman_cat_space"),
        HangmanWordEntry(word: "SATURNE", categoryKey: "hangman_cat_space"),
        HangmanWordEntry(word: "BOUSSOLE", categoryKey: "hangman_cat_travel"),
        HangmanWordEntry(word: "ARCHIPEL", categoryKey: "hangman_cat_travel"),
        HangmanWordEntry(word: "PHARE", categoryKey: "hangman_cat_travel"),
        HangmanWordEntry(word: "ESCALE", categoryKey: "hangman_cat_travel"),
        HangmanWordEntry(word: "SENTIER", categoryKey: "hangman_cat_travel")
    ]

    public static let englishWords: [HangmanWordEntry] = [
        HangmanWordEntry(word: "AXOLOTL", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "REDWOOD", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "GLACIER", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "VOLCANO", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "MONSOON", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "CANYON", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "HORIZON", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "MEADOW", categoryKey: "hangman_cat_nature"),
        HangmanWordEntry(word: "KERNEL", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "COMPILER", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "NETWORK", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "SHADER", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "SOCKET", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "TERMINAL", categoryKey: "hangman_cat_tech"),
        HangmanWordEntry(word: "NEBULA", categoryKey: "hangman_cat_space"),
        HangmanWordEntry(word: "ECLIPSE", categoryKey: "hangman_cat_space"),
        HangmanWordEntry(word: "QUASAR", categoryKey: "hangman_cat_space"),
        HangmanWordEntry(word: "GALAXY", categoryKey: "hangman_cat_space"),
        HangmanWordEntry(word: "SOLSTICE", categoryKey: "hangman_cat_space"),
        HangmanWordEntry(word: "COMPASS", categoryKey: "hangman_cat_travel"),
        HangmanWordEntry(word: "HARBOR", categoryKey: "hangman_cat_travel"),
        HangmanWordEntry(word: "ISLAND", categoryKey: "hangman_cat_travel"),
        HangmanWordEntry(word: "SUMMIT", categoryKey: "hangman_cat_travel"),
        HangmanWordEntry(word: "VOYAGE", categoryKey: "hangman_cat_travel")
    ]
}

@MainActor
public final class HangmanSession: ObservableObject {
    @Published public private(set) var engine: HangmanEngine
    @Published public private(set) var score: HangmanScoreSave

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
        engine = HangmanEngine(entry: HangmanEngine.randomWord(for: language))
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
