import AxolotlKit
import SwiftUI
import ScreenCaptureKit
import Accelerate

struct BeatTracker {
    var envelope = 0.015
    var last = -10.0, period = 0.5
    var markers = [Double]()
    var samples = [(time: Double, value: Double)]()
    var hits = 0, streak = 0
    var started: Double?

    mutating func add(_ level: Double, at time: Double) {
        if started == nil { started = time }
        samples.append((time, level))
        samples.removeAll { time - $0.time > 2.5 }
        while let first = markers.first, time - first > 0.16 {
            markers.removeFirst()
            streak = 0
        }
        let interval = time - last
        if level > max(0.018, envelope * 1.56), interval > 0.24 {
            if interval < 1 { period = period * 0.35 + interval * 0.65 }
            last = time
            // Give the player one beat of visual lead time.
            if markers.last.map({ time + period - $0 > 0.2 }) ?? true { markers.append(time + period) }
        }
        envelope += (level - envelope) * (level > envelope ? 0.33 : 0.11)
    }

    mutating func strike(at time: Double) {
        guard let i = markers.indices.min(by: { abs(markers[$0]-time) < abs(markers[$1]-time) }),
              abs(markers[i] - time) <= 0.145 else { streak = 0; return }
        hits += abs(markers.remove(at: i) - time) < 0.055 ? 100 : 50
        streak += 1
    }
}

private final class Meter: NSObject, SCStreamOutput, SCStreamDelegate {
    var publish: ((Double) -> Void)?
    var failure: (() -> Void)?
    private var last = 0.0, peak = 0.0
    func stream(_ stream: SCStream, didStopWithError error: Error) { failure?() }
    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, let fmt = buffer.formatDescription?.audioStreamBasicDescription,
              fmt.mFormatFlags & kAudioFormatFlagIsFloat != 0, fmt.mBitsPerChannel == 32 else { return }
        try? buffer.withAudioBufferList { list, _ in
            for b in list {
                guard let raw = b.mData, b.mDataByteSize > 0 else { continue }
                var rms: Float = 0
                vDSP_rmsqv(raw.assumingMemoryBound(to: Float.self), 1, &rms, vDSP_Length(b.mDataByteSize / 4))
                peak = max(peak, Double(rms))
            }
        }
        let t = ProcessInfo.processInfo.systemUptime
        if t - last >= 0.03 { publish?(peak); last = t; peak = 0 }
    }
}

@MainActor
private final class SoundTrack: ObservableObject {
    @Published var beats = BeatTracker()
    @Published var running = false
    @Published var failed = false
    private var stream: SCStream?
    private var meter: Meter?
    private var key = UUID()
    private var demo: Task<Void, Never>?

    func stop() {
        key = UUID()
        demo?.cancel()
        if let stream { Task { try? await stream.stopCapture() } }
        stream = nil
        meter = nil
        running = false
    }

    func start(practice: Bool) {
        stop()
        beats = BeatTracker()
        running = true
        failed = false
        let token = key
        if practice {
            demo = Task { [weak self] in
                var i = 0
                while !Task.isCancelled {
                    self?.beats.add(i % 15 == 0 ? 0.4 : 0.01, at: ProcessInfo.processInfo.systemUptime)
                    i += 1
                    try? await Task.sleep(for: .milliseconds(33))
                }
            }
            return
        }
        Task { [weak self] in
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
                guard let display = content.displays.first else { throw CocoaError(.featureUnsupported) }
                guard let self, self.key == token else { return }
                let config = SCStreamConfiguration()
                config.capturesAudio = true
                config.excludesCurrentProcessAudio = false
                config.width = 2
                config.height = 2
                config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
                let output = Meter()
                output.publish = { [weak self] rms in
                    let now = ProcessInfo.processInfo.systemUptime
                    DispatchQueue.main.async {
                        guard self?.key == token else { return }
                        self?.beats.add(rms, at: now)
                    }
                }
                output.failure = { [weak self] in
                    DispatchQueue.main.async {
                        guard self?.key == token else { return }
                        self?.stop()
                        self?.failed = true
                    }
                }
                let filter = SCContentFilter(display: display, excludingWindows: [])
                let stream = SCStream(filter: filter, configuration: config, delegate: output)
                try stream.addStreamOutput(output, type: .audio, sampleHandlerQueue: DispatchQueue(label: "com.infinition.Axolotl.meter"))
                self.meter = output
                self.stream = stream
                try await stream.startCapture()
                if self.key != token { try? await stream.stopCapture() }
            } catch {
                guard self?.key == token else { return }
                self?.stop()
                self?.failed = true
            }
        }
    }
}

struct RhythmView: View {
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    let back: () -> Void
    @StateObject private var track = SoundTrack()
    @FocusState private var focus: Bool

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button(action: back) { Label(catalog.text("arcade_back"), systemImage: "chevron.left") }
                Spacer()
                Text(catalog.format("rhythm_score", track.beats.hits, track.beats.streak)).monospacedDigit()
                Spacer()
                if track.running {
                    Button(catalog.text("rhythm_stop")) { track.stop() }
                } else {
                    Button(catalog.text("rhythm_demo")) { track.start(practice: true); focus = true }
                    Button(catalog.text("rhythm_mac")) { track.start(practice: false); focus = true }.foregroundStyle(palette.accent)
                }
            }
            Canvas { c,s in
                let t = track.beats.samples.last?.time ?? 0
                let target = s.width * 0.25, mid = s.height / 2
                for sample in track.beats.samples {
                    let h = min(mid-8, max(2, sqrt(sample.value)*130))
                    let x = s.width - (t - sample.time) * s.width / 2.5
                    c.fill(Path(roundedRect: CGRect(x: x, y: mid-h, width: 4, height: 2*h), cornerRadius: 2), with: .color(palette.accent.opacity(0.38)))
                }
                c.stroke(Path(ellipseIn: CGRect(x: target-20, y: mid-20, width: 40, height: 40)), with: .color(.white), lineWidth: 3)
                for marker in track.beats.markers {
                    let x = target + (marker - t) * s.width * 0.74
                    c.fill(Path(ellipseIn: CGRect(x: x-12, y: mid-12, width: 24, height: 24)), with: .color(abs(marker-t) < 0.09 ? .mint : palette.accent))
                }
            }.frame(height: 132).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
            .contentShape(Rectangle()).onTapGesture { strike() }
            Text(catalog.text(track.failed ? "rhythm_error" : "rhythm_help")).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }.buttonStyle(.plain).font(.system(size: 12, weight: .medium))
        .focusable().focusEffectDisabled().focused($focus)
        .onKeyPress(.space, phases: .down) { _ in strike(); return .handled }
        .onDisappear { track.stop() }
    }

    private func strike() {
        if track.running { track.beats.strike(at: ProcessInfo.processInfo.systemUptime) }
    }
}
