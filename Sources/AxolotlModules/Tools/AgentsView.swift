import AxolotlKit
import SwiftUI

struct AgentsView: View {
    @ObservedObject var store: AgentActivity
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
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
                                        Text(catalog.text("agent_" + session.client))
                                        Text(catalog.text("agent_" + session.state.rawValue))
                                            .foregroundStyle(session.state == .waiting ? palette.accent : palette.secondaryAccent)
                                    }
                                    Spacer()
                                    Text(session.date, style: .time).foregroundStyle(palette.muted)
                                    Button { copy(session.resume) } label: { Image(systemName: "doc.on.doc") }
                                        .help(catalog.text("agent_resume"))
                                    Button { store.dismiss(session.id) } label: { Image(systemName: "xmark") }
                                        .help(catalog.text("agent_dismiss"))
                                }
                                .padding(7).background(palette.elevated, in: RoundedRectangle(cornerRadius: 9))
                            }
                        }
                    }
                    Menu(catalog.text(copied ? "agent_copied" : "agent_config")) {
                        ForEach(["codex", "claude"], id: \.self) { client in
                            Button(catalog.text("agent_" + client)) { copyHooks(client) }
                        }
                    }.menuStyle(.borderlessButton)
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

    private func copyHooks(_ client: String) {
        let path = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/AxolotlSignal").path
        let command = "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "' " + client
        let events = ["UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop"] + (client == "codex" ? ["Interrupt"] : ["Notification"])
        let hooks = Dictionary(uniqueKeysWithValues: events.map {
            ($0, [["hooks": [["type": "command", "command": command]]]])
        })
        if let data = try? JSONSerialization.data(withJSONObject: ["hooks": hooks], options: [.prettyPrinted, .sortedKeys]) {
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

struct TerminalFolders: View {
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    @State private var folders = UserDefaults.standard.stringArray(forKey: "terminal.folders") ?? []
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { open(FileManager.default.homeDirectoryForCurrentUser) } label: {
                    Label(catalog.text("terminal_home"), systemImage: "house")
                }
                Spacer()
                Button {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    if panel.runModal() == .OK, let path = panel.url?.path, !folders.contains(path) {
                        folders.insert(path, at: 0)
                    }
                } label: {
                    Label(catalog.text("terminal_add"), systemImage: "pin").foregroundStyle(palette.secondaryAccent)
                }
            }
            Text(catalog.text(failed ? "terminal_error" : "terminal_hint")).foregroundStyle(palette.muted)
            ScrollView {
                ForEach(folders, id: \.self) { path in
                    HStack {
                        Button { open(URL(fileURLWithPath: path, isDirectory: true)) } label: {
                            Label((path as NSString).abbreviatingWithTildeInPath, systemImage: "terminal")
                                .lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Button { folders.removeAll { $0 == path } } label: { Image(systemName: "pin.slash") }
                            .help(catalog.text("unfavorite"))
                    }.padding(9).background(palette.elevated, in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .onChange(of: folders) { _, value in UserDefaults.standard.set(value, forKey: "terminal.folders") }
        .font(.system(size: 12)).foregroundStyle(palette.foreground).buttonStyle(.plain)
    }

    private func open(_ url: URL) {
        guard let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal"),
              (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { failed = true; return }
        NSWorkspace.shared.open([url], withApplicationAt: terminal, configuration: .init()) { _, error in
            DispatchQueue.main.async { failed = error != nil }
        }
    }
}
