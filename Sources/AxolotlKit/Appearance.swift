import SwiftUI

public enum AxolotlTheme: String, CaseIterable, Codable, Identifiable, Sendable {
    case obsidian
    case liquidGlass
    case warmInk

    public var id: String { rawValue }

    public var localizationKey: String {
        switch self {
        case .obsidian: "settings_theme_obsidian"
        case .liquidGlass: "settings_theme_glass"
        case .warmInk: "settings_theme_warm"
        }
    }

    public var palette: AxolotlPalette {
        switch self {
        case .obsidian:
            AxolotlPalette(
                surface: .black,
                elevated: Color.white.opacity(0.085),
                foreground: Color(red: 0.96, green: 0.97, blue: 0.99),
                muted: Color(red: 0.58, green: 0.62, blue: 0.70),
                accent: Color(red: 0.96, green: 0.48, blue: 0.62),
                secondaryAccent: Color(red: 0.36, green: 0.80, blue: 0.96),
                border: Color.white.opacity(0.11)
            )
        case .liquidGlass:
            AxolotlPalette(
                surface: Color(red: 0.07, green: 0.08, blue: 0.11),
                elevated: Color.white.opacity(0.09),
                foreground: Color(red: 0.96, green: 0.97, blue: 0.99),
                muted: Color(red: 0.70, green: 0.74, blue: 0.82),
                accent: Color(red: 0.44, green: 0.84, blue: 0.98),
                secondaryAccent: Color(red: 0.95, green: 0.56, blue: 0.72),
                border: Color.white.opacity(0.22)
            )
        case .warmInk:
            AxolotlPalette(
                surface: Color(red: 0.12, green: 0.10, blue: 0.09),
                elevated: Color.white.opacity(0.065),
                foreground: Color(red: 0.89, green: 0.83, blue: 0.71),
                muted: Color(red: 0.65, green: 0.60, blue: 0.51),
                accent: Color(red: 0.78, green: 0.61, blue: 0.34),
                secondaryAccent: Color(red: 0.88, green: 0.49, blue: 0.54),
                border: Color(red: 0.78, green: 0.61, blue: 0.34).opacity(0.45)
            )
        }
    }
}

public struct AxolotlPalette: Sendable {
    public let surface: Color
    public let elevated: Color
    public let foreground: Color
    public let muted: Color
    public let accent: Color
    public fileprivate(set) var accentFill: Color
    public fileprivate(set) var onAccent: Color = .black
    public let secondaryAccent: Color
    public let border: Color

    public init(
        surface: Color,
        elevated: Color,
        foreground: Color,
        muted: Color,
        accent: Color,
        secondaryAccent: Color,
        border: Color
    ) {
        self.surface = surface
        self.elevated = elevated
        self.foreground = foreground
        self.muted = muted
        self.accent = accent
        self.accentFill = accent
        self.secondaryAccent = secondaryAccent
        self.border = border
    }
}

public enum HaloPulseKind: Equatable, Sendable {
    case idle
    case hover
    case drop
    case switchCategory
    case success
    case alert

    public var color: Color {
        switch self {
        case .idle: .clear
        case .hover: Color(red: 0.48, green: 0.78, blue: 1.0)
        case .drop: Color(red: 0.35, green: 0.92, blue: 0.75)
        case .switchCategory: Color(red: 0.96, green: 0.52, blue: 0.68)
        case .success: Color(red: 0.42, green: 0.90, blue: 0.58)
        case .alert: Color(red: 0.98, green: 0.42, blue: 0.38)
        }
    }
}

public struct AccentColor: Equatable, Sendable {
    public let rgb: Int

    public init(rgb: Int) { self.rgb = rgb & 0xFFFFFF }

    public init(_ color: Color) {
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .white
        func byte(_ value: CGFloat) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        rgb = byte(c.redComponent) << 16 | byte(c.greenComponent) << 8 | byte(c.blueComponent)
    }

    private var red: Double { Double(rgb >> 16) / 255 }
    private var green: Double { Double((rgb >> 8) & 255) / 255 }
    private var blue: Double { Double(rgb & 255) / 255 }

    public func color(lighten amount: Double = 0) -> Color {
        func tint(_ component: Double) -> Double { component + (1 - component) * amount }
        return Color(.sRGB, red: tint(red), green: tint(green), blue: tint(blue))
    }

    public var needsLightText: Bool {
        func linear(_ n: Double) -> Double { n <= 0.04045 ? n / 12.92 : pow((n + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue) < 0.179
    }
}

public extension AxolotlPalette {
    func customized(_ choice: AccentColor?) -> Self {
        guard let choice else { return self }
        var result = Self(surface: surface, elevated: elevated, foreground: foreground, muted: muted,
                          accent: choice.color(lighten: choice.needsLightText ? 0.52 : 0),
                          secondaryAccent: choice.color(lighten: choice.needsLightText ? 0.72 : 0.36),
                          border: choice.color(lighten: 0.35).opacity(0.24))
        result.accentFill = choice.color()
        result.onAccent = choice.needsLightText ? .white : .black
        return result
    }
}
