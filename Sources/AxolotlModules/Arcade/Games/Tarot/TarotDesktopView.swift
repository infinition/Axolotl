import AppKit
import AxolotlKit
import SwiftUI

public struct TarotDesktopSpreadView: View {
    @ObservedObject public var session: TarotSession
    public let catalog: LocalizationCatalog

    private var cardSize: CGSize {
        switch session.spreadMode {
        case .single: CGSize(width: 130, height: 228)
        case .three: CGSize(width: 126, height: 221)
        case .five: CGSize(width: 112, height: 196)
        }
    }

    public var body: some View {
        GeometryReader { geometry in
            let cards = Array(session.cards.prefix(session.spreadMode.count))
            let scale = session.spreadMode == .five ? min(1, geometry.size.height * 0.31 / cardSize.height) : 1
            let displayedCardSize = CGSize(width: cardSize.width * scale, height: cardSize.height * scale)

            ForEach(Array(cards.enumerated()), id: \.element.id) { index, readingCard in
                Button {
                    withAnimation(.easeInOut(duration: 0.52)) {
                        session.reveal(index)
                    }
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                } label: {
                    TarotFlippingCardView(
                        imageID: readingCard.imageID,
                        reversed: readingCard.isReversed,
                        isFaceUp: session.revealedCardIDs.contains(readingCard.id)
                    )
                    .frame(width: displayedCardSize.width, height: displayedCardSize.height)
                    .shadow(color: .black.opacity(0.52), radius: 16, y: 9)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    session.revealedCardIDs.contains(readingCard.id)
                        ? (session.cardMeanings[readingCard.imageID]?.name ?? readingCard.imageID)
                        : catalog.text("tarot_card_hidden")
                )
                .position(position(for: index, count: cards.count, in: geometry.size))
                .transition(.scale(scale: 0.72).combined(with: .opacity))
                .animation(.spring(response: 0.62, dampingFraction: 0.76).delay(Double(index) * 0.09), value: cards.count)
            }
        }
        .background(Color.clear)
    }

    private func position(for index: Int, count: Int, in size: CGSize) -> CGPoint {
        if count == 5 {
            let points = [
                CGPoint(x: 0.18, y: 0.50),
                CGPoint(x: 0.50, y: 0.50),
                CGPoint(x: 0.82, y: 0.50),
                CGPoint(x: 0.50, y: 0.18),
                CGPoint(x: 0.50, y: 0.82)
            ]
            return CGPoint(x: size.width * points[index].x, y: size.height * points[index].y)
        }
        if count == 3 {
            return CGPoint(x: size.width * CGFloat(index + 1) / 4, y: size.height * 0.52)
        }
        return CGPoint(x: size.width / 2, y: size.height / 2)
    }
}
