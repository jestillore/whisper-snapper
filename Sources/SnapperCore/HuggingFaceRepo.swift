import Foundation

/// A Hugging Face model repository reference ("owner/name") parsed from user input.
///
/// Accepts any of:
/// - `owner/name`
/// - `https://huggingface.co/owner/name`
/// - `https://huggingface.co/owner/name/tree/main`, `/blob/main/model.bin`, `?query`, `#fragment`
/// - `hf.co/owner/name`, `www.huggingface.co/owner/name`, with or without a scheme
public struct HuggingFaceRepo: Equatable, Sendable, CustomStringConvertible {
    public let owner: String
    public let name: String

    public var id: String { "\(owner)/\(name)" }
    public var description: String { id }
    public var url: URL { URL(string: "https://huggingface.co/\(id)")! }

    public enum ParseError: Error, Equatable, LocalizedError {
        case empty
        case notHuggingFace(host: String)
        case notAModel(kind: String)
        case missingRepo
        case invalidCharacters

        public var errorDescription: String? {
            switch self {
            case .empty:
                return "Paste a Hugging Face model URL or an owner/name repo ID."
            case .notHuggingFace(let host):
                return "“\(host)” is not a Hugging Face URL."
            case .notAModel(let kind):
                return "That link points to a \(kind.dropLast()), not a model."
            case .missingRepo:
                return "The URL needs both an owner and a model name, e.g. huggingface.co/Systran/faster-whisper-small."
            case .invalidCharacters:
                return "Repo IDs may only contain letters, digits, “.”, “-” and “_”."
            }
        }
    }

    private static let hosts: Set<String> = ["huggingface.co", "www.huggingface.co", "hf.co"]
    private static let nonModelKinds: Set<String> = ["datasets", "spaces", "collections", "docs", "papers", "blog", "organizations"]

    public init(owner: String, name: String) {
        self.owner = owner
        self.name = name
    }

    public static func parse(_ input: String) throws -> HuggingFaceRepo {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ParseError.empty }

        // Strip query string and fragment.
        if let cut = text.firstIndex(where: { $0 == "?" || $0 == "#" }) {
            text = String(text[..<cut])
        }

        let lowered = text.lowercased()
        let looksLikeURL = lowered.hasPrefix("http://") || lowered.hasPrefix("https://")
            || hosts.contains(where: { lowered.hasPrefix($0 + "/") || lowered == $0 })

        var pathComponents: [String]
        if looksLikeURL {
            let withScheme = (lowered.hasPrefix("http://") || lowered.hasPrefix("https://")) ? text : "https://" + text
            guard let components = URLComponents(string: withScheme), let host = components.host?.lowercased() else {
                throw ParseError.missingRepo
            }
            guard hosts.contains(host) else { throw ParseError.notHuggingFace(host: host) }
            pathComponents = components.path.split(separator: "/").map(String.init)
        } else {
            pathComponents = text.split(separator: "/").map(String.init)
            // A bare "owner/name" must be exactly two parts.
            guard pathComponents.count == 2 else {
                // "github.com/owner/repo" and the like: a host from another site.
                if pathComponents.count > 2, pathComponents[0].contains(".") {
                    throw ParseError.notHuggingFace(host: pathComponents[0].lowercased())
                }
                throw ParseError.missingRepo
            }
        }

        if let first = pathComponents.first, nonModelKinds.contains(first.lowercased()) {
            throw ParseError.notAModel(kind: first.lowercased())
        }
        // "/models/owner/name" is not a canonical HF path, but tolerate it.
        if pathComponents.first?.lowercased() == "models" {
            pathComponents.removeFirst()
        }
        guard pathComponents.count >= 2 else { throw ParseError.missingRepo }

        let owner = pathComponents[0]
        let name = pathComponents[1]
        guard isValidComponent(owner), isValidComponent(name) else { throw ParseError.invalidCharacters }
        return HuggingFaceRepo(owner: owner, name: name)
    }

    /// Mirrors MetalWhisper's own repo-ID validation (`^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$`).
    private static func isValidComponent(_ part: String) -> Bool {
        guard !part.isEmpty, part != ".", part != ".." else { return false }
        return part.unicodeScalars.allSatisfy { scalar in
            (scalar.isASCII && CharacterSet.alphanumerics.contains(scalar)) || scalar == "." || scalar == "-" || scalar == "_"
        }
    }
}
