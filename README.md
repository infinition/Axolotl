<div align="center">
  <img src=".github/axolotl.png" width="160" alt="Axolotl icon">
  <h1>Axolotl</h1>
  <p>A modular native macOS liquid notch hub and desktop mini-game arcade.</p>
  <p>
    <img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-green.svg">
    <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-blue.svg">
    <img alt="Swift" src="https://img.shields.io/badge/Swift-5.9-orange.svg">
    <a href="https://github.com/infinition/axolotl/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/infinition/axolotl/actions/workflows/ci.yml/badge.svg"></a>
    <a href="https://github.com/infinition/axolotl/releases"><img alt="Release" src="https://img.shields.io/github/v/release/infinition/axolotl"></a>
  </p>
  <p><a href="#english">English</a> | <a href="#francais">Français</a></p>
</div>

## English

Axolotl is a native macOS SwiftUI and AppKit application that turns the MacBook hardware notch (or a floating top-center pill on notchless displays) into an elastic, modular control hub and mini-game launcher.

### Highlights

- **Liquid Notch Shell (`AxolotlCore`)**: concave bezel curves with organic droplet elasticity, reactive halo ripples on events, dynamic auto-resizing per category or game, hover peeking, pinned mode, and full 2-finger trackpad swipe navigation (horizontal across categories or game covers, vertical to open or collapse).
- **Arcade Module (`Arcade`)**: animated cover-art launcher with **Tarot Desk** (78 Rider-Waite cards, 1/3/5 spreads floating above apps, bilingual interpretations, iCloud history compatible with TarotDesk, bounded `NSCache` art cache), **Hangman** (inline notch gameplay with keyboard input and saved streaks), **Checkers** (8x8 tactical board, mandatory captures and multi-jumps, Alpha-Beta AI and 2P local mode, auto-resume, `TurnEnvelope` network protocol), and **Battleship** (dual 8x8 fleet and sonar grids, interactive fleet placement, hunt-and-target AI, auto-resume, `TurnEnvelope` network protocol).
- **Drop Shelf (`Shelf`)**: automatic notch wake-up when dragging files toward the top center of the screen, drag-out staging to other apps, and one-click native AirDrop sharing.
- **Quick Tools (`Tools`)**: native macOS `NSColorSampler` screen color picker (HEX, RGB, SwiftUI) and asynchronous Apple Shortcuts runner.
- **Opt-In Modularity & Sobriety**: disable any category in Settings, choose between Obsidian, macOS Liquid Glass, or Warm Ink themes, switch between English and French at runtime, with zero background polling at rest.

### Build from source

Requirements: macOS 14 or later and Xcode Command Line Tools.

```sh
swift test
scripts/build_app.sh
```

The app bundle is created in `dist/Axolotl.app`. To install it into Applications, run `scripts/build_app.sh --install`. To create a DMG archive, run `scripts/build_app.sh --dmg`.

Open-source builds use ad-hoc signing. Before first launch, run:

```sh
xattr -cr /Applications/Axolotl.app
```

Axolotl does not request protected macOS permissions at launch.

### Architecture

Axolotl is split into four SwiftPM targets:

- `AxolotlKit`: i18n JSON catalog (`en.json` / `fr.json`), themes, module protocols, `MiniGameDescriptor`, `MultiplayerTransport`, and iCloud/local JSON storage.
- `AxolotlCore`: hardware notch detection (`auxiliaryTopLeftArea` / `auxiliaryTopRightArea`), `NotchLiquidShape`, `NotchHaloOverlay`, `NotchWindowController`, `NotchGestureMonitor`, and `DesktopStageController`.
- `AxolotlModules`: independent `Shelf`, `Tools` (`ColorPicker`, `Shortcuts`), and `Arcade` (`Tarot`, `Hangman`, upcoming board game slots).
- `AxolotlApp`: menu bar entry point, `AxolotlCoordinator`, `NotchRootView`, and `SettingsView`.

### Legal notice

Axolotl is an independent open-source project licensed under the MIT License. It is not affiliated with or endorsed by Apple Inc. or any third-party deck publisher or trademark owner. Rider-Waite card interpretations are adapted from the MIT-licensed Tarotoo dataset; see [Third party notices](THIRD_PARTY_NOTICES.md).

## Français

Axolotl est une application native macOS écrite en SwiftUI et AppKit qui transforme l'encoche matérielle du MacBook (ou une pilule flottante centrée sur les écrans sans encoche) en hub liquide modulaire et lanceur de mini-jeux de bureau.

### Points clés

- **Noyau Notch Liquide (`AxolotlCore`)** : courbes concaves intégrées au bord supérieur avec élasticité effet goutte, halo lumineux et ondulation réactive lors des événements, redimensionnement automatique selon la catégorie ou le jeu actif, aperçu au survol, mode épinglé et gestes trackpad à deux doigts (swipe horizontal entre catégories ou jaquettes de jeux, swipe vertical pour ouvrir ou replier).
- **Module Arcade (`Arcade`)** : carrousel de jaquettes animées intégrant **Tarot Desk** (78 cartes Rider-Waite, tirages 1/3/5 cartes flottantes au premier plan, interprétations bilingues, historique iCloud rétro-compatible avec TarotDesk, cache `NSCache` borné), **Pendu** (jouable directement dans le notch au clavier avec séries sauvegardées), **Dames** (plateau 8x8, prises obligatoires et rafles multiples, IA Alpha-Beta et mode 2 joueurs local, reprise automatique, protocole réseau `TurnEnvelope`) et **Bataille navale** (double grille 8x8 flotte et radar sonar, placement libre ou aléatoire, IA chasse/ciblage, reprise automatique, protocole réseau `TurnEnvelope`).
- **Zone de dépôt (`Shelf`)** : réveil automatique du notch lorsqu'un fichier est glissé vers le haut de l'écran, glisser-déposer sortant vers n'importe quelle application et partage AirDrop natif en un clic.
- **Outils rapides (`Tools`)** : pipette écran native `NSColorSampler` (HEX, RGB, SwiftUI) et exécuteur asynchrone de Raccourcis Apple.
- **Modularité opt-in et sobriété** : chaque catégorie est activable dans les réglages, trois apparences disponibles (Obsidienne, Verre liquide macOS, Encre chaude), interface bilingue FR/EN et zéro polling au repos.

### Compiler depuis les sources

Prérequis : macOS 14 ou ultérieur et les outils de ligne de commande Xcode.

```sh
swift test
scripts/build_app.sh
```

Le bundle applicatif est généré dans `dist/Axolotl.app`. Pour l'installer dans Applications, exécuter `scripts/build_app.sh --install`. Pour créer un DMG, lancer `scripts/build_app.sh --dmg`.

Les builds open source utilisent une signature ad-hoc. Avant le premier lancement, exécuter :

```sh
xattr -cr /Applications/Axolotl.app
```

Axolotl ne demande aucune permission système protégée au lancement.

### Architecture

Le projet est découpé en quatre cibles SwiftPM :

- `AxolotlKit` : catalogue i18n JSON (`en.json` / `fr.json`), thèmes, protocoles modulaires, `MiniGameDescriptor`, `MultiplayerTransport` et persistance JSON iCloud/locale.
- `AxolotlCore` : détection matérielle d'encoche (`auxiliaryTopLeftArea` / `auxiliaryTopRightArea`), `NotchLiquidShape`, `NotchHaloOverlay`, `NotchWindowController`, `NotchGestureMonitor` et `DesktopStageController`.
- `AxolotlModules` : modules indépendants `Shelf`, `Tools` (`ColorPicker`, `Shortcuts`) et `Arcade` (`Tarot`, `Hangman`, emplacements des futurs jeux de plateau).
- `AxolotlApp` : point d'entrée barre de menus, `AxolotlCoordinator`, `NotchRootView` et `SettingsView`.

### Mention légale

Axolotl est un projet open source indépendant sous licence MIT. Il n'est ni affilié ni approuvé par Apple Inc. ni par aucun éditeur de jeux de tarot ou titulaire de marque tierce. Les interprétations des cartes Rider-Waite sont adaptées du jeu de données Tarotoo sous licence MIT ; voir [Third party notices](THIRD_PARTY_NOTICES.md).
