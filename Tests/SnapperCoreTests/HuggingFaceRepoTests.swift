import XCTest
@testable import SnapperCore

final class HuggingFaceRepoTests: XCTestCase {
    func testParsesValidInputs() throws {
        let cases: [(String, String)] = [
            ("Systran/faster-whisper-small", "Systran/faster-whisper-small"),
            ("https://huggingface.co/Systran/faster-whisper-small", "Systran/faster-whisper-small"),
            ("https://huggingface.co/Systran/faster-whisper-small/", "Systran/faster-whisper-small"),
            ("https://huggingface.co/Systran/faster-whisper-small/tree/main", "Systran/faster-whisper-small"),
            ("https://huggingface.co/Systran/faster-whisper-small/blob/main/model.bin", "Systran/faster-whisper-small"),
            ("https://huggingface.co/mobiuslabsgmbh/faster-whisper-large-v3-turbo?library=ctranslate2", "mobiuslabsgmbh/faster-whisper-large-v3-turbo"),
            ("https://huggingface.co/a/b#readme", "a/b"),
            ("http://www.huggingface.co/a.b/c_d", "a.b/c_d"),
            ("HTTPS://HuggingFace.co/Owner/Name", "Owner/Name"),
            ("huggingface.co/owner/name", "owner/name"),
            ("hf.co/owner/name", "owner/name"),
            ("https://huggingface.co/models/owner/name", "owner/name"),
            ("  owner/name \n", "owner/name"),
        ]
        for (input, expected) in cases {
            XCTAssertEqual(try HuggingFaceRepo.parse(input).id, expected, "input: \(input)")
        }
    }

    func testRejectsInvalidInputs() {
        let cases: [(String, HuggingFaceRepo.ParseError)] = [
            ("", .empty),
            ("   ", .empty),
            ("tiny", .missingRepo),
            ("https://huggingface.co/", .missingRepo),
            ("https://huggingface.co/Systran", .missingRepo),
            ("https://github.com/owner/repo", .notHuggingFace(host: "github.com")),
            ("github.com/owner/repo", .notHuggingFace(host: "github.com")),
            ("https://huggingface.co/datasets/owner/data", .notAModel(kind: "datasets")),
            ("https://huggingface.co/spaces/owner/app", .notAModel(kind: "spaces")),
            ("owner/na me", .invalidCharacters),
            ("own%2Fer/name", .invalidCharacters),
            ("../name", .invalidCharacters),
            ("ówner/name", .invalidCharacters),
        ]
        for (input, expected) in cases {
            XCTAssertThrowsError(try HuggingFaceRepo.parse(input), "input: \(input)") { error in
                XCTAssertEqual(error as? HuggingFaceRepo.ParseError, expected, "input: \(input)")
            }
        }
    }

    func testErrorsHaveMessages() {
        XCTAssertNotNil(HuggingFaceRepo.ParseError.notAModel(kind: "datasets").errorDescription)
        XCTAssertEqual(HuggingFaceRepo.ParseError.notAModel(kind: "spaces").errorDescription,
                       "That link points to a space, not a model.")
    }
}
