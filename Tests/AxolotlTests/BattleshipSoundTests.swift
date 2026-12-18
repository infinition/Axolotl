import AppKit
import XCTest
@testable import AxolotlModules

@MainActor
final class BattleshipSoundTests: XCTestCase {
    func testGeneratedSoundsAreValidWAVData() {
        for effect in BattleshipSoundEffect.allCases {
            let data = BattleshipSoundPlayer.generatedData(for: effect)
            XCTAssertGreaterThan(data.count, 44)
            XCTAssertEqual(String(data: data.prefix(4), encoding: .ascii), "RIFF")
            XCTAssertEqual(String(data: data.dropFirst(8).prefix(4), encoding: .ascii), "WAVE")
            XCTAssertNotNil(NSSound(data: data), "Generated WAV for \(effect) must be playable")
        }
    }
}
