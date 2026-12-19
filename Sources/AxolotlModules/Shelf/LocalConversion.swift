import AppKit
import AxolotlKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import ZIPFoundation

enum LocalConversion: String, CaseIterable {
    case png, jpg, heic, tiff, pdf, zip

    static func choices(_ file: URL) -> [Self] {
        guard UTType(filenameExtension: file.pathExtension)?.conforms(to: .image) == true else { return [.zip] }
        return allCases.filter { $0.rawValue != file.pathExtension.lowercased() }
    }

    func convert(_ url: URL, folder: URL) throws -> URL {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard url.isFileURL, values.isRegularFile == true, values.isSymbolicLink != true else { throw CocoaError(.fileReadUnsupportedScheme) }
        let base = url.deletingPathExtension().lastPathComponent
        let fm = FileManager.default
        let temp = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension(rawValue)
        defer { try? fm.removeItem(at: temp) }
        if self == .zip {
            try fm.zipItem(at: url, to: temp, compressionMethod: .deflate)
        } else {
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 8192
                  ] as CFDictionary) else { throw CocoaError(.fileReadCorruptFile) }
            if self == .pdf {
                var rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
                guard let pdf = CGContext(temp as CFURL, mediaBox: &rect, nil) else { throw CocoaError(.fileWriteUnknown) }
                pdf.beginPDFPage(nil)
                pdf.draw(image, in: rect)
                pdf.endPDFPage()
                pdf.closePDF()
            } else {
                guard let id = UTType(filenameExtension: rawValue)?.identifier,
                      let dst = CGImageDestinationCreateWithURL(temp as CFURL, id as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
                CGImageDestinationAddImage(dst, image, [kCGImageDestinationLossyCompressionQuality: 0.91] as CFDictionary)
                guard CGImageDestinationFinalize(dst) else { throw CocoaError(.fileWriteUnknown) }
            }
        }
        for n in 1...999 {
            let target = folder.appendingPathComponent(base + (n == 1 ? "" : " \(n)")).appendingPathExtension(rawValue)
            if fm.fileExists(atPath: target.path) { continue }
            try fm.moveItem(at: temp, to: target)
            return target
        }
        throw CocoaError(.fileWriteFileExists)
    }
}

struct ConversionMenu: View {
    @ObservedObject var store: ShelfStore
    let catalog: LocalizationCatalog
    @State private var busy = false
    @State private var failed = false

    var body: some View {
        Menu {
            ForEach(store.items) { item in
                Menu(item.name) {
                    ForEach(LocalConversion.choices(item.url), id: \.self) { format in
                        Button(format.rawValue.uppercased()) { run(format, item.url) }
                    }
                }
            }
        } label: {
            Image(systemName: busy ? "hourglass" : "arrow.triangle.2.circlepath")
        }.menuStyle(.borderlessButton).fixedSize().disabled(busy)
        .help(catalog.text("convert_help")).accessibilityLabel(catalog.text("convert_help"))
        .alert(catalog.text("convert_fail"), isPresented: $failed) {}
    }

    private func run(_ format: LocalConversion, _ input: URL) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let out = try await Task.detached(priority: .utility) {
                    let dir = try FileManager.default.url(for: .downloadsDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                    return try format.convert(input, folder: dir)
                }.value
                _ = store.add(urls: [out])
            } catch { failed = true }
        }
    }
}
