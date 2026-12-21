import AxolotlKit
import Foundation
import XCTest

final class AxolotlResourcesTests: XCTestCase {
    func testPackagedResourcesWithoutBuildDirectory() throws {
        let files = FileManager.default
        let app = files.temporaryDirectory.appendingPathComponent("\(UUID()).app")
        defer { try? files.removeItem(at: app) }
        let kit = app.appendingPathComponent("Contents/Resources/Axolotl_AxolotlKit.bundle")
        try files.createDirectory(at: kit, withIntermediateDirectories: true)
        let main = try XCTUnwrap(Bundle(url: app))
        let found = try XCTUnwrap(AxolotlResources.bundle(for: "AxolotlKit", main: main))
        XCTAssertEqual(found.bundleURL.resolvingSymlinksInPath().path, kit.resolvingSymlinksInPath().path)
        XCTAssertNil(AxolotlResources.bundle(for: "Missing", main: main))
    }

    func testSwiftPMLocales() {
        for language in AppLanguage.allCases {
            XCTAssertFalse(LocalizationCatalog.load(language).strings.isEmpty)
        }
    }
}
