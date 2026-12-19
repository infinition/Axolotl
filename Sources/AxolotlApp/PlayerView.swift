import AxolotlKit
import SwiftUI

struct CoverView: View {
    @ObservedObject var media: MediaStore
    let size: CGFloat
    @AppStorage("appearance.rgb") private var rgb: Int?

    var body: some View {
        ZStack {
            LinearGradient(colors: [.indigo, .purple.opacity(0.55), AccentColor(rgb: rgb ?? 0xF57A9E).color().opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let cover = media.cover {
                Image(nsImage: cover).resizable().scaledToFill()
            } else {
                Image(systemName: media.hasVideo ? "film" : "music.note")
                    .font(.system(size: size * 0.38, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.15))
    }
}

struct CaptionView: View {
    @ObservedObject var media: MediaStore
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let active = media.lyrics.index(at: media.position()) ?? -1
            VStack(spacing: 2) {
                ForEach(0..<media.captionCount, id: \.self) { i in
                    let row = active + i
                    let text = media.lyrics.cues.indices.contains(row) ? media.lyrics.cues[row].text : ""
                    Text(text.isEmpty && i == 0 ? media.title : text)
                        .font(.system(size: i == 0 ? 13 : 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(i == 0 ? 1 : 0.6))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(height: 16)
                }
            }
        }
        .shadow(color: .black, radius: 2, y: 1)
        .padding(.horizontal, 15)
    }
}

struct PlayerView: View {
    @ObservedObject var media: MediaStore
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    let collapse: () -> Void
    @State private var seeking: Double?

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(MusicSource.allCases, id: \.self) { source in
                    let active = media.source == source
                    Button {
                        if !active { media.connect(source) }
                        else if source != .local { media.perform(.read) }
                    } label: {
                        Text(active && source == .system && !media.systemName.isEmpty ? media.systemName : catalog.text("media_" + source.rawValue)).lineLimit(1).minimumScaleFactor(0.82)
                            .padding(.horizontal, 8).padding(.vertical, 6)
                            .foregroundStyle(active ? palette.onAccent : palette.foreground)
                            .background(active ? palette.accentFill : palette.elevated, in: Capsule())
                    }
                }
                Spacer()
                Toggle(catalog.text("lyrics_auto"), isOn: $media.automaticLyrics)
                    .toggleStyle(.switch).controlSize(.mini).fixedSize().help(catalog.text("lyrics_auto_setting"))
                Button { media.pick(catalog: catalog); if media.hasVideo { collapse() } } label: {
                    Label(catalog.text("media_open"), systemImage: "folder.badge.plus").labelStyle(.iconOnly).help(catalog.text("media_open"))
                }
                .foregroundStyle(palette.secondaryAccent)
                if media.hasTrack || media.source != .local {
                    icon("xmark.circle", "media_stop") { media.stop() }
                }
            }
            if media.hasTrack {
                nowPlaying
                HStack(spacing: 10) {
                    Button { media.showLyrics.toggle() } label: {
                        Label(catalog.text("media_lyrics"), systemImage: "quote.bubble")
                    }.foregroundStyle(media.showLyrics ? palette.accent : palette.foreground)
                    Button { media.attachLyrics() } label: {
                        Label(catalog.text("lyrics_file"), systemImage: "plus")
                    }
                    Button { media.lookup() } label: {
                        Label(catalog.text(media.searching ? "lyrics_loading" : "lyrics_search"), systemImage: "magnifyingglass")
                    }
                    .help(catalog.text("lyrics_privacy"))
                    .disabled(media.searching || media.artist.isEmpty)
                    Spacer()
                    if !media.lyrics.cues.isEmpty {
                        HStack(spacing: 3) {
                            ForEach(0...2, id: \.self) { count in
                                Button { media.lines = count } label: {
                                    Text(catalog.text("lyrics_lines_\(count)"))
                                        .lineLimit(1)
                                        .padding(.horizontal, 8).padding(.vertical, 5)
                                        .foregroundStyle(media.lines == count ? palette.onAccent : palette.foreground)
                                        .background(media.lines == count ? palette.accentFill : palette.elevated, in: Capsule())
                                }
                            }
                        }
                    }
                }
                if let key = media.problem { message(key) }
                if media.showLyrics {
                    if media.lyrics.plain.isEmpty {
                        if media.problem == nil { message(media.searching ? "lyrics_loading" : "lyrics_hint") }
                    } else {
                        lyricSheet
                    }
                } else {
                    queue
                }
            } else {
                Spacer()
                Image(systemName: "music.note.list").font(.system(size: 32)).foregroundStyle(palette.accent)
                message(media.problem ?? "media_hint")
                Spacer()
            }
        }
        .font(.system(size: 11, weight: .medium, design: .rounded))
        .foregroundStyle(palette.foreground)
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func message(_ key: String) -> some View {
        Text(catalog.text(key)).multilineTextAlignment(.center).foregroundStyle(palette.muted)
    }

    private var nowPlaying: some View {
        HStack(spacing: 16) {
            CoverView(media: media, size: 132)
                .shadow(color: palette.accent.opacity(0.14), radius: 11, y: 3)
            VStack(alignment: .leading, spacing: 5) {
                Text(media.title).font(.system(size: 16, weight: .bold)).lineLimit(1)
                Text([media.artist, media.album].filter { !$0.isEmpty }.joined(separator: " · "))
                    .foregroundStyle(palette.muted).lineLimit(1)
                TimelineView(.animation(minimumInterval: 0.5, paused: !media.playing)) { _ in
                    HStack {
                        Text(Duration.seconds(seeking ?? media.position()).formatted(.time(pattern: .minuteSecond)))
                        Slider(value: Binding(get: { seeking ?? media.position() }, set: { seeking = $0 }),
                               in: 0...max(1, media.duration), onEditingChanged: { editing in
                            if !editing, let target = seeking {
                                media.perform(.seek(target))
                                seeking = nil
                            }
                        }).controlSize(.small).tint(palette.accent).disabled(media.duration == 0)
                        Text(Duration.seconds(media.duration).formatted(.time(pattern: .minuteSecond)))
                    }.font(.system(size: 10, design: .monospaced))
                }
                HStack(spacing: 14) {
                    icon("backward.fill", "media_prev") { media.perform(.previous) }
                    icon(media.playing ? "pause.fill" : "play.fill", "media_toggle") { media.perform(.toggle) }
                        .foregroundStyle(palette.accent)
                    icon("forward.fill", "media_next") { media.perform(.next) }
                    Spacer()
                    if media.hasVideo {
                        icon("pip.enter", "media_pip") { media.showVideo(catalog: catalog); collapse() }
                    }
                    if media.source != .local {
                        icon("arrow.clockwise", "shortcuts_refresh") { media.perform(.read) }
                    }
                }
            }
        }
        .padding(11)
        .background(palette.elevated, in: RoundedRectangle(cornerRadius: 16))
    }

    private func icon(_ symbol: String, _ key: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14)).frame(width: 26, height: 24).contentShape(Rectangle())
        }.help(catalog.text(key)).accessibilityLabel(catalog.text(key))
    }

    @ViewBuilder private var queue: some View {
        if media.source == .local {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(media.queue.indices, id: \.self) { i in
                        Button {
                            media.play(i)
                            if media.hasVideo { media.showVideo(catalog: catalog); collapse() }
                        } label: {
                            Label(media.queue[i].lastPathComponent, systemImage: i == media.index ? "waveform" : "play")
                                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(5)
                                .foregroundStyle(i == media.index ? palette.secondaryAccent : palette.muted)
                        }
                    }
                }
            }
        } else { message(media.source == .system ? "system_hint" : "remote_hint") }
    }

    @ViewBuilder private var lyricSheet: some View {
        if media.lyrics.cues.isEmpty {
            ScrollView { Text(media.lyrics.plain).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
        } else {
            ScrollViewReader { reader in
                TimelineView(.animation(minimumInterval: 0.3, paused: !media.playing)) { _ in
                    let active = media.lyrics.index(at: media.position())
                    ScrollView {
                        LazyVStack(spacing: 5) {
                            ForEach(media.lyrics.cues.indices, id: \.self) { row in
                                let cue = media.lyrics.cues[row]
                                Button(cue.text) { media.perform(.seek(max(0, cue.time))) }
                                    .foregroundStyle(row == active ? palette.accent : palette.muted)
                                    .font(.system(size: 13, weight: .semibold)).id(row)
                            }
                        }
                    }
                    .onChange(of: active, initial: true) { _, row in
                        if let row { reader.scrollTo(row, anchor: .center) }
                    }
                }
            }
        }
    }
}
