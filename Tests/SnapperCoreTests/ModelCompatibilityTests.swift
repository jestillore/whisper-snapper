import XCTest
@testable import SnapperCore

/// Regression tests for "transcription finishes with zero segments".
///
/// MetalWhisper 0.2.2 guesses the encoder's hidden size by trying 1280, 512, 384, 192 and taking the
/// first that divides the output. 1500 × d is divisible by 1280 for every Whisper size, so only
/// 1280-wide models decode; the rest fail inside generate and come back as an empty transcript.
final class ModelCompatibilityTests: XCTestCase {
    func testLibraryGuessIsWrongForEveryNarrowModel() {
        // tiny, base, small, medium
        for hidden in [384, 512, 768, 1024] {
            XCTAssertEqual(ModelCompatibility.libraryInferredHiddenSize(elements: 1500 * hidden), 1280, "d_model \(hidden)")
            XCTAssertFalse(ModelCompatibility.isSupported(hiddenSize: hidden), "d_model \(hidden)")
        }
    }

    func testLargeModelsAreSupported() {
        XCTAssertEqual(ModelCompatibility.libraryInferredHiddenSize(elements: 1500 * 1280), 1280)
        XCTAssertTrue(ModelCompatibility.isSupported(hiddenSize: 1280))
    }

    func testParsesEncoderShape() {
        XCTAssertEqual(ModelCompatibility.hiddenSize(fromEncoderShape: "[1, 1500, 384]"), 384)
        XCTAssertEqual(ModelCompatibility.hiddenSize(fromEncoderShape: "[1,1500,1280]"), 1280)
        XCTAssertNil(ModelCompatibility.hiddenSize(fromEncoderShape: ""))
        XCTAssertNil(ModelCompatibility.hiddenSize(fromEncoderShape: "garbage"))
    }

    func testCheckThrowsReadableError() {
        XCTAssertNoThrow(try ModelCompatibility.check(hiddenSize: 1280))
        XCTAssertThrowsError(try ModelCompatibility.check(hiddenSize: 384)) { error in
            XCTAssertEqual(error as? ModelCompatibility.Unsupported, .init(hiddenSize: 384))
            XCTAssertTrue(error.localizedDescription.contains("large"), error.localizedDescription)
        }
    }

    func testBuiltInListOnlyOffersWorkingModels() {
        XCTAssertFalse(BuiltInModels.all.isEmpty)
        for alias in BuiltInModels.all {
            let hidden = BuiltInModels.hiddenSize[alias]
            XCTAssertNotNil(hidden, alias)
            XCTAssertTrue(ModelCompatibility.isSupported(hiddenSize: hidden ?? 0), alias)
        }
        XCTAssertTrue(BuiltInModels.all.contains(BuiltInModels.defaultModel))
    }
}
