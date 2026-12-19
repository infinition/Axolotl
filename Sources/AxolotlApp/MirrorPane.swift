import AVFoundation
import AxolotlKit
import SwiftUI

private final class CameraFeed: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.infinition.Axolotl.camera")

    func start() async -> Bool {
        guard await AVCaptureDevice.requestAccess(for: .video), !Task.isCancelled else { return false }
        return await withCheckedContinuation { result in
            queue.async { [self] in
                if session.inputs.isEmpty {
                    guard let device = AVCaptureDevice.default(for: .video),
                          let input = try? AVCaptureDeviceInput(device: device),
                          session.canAddInput(input) else { result.resume(returning: false); return }
                    session.beginConfiguration()
                    if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
                    session.addInput(input)
                    session.commitConfiguration()
                }
                session.startRunning()
                result.resume(returning: session.isRunning)
            }
        }
    }

    func stop() {
        queue.async { [session] in
            if session.isRunning { session.stopRunning() }
            for input in session.inputs { session.removeInput(input) }
        }
    }
}

private struct CameraPreview: NSViewRepresentable {
    let feed: CameraFeed
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let preview = AVCaptureVideoPreviewLayer(session: feed.session)
        preview.videoGravity = .resizeAspectFill
        view.wantsLayer = true
        view.layer = preview
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
}

struct MirrorPane: View {
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    @State private var feed = CameraFeed()
    @State private var mirrored = true
    @State private var running = false
    @State private var failed = false
    @State private var requested = true

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(palette.elevated)
                if running {
                    CameraPreview(feed: feed)
                        .scaleEffect(x: mirrored ? -1 : 1, y: 1)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                } else if failed {
                    Button(catalog.text("camera_error")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                } else { Image(systemName: "camera").font(.largeTitle).foregroundStyle(palette.muted) }
            }
            HStack {
                Button { mirrored.toggle() } label: {
                    Label(catalog.text("camera_flip"), systemImage: "arrow.left.and.right")
                }.disabled(!running)
                Spacer()
                Button { requested.toggle() } label: {
                    Label(catalog.text(requested ? "camera_stop" : "camera_start"),
                          systemImage: requested ? "stop.circle.fill" : "video.fill").foregroundStyle(palette.accent)
                }
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(palette.foreground).buttonStyle(.plain)
        .task(id: requested) {
            failed = false
            guard requested else { running = false; feed.stop(); return }
            let started = await feed.start()
            guard !Task.isCancelled else { feed.stop(); return }
            running = started
            failed = !started
        }
        .onDisappear { feed.stop() }
    }
}
