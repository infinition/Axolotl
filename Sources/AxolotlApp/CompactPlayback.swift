import SwiftUI
import AxolotlKit

struct CompactPlayback: View {
    @ObservedObject var media: MediaStore
    let palette: AxolotlPalette
    let catalog: LocalizationCatalog
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 5) {
            if media.safariVideo {
                Button { media.perform(.pip) } label: {
                    Image(systemName: media.inPip ? "pip.exit" : "pip.enter").frame(width: 19, height: 24)
                }.help(catalog.text("media_pip")).accessibilityLabel(catalog.text("media_pip"))
            }
            Button { media.perform(.previous) } label: {
                Image(systemName: "backward.fill").frame(width: 17, height: 24)
            }.help(catalog.text("media_prev"))
            Button { media.perform(.toggle) } label: {
                if media.playing {
                    TimelineView(.animation(minimumInterval: 1 / 12, paused: reduceMotion)) { tick in
                        let time = tick.date.timeIntervalSinceReferenceDate
                        HStack(spacing: 2) {
                            ForEach(0..<5, id: \.self) { i in
                                let wave = sin(time * (5.0 + Double(i)) + Double(i * 3))
                                Capsule().fill(i.isMultiple(of: 2) ? palette.accent : palette.secondaryAccent)
                                    .frame(width: 3, height: 4 + 14 * abs(wave))
                            }
                        }.frame(width: 26, height: 24).contentShape(Rectangle())
                    }
                } else {
                    Image(systemName: "play.fill").foregroundStyle(palette.accent).frame(width: 26, height: 24)
                }
            }
            .help(catalog.text("media_toggle"))
            .accessibilityLabel(catalog.text("media_toggle"))
            Button { media.perform(.next) } label: {
                Image(systemName: "forward.fill").frame(width: 17, height: 24)
            }.help(catalog.text("media_next"))
        }
        .font(.system(size: 10, weight: .semibold))
    }
}
