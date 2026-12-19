import XCTest
import PDFKit
import ZIPFoundation
@testable import AxolotlModules

final class BookTests: XCTestCase {
    private func tempFolder() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        return root
    }

    func testScanAndFilter() throws {
        let root = try tempFolder()
        let folder = root.appendingPathComponent("Été/Mer", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in ["Marée.PDF", "roman.epub", ".private.pdf", "other.txt"] {
            try Data().write(to: folder.appendingPathComponent(file))
        }
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("link.pdf"),
                                                  withDestinationURL: folder.appendingPathComponent("Marée.PDF"))
        let books = try LibraryBook.scan(root)
        XCTAssertEqual(books.map(\.title), ["Marée", "roman"])
        XCTAssertEqual(books[0].folder, "Été/Mer")
        XCTAssertTrue(books[0].matches("maree", folder: "Été"))
        XCTAssertFalse(books[0].matches("", folder: "Ét"))
        XCTAssertTrue(books[1].matches("mer", folder: ""))
    }

    private func fixture(_ path: String) throws -> URL {
        let url = try tempFolder().appendingPathComponent("demo.epub")
        let zip = try Archive(url: url, accessMode: .create)
        let snippets = [
            "META-INF/container.xml": "<container><rootfile full-path='OPS/content.opf'/></container>",
            "OPS/content.opf": """
            <package><manifest><item id='one' href='\(path)'/><item id='two' href='after.xhtml'/></manifest>
            <spine><itemref idref='one'/><itemref idref='two'/></spine></package>
            """,
            "OPS/Text/part one.xhtml": "<html><body><h1>Première</h1><script>hidden</script><p>Un été</p></body></html>",
            "OPS/after.xhtml": "<html><body><p>Dernière</p></body></html>"
        ]
        for (file, xml) in snippets {
            let data = Data(xml.utf8)
            try zip.addEntry(with: file, type: .file, uncompressedSize: Int64(data.count), compressionMethod: .deflate) {
                data.subdata(in: Int($0)..<(Int($0) + $1))
            }
        }
        return url
    }

    func testSpineAndSelectableText() throws {
        let book = try EPUBBook(url: fixture("Text/part%20one.xhtml#section"))
        let pdf = try XCTUnwrap(PDFDocument(data: book.paginated()))
        XCTAssertEqual(pdf.pageCount, 2)
        XCTAssertTrue(pdf.page(at: 0)?.string?.contains("Première") == true)
        XCTAssertFalse(pdf.string?.contains("hidden") == true)
        XCTAssertTrue(pdf.page(at: 1)?.string?.contains("Dernière") == true)
    }

    func testUntrustedPaths() throws {
        for path in ["../../escape", "https://example.com", "file:///etc/hosts"] {
            let book = try EPUBBook(url: fixture(path))
            XCTAssertThrowsError(try book.paginated())
        }
    }
}
