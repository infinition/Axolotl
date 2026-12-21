<div align="center">
  <img src=".github/axolotl.png" width="160" alt="Axolotl icon">
  <h1>Axolotl</h1>
  <p>Native macOS notch controls, desktop reader, terminal and games.</p>
  <p>
    <img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-green.svg">
    <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-blue.svg">
    <img alt="Swift" src="https://img.shields.io/badge/Swift-6.2-orange.svg">
    <a href="https://github.com/infinition/axolotl/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/infinition/axolotl/actions/workflows/ci.yml/badge.svg"></a>
    <a href="https://github.com/infinition/axolotl/releases"><img alt="Release" src="https://img.shields.io/github/v/release/infinition/axolotl"></a>
  </p>
  <p><a href="#english">English</a> | <a href="#francais">Français</a></p>
</div>

## English

Axolotl is a native macOS SwiftUI and AppKit application that turns the MacBook hardware notch (or a control attached to the top edge on notchless displays) into an elastic, modular control hub and mini-game launcher.

![Compact playback with sample lyrics and volume alert](docs/screenshots/alert.png)

### Daily use

- **Compact controls**. Use the lightning bolt for Shortcuts or the terminal icon to open a shell. During playback, click the cover to open the [player](docs/screenshots/media.png). Music and Spotify detection is optional. Load a matching .lrc file or search LRCLIB, which receives the song title and artist. Local videos open in a floating player.
- **Shortcuts**. Star an action for all apps, or pin it for the frontmost app. App pins take priority in the four quick slots. Press Return to run the first search result. Discreet mode hides compact media details, meeting titles and banner indicators and stops hover expansion.
- **[Agenda](docs/screenshots/today.png)**. Check overlaps, find free slots from 09:00 to 18:00, add events, join supported meetings, complete reminders and start timers.
- **[Books](docs/screenshots/books.png)**. Select a folder to scan its subfolders. The plus button copies PDF and EPUB files to the selected folder and skips existing names. Filter by title, folder or favorite. Switch between covers and list. Resume opens the [desktop reader](docs/screenshots/reader.png) at the saved page. Adjust zoom, page opacity and one or two page mode. Progress is local and keyed by file path. Text EPUBs without DRM are repaginated locally. Complex layouts, inline illustrations and encrypted files are unsupported.
- **Tools**. The SwiftTerm terminal runs interactive login zsh with your shell completion. Right-click pastes, Shift-right-click opens the menu. Use Command-T, W and F for tabs, closing and search. Pin the notch to keep it open. Sessions survive collapse until quit. The mirror stops capture when closed. The color picker reports HEX, RGB, SwiftUI and contrast.
- **[Agents](docs/screenshots/agents.png)**. Merge the hook snippets from Tools > Agents into your Codex, Claude Code or Cursor settings. The helper forwards local session IDs, state, host and available numeric metrics. Review opens the host for confirmation. Codex limits are read on request. The optional Claude Code status line reports estimated cost and quotas when available. Merge it with any existing status line.
- **[Clipboard](docs/screenshots/clipboard.png)**. Optional memory-only history pauses in discreet mode. Marked sensitive content is skipped. Use the conversion menu in Shelf to export images or ZIP files to Downloads. Image exports use the first frame and a maximum edge of 8192 pixels.
- **Arcade and desktop**. Play [naval strategy](docs/screenshots/battleship.png), [checkers](docs/screenshots/checkers.png) or hangman, or arrange tarot spreads on the desktop. Drag files to the shelf to share them. Swipe on the header to change modules. Customize the axolotl, rain and snow in [Settings](docs/screenshots/settings.png).

### Playback and reading

[Playback stays visible](docs/screenshots/expanded.png) when you switch modules. Music can supply plain text without timing. Auto LRCLIB is optional and sends song and artist names when synchronized lyrics are missing. System playback follows the current macOS session including Safari through [MediaRemote Adapter](https://github.com/ungive/mediaremote-adapter). No Safari scripting is needed. This private interface may change. Artwork depends on the source. Settings controls the background opacity of timed lyrics.

Use the vertical arrows to fit a book between the notch and Dock. Escape or an outside click hides an unpinned book. Opening the notch brings it back, except in discreet mode. Close the book to end the session. Opening a messaging app acknowledges its badge in Axolotl. Agent alerts expire after six seconds. Calendar previews end five minutes after the start or when the meeting ends, whichever comes first.

### Arcade

Use arrow keys or drag to merge [Pearls](docs/screenshots/pearls.png). Click or press Space to swim through [Cenote](docs/screenshots/cenote.png). In Settings, choose a custom accent or turn on snow and rain. Snow accumulates on window ledges and shakes loose. Water collects between connected windows and flows over the lower edge. Enable desktop widgets in Settings to include LiveFrame. Each display remembers up to six sets of window IDs across Spaces.

Scroll through [Arcade](docs/screenshots/arcade.png) to play [golf](docs/screenshots/golf.png), chase the pointer, follow windows or play [Corals](docs/screenshots/corals.png) on the desktop. The game opens in the center of the display under the pointer. Use the pin to turn off always-on-top mode. Use the arrow keys to move and rotate and Space to drop. The game pauses when its window loses focus. Press Return to resume. Stop the animated companion from the menu bar. Pulse offers practice or live Mac audio with capture permission. Only audio levels are processed in memory.

For checkers or naval strategy, open the same game on both Macs. Choose **Host nearby game** on one and enter its nine-digit code on the other. Allow local network access. The host plays light or fires first once both fleets are ready. Each Mac only reveals ships after they sink. The match stays separate from solo progress. Leaving or losing the connection ends the network game.

### Installation and permissions

Open the DMG and drag Axolotl to Applications. Grant Camera, Calendar, Reminders and Automation permissions only for features you use. Optional Dock badges and visible Messages and FaceTime banners require Accessibility. Detection depends on macOS and banner settings. Actions stay in the original app. Brightness indicators show key direction. To request a permission again after replacing a local build, quit the app and reset only that permission, for example `tccutil reset Accessibility com.infinition.Axolotl` or `tccutil reset Camera com.infinition.Axolotl`.

### Build from source

Use macOS 14 or later and a Swift 6.2 or newer toolchain. Install CMake to build the pinned playback dependency. The first build downloads and verifies its source.

```sh
swift test
scripts/build_app.sh
```

The app bundle is created in `dist/Axolotl.app`. To install it into Applications, run `scripts/build_app.sh --install`. To create a DMG archive, run `scripts/build_app.sh --dmg`.

Open-source builds use ad-hoc signing. Before first launch, run:

```sh
xattr -cr /Applications/Axolotl.app
```

### Architecture

The five application targets include the local hook helper `AxolotlSignal`.

- `AxolotlKit`: i18n JSON catalog (`en.json` / `fr.json`), themes, module protocols, `MiniGameDescriptor`, `MultiplayerTransport`, and iCloud/local JSON storage.
- `AxolotlCore`: hardware notch detection (`auxiliaryTopLeftArea` / `auxiliaryTopRightArea`), `NotchLiquidShape`, `NotchHaloOverlay`, `NotchWindowController`, `NotchGestureMonitor`, and `DesktopStageController`.
- `AxolotlModules`: independent `Library`, `Shelf`, `Tools` (`ColorPicker`, `Shortcuts`), and `Arcade` (`Tarot`, `Hangman`, `Checkers`, `Battleship`).
- `AxolotlApp`: menu bar entry point, `AxolotlCoordinator`, `NotchRootView`, and `SettingsView`.

### Legal notice

Axolotl is an independent open-source project licensed under the MIT License. It is not affiliated with or endorsed by Apple Inc. or any third-party deck publisher or trademark owner. Rider-Waite card interpretations are adapted from the MIT-licensed Tarotoo dataset. See [Third party notices](THIRD_PARTY_NOTICES.md).

<a id="francais"></a>

## Français

Axolotl est une application native macOS écrite en SwiftUI et AppKit qui transforme l'encoche matérielle du MacBook (ou une barre centrée contre le bord supérieur des écrans sans encoche) en hub liquide modulaire et lanceur de mini-jeux de bureau.

![Notch replié avec paroles de test et volume](docs/screenshots/alert.png)

### Utilisation

- **Notch replié**. L’éclair ouvre Raccourcis et l’icône du terminal ouvre un shell. Pendant la lecture, clique sur la jaquette pour ouvrir le [lecteur](docs/screenshots/media.png). La détection de Musique et Spotify est facultative. Charge un fichier .lrc associé ou lance une recherche sur LRCLIB, qui reçoit le titre et l’artiste. Les vidéos locales s’ouvrent dans un lecteur flottant.
- **Raccourcis**. L’étoile crée un favori commun. L’épingle associe une action à l’app active. Les actions de cette app passent en premier dans les quatre accès rapides. Entrée lance le premier résultat. Le mode discret masque les détails de lecture, les titres des rendez-vous et les indicateurs de bannières dans le notch replié. Il désactive l’ouverture au survol.
- **[Agenda](docs/screenshots/today.png)**. Repère les conflits et les créneaux libres entre 9 h et 18 h, crée un événement, rejoins une réunion compatible, termine un rappel ou démarre le minuteur.
- **[Livres](docs/screenshots/books.png)**. Choisis un dossier pour parcourir ses sous-dossiers. Le bouton + copie des PDF et EPUB dans le dossier sélectionné en conservant les fichiers existants. Filtre par titre, dossier ou favoris. Bascule entre liste et couvertures. Reprendre rouvre le [livre sur le bureau](docs/screenshots/reader.png) à la page mémorisée. Le zoom, l’opacité et la vue simple ou double page sont réglables. La progression locale dépend du chemin du fichier. Les EPUB textuels sans DRM sont repaginés localement. Les illustrations intégrées, les mises en page complexes et les livres chiffrés ne sont pas pris en charge.
- **Outils**. Le terminal SwiftTerm ouvre zsh en mode interactif avec ta complétion habituelle. Clic droit pour coller, Maj et clic droit pour le menu. Cmd-T ouvre un onglet, Cmd-W le ferme, Cmd-F lance une recherche. Les sessions restent actives après repli jusqu’à la fermeture de l’app. Épingle le notch pour le garder ouvert. Le miroir coupe la caméra en quittant la vue. La pipette fournit HEX, RGB, SwiftUI et le contraste.
- **[Agents](docs/screenshots/agents.png)**. Fusionne les hooks proposés dans Outils > Agents avec ta configuration Codex, Claude Code ou Cursor. Le module transmet localement identifiant de session, état, application hôte et métriques numériques disponibles. Le bouton de vérification ouvre l’app pour confirmer la demande. Les limites Codex se lisent à la demande. La ligne de statut facultative de Claude Code transmet le coût estimé et les quotas disponibles. Si tu utilises déjà une ligne de statut, fusionne les deux commandes.
- **[Presse-papiers](docs/screenshots/clipboard.png)**. L’historique facultatif en mémoire se suspend en mode discret et ignore les contenus marqués sensibles. Le menu de conversion du Dépôt exporte images et archives ZIP dans Téléchargements. La conversion d’image garde la première vue et limite le grand côté à 8 192 pixels.
- **Jeux et bureau**. Lance une [bataille navale](docs/screenshots/battleship.png), une partie de [dames](docs/screenshots/checkers.png), un pendu ou un tirage de tarot sur le bureau. Dépose des fichiers pour les partager. Balaye l’en-tête pour changer de module. Personnalise l’axolotl, la pluie et la neige dans les [réglages](docs/screenshots/settings.png).

### Lecture et musique

[La lecture reste visible](docs/screenshots/expanded.png) quand tu changes de module. Musique peut fournir du texte sans horodatage. Auto LRCLIB est facultatif et transmet le titre et l’artiste quand les paroles synchronisées manquent. La source Système suit la lecture macOS, y compris Safari, via [MediaRemote Adapter](https://github.com/ungive/mediaremote-adapter). Cette interface privée peut changer. Aucune automatisation Safari n’est nécessaire. La jaquette dépend de la source. Règle l’opacité du fond des paroles synchronisées dans Réglages.

Les flèches verticales ajustent le livre entre le notch et le Dock. Échap ou un clic extérieur masque un livre non épinglé. Ouvrir le notch le fait revenir, sauf en mode discret. La croix ferme le livre. Ouvrir une messagerie efface son badge dans Axolotl. Les alertes des agents expirent après six secondes. Les rendez-vous disparaissent cinq minutes après leur début ou dès leur fin si elle intervient avant.

### Arcade

Utilise les flèches ou le glisser pour fusionner les [nacres](docs/screenshots/pearls.png). Clique ou appuie sur Espace pour nager dans le [cénote](docs/screenshots/cenote.png). Dans Réglages, personnalise la couleur ou active la météo. La neige s’accumule et tombe quand tu secoues les fenêtres. L’eau reste dans les cuvettes fermées et déborde du côté le plus bas. Active les widgets du bureau dans Réglages pour inclure LiveFrame. Chaque écran garde en mémoire six configurations de fenêtres lors des changements de bureau.

Fais défiler [Arcade](docs/screenshots/arcade.png) pour trouver le [golf](docs/screenshots/golf.png), Chasseur de curseur, Cache-cache et [Coraux](docs/screenshots/corals.png) sur le bureau. Le jeu s’ouvre au centre de l’écran où se trouve le pointeur. Clique sur la punaise pour quitter le mode toujours au premier plan. Utilise les flèches pour déplacer et tourner les pièces et Espace pour les lâcher. Le jeu se met en pause quand sa fenêtre perd le focus. Entrée reprend la partie. Arrête le compagnon animé depuis la barre des menus. Pulsations propose un entraînement et un mode audio du Mac sur autorisation. Le jeu traite les niveaux sonores en mémoire.

Pour les dames et la bataille navale, ouvre le même jeu sur les deux Mac. Clique sur **Créer une partie réseau** sur le premier puis saisis son code à neuf chiffres sur le second. Autorise l’accès au réseau local. L’hôte joue les blancs ou tire le premier une fois les deux flottes prêtes. Chaque Mac révèle uniquement les navires coulés. La partie réseau reste séparée des sauvegardes solo et prend fin à la déconnexion.

### Installation et autorisations

Ouvre le DMG puis glisse Axolotl dans Applications. Autorise la caméra, Calendrier, Rappels et Automatisation selon tes usages. Les options de badges du Dock et de relais des bannières visibles Messages et FaceTime nécessitent Accessibilité. La détection dépend de macOS et des réglages des bannières. Les actions restent dans l’app d’origine. La luminosité indique le sens de la touche pressée. Pour redemander une autorisation après remplacement de l’app, quitte Axolotl et réinitialise seulement celle qui pose problème, par exemple `tccutil reset Accessibility com.infinition.Axolotl` ou `tccutil reset Camera com.infinition.Axolotl`.

### Compiler depuis les sources

Utilise macOS 14 ou ultérieur et Swift 6.2 ou ultérieur. Installe CMake pour compiler le module de lecture système. La première compilation télécharge et vérifie ses sources.

```sh
swift test
scripts/build_app.sh
```

Le bundle applicatif est généré dans `dist/Axolotl.app`. Pour l'installer dans Applications, exécuter `scripts/build_app.sh --install`. Pour créer un DMG, lancer `scripts/build_app.sh --dmg`.

Les builds open source utilisent une signature ad-hoc. Avant le premier lancement, exécuter :

```sh
xattr -cr /Applications/Axolotl.app
```

### Architecture

Les cinq cibles de l’application incluent le programme auxiliaire `AxolotlSignal`.

- `AxolotlKit` : catalogue i18n JSON (`en.json` / `fr.json`), thèmes, protocoles modulaires, `MiniGameDescriptor`, `MultiplayerTransport` et persistance JSON iCloud/locale.
- `AxolotlCore` : détection matérielle d'encoche (`auxiliaryTopLeftArea` / `auxiliaryTopRightArea`), `NotchLiquidShape`, `NotchHaloOverlay`, `NotchWindowController`, `NotchGestureMonitor` et `DesktopStageController`.
- `AxolotlModules` : modules indépendants `Library`, `Shelf`, `Tools` (`ColorPicker`, `Shortcuts`) et `Arcade` (`Tarot`, `Hangman`, `Dames`, `Bataille navale`).
- `AxolotlApp` : point d'entrée barre de menus, `AxolotlCoordinator`, `NotchRootView` et `SettingsView`.

### Mention légale

Axolotl est un projet open source indépendant sous licence MIT. Il n'est ni affilié ni approuvé par Apple Inc. ni par aucun éditeur de jeux de tarot ou titulaire de marque tierce. Les interprétations des cartes Rider-Waite sont adaptées du jeu de données Tarotoo sous licence MIT. Voir [Third party notices](THIRD_PARTY_NOTICES.md).
