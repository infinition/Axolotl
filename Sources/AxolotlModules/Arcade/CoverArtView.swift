import AxolotlKit
import SwiftUI

public struct GameCoverCardView: View {
    public let game: MiniGameDescriptor
    public let catalog: LocalizationCatalog
    public let isSelected: Bool
    public let isActive: Bool
    public let onSelect: () -> Void
    public let onLaunch: () -> Void

    @State private var isHovered = false

    public init(
        game: MiniGameDescriptor,
        catalog: LocalizationCatalog,
        isSelected: Bool,
        isActive: Bool,
        onSelect: @escaping () -> Void,
        onLaunch: @escaping () -> Void
    ) {
        self.game = game
        self.catalog = catalog
        self.isSelected = isSelected
        self.isActive = isActive
        self.onSelect = onSelect
        self.onLaunch = onLaunch
    }

    public var body: some View {
        Button {
            if isSelected && game.isPlayable {
                onLaunch()
            } else {
                onSelect()
            }
        } label: {
            ZStack(alignment: .bottomLeading) {
                coverBackground
                coverArtwork
                LinearGradient(
                    colors: [.clear, .black.opacity(0.25), .black.opacity(0.86)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        badgePill(
                            game.supportsNetwork ? catalog.text("arcade_badge_network") : modeBadgeText,
                            tint: accentColor
                        )
                        Spacer(minLength: 0)
                    }
                    Spacer()
                    Text(catalog.text(game.titleKey))
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(game.isPlayable
                         ? catalog.text(isActive ? "arcade_resume" : "arcade_play")
                         : catalog.text("arcade_coming_soon"))
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(game.isPlayable ? accentColor : .white.opacity(0.62))
                }
                .padding(9)
            }
            .frame(maxWidth: .infinity).frame(height: 119)
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(
                        isSelected ? accentColor.opacity(0.95) : .white.opacity(0.16),
                        lineWidth: isSelected ? 1.8 : 1
                    )
            )
            .shadow(color: isSelected ? accentColor.opacity(0.32) : .black.opacity(0.35), radius: isSelected ? 12 : 6, y: 5)
            .rotation3DEffect(
                .degrees(isHovered ? 6 : 0),
                axis: (x: -0.4, y: 1, z: 0)
            )
            .scaleEffect(isHovered ? 1.04 : 1.0)
            .opacity(game.isPlayable ? 1.0 : 0.72)
            .animation(.spring(response: 0.30, dampingFraction: 0.76), value: isSelected)
            .animation(.spring(response: 0.24, dampingFraction: 0.75), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var modeBadgeText: String {
        switch game.displayMode {
        case .inlineNotch: catalog.text("arcade_badge_inline")
        case .notchAndDesktop, .notchAndBoard: catalog.text("arcade_badge_desktop")
        }
    }

    private var accentColor: Color {
        switch game.id {
        case "hunter": .orange
        case "climb": .yellow
        case "golf": .mint
        case "corals": .cyan
        case "rhythm": .purple
        case "pearls": Color.mint
        case "cenote": Color.cyan
        case "tarot": Color(red: 0.87, green: 0.70, blue: 0.38)
        case "hangman": Color(red: 0.48, green: 0.88, blue: 0.76)
        case "checkers": Color(red: 0.94, green: 0.62, blue: 0.36)
        default: Color(red: 0.38, green: 0.76, blue: 0.98)
        }
    }

    @ViewBuilder
    private var coverBackground: some View {
        switch game.id {
        case "tarot":
            LinearGradient(
                colors: [Color(red: 0.36, green: 0.11, blue: 0.14), Color(red: 0.12, green: 0.08, blue: 0.09)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "hangman":
            LinearGradient(
                colors: [Color(red: 0.10, green: 0.23, blue: 0.26), Color(red: 0.07, green: 0.11, blue: 0.14)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "checkers":
            LinearGradient(
                colors: [Color(red: 0.31, green: 0.19, blue: 0.12), Color(red: 0.14, green: 0.09, blue: 0.07)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        default:
            LinearGradient(
                colors: [Color(red: 0.07, green: 0.17, blue: 0.30), Color(red: 0.04, green: 0.08, blue: 0.16)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    @ViewBuilder
    private var coverArtwork: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            switch game.id {
            case "hunter", "climb", "golf", "corals", "rhythm":
                let symbol = ["hunter": "eyes", "climb": "macwindow", "golf": "figure.golf", "corals": "square.grid.3x3.fill", "rhythm": "waveform"]
                ZStack {
                    ForEach(0..<4, id: \.self) { i in
                        Circle().stroke(accentColor.opacity(0.24 - Double(i)*0.05), lineWidth: 1)
                            .frame(width: CGFloat(58+i*23))
                    }
                    Image(systemName: symbol[game.id] ?? "gamecontroller")
                        .font(.system(size: 38, weight: .medium)).symbolRenderingMode(.hierarchical).foregroundStyle(accentColor)
                }.position(x: w*0.55, y: h*0.45)
            case "cenote":
                Canvas { context, size in
                    context.scaleBy(x: size.width / 365, y: size.height / 284)
                    CenoteView.draw(Cenote(), accent: AccentColor(rgb: UserDefaults.standard.object(forKey: "appearance.rgb") as? Int ?? 0xF57A9E).color(), in: &context)
                }
            case "pearls":
                HStack(spacing: 4) {
                    ForEach([2, 4, 8], id: \.self) { value in
                        Text(value.formatted()).font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(.black.opacity(0.8)).frame(width: 31, height: 33)
                            .background(value == 2 ? Color.cyan : value == 4 ? .mint : .yellow, in: RoundedRectangle(cornerRadius: 8))
                            .offset(y: value == 4 ? -7 : 0)
                    }
                }.position(x: w * 0.5, y: h * 0.48)
            case "tarot":
                ZStack {
                    Circle()
                        .stroke(accentColor.opacity(0.45), lineWidth: 1.2)
                        .frame(width: w * 0.52, height: w * 0.52)
                    Image(systemName: "sparkles")
                        .font(.system(size: w * 0.28, weight: .light))
                        .foregroundStyle(accentColor.opacity(0.9))
                }
                .position(x: w * 0.5, y: h * 0.42)
            case "hangman":
                VStack(spacing: 4) {
                    Image(systemName: "character.textbox")
                        .font(.system(size: w * 0.26, weight: .medium))
                        .foregroundStyle(accentColor.opacity(0.9))
                    HStack(spacing: 3) {
                        ForEach(0..<4, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(accentColor.opacity(0.55))
                                .frame(width: 10, height: 2.5)
                        }
                    }
                }
                .position(x: w * 0.5, y: h * 0.43)
            case "checkers":
                VStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { row in
                        HStack(spacing: 2) {
                            ForEach(0..<3, id: \.self) { col in
                                RoundedRectangle(cornerRadius: 3)
                                    .fill((row + col).isMultiple(of: 2) ? accentColor.opacity(0.35) : .white.opacity(0.08))
                                    .frame(width: 14, height: 14)
                                    .overlay {
                                        if row == 1 && col == 1 {
                                            Circle().fill(accentColor).padding(3)
                                        }
                                    }
                            }
                        }
                    }
                }
                .position(x: w * 0.5, y: h * 0.42)
            default:
                ZStack {
                    ForEach([0.24, 0.42, 0.60], id: \.self) { ratio in
                        Circle()
                            .stroke(accentColor.opacity(0.38), lineWidth: 1)
                            .frame(width: w * ratio, height: w * ratio)
                    }
                    Image(systemName: "scope")
                        .font(.system(size: w * 0.22, weight: .medium))
                        .foregroundStyle(accentColor.opacity(0.92))
                }
                .position(x: w * 0.5, y: h * 0.42)
            }
        }
    }

    private func badgePill(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 7.5, weight: .bold, design: .monospaced))
            .foregroundStyle(tint)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(.black.opacity(0.52), in: Capsule())
    }
}
