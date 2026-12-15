import Foundation

public struct WhisperLanguage: Hashable, Identifiable, Sendable {
    public let code: String
    public let name: String
    public var id: String { code }
}

/// The languages Whisper's multilingual tokenizer knows, sorted by display name.
public enum WhisperLanguages {
    private static let codes: [(String, String)] = [
        ("af", "Afrikaans"), ("am", "Amharic"), ("ar", "Arabic"), ("as", "Assamese"), ("az", "Azerbaijani"),
        ("ba", "Bashkir"), ("be", "Belarusian"), ("bg", "Bulgarian"), ("bn", "Bengali"), ("bo", "Tibetan"),
        ("br", "Breton"), ("bs", "Bosnian"), ("ca", "Catalan"), ("cs", "Czech"), ("cy", "Welsh"),
        ("da", "Danish"), ("de", "German"), ("el", "Greek"), ("en", "English"), ("es", "Spanish"),
        ("et", "Estonian"), ("eu", "Basque"), ("fa", "Persian"), ("fi", "Finnish"), ("fo", "Faroese"),
        ("fr", "French"), ("gl", "Galician"), ("gu", "Gujarati"), ("ha", "Hausa"), ("haw", "Hawaiian"),
        ("he", "Hebrew"), ("hi", "Hindi"), ("hr", "Croatian"), ("ht", "Haitian Creole"), ("hu", "Hungarian"),
        ("hy", "Armenian"), ("id", "Indonesian"), ("is", "Icelandic"), ("it", "Italian"), ("ja", "Japanese"),
        ("jw", "Javanese"), ("ka", "Georgian"), ("kk", "Kazakh"), ("km", "Khmer"), ("kn", "Kannada"),
        ("ko", "Korean"), ("la", "Latin"), ("lb", "Luxembourgish"), ("ln", "Lingala"), ("lo", "Lao"),
        ("lt", "Lithuanian"), ("lv", "Latvian"), ("mg", "Malagasy"), ("mi", "Maori"), ("mk", "Macedonian"),
        ("ml", "Malayalam"), ("mn", "Mongolian"), ("mr", "Marathi"), ("ms", "Malay"), ("mt", "Maltese"),
        ("my", "Myanmar"), ("ne", "Nepali"), ("nl", "Dutch"), ("nn", "Nynorsk"), ("no", "Norwegian"),
        ("oc", "Occitan"), ("pa", "Punjabi"), ("pl", "Polish"), ("ps", "Pashto"), ("pt", "Portuguese"),
        ("ro", "Romanian"), ("ru", "Russian"), ("sa", "Sanskrit"), ("sd", "Sindhi"), ("si", "Sinhala"),
        ("sk", "Slovak"), ("sl", "Slovenian"), ("sn", "Shona"), ("so", "Somali"), ("sq", "Albanian"),
        ("sr", "Serbian"), ("su", "Sundanese"), ("sv", "Swedish"), ("sw", "Swahili"), ("ta", "Tamil"),
        ("te", "Telugu"), ("tg", "Tajik"), ("th", "Thai"), ("tk", "Turkmen"), ("tl", "Tagalog"),
        ("tr", "Turkish"), ("tt", "Tatar"), ("uk", "Ukrainian"), ("ur", "Urdu"), ("uz", "Uzbek"),
        ("vi", "Vietnamese"), ("yi", "Yiddish"), ("yo", "Yoruba"), ("yue", "Cantonese"), ("zh", "Chinese"),
    ]

    public static let all: [WhisperLanguage] = codes
        .map { WhisperLanguage(code: $0.0, name: $0.1) }
        .sorted { $0.name < $1.name }
}

/// Built-in model aliases understood by MetalWhisper's model manager.
///
/// Only models MetalWhisper 0.2.2 can actually decode are offered (see `ModelCompatibility`).
public enum BuiltInModels {
    /// Encoder hidden size (d_model) of every alias MetalWhisper knows.
    public static let hiddenSize: [String: Int] = [
        "tiny": 384, "tiny.en": 384, "base": 512, "base.en": 512,
        "small": 768, "small.en": 768, "medium": 1024, "medium.en": 1024,
        "large-v1": 1280, "large-v2": 1280, "large-v3": 1280, "large": 1280,
        "turbo": 1280, "large-v3-turbo": 1280,
        "distil-small.en": 768, "distil-medium.en": 1024,
        "distil-large-v2": 1280, "distil-large-v3": 1280,
    ]

    private static let preferredOrder = [
        "turbo", "large-v3", "large-v2", "large-v1", "distil-large-v3", "distil-large-v2",
        "medium", "medium.en", "small", "small.en", "base", "base.en", "tiny", "tiny.en",
        "distil-medium.en", "distil-small.en",
    ]

    /// Aliases shown in the model dropdown: the ones that decode with this MetalWhisper build.
    public static let all: [String] = preferredOrder.filter {
        ModelCompatibility.isSupported(hiddenSize: hiddenSize[$0] ?? 0)
    }

    public static let defaultModel = "turbo"

    /// English-only models cannot transcribe other languages.
    public static func isEnglishOnly(_ alias: String) -> Bool { alias.hasSuffix(".en") }

    public static func summary(_ alias: String) -> String {
        switch alias {
        case "turbo": return "turbo: fast, near large-v3 quality"
        case "large-v3": return "large-v3: most accurate"
        case "distil-large-v3": return "distil-large-v3: faster, English-focused"
        default: return alias
        }
    }
}
