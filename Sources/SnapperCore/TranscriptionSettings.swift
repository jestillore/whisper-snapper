import Foundation

/// Compute precision for the CTranslate2 model on Metal.
public enum ComputeTypeOption: String, CaseIterable, Identifiable, Sendable {
    case auto, float16, float32, int8, int8Float16 = "int8_float16", int8Float32 = "int8_float32"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "Auto (float16 on Apple Silicon)"
        case .float16: return "float16 (recommended)"
        case .float32: return "float32"
        case .int8: return "int8"
        case .int8Float16: return "int8_float16 (low memory)"
        case .int8Float32: return "int8_float32"
        }
    }
}

public enum TemperatureParseError: Error, Equatable, LocalizedError {
    case empty
    case notANumber(String)
    case outOfRange(Double)

    public var errorDescription: String? {
        switch self {
        case .empty: return "Enter at least one temperature, e.g. 0.0"
        case .notANumber(let token): return "“\(token)” is not a number."
        case .outOfRange(let value): return "Temperature \(value) must be between 0 and 1."
        }
    }
}

/// Parses "0", "0.0, 0.2, 0.4" or "0 0.6" into a temperature fallback list.
public func parseTemperatures(_ input: String) throws -> [Double] {
    let tokens = input
        .split(whereSeparator: { $0 == "," || $0 == ";" || $0.isWhitespace })
        .map(String.init)
    guard !tokens.isEmpty else { throw TemperatureParseError.empty }
    return try tokens.map { token in
        guard let value = Double(token), value.isFinite else { throw TemperatureParseError.notANumber(token) }
        guard (0...1).contains(value) else { throw TemperatureParseError.outOfRange(value) }
        return value
    }
}

/// Turns the glossary editor's contents (one term per line, or comma-separated) into the
/// single hotwords string the decoder expects. Returns nil when there are no terms.
public func normalizeHotwords(_ input: String) -> String? {
    let terms = input
        .split(whereSeparator: { $0.isNewline || $0 == "," })
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
    return terms.isEmpty ? nil : terms.joined(separator: ", ")
}

/// Everything the user can configure for one transcription run.
public struct TranscriptionSettings: Equatable, Sendable {
    public var languageCode: String?          // nil = auto-detect
    public var outputFormat: OutputFormat = .srt
    public var wordTimestamps = false
    public var computeType: ComputeTypeOption = .auto
    public var beamSize = 6                    // MetalWhisper's default
    public var initialPrompt = ""
    public var hotwords = ""
    public var temperatures = "0.0, 0.6"       // MetalWhisper's default fallback list

    public init() {}
}
