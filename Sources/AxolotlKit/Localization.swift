import Foundation

public enum AppLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    case fr
    case en

    public var id: String { rawValue }
    public var toggled: AppLanguage { self == .fr ? .en : .fr }
    public var locale: Locale { Locale(identifier: rawValue) }
}

public final class LocalizationCatalog: Sendable {
    public let language: AppLanguage
    public let strings: [String: String]

    public init(language: AppLanguage, strings: [String: String]) {
        self.language = language
        self.strings = strings
    }

    public static func load(_ language: AppLanguage) -> LocalizationCatalog {
        let url = AxolotlResources.kit?.url(
            forResource: language.rawValue,
            withExtension: "json",
            subdirectory: "Resources/locales"
        ) ?? AxolotlResources.kit?.url(
            forResource: language.rawValue,
            withExtension: "json",
            subdirectory: "locales"
        ) ?? AxolotlResources.kit?.url(forResource: language.rawValue, withExtension: "json")
        guard let url,
              let data = try? Data(contentsOf: url),
              let dict = try? JSONDecoder().decode([String: String].self, from: data) else {
            return LocalizationCatalog(language: language, strings: [:])
        }
        return LocalizationCatalog(language: language, strings: dict)
    }

    public func text(_ key: String) -> String {
        strings[key] ?? key
    }

    public func format(_ key: String, _ args: CVarArg...) -> String {
        let template = text(key)
        return String(format: template, locale: language.locale, arguments: args)
    }

    public func plural(count: Int, oneKey: String, otherKey: String) -> String {
        let key = count == 1 ? oneKey : otherKey
        return format(key, count)
    }
}
