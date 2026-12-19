import AxolotlKit
import SwiftUI

public struct NotchLiquidShape: Shape {
    public var topEarRadius: CGFloat
    public var bottomCornerRadius: CGFloat
    public var dropletSag: CGFloat
    public var horizontalSkew: CGFloat
    public var isAttachedToTop: Bool

    public init(
        topEarRadius: CGFloat = 14,
        bottomCornerRadius: CGFloat = 22,
        dropletSag: CGFloat = 0,
        horizontalSkew: CGFloat = 0,
        isAttachedToTop: Bool = true
    ) {
        self.topEarRadius = topEarRadius
        self.bottomCornerRadius = bottomCornerRadius
        self.dropletSag = dropletSag
        self.horizontalSkew = horizontalSkew
        self.isAttachedToTop = isAttachedToTop
    }

    public var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get {
            AnimatablePair(
                AnimatablePair(topEarRadius, bottomCornerRadius),
                AnimatablePair(dropletSag, horizontalSkew)
            )
        }
        set {
            topEarRadius = newValue.first.first
            bottomCornerRadius = newValue.first.second
            dropletSag = newValue.second.first
            horizontalSkew = newValue.second.second
        }
    }

    public func path(in rect: CGRect) -> Path {
        if !isAttachedToTop {
            return floatingPillPath(in: rect)
        }
        var path = openPerimeterPath(in: rect)
        path.closeSubpath()
        return path
    }

    public func openPerimeterPath(in rect: CGRect) -> Path {
        if !isAttachedToTop {
            return floatingPillPath(in: rect)
        }

        let ear = min(max(topEarRadius, 6), min(rect.width * 0.14, 24))
        let br = min(max(bottomCornerRadius, 8), min((rect.width - ear * 2) * 0.45, rect.height * 0.65))
        let sag = min(max(dropletSag, -6), 14)
        let skew = min(max(horizontalSkew, -14), 14)

        let leftBody = rect.minX + ear
        let rightBody = rect.maxX - ear
        let bottomY = rect.maxY

        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))

        // Concave left shoulder melting into the display bezel
        path.addCurve(
            to: CGPoint(x: leftBody + skew * 0.25, y: rect.minY + ear),
            control1: CGPoint(x: rect.minX + ear * 0.62, y: rect.minY),
            control2: CGPoint(x: leftBody + skew * 0.15, y: rect.minY + ear * 0.28)
        )

        // Left wall
        path.addLine(to: CGPoint(x: leftBody + skew * 0.45, y: bottomY - br))

        // Bottom-left rounded curve
        path.addCurve(
            to: CGPoint(x: leftBody + br + skew * 0.35, y: bottomY),
            control1: CGPoint(x: leftBody + skew * 0.45, y: bottomY - br * 0.36),
            control2: CGPoint(x: leftBody + br * 0.36 + skew * 0.35, y: bottomY)
        )

        // Bottom edge with subtle organic droplet sag
        path.addCurve(
            to: CGPoint(x: rightBody - br + skew * 0.35, y: bottomY),
            control1: CGPoint(x: rect.midX - rect.width * 0.16 + skew * 0.4, y: bottomY + sag),
            control2: CGPoint(x: rect.midX + rect.width * 0.16 + skew * 0.4, y: bottomY + sag)
        )

        // Bottom-right rounded curve
        path.addCurve(
            to: CGPoint(x: rightBody + skew * 0.45, y: bottomY - br),
            control1: CGPoint(x: rightBody - br * 0.36 + skew * 0.35, y: bottomY),
            control2: CGPoint(x: rightBody + skew * 0.45, y: bottomY - br * 0.36)
        )

        // Right wall
        path.addLine(to: CGPoint(x: rightBody + skew * 0.25, y: rect.minY + ear))

        // Concave right shoulder melting into the display bezel
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control1: CGPoint(x: rightBody + skew * 0.15, y: rect.minY + ear * 0.28),
            control2: CGPoint(x: rect.maxX - ear * 0.62, y: rect.minY)
        )

        return path
    }

    private func floatingPillPath(in rect: CGRect) -> Path {
        let radius = min(bottomCornerRadius, min(rect.width, rect.height) * 0.5)
        let insetRect = CGRect(
            x: rect.minX + 6 + horizontalSkew * 0.2,
            y: rect.minY,
            width: max(40, rect.width - 12),
            height: max(24, rect.height + dropletSag * 0.35)
        )
        return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: insetRect)
    }
}

public struct NotchLiquidRimShape: Shape {
    public var base: NotchLiquidShape

    public init(base: NotchLiquidShape) {
        self.base = base
    }

    public var animatableData: NotchLiquidShape.AnimatableData {
        get { base.animatableData }
        set { base.animatableData = newValue }
    }

    public func path(in rect: CGRect) -> Path {
        base.openPerimeterPath(in: rect)
    }
}

public struct NotchHaloOverlay: View {
    public let shape: NotchLiquidShape
    public let pulseKind: HaloPulseKind
    public let pulseToken: UUID
    public let isEnabled: Bool
    public let accentColor: Color

    @State private var isVisible = false
    @State private var rippleProgress: CGFloat = 0
    @State private var glowIntensity: CGFloat = 0
    @State private var hideTask: DispatchWorkItem?

    public init(
        shape: NotchLiquidShape,
        pulseKind: HaloPulseKind,
        pulseToken: UUID,
        isEnabled: Bool,
        accentColor: Color
    ) {
        self.shape = shape
        self.pulseKind = pulseKind
        self.pulseToken = pulseToken
        self.isEnabled = isEnabled
        self.accentColor = accentColor
    }

    public var body: some View {
        let rim = NotchLiquidRimShape(base: shape)
        ZStack {
            if isEnabled && isVisible {
                rim
                    .stroke(
                        LinearGradient(
                            colors: [
                                activeColor.opacity(0.9),
                                accentColor.opacity(0.75),
                                activeColor.opacity(0.85)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
                    )
                    .blur(radius: 4)
                    .opacity(glowIntensity * 0.82)

                rim
                    .stroke(
                        activeColor.opacity(0.55),
                        style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round)
                    )
                    .scaleEffect(x: 1 + rippleProgress * 0.04, y: 1 + rippleProgress * 0.055, anchor: .top)
                    .opacity((1 - rippleProgress) * 0.68)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: pulseToken) { _, _ in
            triggerRipple()
        }
    }

    private var activeColor: Color {
        pulseKind == .idle || pulseKind == .switchCategory ? accentColor : pulseKind.color
    }

    private func triggerRipple() {
        guard isEnabled, pulseKind != .idle else { return }
        hideTask?.cancel()
        isVisible = true
        rippleProgress = 0
        glowIntensity = 1
        withAnimation(.easeOut(duration: 0.58)) {
            rippleProgress = 1
        }
        withAnimation(.easeOut(duration: 0.72)) {
            glowIntensity = 0
        }
        let work = DispatchWorkItem {
            isVisible = false
        }
        hideTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.76, execute: work)
    }
}
