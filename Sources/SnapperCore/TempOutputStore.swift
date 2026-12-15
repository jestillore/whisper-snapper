import Foundation

/// Holds transcription results in a private temp folder until the user exports them.
///
/// Every result lives in its own subfolder of `root`. Exporting copies the file to the
/// destination the user picked, then deletes the temp copy. Leftovers from earlier runs
/// (for example after a crash) are removed by `purgeAll()`, which the app calls at launch
/// and quit.
public final class TempOutputStore: @unchecked Sendable {
    public let root: URL
    private let fileManager: FileManager

    public init(root: URL = FileManager.default.temporaryDirectory.appendingPathComponent("WhisperSnapper", isDirectory: true),
                fileManager: FileManager = .default) {
        self.root = root
        self.fileManager = fileManager
    }

    /// Writes `contents` to `<root>/<uuid>/<baseName>.<ext>` and returns that URL.
    public func write(_ contents: String, baseName: String, fileExtension: String) throws -> URL {
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true,
                                        attributes: [.posixPermissions: 0o700])
        let safeName = Self.sanitize(baseName)
        let url = folder.appendingPathComponent(safeName).appendingPathExtension(fileExtension)
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Copies the temp file to `destination` (replacing anything there), then removes the temp file.
    public func export(_ tempURL: URL, to destination: URL) throws {
        try requireOwned(tempURL)
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: copyAside(tempURL, near: destination))
        } else {
            try fileManager.copyItem(at: tempURL, to: destination)
        }
        discard(tempURL)
    }

    /// Removes a temp result and its folder. Safe to call more than once.
    public func discard(_ tempURL: URL) {
        guard (try? requireOwned(tempURL)) != nil else { return }
        try? fileManager.removeItem(at: tempURL.deletingLastPathComponent())
    }

    /// Removes every temp result.
    public func purgeAll() {
        try? fileManager.removeItem(at: root)
    }

    // MARK: - Private

    /// Only ever touch files inside our own folder.
    private func requireOwned(_ url: URL) throws {
        let rootPath = root.standardizedFileURL.resolvingSymlinksInPath().path
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path
        guard path.hasPrefix(rootPath + "/") else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: url.path])
        }
    }

    /// `replaceItemAt` moves its source, so give it a copy on the destination's volume.
    private func copyAside(_ source: URL, near destination: URL) throws -> URL {
        let scratch = try fileManager.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                          appropriateFor: destination, create: true)
        let copy = scratch.appendingPathComponent(source.lastPathComponent)
        try fileManager.copyItem(at: source, to: copy)
        return copy
    }

    static func sanitize(_ name: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/:\\\0").union(.newlines).union(.controlCharacters)
        let cleaned = name.unicodeScalars.map { forbidden.contains($0) ? "_" : String($0) }.joined()
            .trimmingCharacters(in: .whitespaces)
        let trimmed = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return trimmed.isEmpty ? "transcript" : String(trimmed.prefix(200))
    }
}
