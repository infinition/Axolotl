import XCTest
import AppKit
@testable import AxolotlModules

final class UtilitiesTests: XCTestCase {
    @MainActor func testSensitivePasteboardAndDeduplication() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let history = ClipboardHistory()
        history.suspended = false
        board.setString("test", forType: .string)
        board.setString("", forType: .init("org.nspasteboard.ConcealedType"))
        history.capture(board)
        XCTAssertTrue(history.entries.isEmpty)
        board.clearContents()
        board.setString("text", forType: .string)
        history.capture(board)
        history.capture(board)
        XCTAssertEqual(history.entries.count, 1)
        history.suspended = true
    }

    func testLocalFilesNeverReplaceExistingOutput() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("demo.png")
        let img = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 16, pixelsHigh: 16, bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        try img.representation(using: .png, properties: [:])!.write(to: source)
        for format in LocalConversion.choices(source) {
            let out = try format.convert(source, folder: folder)
            XCTAssertGreaterThan(try Data(contentsOf: out).count, 0)
            XCTAssertNotEqual(out, try format.convert(source, folder: folder))
        }
    }
}
