import Foundation

public struct ModelLanguage: Identifiable, Hashable, Codable, Sendable {
    public let code: String
    public let name: String

    public var id: String { code }

    public init(code: String, name: String) {
        self.code = code
        self.name = name
    }
}

public struct ModelPack: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let displayName: String
    public let remoteGzPath: String
    public let localFilename: String
    public let approxSizeMiB: Double
    public let languages: [ModelLanguage]

    public var downloadURL: URL {
        URL(string: "https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/\(remoteGzPath)")!
    }

    public init(
        id: String,
        displayName: String,
        approxSizeMiB: Double,
        languages: [ModelLanguage]
    ) {
        self.id = id
        self.displayName = displayName
        self.remoteGzPath = "models/\(id).tzf.gz"
        self.localFilename = "\(id).tzf"
        self.approxSizeMiB = approxSizeMiB
        self.languages = languages
    }
}

public struct AuxiliaryModel: Sendable {
    public let id: String
    public let displayName: String
    public let remoteGzPath: String
    public let localFilename: String
    public let approxSizeMiB: Double

    public var downloadURL: URL {
        URL(string: "https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/\(remoteGzPath)")!
    }
}

public enum ModelCatalog {
    public static let defaultPackID = "en-ru-uk"
    public static let defaultLanguageCode = "en"

    public static let sileroVAD = AuxiliaryModel(
        id: "silero_vad",
        displayName: "Silero VAD",
        remoteGzPath: "models/silero_vad.onnx.gz",
        localFilename: "silero_vad.onnx",
        approxSizeMiB: 1.1
    )

    public static let tinyPar = AuxiliaryModel(
        id: "tinypar",
        displayName: "TinyPar (Auto Paragraphs)",
        remoteGzPath: "models/tinypar.tpar.gz",
        localFilename: "tinypar.tpar",
        approxSizeMiB: 0.7
    )

    public static let tinyLID = AuxiliaryModel(
        id: "tinylid",
        displayName: "TinyLID (78-Language Auto-Detect)",
        remoteGzPath: "models/tinylid.bin.gz",
        localFilename: "tinylid.bin",
        approxSizeMiB: 4.0
    )

    public static let packs: [ModelPack] = [
        ModelPack(
            id: "en-ru-uk",
            displayName: "English, Russian, Ukrainian",
            approxSizeMiB: 31.9,
            languages: [
                ModelLanguage(code: "en", name: "English"),
                ModelLanguage(code: "ru", name: "Russian"),
                ModelLanguage(code: "uk", name: "Ukrainian"),
            ]
        ),
        ModelPack(
            id: "en-es-it-pt",
            displayName: "English, Spanish, Italian, Portuguese",
            approxSizeMiB: 30.7,
            languages: [
                ModelLanguage(code: "en", name: "English"),
                ModelLanguage(code: "es", name: "Spanish"),
                ModelLanguage(code: "it", name: "Italian"),
                ModelLanguage(code: "pt", name: "Portuguese"),
            ]
        ),
        ModelPack(
            id: "hi-mr-ur",
            displayName: "Hindi, Marathi, Urdu",
            approxSizeMiB: 30.4,
            languages: [
                ModelLanguage(code: "hi", name: "Hindi"),
                ModelLanguage(code: "mr", name: "Marathi"),
                ModelLanguage(code: "ur", name: "Urdu"),
            ]
        ),
        ModelPack(
            id: "fr-de",
            displayName: "French, German",
            approxSizeMiB: 30.8,
            languages: [
                ModelLanguage(code: "fr", name: "French"),
                ModelLanguage(code: "de", name: "German"),
            ]
        ),
        ModelPack(
            id: "zh",
            displayName: "Chinese (Simplified & Traditional)",
            approxSizeMiB: 35.5,
            languages: [
                ModelLanguage(code: "zh", name: "Chinese"),
            ]
        ),
        ModelPack(
            id: "ja",
            displayName: "Japanese",
            approxSizeMiB: 37.0,
            languages: [
                ModelLanguage(code: "ja", name: "Japanese"),
            ]
        ),
        ModelPack(
            id: "ko",
            displayName: "Korean",
            approxSizeMiB: 36.0,
            languages: [
                ModelLanguage(code: "ko", name: "Korean"),
            ]
        ),
        ModelPack(
            id: "ar",
            displayName: "Arabic",
            approxSizeMiB: 29.8,
            languages: [
                ModelLanguage(code: "ar", name: "Arabic"),
            ]
        ),
        ModelPack(
            id: "bn",
            displayName: "Bengali",
            approxSizeMiB: 34.2,
            languages: [
                ModelLanguage(code: "bn", name: "Bengali"),
            ]
        ),
        ModelPack(
            id: "ta-te-kn-ml",
            displayName: "Tamil, Telugu, Kannada, Malayalam",
            approxSizeMiB: 37.0,
            languages: [
                ModelLanguage(code: "ta", name: "Tamil"),
                ModelLanguage(code: "te", name: "Telugu"),
                ModelLanguage(code: "kn", name: "Kannada"),
                ModelLanguage(code: "ml", name: "Malayalam"),
            ]
        ),
        ModelPack(
            id: "gu-bn-pa-si-or-as",
            displayName: "Gujarati, Punjabi, Bengali, Sinhala, Odia, Assamese",
            approxSizeMiB: 36.5,
            languages: [
                ModelLanguage(code: "gu", name: "Gujarati"),
                ModelLanguage(code: "pa", name: "Punjabi"),
                ModelLanguage(code: "bn", name: "Bengali"),
                ModelLanguage(code: "si", name: "Sinhala"),
                ModelLanguage(code: "or", name: "Odia"),
                ModelLanguage(code: "as", name: "Assamese"),
            ]
        ),
        ModelPack(
            id: "nl-sv-no-da-is-af",
            displayName: "Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans",
            approxSizeMiB: 36.5,
            languages: [
                ModelLanguage(code: "nl", name: "Dutch"),
                ModelLanguage(code: "sv", name: "Swedish"),
                ModelLanguage(code: "no", name: "Norwegian"),
                ModelLanguage(code: "da", name: "Danish"),
                ModelLanguage(code: "is", name: "Icelandic"),
                ModelLanguage(code: "af", name: "Afrikaans"),
            ]
        ),
        ModelPack(
            id: "pl-cs-sk",
            displayName: "Polish, Czech, Slovak",
            approxSizeMiB: 30.3,
            languages: [
                ModelLanguage(code: "pl", name: "Polish"),
                ModelLanguage(code: "cs", name: "Czech"),
                ModelLanguage(code: "sk", name: "Slovak"),
            ]
        ),
        ModelPack(
            id: "tr-az",
            displayName: "Turkish, Azerbaijani",
            approxSizeMiB: 29.9,
            languages: [
                ModelLanguage(code: "tr", name: "Turkish"),
                ModelLanguage(code: "az", name: "Azerbaijani"),
            ]
        ),
        ModelPack(
            id: "id-ms",
            displayName: "Indonesian, Malay",
            approxSizeMiB: 29.9,
            languages: [
                ModelLanguage(code: "id", name: "Indonesian"),
                ModelLanguage(code: "ms", name: "Malay"),
            ]
        ),
        ModelPack(
            id: "vi",
            displayName: "Vietnamese",
            approxSizeMiB: 35.1,
            languages: [
                ModelLanguage(code: "vi", name: "Vietnamese"),
            ]
        ),
        ModelPack(
            id: "yue",
            displayName: "Cantonese",
            approxSizeMiB: 37.9,
            languages: [
                ModelLanguage(code: "yue", name: "Cantonese"),
            ]
        ),
        ModelPack(
            id: "th-lo",
            displayName: "Thai, Lao",
            approxSizeMiB: 35.1,
            languages: [
                ModelLanguage(code: "th", name: "Thai"),
                ModelLanguage(code: "lo", name: "Lao"),
            ]
        ),
        ModelPack(
            id: "en-fa",
            displayName: "English, Persian",
            approxSizeMiB: 34.2,
            languages: [
                ModelLanguage(code: "en", name: "English"),
                ModelLanguage(code: "fa", name: "Persian"),
            ]
        ),
        ModelPack(
            id: "fa",
            displayName: "Persian",
            approxSizeMiB: 34.2,
            languages: [
                ModelLanguage(code: "fa", name: "Persian"),
            ]
        ),
        ModelPack(
            id: "he",
            displayName: "Hebrew",
            approxSizeMiB: 36.0,
            languages: [
                ModelLanguage(code: "he", name: "Hebrew"),
            ]
        ),
        ModelPack(
            id: "el",
            displayName: "Greek",
            approxSizeMiB: 34.2,
            languages: [
                ModelLanguage(code: "el", name: "Greek"),
            ]
        ),
        ModelPack(
            id: "hu-fi-et",
            displayName: "Hungarian, Finnish, Estonian",
            approxSizeMiB: 36.0,
            languages: [
                ModelLanguage(code: "hu", name: "Hungarian"),
                ModelLanguage(code: "fi", name: "Finnish"),
                ModelLanguage(code: "et", name: "Estonian"),
            ]
        ),
        ModelPack(
            id: "ro-sq",
            displayName: "Romanian, Albanian",
            approxSizeMiB: 35.1,
            languages: [
                ModelLanguage(code: "ro", name: "Romanian"),
                ModelLanguage(code: "sq", name: "Albanian"),
            ]
        ),
        ModelPack(
            id: "bg-sr-hr-bs-sl-mk",
            displayName: "Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian",
            approxSizeMiB: 35.1,
            languages: [
                ModelLanguage(code: "bg", name: "Bulgarian"),
                ModelLanguage(code: "sr", name: "Serbian"),
                ModelLanguage(code: "hr", name: "Croatian"),
                ModelLanguage(code: "bs", name: "Bosnian"),
                ModelLanguage(code: "sl", name: "Slovenian"),
                ModelLanguage(code: "mk", name: "Macedonian"),
            ]
        ),
        ModelPack(
            id: "lt-lv",
            displayName: "Lithuanian, Latvian",
            approxSizeMiB: 35.1,
            languages: [
                ModelLanguage(code: "lt", name: "Lithuanian"),
                ModelLanguage(code: "lv", name: "Latvian"),
            ]
        ),
        ModelPack(
            id: "be",
            displayName: "Belarusian",
            approxSizeMiB: 35.1,
            languages: [
                ModelLanguage(code: "be", name: "Belarusian"),
            ]
        ),
        ModelPack(
            id: "ka-hy",
            displayName: "Georgian, Armenian",
            approxSizeMiB: 35.1,
            languages: [
                ModelLanguage(code: "ka", name: "Georgian"),
                ModelLanguage(code: "hy", name: "Armenian"),
            ]
        ),
        ModelPack(
            id: "uz",
            displayName: "Uzbek",
            approxSizeMiB: 32.6,
            languages: [
                ModelLanguage(code: "uz", name: "Uzbek"),
            ]
        ),
        ModelPack(
            id: "kk-ky",
            displayName: "Kazakh, Kyrgyz",
            approxSizeMiB: 36.0,
            languages: [
                ModelLanguage(code: "kk", name: "Kazakh"),
                ModelLanguage(code: "ky", name: "Kyrgyz"),
            ]
        ),
        ModelPack(
            id: "ku",
            displayName: "Kurdish (Kurmanji & Sorani)",
            approxSizeMiB: 35.1,
            languages: [
                ModelLanguage(code: "ku-Kurmanji", name: "Kurdish (Kurmanji)"),
                ModelLanguage(code: "ku-Sorani", name: "Kurdish (Sorani)"),
            ]
        ),
        ModelPack(
            id: "tg",
            displayName: "Tajik",
            approxSizeMiB: 35.0,
            languages: [
                ModelLanguage(code: "tg", name: "Tajik"),
            ]
        ),
        ModelPack(
            id: "tk",
            displayName: "Turkmen",
            approxSizeMiB: 35.1,
            languages: [
                ModelLanguage(code: "tk", name: "Turkmen"),
            ]
        ),
        ModelPack(
            id: "tt-ba",
            displayName: "Tatar, Bashkir",
            approxSizeMiB: 36.0,
            languages: [
                ModelLanguage(code: "tt", name: "Tatar"),
                ModelLanguage(code: "ba", name: "Bashkir"),
            ]
        ),
        ModelPack(
            id: "mn",
            displayName: "Mongolian",
            approxSizeMiB: 35.0,
            languages: [
                ModelLanguage(code: "mn", name: "Mongolian"),
            ]
        ),
        ModelPack(
            id: "am",
            displayName: "Amharic",
            approxSizeMiB: 35.0,
            languages: [
                ModelLanguage(code: "am", name: "Amharic"),
            ]
        ),
        ModelPack(
            id: "my",
            displayName: "Burmese",
            approxSizeMiB: 34.2,
            languages: [
                ModelLanguage(code: "my", name: "Burmese"),
            ]
        ),
        ModelPack(
            id: "en-km",
            displayName: "English, Khmer",
            approxSizeMiB: 28.7,
            languages: [
                ModelLanguage(code: "en", name: "English"),
                ModelLanguage(code: "km", name: "Khmer"),
            ]
        ),
    ]

    public static func pack(id: String) -> ModelPack? {
        packs.first { $0.id == id }
    }

    public static func friendlyLanguageName(for code: String) -> String {
        let lower = code.lowercased()
        for pack in packs {
            if let exact = pack.languages.first(where: { $0.code.lowercased() == lower }) {
                return exact.name
            }
        }
        let base = code.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? code
        if let localeName = Locale.current.localizedString(forLanguageCode: base) {
            if base.lowercased() != lower {
                return "\(localeName.capitalized) (\(code))"
            }
            return localeName.capitalized
        }
        return code.uppercased()
    }
}
