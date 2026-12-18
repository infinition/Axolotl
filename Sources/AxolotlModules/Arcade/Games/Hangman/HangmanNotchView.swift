import AppKit
import AxolotlKit
import SwiftUI

public struct HangmanNotchView: View {
    @ObservedObject public var session: HangmanSession
    public let catalog: LocalizationCatalog
    public let palette: AxolotlPalette
    public let onBackToLibrary: () -> Void
    public let onPulse: (HaloPulseKind) -> Void

    @FocusState private var boardFocused: Bool

    private var alphabetRows: [[Character]] {
        (catalog.language == .fr ? ["AZERTYUIOP", "QSDFGHJKLM", "WXCVBN"] : ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]).map(Array.init)
    }

    public init(
        session: HangmanSession,
        catalog: LocalizationCatalog,
        palette: AxolotlPalette,
        onBackToLibrary: @escaping () -> Void,
        onPulse: @escaping (HaloPulseKind) -> Void
    ) {
        self.session = session
        self.catalog = catalog
        self.palette = palette
        self.onBackToLibrary = onBackToLibrary
        self.onPulse = onPulse
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            HStack(spacing: 14) {
                HangmanGallowsView(mistakes: session.engine.mistakes, accent: palette.accent, stroke: palette.foreground)
                    .frame(width: 78, height: 84)
                    .padding(6)
                    .background(palette.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(catalog.format("hangman_category_label", catalog.text(session.engine.categoryKey)))
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.secondaryAccent)
                        Spacer()
                        Text(catalog.plural(count: session.engine.attemptsRemaining, oneKey: "hangman_one", otherKey: "hangman_attempts_left"))
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(session.engine.attemptsRemaining <= 2 ? Color(red: 0.98, green: 0.44, blue: 0.42) : palette.muted)
                    }

                    HStack(spacing: 5) {
                        ForEach(Array(session.engine.maskedLetters.enumerated()), id: \.offset) { _, letter in
                            VStack(spacing: 3) {
                                Text(letter.map(String.init) ?? " ")
                                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                                    .foregroundStyle(letterColor(letter))
                                    .frame(width: 22, height: 22)
                                Rectangle()
                                    .fill(palette.border)
                                    .frame(width: 20, height: 2)
                            }
                        }
                    }

                    if session.engine.status == .won {
                        Text(catalog.format("hangman_won", session.engine.spelling))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(red: 0.42, green: 0.90, blue: 0.58))
                    } else if session.engine.status == .lost {
                        Text(catalog.format("hangman_lost", session.engine.spelling))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(red: 0.98, green: 0.44, blue: 0.42))
                    } else {
                        HStack {
                            Text(catalog.text("hangman_hint_type")).foregroundStyle(palette.muted)
                            Spacer()
                            Button {
                                guard let hint = session.engine.hint else { return }
                                session.usedHint = true
                                handleGuess(hint)
                            } label: {
                                Label(catalog.text("hangman_clue"), systemImage: "lightbulb.fill")
                                    .foregroundStyle(palette.accent)
                            }
                            .buttonStyle(.plain)
                            .disabled(session.usedHint)
                            .help(catalog.text("hangman_clue_help"))
                        }
                        .font(.system(size: 10, weight: .medium))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(spacing: 5) {
                ForEach(alphabetRows, id: \.self) { row in
                    HStack(spacing: 4) {
                        ForEach(row, id: \.self) { letter in
                            letterButton(letter).frame(width: 44)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .focusable()
        .focused($boardFocused)
        .onKeyPress(characters: .letters) { press in
            if press.modifiers.intersection([.command, .control, .option]).isEmpty, let char = press.characters.first {
                handleGuess(char)
                return .handled
            }
            return .ignored
        }
        .onAppear {
            boardFocused = true
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: onBackToLibrary) {
                Label(catalog.text("arcade_back"), systemImage: "chevron.left")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.foreground)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(palette.elevated, in: Capsule())
            }
            .buttonStyle(.plain)

            Text(catalog.text("game_hangman_title"))
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(palette.foreground)

            Spacer()

            Text(catalog.format("hangman_streak", session.score.streak))
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.accent)
            Text(catalog.format("hangman_best", session.score.bestStreak))
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.muted)

            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    session.newRound()
                }
                onPulse(.hover)
            } label: {
                Label(catalog.text("hangman_new_word"), systemImage: "arrow.clockwise")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(palette.accent, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func letterColor(_ letter: Character?) -> Color {
        guard let letter else { return .clear }
        if session.engine.status == .lost && !session.engine.guessedLetters.contains(HangmanEngine.normalize(String(letter)).first ?? letter) {
            return Color(red: 0.98, green: 0.44, blue: 0.42)
        }
        return palette.foreground
    }

    private func letterButton(_ letter: Character) -> some View {
        let used = session.engine.guessedLetters.contains(letter)
        let hit = used && session.engine.targetWord.contains(letter)
        return Button {
            handleGuess(letter)
        } label: {
            Text(String(letter))
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(used ? (hit ? .black : palette.muted.opacity(0.45)) : palette.foreground)
                .frame(maxWidth: .infinity)
                .frame(height: 25)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(hit ? Color(red: 0.42, green: 0.90, blue: 0.58) : (used ? palette.elevated.opacity(0.35) : palette.elevated))
                )
        }
        .buttonStyle(.plain)
        .disabled(used || session.engine.status != .playing)
    }

    private func handleGuess(_ letter: Character) {
        guard session.engine.status == .playing else { return }
        guard let key = HangmanEngine.normalize(String(letter)).first, !session.engine.guessedLetters.contains(key) else { return }
        let beforeMistakes = session.engine.mistakes
        let status = session.submit(letter)
        if status == .won {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            onPulse(.success)
        } else if status == .lost {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            onPulse(.alert)
        } else if session.engine.mistakes > beforeMistakes {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        } else {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }
}

private struct HangmanGallowsView: View {
    let mistakes: Int
    let accent: Color
    let stroke: Color

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height

            var frame = Path()
            frame.move(to: CGPoint(x: w * 0.14, y: h * 0.90))
            frame.addLine(to: CGPoint(x: w * 0.52, y: h * 0.90))
            frame.move(to: CGPoint(x: w * 0.28, y: h * 0.90))
            frame.addLine(to: CGPoint(x: w * 0.28, y: h * 0.12))
            frame.addLine(to: CGPoint(x: w * 0.68, y: h * 0.12))
            frame.addLine(to: CGPoint(x: w * 0.68, y: h * 0.24))
            context.stroke(frame, with: .color(stroke.opacity(0.45)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))

            let figureStyle = StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round)
            let figureColor = mistakes >= 6 ? Color(red: 0.98, green: 0.44, blue: 0.42) : accent

            if mistakes >= 1 {
                let head = Path(ellipseIn: CGRect(x: w * 0.58, y: h * 0.24, width: w * 0.20, height: w * 0.20))
                context.stroke(head, with: .color(figureColor), style: figureStyle)
            }
            if mistakes >= 2 {
                var body = Path()
                body.move(to: CGPoint(x: w * 0.68, y: h * 0.43))
                body.addLine(to: CGPoint(x: w * 0.68, y: h * 0.66))
                context.stroke(body, with: .color(figureColor), style: figureStyle)
            }
            if mistakes >= 3 {
                var leftArm = Path()
                leftArm.move(to: CGPoint(x: w * 0.68, y: h * 0.49))
                leftArm.addLine(to: CGPoint(x: w * 0.56, y: h * 0.59))
                context.stroke(leftArm, with: .color(figureColor), style: figureStyle)
            }
            if mistakes >= 4 {
                var rightArm = Path()
                rightArm.move(to: CGPoint(x: w * 0.68, y: h * 0.49))
                rightArm.addLine(to: CGPoint(x: w * 0.80, y: h * 0.59))
                context.stroke(rightArm, with: .color(figureColor), style: figureStyle)
            }
            if mistakes >= 5 {
                var leftLeg = Path()
                leftLeg.move(to: CGPoint(x: w * 0.68, y: h * 0.66))
                leftLeg.addLine(to: CGPoint(x: w * 0.57, y: h * 0.82))
                context.stroke(leftLeg, with: .color(figureColor), style: figureStyle)
            }
            if mistakes >= 6 {
                var rightLeg = Path()
                rightLeg.move(to: CGPoint(x: w * 0.68, y: h * 0.66))
                rightLeg.addLine(to: CGPoint(x: w * 0.79, y: h * 0.82))
                context.stroke(rightLeg, with: .color(figureColor), style: figureStyle)
            }
        }
    }
}
