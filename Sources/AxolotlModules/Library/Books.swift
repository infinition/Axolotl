import Foundation
import CoreGraphics
import CoreText
import ImageIO
import ZIPFoundation

public struct LibraryBook: Identifiable, Hashable, Sendable {
    public let url: URL
    public let folder: String
    public let revision: Date
    public var id: String { url.path }
    public var title: String { url.deletingPathExtension().lastPathComponent }
    public var isPDF: Bool { url.pathExtension.lowercased() == "pdf" }

    public static func scan(_ root: URL) throws -> [LibraryBook] {
        let root = root.resolvingSymlinksInPath().standardizedFileURL
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]
        guard root.hasDirectoryPath || (try? root.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
              FileManager.default.isReadableFile(atPath: root.path),
              let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { throw CocoaError(.fileReadNoPermission) }
        var result: [LibraryBook] = []
        for case let file as URL in files {
            try Task.checkCancellation()
            guard ["pdf", "epub"].contains(file.pathExtension.lowercased()),
                  let values = try? file.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true, values.isSymbolicLink != true else { continue }
            let folder = file.pathComponents.dropLast().suffix(max(0, files.level - 1)).joined(separator: "/")
            result.append(Self(url: file, folder: folder.precomposedStringWithCanonicalMapping, revision: values.contentModificationDate ?? .distantPast))
        }
        return result.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    public func matches(_ text: String, folder selected: String) -> Bool {
        (selected.isEmpty || folder == selected || folder.hasPrefix(selected + "/")) &&
            (text.isEmpty || [title, folder].contains { $0.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil })
    }
}

// Read only manifest resources in memory. Never open external URLs or execute book content.
private final class BookXML: NSObject, XMLParserDelegate {
    var package: String?
    var items = [String: String]()
    var cover: String?
    var spine = [String]()
    var body = ""
    var inBody = false
    var skip = 0

    static func parse(_ data: Data) throws -> BookXML {
        let parser = XMLParser(data: data)
        let result = BookXML()
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = result
        guard parser.parse() else { throw CocoaError(.fileReadCorruptFile) }
        return result
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes a: [String: String]) {
        if skip > 0 { skip += 1; return }
        switch name.lowercased() {
        case "rootfile": if package == nil { package = a["full-path"] }
        case "item":
            if let id = a["id"], let href = a["href"] {
                items[id] = href
                if a["properties"]?.split(separator: " ").contains("cover-image") == true { cover = id }
            }
        case "itemref": if let id = a["idref"], a["linear"] != "no" { spine.append(id) }
        case "meta": if a["name"] == "cover" { cover = a["content"] }
        case "body": inBody = true
        case "script", "style", "svg", "noscript": skip = 1
        case "br", "p", "h1", "h2", "h3", "h4", "div", "li", "tr", "blockquote":
            if inBody { body += "\n" }
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName qName: String?) {
        if skip > 0 { skip -= 1 }
        else if name == "body" { inBody = false }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inBody && skip == 0 { body += string }
    }

    func parser(_ parser: XMLParser, foundCDATA data: Data) {
        self.parser(parser, foundCharacters: String(decoding: data, as: UTF8.self))
    }

    func parser(_ parser: XMLParser, foundInternalEntityDeclarationWithName name: String, value: String?) {
        parser.abortParsing()
    }
}

public final class EPUBBook {
    private let archive: Archive
    private let manifest: BookXML
    private let directory: String
    private var remaining = 48 * 1024 * 1024
    private static let invalid = CocoaError(.fileReadCorruptFile)

    public init(url: URL) throws {
        let zip = try Archive(url: url, accessMode: .read)
        archive = zip
        guard let path = try BookXML.parse(Self.read(zip, "META-INF/container.xml")).package else { throw Self.invalid }
        directory = (path as NSString).deletingLastPathComponent
        manifest = try BookXML.parse(Self.read(zip, path))
        guard !manifest.spine.isEmpty, manifest.spine.count <= 4000 else { throw Self.invalid }
    }

    private static func read(_ zip: Archive, _ path: String) throws -> Data {
        let limit = 12 * 1024 * 1024
        guard let entry = zip[path], entry.type == .file, entry.uncompressedSize <= limit else { throw invalid }
        var data = Data()
        let crc = try zip.extract(entry) { chunk in
            try Task.checkCancellation()
            guard data.count + chunk.count <= limit else { throw invalid }
            data.append(chunk)
        }
        guard crc == entry.checksum else { throw invalid }
        return data
    }

    private func resource(_ id: String) throws -> Data {
        guard let href = manifest.items[id], let path = href.components(separatedBy: "#")[0].removingPercentEncoding,
              !path.contains(":"), !path.hasPrefix("/") else { throw Self.invalid }
        var parts = directory.split(separator: "/")
        for part in path.split(separator: "/") where part != "." {
            if part == ".." {
                guard parts.popLast() != nil else { throw Self.invalid }
            } else { parts.append(part) }
        }
        let data = try Self.read(archive, parts.joined(separator: "/"))
        remaining -= data.count
        guard remaining >= 0 else { throw Self.invalid }
        return data
    }

    public func cover(size: Int) -> CGImage? {
        guard let id = manifest.cover, let data = try? resource(id),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: size,
            kCGImageSourceCreateThumbnailWithTransform: true
        ] as CFDictionary)
    }

    public func paginated() throws -> Data {
        var paper = CGRect(x: 0, y: 0, width: 480, height: 680)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data),
              let pdf = CGContext(consumer: consumer, mediaBox: &paper, nil) else { throw Self.invalid }
        var pages = 0
        if let image = cover(size: 1200) {
            let ratio = min(paper.width / CGFloat(image.width), paper.height / CGFloat(image.height))
            let size = CGSize(width: CGFloat(image.width) * ratio, height: CGFloat(image.height) * ratio)
            pdf.beginPDFPage(nil)
            pdf.draw(image, in: CGRect(x: (paper.width - size.width) / 2, y: (paper.height - size.height) / 2,
                                       width: size.width, height: size.height))
            pdf.endPDFPage()
        }
        let font = CTFontCreateWithName("Georgia" as CFString, 16, nil)
        let path = CGPath(rect: paper.insetBy(dx: 42, dy: 45), transform: nil)
        for id in manifest.spine {
            try Task.checkCancellation()
            let raw = try resource(id)
            let chapter = try BookXML.parse(raw)
            let text = chapter.body.split(separator: "\n").map {
                $0.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            }.filter { !$0.isEmpty }.joined(separator: "\n\n")
            guard !text.isEmpty else { continue }
            guard text.utf8.count < 4_000_000 else { throw Self.invalid }
            let attributed = NSAttributedString(string: text, attributes: [.init(kCTFontAttributeName as String): font])
            let setter = CTFramesetterCreateWithAttributedString(attributed)
            var cursor = 0
            while cursor < attributed.length {
                try Task.checkCancellation()
                let frame = CTFramesetterCreateFrame(setter, CFRange(location: cursor, length: 0), path, nil)
                let count = CTFrameGetVisibleStringRange(frame).length
                guard count > 0, pages < 5000, data.length < 128 * 1024 * 1024 else { throw Self.invalid }
                pdf.beginPDFPage(nil)
                pdf.setFillColor(red: 1, green: 0.985, blue: 0.95, alpha: 1)
                pdf.fill(paper)
                pdf.setFillColor(gray: 0.1, alpha: 1)
                pdf.textMatrix = .identity
                CTFrameDraw(frame, pdf)
                pdf.endPDFPage()
                cursor += count
                pages += 1
            }
        }
        guard pages > 0 else { throw Self.invalid }
        // Finalize the trailer before bridging to immutable Data.
        pdf.closePDF()
        return data as Data
    }
}
