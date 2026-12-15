import Foundation

/// Turns the end time of the latest decoded segment into a 0...1 fraction of the audio.
///
/// Segments arrive in order, but a later segment can report an earlier end than one before it
/// after a temperature fallback, so the fraction never goes backwards.
public struct ProgressEstimator: Sendable {
    public let duration: Double?
    public private(set) var fraction: Double = 0

    public init(duration: Double?) {
        self.duration = (duration ?? 0) > 0 ? duration : nil
    }

    /// Nil when the audio length is unknown (the UI then shows an indeterminate bar).
    public var isDeterminate: Bool { duration != nil }

    @discardableResult
    public mutating func update(segmentEnd: Double) -> Double {
        guard let duration else { return 0 }
        // Never claim 100% before the run actually finishes.
        let value = min(max(segmentEnd / duration, 0), 0.99)
        fraction = max(fraction, value)
        return fraction
    }

    public mutating func finish() {
        fraction = 1
    }
}

/// Model download progress: bytes of the current file, for a "Downloading model.bin… 42%" line.
public func downloadStatus(fileName: String, bytesDownloaded: Int64, totalBytes: Int64) -> (text: String, fraction: Double?) {
    let formatter = ByteCountFormatter()
    formatter.countStyle = .file
    if totalBytes > 0 {
        let fraction = min(max(Double(bytesDownloaded) / Double(totalBytes), 0), 1)
        return ("Downloading \(fileName) — \(formatter.string(fromByteCount: bytesDownloaded)) of \(formatter.string(fromByteCount: totalBytes))", fraction)
    }
    return ("Downloading \(fileName) — \(formatter.string(fromByteCount: bytesDownloaded))", nil)
}
