import AxolotlKit
import SwiftUI

struct NearbyBar: View {
    @ObservedObject var match: NearbyMatch
    let game: String
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    @State private var entered = ""

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "person.2.fill").foregroundStyle(palette.secondaryAccent)
            if match.status == .idle {
                Button(catalog.text("lan_host")) { match.create(game) }
                Spacer()
                TextField(catalog.text("lan_code"), text: $entered)
                    .textFieldStyle(.plain).monospacedDigit().frame(width: 118)
                    .onChange(of: entered) { _, value in
                        entered = String(value.filter { $0.isASCII && $0.isNumber }.prefix(9))
                    }
                    .onSubmit { if entered.count == 9 { join() } }
                Button(catalog.text("lan_join")) { join() }.disabled(entered.count != 9)
            } else {
                if match.status == .failed {
                    Text(catalog.text("lan_failed")).foregroundStyle(.orange)
                } else if match.game != game {
                    Text(catalog.text("game_" + match.game + "_title"))
                } else if match.status == .hosting {
                    Text(catalog.text("lan_share"))
                    Text(match.code).font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.accent).textSelection(.enabled)
                } else if match.status == .searching {
                    Text(catalog.text("lan_searching"))
                } else {
                    Text(catalog.text("lan_connected")).foregroundStyle(.mint)
                }
                Spacer()
                Button(catalog.text(match.status == .failed ? "lan_retry" : "lan_leave")) { match.leave() }
            }
        }
        .font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.82)
        .foregroundStyle(palette.foreground).buttonStyle(.plain)
        .padding(.horizontal, 12).frame(height: 27)
        .background(palette.elevated, in: RoundedRectangle(cornerRadius: 9))
    }

    private func join() {
        match.join(game, code: entered)
        entered = ""
    }
}
