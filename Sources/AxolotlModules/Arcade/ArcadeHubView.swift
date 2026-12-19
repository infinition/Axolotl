import AxolotlKit
import SwiftUI

public enum ArcadeCatalog {
    public static let games: [MiniGameDescriptor] = [
        MiniGameDescriptor(
            id: "tarot",
            titleKey: "game_tarot_title",
            subtitleKey: "game_tarot_subtitle",
            displayMode: .notchAndDesktop,
            supportsNetwork: false,
            isPlayable: true,
            preferredExpandedSize: CGSize(width: 564, height: 390)
        ),
        MiniGameDescriptor(
            id: "hangman",
            titleKey: "game_hangman_title",
            subtitleKey: "game_hangman_subtitle",
            displayMode: .inlineNotch,
            supportsNetwork: false,
            isPlayable: true,
            preferredExpandedSize: CGSize(width: 564, height: 288)
        ),
        MiniGameDescriptor(
            id: "checkers",
            titleKey: "game_checkers_title",
            subtitleKey: "game_checkers_subtitle",
            displayMode: .inlineNotch,
            supportsNetwork: true,
            isPlayable: true,
            preferredExpandedSize: CGSize(width: 564, height: 460)
        ),
        MiniGameDescriptor(
            id: "battleship",
            titleKey: "game_battleship_title",
            subtitleKey: "game_battleship_subtitle",
            displayMode: .inlineNotch,
            supportsNetwork: true,
            isPlayable: true,
            preferredExpandedSize: CGSize(width: 564, height: 434)
        ),
        MiniGameDescriptor(id: "pearls", titleKey: "game_pearls_title", subtitleKey: "game_pearls_subtitle",
                           displayMode: .inlineNotch, supportsNetwork: false, isPlayable: true,
                           preferredExpandedSize: CGSize(width: 564, height: 397)),
        MiniGameDescriptor(id: "cenote", titleKey: "game_cenote_title", subtitleKey: "game_cenote_subtitle",
                           displayMode: .inlineNotch, supportsNetwork: false, isPlayable: true,
                           preferredExpandedSize: CGSize(width: 564, height: 407)),
        MiniGameDescriptor(id: "golf", titleKey: "game_golf_title", subtitleKey: "game_golf_subtitle",
                           displayMode: .inlineNotch, supportsNetwork: false, isPlayable: true,
                           preferredExpandedSize: CGSize(width: 564, height: 348)),
        MiniGameDescriptor(id: "rhythm", titleKey: "game_rhythm_title", subtitleKey: "game_rhythm_subtitle",
                           displayMode: .inlineNotch, supportsNetwork: false, isPlayable: true,
                           preferredExpandedSize: CGSize(width: 564, height: 336)),
        MiniGameDescriptor(id: "hunter", titleKey: "game_hunter_title", subtitleKey: "game_hunter_subtitle",
                           displayMode: .notchAndDesktop, supportsNetwork: false, isPlayable: true,
                           preferredExpandedSize: CGSize(width: 564, height: 320)),
        MiniGameDescriptor(id: "climb", titleKey: "game_climb_title", subtitleKey: "game_climb_subtitle",
                           displayMode: .notchAndDesktop, supportsNetwork: false, isPlayable: true,
                           preferredExpandedSize: CGSize(width: 564, height: 320)),
        MiniGameDescriptor(id: "corals", titleKey: "game_corals_title", subtitleKey: "game_corals_subtitle",
                           displayMode: .notchAndDesktop, supportsNetwork: false, isPlayable: true,
                           preferredExpandedSize: CGSize(width: 564, height: 337))
    ]
}

public struct ArcadeHubView: View {
    public let games: [MiniGameDescriptor]
    @Binding public var selectedIndex: Int
    @Binding public var activeGameID: String?
    public let tarotSession: TarotSession
    public let hangmanSession: HangmanSession
    @ObservedObject var nearby: NearbyMatch
    public let checkersSession: CheckersSession
    public let battleshipSession: BattleshipSession
    public let catalog: LocalizationCatalog
    public let palette: AxolotlPalette
    @Binding public var soundEnabled: Bool
    let fold: () -> Void
    public let onPulse: (HaloPulseKind) -> Void

    public init(
        games: [MiniGameDescriptor] = ArcadeCatalog.games,
        selectedIndex: Binding<Int>,
        activeGameID: Binding<String?>,
        tarotSession: TarotSession,
        hangmanSession: HangmanSession,
        nearby: NearbyMatch,
        checkersSession: CheckersSession,
        battleshipSession: BattleshipSession,
        catalog: LocalizationCatalog,
        palette: AxolotlPalette,
        soundEnabled: Binding<Bool>,
        fold: @escaping () -> Void = {},
        onPulse: @escaping (HaloPulseKind) -> Void
    ) {
        self.fold = fold
        self.games = games
        self._selectedIndex = selectedIndex
        self._activeGameID = activeGameID
        self.tarotSession = tarotSession
        self.hangmanSession = hangmanSession
        self.nearby = nearby
        self.checkersSession = checkersSession
        self.battleshipSession = battleshipSession
        self.catalog = catalog
        self.palette = palette
        self._soundEnabled = soundEnabled
        self.onPulse = onPulse
    }

    private var selectedGame: MiniGameDescriptor {
        games[min(max(selectedIndex, 0), games.count - 1)]
    }

    private func isGameResumable(_ gameID: String) -> Bool {
        switch gameID {
        case "pearls": UserDefaults.standard.data(forKey: "pearls.board") != nil
        case "tarot": !tarotSession.cards.isEmpty
        case "checkers": checkersSession.hasResumableGame
        case "battleship": battleshipSession.hasResumableGame
        default: false
        }
    }

    private func closeActiveGame() {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            activeGameID = nil
        }
        onPulse(.switchCategory)
    }

    public var body: some View {
        VStack(spacing: 8) {
            if let game = activeGameID, game == "checkers" || game == "battleship" {
                NearbyBar(match: nearby, game: game, catalog: catalog, palette: palette)
            }
            if activeGameID == "golf" {
                GolfView(catalog: catalog, palette: palette, back: closeActiveGame)
            } else if activeGameID == "rhythm" {
                RhythmView(catalog: catalog, palette: palette, back: closeActiveGame)
            } else if let id = activeGameID, id == "hunter" || id == "climb" {
                PetControls(game: id, catalog: catalog, palette: palette, back: closeActiveGame, fold: fold)
            } else if activeGameID == "pearls" {
                PearlsView(catalog: catalog, palette: palette, back: closeActiveGame, pulse: onPulse)
            } else if activeGameID == "cenote" {
                CenoteView(catalog: catalog, palette: palette, back: closeActiveGame, pulse: onPulse)
            } else if activeGameID == "tarot" {
                TarotNotchView(
                    session: tarotSession,
                    catalog: catalog,
                    palette: palette,
                    onBackToLibrary: closeActiveGame,
                    onPulse: onPulse
                )
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            } else if activeGameID == "hangman" {
                HangmanNotchView(
                    session: hangmanSession,
                    catalog: catalog,
                    palette: palette,
                    onBackToLibrary: closeActiveGame,
                    onPulse: onPulse
                )
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            } else if activeGameID == "checkers" {
                CheckersNotchView(
                    session: nearby.checkers ?? checkersSession,
                    catalog: catalog,
                    palette: palette,
                    onBackToLibrary: closeActiveGame,
                    onPulse: onPulse
                )
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            } else if activeGameID == "battleship" {
                BattleshipNotchView(
                    session: nearby.battle ?? battleshipSession,
                    catalog: catalog,
                    palette: palette,
                    soundEnabled: $soundEnabled,
                    onBackToLibrary: closeActiveGame,
                    onPulse: onPulse
                )
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            } else {
                libraryCarousel
                    .transition(.opacity)
            }
        }
    }

    private var libraryCarousel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(catalog.text("arcade_title"))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.foreground)
                    Text(catalog.text(selectedGame.subtitleKey))
                        .font(.system(size: 10))
                        .foregroundStyle(palette.muted)
                        .lineLimit(1)
                }
                Spacer()
                if selectedGame.isPlayable {
                    Button {
                        launch(selectedGame)
                    } label: {
                        Label(
                            catalog.text(isGameResumable(selectedGame.id) ? "arcade_resume" : "arcade_play"),
                            systemImage: "play.fill"
                        )
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(palette.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(catalog.text("arcade_coming_soon"))
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.muted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(palette.elevated, in: Capsule())
                }
            }

            ScrollViewReader { reader in
            ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                    GameCoverCardView(
                        game: game,
                        catalog: catalog,
                        isSelected: index == selectedIndex,
                        isActive: isGameResumable(game.id),
                        onSelect: {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                                selectedIndex = index
                            }
                            onPulse(.hover)
                        },
                        onLaunch: {
                            launch(game)
                        }
                    ).id(index)
                }
            }
            .padding(.horizontal, 4).padding(.vertical, 6)
            }
            .onChange(of: selectedIndex, initial: true) { _, i in
                withAnimation(.easeOut(duration: 0.18)) { reader.scrollTo(i) }
            }
            }

            HStack(spacing: 6) {
                ForEach(0..<games.count, id: \.self) { index in
                    Capsule()
                        .fill(index == selectedIndex ? palette.accent : palette.muted.opacity(0.35))
                        .frame(width: index == selectedIndex ? 16 : 5, height: 4)
                        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: selectedIndex)
                }
                Spacer()
                Text(catalog.text("arcade_subtitle"))
                    .font(.system(size: 9))
                    .foregroundStyle(palette.muted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func launch(_ game: MiniGameDescriptor) {
        guard game.isPlayable else { return }
        if game.id == "corals" {
            fold()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { CoralDesktop.show(catalog, palette) }
            return
        }
        withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
            activeGameID = game.id
        }
        onPulse(.switchCategory)
    }
}
