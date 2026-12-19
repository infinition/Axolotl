import AVKit
import AxolotlKit
import AxolotlModules
import Combine
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class MediaStore: ObservableObject {
    @Published private(set) var source = MusicSource.local
    @Published private(set) var title = ""
    @Published private(set) var artist = ""
    @Published private(set) var album = ""
    @Published private(set) var cover: NSImage?
    @Published private(set) var lyrics = Lyrics()
    @Published private(set) var playing = false
    @Published private(set) var duration: Double = 0
    @Published private(set) var queue = [URL]()
    @Published private(set) var index = 0
    @Published private(set) var problem: String?
    @Published private(set) var searching = false
    @Published var lines = min(2, max(0, UserDefaults.standard.object(forKey: "lyrics.lines") as? Int ?? 2)) {
        didSet { UserDefaults.standard.set(lines, forKey: "lyrics.lines") }
    }
    @Published var showLyrics = false
    @Published var backdrop = min(1, max(0, UserDefaults.standard.object(forKey: "lyrics.opacity") as? Double ?? 1)) {
        didSet { UserDefaults.standard.set(backdrop, forKey: "lyrics.opacity") }
    }
    @Published var detectSystem = !UserDefaults.standard.bool(forKey: "media.systemOff") {
        didSet {
            UserDefaults.standard.set(!detectSystem, forKey: "media.systemOff")
            if !detectSystem && source == .system { stop() }
            configureDetection()
        }
    }
    @Published private(set) var systemName = ""
    private let system = SystemPlayback()
    private(set) var latest: NowPlaying?
    private var dismissed: String?
    private var manual = false
    private var systemFallback = false
    private var playbackRate = 1.0

    @Published var automaticLyrics = UserDefaults.standard.bool(forKey: "lyrics.automatic") {
        didSet {
            UserDefaults.standard.set(automaticLyrics, forKey: "lyrics.automatic")
            if automaticLyrics {
                loadAutomaticLyrics()
            } else if automaticSearch {
                searchTask?.cancel()
                searching = false
                automaticSearch = false
            }
        }
    }

    private var automaticSearch = false
    private var importedLyrics = false
    private var cachedLyrics: [(title: String, artist: String, duration: Double, lyrics: Lyrics)] = []

    private func loadAutomaticLyrics() {
        guard automaticLyrics, hasTrack, !hasVideo, (source != .system || latest?.owner == MusicSource.music.bundleID || latest?.owner == MusicSource.spotify.bundleID), !importedLyrics else { return }
        showLyrics = true
        guard lyrics.cues.isEmpty, !artist.isEmpty else { return }
        if let match = cachedLyrics.first(where: { $0.title == title && $0.artist == artist && abs($0.duration - duration) < 1 }) {
            lyrics = match.lyrics
        } else {
            lookup(automatic: true)
        }
    }

    @Published var showTrack = !UserDefaults.standard.bool(forKey: "media.hideTitle") {
        didSet { UserDefaults.standard.set(!showTrack, forKey: "media.hideTitle") }
    }
    @Published var detect = UserDefaults.standard.bool(forKey: "media.automatic") {
        didSet {
            UserDefaults.standard.set(detect, forKey: "media.automatic")
            configureDetection()
        }
    }
    var detectionEnabled = false { didSet { configureDetection() } }
    private var detectionObservers = Set<AnyCancellable>()

    private func configureDetection() {
        detectionObservers.removeAll()
        guard detectionEnabled else { system.stop(); latest = nil; return }
        system.onUpdate = { [weak self] item in self?.receive(item) }
        system.onFailure = { [weak self] in
            if self?.source == .system { self?.problem = "system_failure" }
        }
        if detectionEnabled && (detectSystem || source == .system) { system.start() }
        else { system.stop(); latest = nil }
        guard detectionEnabled, detect else { return }
        let clients = [MusicSource.music, .spotify]
        if source == .local && queue.isEmpty {
            Task { [weak self, remote] in
                for client in clients {
                    guard self?.detect == true, self?.detectionEnabled == true, self?.source == .local,
                          self?.queue.isEmpty == true else { return }
                    guard !NSRunningApplication.runningApplications(withBundleIdentifier: client.bundleID).isEmpty,
                          let current = try? await remote.read(client, action: .read), current.playing else { continue }
                    guard self?.detect == true, self?.detectionEnabled == true, self?.source == .local,
                          self?.queue.isEmpty == true else { return }
                    self?.connect(client, automatic: true)
                    return
                }
            }
        }
        for client in clients {
            DistributedNotificationCenter.default().publisher(for: client.notification)
                .debounce(for: .milliseconds(200), scheduler: RunLoop.main)
                .sink { [weak self] note in
                    guard let self, !self.manual, self.source != client, self.queue.isEmpty,
                          (note.userInfo?["Player State"] as? String)?.lowercased() == "playing",
                          !NSRunningApplication.runningApplications(withBundleIdentifier: client.bundleID).isEmpty
                    else { return }
                    self.connect(client, automatic: true)
                }.store(in: &detectionObservers)
        }
    }

    var alternative: String? {
        guard detectSystem, let item = latest, source != .system, source != .local, source.bundleID != item.owner else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: item.owner).first?.localizedName ?? item.owner
    }

    private func receive(_ item: NowPlaying?) {
        let prior = latest
        if item?.owner != prior?.owner { systemFallback = false }
        latest = item
        guard queue.isEmpty, !manual || source == .system else {
            if prior?.owner != item?.owner { objectWillChange.send() }
            return
        }
        guard let item else {
            dismissed = nil
            if source == .system { resetTrack() }
            return
        }
        if item.title != dismissed || !item.playing { dismissed = nil }
        guard dismissed == nil, item.playing || (source == .system && (hasTrack || manual)) else { return }
        if detect && !manual && !systemFallback, let app = [MusicSource.music, .spotify].first(where: { $0.bundleID == item.owner }) {
            if source != app { connect(app, automatic: true) }
            return
        }
        guard detectSystem || source == .system else { return }
        if source != .system {
            externalTask?.cancel()
            sourceObservers.removeAll()
            source = .system
            resetTrack()
        }
        let changed = title != item.title || artist != (item.artist ?? "") || prior?.owner != item.owner
        if changed {
            resetTrack()
            title = item.title
            artist = item.artist ?? ""
            album = item.album ?? ""
            systemName = NSRunningApplication.runningApplications(withBundleIdentifier: item.owner).first?.localizedName ?? item.owner
            showLyrics = false
            duration = item.duration ?? 0
            loadAutomaticLyrics()
        }
        if let bytes = item.artworkData, changed || bytes != prior?.artworkData || cover == nil {
            cover = NSImage(data: bytes)
        }
        if problem == "system_failure" { problem = nil }
        if duration != (item.duration ?? 0) { duration = item.duration ?? 0 }
        playbackRate = item.playbackRate ?? 1
        start = .now
        offset = item.position(at: start)
        if playing != item.playing { playing = item.playing }
    }

    let player = AVPlayer()
    private let remote = ExternalMusic()
    private var start: Date = .now
    private var offset: Double = 0
    private var trackID = UUID()
    private var loadTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var externalTask: Task<Void, Never>?
    private var playbackObservers = Set<AnyCancellable>()
    private var sourceObservers = Set<AnyCancellable>()
    private var videoPanel: NSPanel?

    var hasTrack: Bool { !title.isEmpty }
    var captionCount: Int { lyrics.cues.isEmpty ? 0 : lines }
    var hasVideo: Bool { source == .local && queue.indices.contains(index) && Self.movie(queue[index]) }

    static func movie(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) == true
    }

    func position() -> Double {
        let seconds = source == .local ? player.currentTime().seconds : offset + (playing ? -start.timeIntervalSinceNow * playbackRate : 0)
        return seconds.isFinite ? min(max(0, seconds), max(duration, 0)) : 0
    }

    func pick(catalog: LocalizationCatalog) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio, .movie]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { open(panel.urls, catalog: catalog) }
    }

    func open(_ urls: [URL], catalog: LocalizationCatalog) {
        guard !urls.isEmpty else { return }
        stop()
        queue = urls
        play(0)
        if hasVideo { showVideo(catalog: catalog) }
    }

    private func resetTrack() {
        searchTask?.cancel()
        loadTask?.cancel()
        trackID = UUID()
        importedLyrics = false
        automaticSearch = false
        problem = nil
        searching = false
        cover = nil
        lyrics = Lyrics()
        title = ""
        artist = ""
        album = ""
        duration = 0
        playing = false
        offset = 0
        systemName = ""
        playbackRate = 1
    }

    func stop() {
        if source != .local { dismissed = title }
        manual = false
        if !detectSystem { system.stop(); latest = nil }
        externalTask?.cancel()
        sourceObservers.removeAll()
        playbackObservers.removeAll()
        player.pause()
        player.replaceCurrentItem(with: nil)
        videoPanel?.orderOut(nil)
        videoPanel?.contentView = nil
        videoPanel = nil
        source = .local
        resetTrack()
        queue = []
        index = 0
    }

    func play(_ selected: Int) {
        guard queue.indices.contains(selected) else { return }
        playbackObservers.removeAll()
        resetTrack()
        index = selected
        let url = queue[selected]
        if !hasVideo { videoPanel?.orderOut(nil) }
        else if let videoPanel { videoPanel.orderFrontRegardless() }
        title = url.deletingPathExtension().lastPathComponent
        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: item)
        let id = trackID
        NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime, object: item)
            .receive(on: RunLoop.main).sink { [weak self] _ in
                guard let self, self.trackID == id else { return }
                if self.index + 1 < self.queue.count { self.play(self.index + 1) }
                else { self.player.pause(); self.player.seek(to: .zero) }
            }.store(in: &playbackObservers)
        player.publisher(for: \.rate).receive(on: RunLoop.main).sink { [weak self] rate in
            guard let self, self.trackID == id else { return }
            self.playing = rate > 0
        }.store(in: &playbackObservers)
        item.publisher(for: \.status).receive(on: RunLoop.main).sink { [weak self] status in
            guard let self, self.trackID == id, status == .failed else { return }
            self.problem = "media_failure"
            self.player.pause()
        }.store(in: &playbackObservers)
        player.play()
        loadTask = Task { [weak self] in
            let length = try? await asset.load(.duration).seconds
            let metadata = (try? await asset.load(.commonMetadata)) ?? []
            func field(_ key: AVMetadataKey) -> AVMetadataItem? { metadata.first { $0.commonKey == key } }
            let name = try? await field(.commonKeyTitle)?.load(.stringValue)
            let artist = try? await field(.commonKeyArtist)?.load(.stringValue)
            let album = try? await field(.commonKeyAlbumName)?.load(.stringValue)
            let artwork = try? await field(.commonKeyArtwork)?.load(.dataValue)
            let embedded = try? await asset.load(.lyrics)
            let sidecar = await Task.detached {
                Self.readLyrics(url.deletingPathExtension().appendingPathExtension("lrc"))
            }.value
            guard let self, self.trackID == id, !Task.isCancelled else { return }
            if let length, length.isFinite { self.duration = length }
            if let name, !name.isEmpty { self.title = name }
            self.artist = artist ?? ""
            self.album = album ?? ""
            self.cover = artwork.flatMap(NSImage.init(data:))
            if self.lyrics.plain.isEmpty { self.lyrics = sidecar ?? Lyrics(embedded ?? "") }
            self.loadAutomaticLyrics()
        }
    }

    func attachLyrics() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "lrc") ?? .plainText, .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        searchTask?.cancel()
        searching = false
        if let result = Self.readLyrics(url) {
            importedLyrics = true
            lyrics = result
            problem = nil
            showLyrics = true
        } else { problem = "lyrics_missing" }
    }

    private nonisolated static func readLyrics(_ url: URL) -> Lyrics? {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              values.isRegularFile == true, let size = values.fileSize, size < 1_000_000,
              let text = try? String(contentsOf: url, encoding: .utf8), !text.isEmpty else { return nil }
        return Lyrics(text)
    }

    func lookup(automatic: Bool = false) {
        guard !artist.isEmpty, !searching else { return }
        searching = true
        automaticSearch = automatic
        let id = trackID
        problem = nil
        searchTask = Task { [weak self, title, artist, duration] in
            let result = try? await Lyrics.lookup(title: title, artist: artist, duration: duration)
            guard !Task.isCancelled, let self, self.trackID == id else { return }
            self.searching = false
            self.automaticSearch = false
            if let result, !result.plain.isEmpty {
                if !automatic || !result.cues.isEmpty || self.lyrics.plain.isEmpty { self.lyrics = result }
                if !automatic { self.showLyrics = true }
                self.cachedLyrics.insert((title, artist, duration, self.lyrics), at: 0)
                if self.cachedLyrics.count > 30 { self.cachedLyrics.removeLast() }
            } else if !automatic || self.lyrics.plain.isEmpty { self.problem = "lyrics_missing" }
        }
    }

    func connect(_ newSource: MusicSource, automatic: Bool = false) {
        stop()
        manual = !automatic && newSource != .local
        dismissed = nil
        source = newSource
        guard source != .local else { return }
        if source == .system {
            system.start()
            receive(latest)
            return
        } else {
            DistributedNotificationCenter.default().publisher(for: source.notification)
                .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
                .sink { [weak self] _ in self?.updateRemote(.read) }
                .store(in: &sourceObservers)
        }
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)
            .receive(on: RunLoop.main).sink { [weak self] note in
                if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                   self?.source.bundleID == app.bundleIdentifier { self?.stop() }
            }.store(in: &sourceObservers)
        updateRemote(.read)
    }

    private func updateRemote(_ action: PlaybackAction) {
        guard source != .local else { return }
        externalTask?.cancel()
        externalTask = Task { [weak self, source, remote] in
            let track: RemoteTrack
            do {
                track = try await remote.read(source, action: action)
            } catch {
                guard let self, !Task.isCancelled, self.source == source else { return }
                if let item = self.latest, item.owner == source.bundleID, self.detectSystem {
                    self.sourceObservers.removeAll()
                    self.source = .system
                    self.systemFallback = true
                    self.receive(item)
                    return
                }
                self.resetTrack()
                self.problem = "remote_failure"
                return
            }
            guard let self, !Task.isCancelled, self.source == source else { return }
            if track.title != self.title || track.artist != self.artist || track.album != self.album {
                self.resetTrack()
                self.title = track.title
                self.artist = track.artist
                self.album = track.album
                self.duration = track.duration
                self.lyrics = Lyrics(track.lyrics ?? "")
                if !self.lyrics.plain.isEmpty { self.showLyrics = true }
                self.loadAutomaticLyrics()
                self.loadTask = Task {
                    let data = try? await remote.cover(source, track: track)
                    if !Task.isCancelled { self.cover = data.flatMap(NSImage.init(data:)) }
                }
            } else if !self.importedLyrics, self.lyrics.plain.isEmpty, let text = track.lyrics, !text.isEmpty {
                self.lyrics = Lyrics(text)
                self.showLyrics = true
            }
            self.start = .now
            self.offset = track.position
            self.duration = track.duration
            self.playing = track.playing
        }
    }

    func perform(_ action: PlaybackAction) {
        if source == .system { system.send(action); return }
        if source != .local { updateRemote(action); return }
        switch action {
        case .read: break
        case .toggle: playing ? player.pause() : player.play()
        case .next: play((index + 1) % max(1, queue.count))
        case .previous: play(index == 0 ? queue.count - 1 : index - 1)
        case .seek(let value): player.seek(to: CMTime(seconds: value, preferredTimescale: 600))
        }
    }

    func showVideo(catalog: LocalizationCatalog) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? .main else { return }
        let width = min(400, screen.visibleFrame.width * 0.8)
        let height = width * 9 / 16
        let rect = NSRect(x: screen.frame.midX - width / 2, y: screen.visibleFrame.maxY - height - 23,
                          width: width, height: height)
        let panel = videoPanel ?? NSPanel(contentRect: rect, styleMask: [.titled, .closable, .resizable, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.title = catalog.text("media_pip")
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.minSize = CGSize(width: 220, height: 130)
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .floating
        view.allowsPictureInPicturePlayback = true
        panel.contentView = view
        panel.orderFrontRegardless()
        videoPanel = panel
    }
}
