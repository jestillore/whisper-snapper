import XCTest
@testable import SnapperCore

final class SettingsAndProgressTests: XCTestCase {
    func testParseTemperatures() throws {
        XCTAssertEqual(try parseTemperatures("0"), [0])
        XCTAssertEqual(try parseTemperatures("0.0, 0.6"), [0, 0.6])
        XCTAssertEqual(try parseTemperatures(" 0 0.2;0.4 ,, 1 "), [0, 0.2, 0.4, 1])
    }

    func testParseTemperaturesRejectsBadInput() {
        XCTAssertThrowsError(try parseTemperatures("  ")) { XCTAssertEqual($0 as? TemperatureParseError, .empty) }
        XCTAssertThrowsError(try parseTemperatures("0, warm")) { XCTAssertEqual($0 as? TemperatureParseError, .notANumber("warm")) }
        XCTAssertThrowsError(try parseTemperatures("1.5")) { XCTAssertEqual($0 as? TemperatureParseError, .outOfRange(1.5)) }
        XCTAssertThrowsError(try parseTemperatures("-0.1")) { XCTAssertEqual($0 as? TemperatureParseError, .outOfRange(-0.1)) }
        XCTAssertThrowsError(try parseTemperatures("nan")) { XCTAssertEqual($0 as? TemperatureParseError, .notANumber("nan")) }
    }

    func testNormalizeHotwords() {
        XCTAssertNil(normalizeHotwords(""))
        XCTAssertNil(normalizeHotwords(" \n , \n"))
        XCTAssertEqual(normalizeHotwords("Kubernetes\n  DigitalTolk \n\nPostgreSQL"), "Kubernetes, DigitalTolk, PostgreSQL")
        XCTAssertEqual(normalizeHotwords("a, b,c"), "a, b, c")
    }

    func testDefaultsMatchLibrary() {
        let settings = TranscriptionSettings()
        XCTAssertNil(settings.languageCode)
        XCTAssertEqual(settings.beamSize, 6)
        XCTAssertEqual(try parseTemperatures(settings.temperatures), [0, 0.6])
        XCTAssertFalse(settings.wordTimestamps)
        XCTAssertEqual(settings.computeType, .auto)
    }

    func testProgressIsMonotonicAndCapped() {
        var progress = ProgressEstimator(duration: 100)
        XCTAssertTrue(progress.isDeterminate)
        XCTAssertEqual(progress.update(segmentEnd: 30), 0.3, accuracy: 1e-9)
        XCTAssertEqual(progress.update(segmentEnd: 20), 0.3, accuracy: 1e-9)
        XCTAssertEqual(progress.update(segmentEnd: 100), 0.99, accuracy: 1e-9)
        XCTAssertEqual(progress.update(segmentEnd: 250), 0.99, accuracy: 1e-9)
        progress.finish()
        XCTAssertEqual(progress.fraction, 1)
    }

    func testProgressWithUnknownDuration() {
        for duration in [nil, 0, -5] as [Double?] {
            var progress = ProgressEstimator(duration: duration)
            XCTAssertFalse(progress.isDeterminate)
            XCTAssertEqual(progress.update(segmentEnd: 10), 0)
        }
    }

    func testDownloadStatus() {
        let known = downloadStatus(fileName: "model.bin", bytesDownloaded: 50, totalBytes: 200)
        XCTAssertEqual(known.fraction, 0.25)
        XCTAssertTrue(known.text.hasPrefix("Downloading model.bin"))
        XCTAssertNil(downloadStatus(fileName: "config.json", bytesDownloaded: 10, totalBytes: -1).fraction)
    }

    func testLanguagesAndModels() {
        XCTAssertEqual(WhisperLanguages.all.count, 100)
        XCTAssertEqual(Set(WhisperLanguages.all.map(\.code)).count, 100)
        XCTAssertTrue(BuiltInModels.all.contains(BuiltInModels.defaultModel))
        XCTAssertTrue(BuiltInModels.isEnglishOnly("distil-small.en"))
        XCTAssertFalse(BuiltInModels.isEnglishOnly("turbo"))
    }
}
