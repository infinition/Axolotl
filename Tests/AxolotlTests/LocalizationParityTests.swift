import AxolotlKit
import AxolotlModules
import XCTest

final class LocalizationParityTests: XCTestCase {
    func testEnglishAndFrenchAppCatalogParity() {
        let en = LocalizationCatalog.load(.en)
        let fr = LocalizationCatalog.load(.fr)

        XCTAssertFalse(en.strings.isEmpty, "English locale catalog should not be empty")
        XCTAssertFalse(fr.strings.isEmpty, "French locale catalog should not be empty")

        let enKeys = Set(en.strings.keys)
        let frKeys = Set(fr.strings.keys)

        XCTAssertEqual(enKeys, frKeys, "EN and FR locale keys must match exactly")

        for (key, value) in en.strings {
            XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty EN value for \(key)")
            XCTAssertFalse(value.contains("\u{2014}"), "EN value for \(key) must not contain em dash")
        }

        for (key, value) in fr.strings {
            XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty FR value for \(key)")
            XCTAssertFalse(value.contains("\u{2014}"), "FR value for \(key) must not contain em dash")
        }
    }

    func testTarotCardCatalogParity() {
        let enCards = TarotCardCatalogLoader.load(.en)
        let frCards = TarotCardCatalogLoader.load(.fr)

        XCTAssertEqual(enCards.count, 78, "Expected 78 EN Rider-Waite tarot cards")
        XCTAssertEqual(frCards.count, 78, "Expected 78 FR Rider-Waite tarot cards")
        XCTAssertEqual(Set(enCards.keys), Set(frCards.keys), "Tarot card IDs must match between EN and FR")
    }
}
