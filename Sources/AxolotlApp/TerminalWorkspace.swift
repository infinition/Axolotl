import AppKit
import AxolotlKit
import SwiftTerm
import SwiftUI

@MainActor
final class ShellView: LocalProcessTerminalView {
    var onExit: (() -> Void)?
    var onNew: (() -> Void)?
    var onClose: (() -> Void)?

    override func rightMouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.shift) { super.rightMouseDown(with: event) }
        else { paste(self) }
    }

    func handleShortcut(_ event: NSEvent) -> Bool {
        if event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command {
            switch event.charactersIgnoringModifiers {
            case "v": paste(self)
            case "c": copy(self)
            case "f": find()
            case "t": onNew?()
            case "w": onClose?()
            default: return false
            }
            return true
        }
        return false
    }

    func find() {
        let item = NSMenuItem()
        item.tag = Int(NSFindPanelAction.showFindPanel.rawValue)
        performFindPanelAction(item)
    }

    override func processTerminated(_ source: LocalProcess, exitCode: Int32?) {
        super.processTerminated(source, exitCode: exitCode)
        onExit?()
    }

    override func processFailedToStart(_ source: LocalProcess, error: LocalProcessError) {
        onExit?()
    }
}

@MainActor
final class TerminalWorkspace: ObservableObject {
    struct Tab: Identifiable {
        let id = UUID()
        let number: Int
        let view: ShellView
        let folder: URL
        var exited = false
    }

    @Published var tabs = [Tab]()
    @Published var selected: UUID?
    @Published var closing: UUID?
    @Published var folders = UserDefaults.standard.stringArray(forKey: "terminal.folders") ?? []
    @Published private(set) var fontSize: CGFloat = 12
    private var sequence = 0
    var active: Tab? { tabs.first { $0.id == selected } }

    private var keyMonitor: Any?
    private var termination: NSObjectProtocol?

    init() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let view = self?.active?.view, let window = view.window, window.isKeyWindow,
                  window.firstResponder === view else { return event }
            return view.handleShortcut(event) ? nil : event
        }
        termination = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tabs.filter { !$0.exited }.forEach { $0.view.terminate() }
            }
        }
    }

    deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let termination { NotificationCenter.default.removeObserver(termination) }
    }

    func add(folder: URL = FileManager.default.homeDirectoryForCurrentUser) {
        let shell = ShellView(frame: NSRect(x: 0, y: 0, width: 575, height: 296))
        shell.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        shell.nativeBackgroundColor = NSColor(red: 0.045, green: 0.054, blue: 0.082, alpha: 1)
        shell.nativeForegroundColor = NSColor(white: 0.95, alpha: 1)
        sequence += 1
        let tab = Tab(number: sequence, view: shell, folder: folder)
        let id = tab.id
        shell.onExit = { [weak self] in
            guard let self, let i = self.tabs.firstIndex(where: { $0.id == id }) else { return }
            self.tabs[i].exited = true
        }
        shell.onNew = { [weak self] in self?.add(folder: folder) }
        shell.onClose = { [weak self] in self?.closing = id }
        tabs.append(tab)
        selected = id
        shell.startProcess(executable: "/bin/zsh", args: ["-il"], currentDirectory: folder.path)
    }

    func close(_ id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        let tab = tabs.remove(at: index)
        tab.view.onExit = nil
        if !tab.exited { tab.view.terminate() }
        if selected == id { selected = tabs.isEmpty ? nil : tabs[min(index, tabs.count - 1)].id }
        closing = nil
    }

    func zoom(_ by: CGFloat) {
        fontSize = min(20, max(9, fontSize + by))
        tabs.forEach { $0.view.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular) }
    }

    func pinFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if !folders.contains(url.path) { folders.insert(url.path, at: 0) }
        UserDefaults.standard.set(folders, forKey: "terminal.folders")
        add(folder: url)
    }
}

private struct ShellHost: NSViewRepresentable {
    let shell: ShellView

    func makeNSView(context: Context) -> NSView {
        let container = NSView(frame: shell.frame)
        shell.removeFromSuperview()
        shell.autoresizingMask = [.width, .height]
        shell.frame = container.bounds
        container.addSubview(shell)
        DispatchQueue.main.async {
            shell.window?.makeKeyAndOrderFront(nil)
            shell.window?.makeFirstResponder(shell)
        }
        return container
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

struct TerminalPane: View {
    @ObservedObject var workspace: TerminalWorkspace
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 9) {
                ScrollViewReader { reader in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(workspace.tabs) { tab in
                                let active = tab.id == workspace.selected
                                HStack(spacing: 6) {
                                    Button { workspace.selected = tab.id } label: {
                                        Text(catalog.format("term_tab", tab.number))
                                    }
                                    Button { if tab.exited { workspace.close(tab.id) } else { workspace.closing = tab.id } } label: {
                                        Image(systemName: "xmark").font(.system(size: 9))
                                    }.help(catalog.text("term_close"))
                                }
                                .foregroundStyle(active ? .black : palette.muted)
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(active ? palette.secondaryAccent : palette.elevated, in: Capsule())
                                .id(tab.id)
                            }
                        }
                    }.onChange(of: workspace.selected) { _, id in if let id { reader.scrollTo(id) } }
                }
                control("plus", "term_new") { workspace.add() }
                Menu {
                    Button(catalog.text("terminal_add")) { workspace.pinFolder() }
                    ForEach(workspace.folders, id: \.self) { path in
                        Menu((path as NSString).abbreviatingWithTildeInPath) {
                            Button(catalog.text("term_new")) { workspace.add(folder: URL(fileURLWithPath: path)) }
                            Button(catalog.text("unfavorite")) {
                                workspace.folders.removeAll { $0 == path }
                                UserDefaults.standard.set(workspace.folders, forKey: "terminal.folders")
                            }
                        }
                    }
                } label: { Image(systemName: "folder") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                control("magnifyingglass", "term_find") { workspace.active?.view.find() }
                control("doc.on.clipboard", "term_paste") { if let view = workspace.active?.view { view.paste(view) } }
                control("textformat.size.smaller", "term_smaller") { workspace.zoom(-1) }
                control("textformat.size.larger", "term_larger") { workspace.zoom(1) }
            }
            if let tab = workspace.active {
                ShellHost(shell: tab.view).id(tab.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(7).background(Color(red: 0.045, green: 0.054, blue: 0.082), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.border))
                HStack {
                    if tab.exited {
                        Button(catalog.text("term_restart")) { workspace.close(tab.id); workspace.add(folder: tab.folder) }
                    } else {
                        Text(catalog.text("term_tip")).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    Spacer()
                    Text(tab.folder.lastPathComponent).lineLimit(1)
                }.foregroundStyle(palette.muted)
            } else {
                Button(catalog.text("term_new")) { workspace.add() }.frame(maxHeight: .infinity)
            }
        }
        .font(.system(size: 11, weight: .medium, design: .rounded))
        .foregroundStyle(palette.foreground).buttonStyle(.plain)
        .onAppear { if workspace.tabs.isEmpty { workspace.add() } }
        .confirmationDialog(catalog.text("term_confirm"), isPresented: Binding(
            get: { workspace.closing != nil }, set: { if !$0 { workspace.closing = nil } }
        ), titleVisibility: .visible, presenting: workspace.closing) { id in
            Button(catalog.text("term_close"), role: .destructive) { workspace.close(id) }
            Button(catalog.text("cal_cancel"), role: .cancel) {}
        }
    }

    private func control(_ icon: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).frame(width: 20, height: 22) }.help(catalog.text(key))
    }
}
