import XCTest
@testable import SnapperCore

final class TempOutputStoreTests: XCTestCase {
    private var sandbox: URL!
    private var store: TempOutputStore!

    override func setUpWithError() throws {
        sandbox = FileManager.default.temporaryDirectory.appendingPathComponent("SnapperTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: sandbox, withIntermediateDirectories: true)
        store = TempOutputStore(root: sandbox.appendingPathComponent("store"))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: sandbox)
    }

    func testWriteThenExportMovesFileAndCleansUp() throws {
        let temp = try store.write("hello", baseName: "interview", fileExtension: "srt")
        XCTAssertEqual(temp.lastPathComponent, "interview.srt")
        XCTAssertTrue(temp.path.hasPrefix(store.root.path))

        let destination = sandbox.appendingPathComponent("out.srt")
        try store.export(temp, to: destination)

        XCTAssertEqual(try String(contentsOf: destination, encoding: .utf8), "hello")
        XCTAssertFalse(FileManager.default.fileExists(atPath: temp.path), "temp file should be deleted after export")
        XCTAssertFalse(FileManager.default.fileExists(atPath: temp.deletingLastPathComponent().path), "temp folder should be deleted")
    }

    func testExportReplacesExistingDestination() throws {
        let destination = sandbox.appendingPathComponent("out.txt")
        try "old".write(to: destination, atomically: true, encoding: .utf8)
        let temp = try store.write("new", baseName: "x", fileExtension: "txt")

        try store.export(temp, to: destination)

        XCTAssertEqual(try String(contentsOf: destination, encoding: .utf8), "new")
        XCTAssertFalse(FileManager.default.fileExists(atPath: temp.path))
    }

    func testFailedExportKeepsTempFile() throws {
        let temp = try store.write("keep me", baseName: "x", fileExtension: "txt")
        let destination = sandbox.appendingPathComponent("missing-dir/out.txt")

        XCTAssertThrowsError(try store.export(temp, to: destination))
        XCTAssertTrue(FileManager.default.fileExists(atPath: temp.path), "user must be able to retry the export")
    }

    func testRefusesToTouchFilesOutsideStore() throws {
        let outsider = sandbox.appendingPathComponent("precious.txt")
        try "precious".write(to: outsider, atomically: true, encoding: .utf8)

        XCTAssertThrowsError(try store.export(outsider, to: sandbox.appendingPathComponent("copy.txt")))
        store.discard(outsider)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outsider.path))
    }

    func testDiscardAndPurge() throws {
        let a = try store.write("a", baseName: "a", fileExtension: "txt")
        let b = try store.write("b", baseName: "b", fileExtension: "txt")
        store.discard(a)
        store.discard(a)
        XCTAssertFalse(FileManager.default.fileExists(atPath: a.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: b.path))

        store.purgeAll()
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.root.path))
    }

    func testSanitizesBaseName() {
        XCTAssertEqual(TempOutputStore.sanitize("a/b:c"), "a_b_c")
        XCTAssertEqual(TempOutputStore.sanitize(".."), "transcript")
        XCTAssertEqual(TempOutputStore.sanitize("  "), "transcript")
        XCTAssertEqual(TempOutputStore.sanitize("My Interview"), "My Interview")
    }
}
