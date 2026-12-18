import AppKit
import AxolotlCore
import AxolotlKit
import SwiftUI

public struct TarotNotchView: View {
    @ObservedObject public var session: TarotSession
    public let catalog: LocalizationCatalog
    public let palette: AxolotlPalette
    public let onBackToLibrary: () -> Void
    public let onPulse: (HaloPulseKind) -> Void

    @State private var shuffleTask: Task<Void, Never>?
    @State private var showingSpread = false
    @State private var isShuffling = false
    @State private var selectedTopic = "general"
    @FocusState private var questionFocused: Bool

    private let gold = Color(red: 0.80, green: 0.63, blue: 0.35)

    public init(
        session: TarotSession,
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

    private var selectedCard: TarotReadingCard? {
        guard session.cards.indices.contains(session.selectedCardIndex) else { return nil }
        return session.cards[session.selectedCardIndex]
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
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

                VStack(alignment: .leading, spacing: 1) {
                    Text(catalog.text(session.isShowingHistory ? "tarot_history_title" : "game_tarot_title"))
                        .font(.custom("Didot", size: 15))
                        .foregroundStyle(palette.foreground)
                    Text(catalog.text("tarot_deck_label"))
                        .font(.system(size: 7, weight: .semibold, design: .monospaced))
                        .tracking(1.1)
                        .foregroundStyle(gold)
                }

                Spacer()

                ForEach(TarotReadingMode.allCases) { mode in
                    Button {
                        session.selectMode(mode)
                    } label: {
                        Text("\(mode.count)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(session.mode == mode ? .black : palette.foreground.opacity(0.78))
                            .frame(width: 24, height: 22)
                            .background(session.mode == mode ? gold : palette.elevated, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(catalog.text(mode.tipKey))
                }
            }

            if session.isShowingHistory {
                historyView
            } else {
                controlsView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .disabled(isShuffling)
        .onDisappear {
            shuffleTask?.cancel()
            isShuffling = false
        }
        .onAppear {
            showingSpread = DesktopStageController.shared.isVisible(id: TarotSession.stageID)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                questionFocused = true
            }
        }
    }

    private var controlsView: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: "text.quote")
                    .font(.system(size: 11))
                    .foregroundStyle(gold)
                TextField(
                    catalog.text(session.cards.isEmpty ? "tarot_question_placeholder" : "tarot_next_question_placeholder"),
                    text: Binding(
                        get: { session.question },
                        set: { session.updateQuestion($0) }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: .serif))
                .foregroundStyle(palette.foreground)
                .focused($questionFocused)
                .onSubmit { draw() }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(palette.elevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(gold.opacity(0.28), lineWidth: 1))

            if isShuffling {
                shuffleAnimation
                    .frame(height: 82)
            } else if session.cards.isEmpty {
                HStack(spacing: 12) {
                    TarotCardImageView(imageName: "CardBacks")
                        .frame(width: 44, height: 77)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(catalog.text("tarot_empty_title"))
                            .font(.custom("Didot", size: 15))
                            .foregroundStyle(palette.foreground)
                        Text(catalog.text("tarot_empty_hint"))
                            .font(.system(size: 10, design: .serif))
                            .foregroundStyle(palette.muted)
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: 82)
            } else {
                if !session.currentQuestion.isEmpty {
                    HStack(spacing: 6) {
                        Text(catalog.text("tarot_current_question"))
                            .font(.system(size: 7, weight: .semibold, design: .monospaced))
                            .tracking(1)
                            .foregroundStyle(gold)
                        Text(session.currentQuestion)
                            .font(.system(size: 11, design: .serif))
                            .foregroundStyle(palette.foreground)
                            .lineLimit(1)
                    }
                }
                cardStrip
                meaningSection
            }

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        session.isShowingHistory = true
                    }
                } label: {
                    Label(catalog.text("tarot_history_button"), systemImage: "clock.arrow.circlepath")
                        .font(.system(size: 10, design: .serif))
                        .foregroundStyle(palette.foreground.opacity(0.82))
                }
                .buttonStyle(.plain)

                Spacer()

                if !session.cards.isEmpty {
                    Button {
                        if DesktopStageController.shared.isVisible(id: TarotSession.stageID) {
                            DesktopStageController.shared.hide(id: TarotSession.stageID)
                            showingSpread = false
                        } else {
                            showSpread()
                        }
                    } label: {
                        Image(systemName: showingSpread ? "eye.slash" : "eye")
                            .font(.system(size: 10))
                            .foregroundStyle(palette.muted)
                            .frame(width: 24, height: 24)
                            .background(palette.elevated, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(catalog.text(showingSpread ? "tarot_hide_cards" : "tarot_show"))
                }

                Button(action: draw) {
                    HStack(spacing: 6) {
                        Image(systemName: isShuffling ? "sparkles" : "shuffle")
                        Text(catalog.text(session.cards.isEmpty ? "tarot_draw" : "tarot_draw_again"))
                    }
                    .font(.system(size: 10, weight: .semibold, design: .serif))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(gold, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(session.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isShuffling)
                .opacity(session.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
            }
        }
    }

    private var cardStrip: some View {
        HStack(spacing: 8) {
            ForEach(Array(session.cards.enumerated()), id: \.element.id) { index, card in
                Button {
                    if session.revealedCardIDs.contains(card.id) {
                        session.selectCard(index)
                    } else {
                        session.reveal(index)
                    }
                } label: {
                    TarotFlippingCardView(
                        imageID: card.imageID,
                        reversed: card.isReversed,
                        isFaceUp: session.revealedCardIDs.contains(card.id)
                    )
                    .frame(width: 36, height: 63)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5)
                            .stroke(index == session.selectedCardIndex ? gold : .clear, lineWidth: 1.5)
                    )
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            Text(catalog.text(session.spreadMode.key))
                .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.muted)
        }
    }

    private var meaningSection: some View {
        Group {
            if let card = selectedCard, session.revealedCardIDs.contains(card.id) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(catalog.text(session.normalizedPositionKey(card.position)).uppercased())
                            .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                            .tracking(1)
                            .foregroundStyle(gold)
                        Spacer()
                        Text(catalog.text(card.isReversed ? "tarot_reversed" : "tarot_upright"))
                            .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.muted)
                    }
                    HStack(alignment: .center, spacing: 8) {
                        Text(card.meaning.name)
                            .font(.custom("Didot", size: 15))
                            .foregroundStyle(palette.foreground)
                        Spacer()
                        ForEach(["general", "love", "career", "spiritual"], id: \.self) { topic in
                            Button(catalog.text("tarot_topic_\(topic)")) {
                                selectedTopic = topic
                            }
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(selectedTopic == topic ? .black : palette.muted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(selectedTopic == topic ? gold : palette.elevated, in: Capsule())
                            .buttonStyle(.plain)
                        }
                    }
                    ScrollView {
                        Text(interpretation(for: card))
                            .font(.system(size: 11, design: .serif))
                            .foregroundStyle(palette.foreground.opacity(0.9))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .id(card.id.uuidString + selectedTopic)
                    .frame(minHeight: 34)
                }
            } else if selectedCard != nil {
                Text(catalog.text("tarot_turn_card_hint"))
                    .font(.system(size: 10.5, design: .serif))
                    .foregroundStyle(palette.muted)
                    .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            }
        }
    }

    private func interpretation(for card: TarotReadingCard) -> String {
        switch selectedTopic {
        case "love":
            return card.isReversed ? (card.meaning.love_reversed ?? card.meaning.reversed) : (card.meaning.love ?? card.meaning.upright)
        case "career":
            return card.isReversed ? (card.meaning.career_reversed ?? card.meaning.reversed) : (card.meaning.career ?? card.meaning.upright)
        case "spiritual":
            return card.isReversed ? (card.meaning.spiritual_reversed ?? card.meaning.reversed) : (card.meaning.spiritual ?? card.meaning.upright)
        default:
            return card.isReversed ? card.meaning.reversed : card.meaning.upright
        }
    }

    private var shuffleAnimation: some View {
        HStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { index in
                TarotCardImageView(imageName: "CardBacks")
                    .frame(width: 36, height: 63)
                    .rotationEffect(.degrees(isShuffling ? (index.isMultiple(of: 2) ? 13 : -13) : 0))
                    .offset(
                        x: isShuffling ? CGFloat(index - 2) * 9 : 0,
                        y: isShuffling && index.isMultiple(of: 2) ? -10 : 0
                    )
                    .animation(
                        .easeInOut(duration: 0.22).repeatCount(5, autoreverses: true).delay(Double(index) * 0.025),
                        value: isShuffling
                    )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var historyView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(catalog.text("tarot_history_subtitle"))
                    .font(.system(size: 9))
                    .foregroundStyle(palette.muted)
                Spacer()
                Button(catalog.text("tarot_back")) {
                    session.isShowingHistory = false
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(gold)
                .buttonStyle(.plain)
            }
            ScrollView {
                if session.history.isEmpty {
                    Text(catalog.text("tarot_history_empty"))
                        .font(.system(size: 11, design: .serif))
                        .foregroundStyle(palette.muted)
                        .frame(maxWidth: .infinity, minHeight: 140)
                } else {
                    LazyVStack(spacing: 6) {
                        ForEach(session.history) { record in
                            Button {
                                session.restore(record)
                                showSpread()
                                onPulse(.success)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(record.date.formatted(
                                            Date.FormatStyle(date: .abbreviated, time: .shortened)
                                                .locale(catalog.language.locale)
                                        ))
                                        Spacer()
                                        Text(catalog.text(record.mode.key))
                                    }
                                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(gold)
                                    Text(record.question)
                                        .font(.system(size: 11, design: .serif))
                                        .foregroundStyle(palette.foreground)
                                        .lineLimit(1)
                                    Text(record.cards.map { session.cardMeanings[$0.imageID]?.name ?? $0.meaning.name }.joined(separator: " · "))
                                        .font(.system(size: 9, design: .serif))
                                        .foregroundStyle(palette.muted)
                                        .lineLimit(1)
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.elevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func showSpread() {
        session.showDesktopSpread(catalog: catalog)
        showingSpread = true
    }

    private func draw() {
        guard !isShuffling, !session.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        isShuffling = true
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        shuffleTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(850))
            guard !Task.isCancelled else { return }
            session.draw()
            isShuffling = false
            showSpread()
            onPulse(.success)
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }
}
