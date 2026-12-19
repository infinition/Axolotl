import AxolotlKit
import SwiftUI

struct AgentsView: View {
    @ObservedObject var store: AgentActivity
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    @State private var reviewFailed = false
    @State private var copied = false

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 9) {
                    if store.sessions.isEmpty {
                        Text(catalog.text("agent_wait")).foregroundStyle(palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ScrollView {
                            ForEach(store.sessions) { session in
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack {
                                            Text(catalog.text("agent_" + session.client))
                                            if let cost = session.cost { Text(cost, format: .currency(code: "USD").precision(.fractionLength(2...4))) }
                                        }
                                        if let tokens = session.tokens { Text(catalog.format("agent_tokens", tokens)) }
                                        if let value = session.fiveHour { Text(catalog.format("agent_5h", 100 - value)) }
                                        if let value = session.sevenDay { Text(catalog.format("agent_week", 100 - value)) }
                                        if session.state == .waiting {
                                            Button(catalog.text("agent_review")) { reviewFailed = !session.review() }
                                                .foregroundStyle(palette.accent)
                                        }
                                        Text(catalog.text("agent_" + session.state.rawValue))
                                            .foregroundStyle(session.state == .waiting ? palette.accent : palette.secondaryAccent)
                                    }
                                    Spacer()
                                    Text(session.date, style: .time).foregroundStyle(palette.muted)
                                    if session.client != "cursor" {
                                    Button { copy(session.resume) } label: { Image(systemName: "doc.on.doc") }
                                        .help(catalog.text("agent_resume"))
                                    }
                                    Button { store.dismiss(session.id) } label: { Image(systemName: "xmark") }
                                        .help(catalog.text("agent_dismiss"))
                                }
                                .padding(7).background(palette.elevated, in: RoundedRectangle(cornerRadius: 9))
                            }
                        }
                    }
                    Menu(catalog.text(copied ? "agent_copied" : "agent_config")) {
                        ForEach(["codex", "claude", "cursor"], id: \.self) { client in
                            Button(catalog.text("agent_" + client)) { copyHooks(client) }
                        }
                        Button(catalog.text("agent_statusline")) { copyHooks("claude", status: true) }
                    }.menuStyle(.borderlessButton)
                    .alert(catalog.text("agent_review_fail"), isPresented: $reviewFailed) {}
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 9) {
                    Text(catalog.text("limit_title")).font(.headline)
                    if let report = store.usage {
                        ForEach(report.windows.indices, id: \.self) { index in
                            window(report.windows[index])
                        }
                        HStack {
                            Text(catalog.text("limit_time"))
                            Text(report.timestamp, format: .dateTime.day().month().hour().minute())
                        }.foregroundStyle(palette.muted)
                    } else {
                        Text(catalog.text(store.attempted ? "limit_empty" : "limit_help"))
                            .foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    Button { store.refresh() } label: {
                        Label(catalog.text(store.refreshing ? "lyrics_loading" : "limit_action"), systemImage: "arrow.clockwise")
                            .foregroundStyle(palette.secondaryAccent)
                    }.disabled(store.refreshing)
                }
                .padding(12)
                .frame(width: 242, alignment: .leading)
                .background(palette.elevated, in: RoundedRectangle(cornerRadius: 13))
            }
        }
        .font(.system(size: 11, weight: .medium, design: .rounded))
        .foregroundStyle(palette.foreground)
        .buttonStyle(.plain)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func window(_ window: LimitWindow) -> some View {
        let reset = window.resetsAt.map { Date(timeIntervalSince1970: $0) }
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                if let minutes = window.windowMinutes, minutes > 0, minutes < 1_000_000 {
                    Text(Duration.seconds(minutes * 60).formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated)))
                }
                Spacer()
                Text(reset ?? .distantFuture <= Date() ? catalog.text("limit_expired") : catalog.format("limit_left", window.remaining))
            }
            ProgressView(value: window.remaining, total: 100).tint(window.remaining <= 15 ? palette.accent : palette.secondaryAccent)
            if let reset {
                HStack {
                    Text(catalog.text("limit_reset"))
                    Text(reset, format: .dateTime.day().month().hour().minute())
                }.foregroundStyle(palette.muted)
            }
        }
    }

    private func copyHooks(_ client: String, status: Bool = false) {
        let path = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/AxolotlSignal").path
        let command = "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "' " + client
        let events = ["UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop"] + (client == "codex" ? ["Interrupt"] : ["Notification"])
        let hooks = Dictionary(uniqueKeysWithValues: events.map {
            ($0, [["hooks": [["type": "command", "command": command]]]])
        })
        var config: [String: Any] = ["hooks": hooks]
        if client == "cursor" {
            let names = ["beforeSubmitPrompt", "postToolUse", "stop"]
            config = ["version": 1, "hooks": Dictionary(uniqueKeysWithValues: names.map { ($0, [["command": command]]) })]
        } else if status {
            config = ["statusLine": ["type": "command", "command": command]]
        }
        if let data = try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys]) {
            copy(String(decoding: data, as: UTF8.self))
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
    }
}
