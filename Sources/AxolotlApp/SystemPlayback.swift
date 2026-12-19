import AppKit
import AxolotlModules
import Combine

@MainActor
final class SystemPlayback {
    private var stream: Process?
    private var token = UUID()
    private var termination: AnyCancellable?
    var onUpdate: ((NowPlaying?) -> Void)?
    var onFailure: (() -> Void)?

    private func process(_ args: [String]) -> Process {
        let root = Bundle.main.bundleURL.appendingPathComponent("Contents")
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        child.arguments = [root.appendingPathComponent("Resources/mediaremote-adapter.pl").path,
                           root.appendingPathComponent("Frameworks/MediaRemoteAdapter.framework").path] + args
        child.standardError = FileHandle.nullDevice
        child.standardOutput = FileHandle.nullDevice
        child.standardInput = FileHandle.nullDevice
        child.qualityOfService = .utility
        return child
    }

    func start() {
        guard stream == nil else { return }
        let child = process(["stream", "--no-diff", "--debounce=110"])
        let pipe = Pipe()
        child.standardOutput = pipe
        let generation = UUID()
        token = generation
        termination = NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
            .sink { _ in if child.isRunning { child.terminate() } }
        do { try child.run() } catch { onFailure?(); return }
        stream = child
        let handle = pipe.fileHandleForReading
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var buffer = Data()
            var oversized = false
            while true {
                let chunk = handle.availableData
                guard !chunk.isEmpty else { break }
                buffer.append(chunk)
                while let newline = buffer.firstIndex(of: 10) {
                    if !oversized {
                        let item = NowPlaying.parse(buffer.prefix(upTo: newline))
                        DispatchQueue.main.async { [weak self] in
                            guard self?.token == generation else { return }
                            self?.onUpdate?(item)
                        }
                    }
                    oversized = false
                    buffer.removeSubrange(...newline)
                }
                if buffer.count > 16_777_216 { buffer.removeAll(); oversized = true }
            }
            DispatchQueue.main.async { [weak self] in
                guard self?.token == generation else { return }
                self?.stream = nil
                self?.onFailure?()
            }
        }
    }

    func stop() {
        token = UUID()
        if let stream, stream.isRunning { stream.terminate() }
        stream = nil
        termination = nil
    }

    func send(_ action: PlaybackAction) {
        let args: [String]
        switch action {
        case .read: stop(); start(); return
        case .toggle: args = ["send", "2"]
        case .next: args = ["send", "4"]
        case .previous: args = ["send", "5"]
        case .seek(let t):
            guard t.isFinite, (0...1e10).contains(t) else { return }
            args = ["seek", String(Int(t * 1_000_000))]
        }
        let command = process(args)
        command.terminationHandler = { [weak self] child in
            if child.terminationStatus != 0 { Task { @MainActor in self?.onFailure?() } }
        }
        do { try command.run() } catch { onFailure?() }
    }
}
