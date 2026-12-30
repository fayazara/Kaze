import Foundation

/// Every speech-to-text model Kaze can run. All run fully on-device.
nonisolated enum SpeechModel: String, CaseIterable, Identifiable, Codable {
    case apple
    case parakeetV2
    case parakeetV3
    case phonon2
    case tinyASR
    case whisperBase
    case whisperSmallEnglish
    case whisperLargeTurbo

    var id: String { rawValue }

    enum Family: String {
        case apple, parakeet, phonon, tinyASR, whisper
    }

    var family: Family {
        switch self {
        case .apple: .apple
        case .parakeetV2, .parakeetV3: .parakeet
        case .phonon2: .phonon
        case .tinyASR: .tinyASR
        case .whisperBase, .whisperSmallEnglish, .whisperLargeTurbo: .whisper
        }
    }

    var title: String {
        switch self {
        case .apple: "Apple Speech"
        case .parakeetV2: "Parakeet v2"
        case .parakeetV3: "Parakeet v3"
        case .phonon2: "Phonon-2"
        case .tinyASR: "TinyASR"
        case .whisperBase: "Whisper Base"
        case .whisperSmallEnglish: "Whisper Small"
        case .whisperLargeTurbo: "Whisper Large v3 Turbo"
        }
    }

    var summary: String {
        switch self {
        case .apple: "Built into macOS. Shows words as you speak."
        case .parakeetV2: "The fastest and most accurate choice."
        case .parakeetV3: "Parakeet for European languages."
        case .phonon2: "Close to Parakeet's accuracy, in a smaller download."
        case .tinyASR: "The smallest. Shows words as you speak."
        case .whisperBase: "Small and quick, but less accurate."
        case .whisperSmallEnglish: "A middle ground in size and accuracy."
        case .whisperLargeTurbo: "The most accurate for most languages, but slower."
        }
    }

    var languages: String {
        switch self {
        case .apple: "~30 languages"
        case .parakeetV2, .phonon2, .tinyASR, .whisperSmallEnglish: "English"
        case .parakeetV3: "25 languages"
        case .whisperBase, .whisperLargeTurbo: "99 languages"
        }
    }

    /// Approximate download size; `nil` when nothing needs downloading.
    var downloadSize: String? {
        switch self {
        case .apple: nil
        case .parakeetV2, .parakeetV3: "480 MB"
        case .phonon2: "345 MB"
        case .tinyASR: "35 MB"
        case .whisperBase: "145 MB"
        case .whisperSmallEnglish: "220 MB"
        case .whisperLargeTurbo: "630 MB"
        }
    }

    /// Whether this model can show text while you are still speaking.
    var streamsLiveText: Bool { self == .apple || self == .tinyASR }

    var requiresDownload: Bool { family != .apple }

    /// Whether custom words can steer what this model writes.
    var usesVocabulary: Bool {
        switch family {
        case .apple, .tinyASR, .whisper: true
        case .parakeet, .phonon: false
        }
    }

    /// WhisperKit folder suffix in `argmaxinc/whisperkit-coreml`.
    var whisperVariant: String? {
        switch self {
        case .whisperBase: "base"
        case .whisperSmallEnglish: "small.en_217MB"
        case .whisperLargeTurbo: "large-v3-v20240930_turbo_632MB"
        default: nil
        }
    }

    /// Whether the model is English-only (used to hide the language picker).
    var isEnglishOnly: Bool {
        self == .parakeetV2 || self == .phonon2 || self == .tinyASR || self == .whisperSmallEnglish
    }

    static let pickerOrder: [SpeechModel] = [.apple, .parakeetV2, .parakeetV3, .phonon2, .tinyASR, .whisperSmallEnglish, .whisperBase, .whisperLargeTurbo]
}

/// Phonon-2's Core ML package from `FermionResearch/Phonon-2-CoreML`.
nonisolated enum PhononModel {
    static let repo = "FermionResearch/Phonon-2-CoreML"
    /// Pinned to a commit; the package must match the Swift runner's version.
    static let revision = "1143812fd4236522232a8c33e3115f0577e3cd7d"
    static let folder = "Phonon-2"
    static let package = "Phonon-2.mlpackage"
    /// The encoder windows in the package, in seconds.
    static let encoderWindows: [Double] = [5, 10, 15, 35]
    static let files = [
        "manifest.json",
        "decoder.bin",
        "Phonon-2.mlpackage/Manifest.json",
        "Phonon-2.mlpackage/Data/com.apple.CoreML/model.mlmodel",
        "Phonon-2.mlpackage/Data/com.apple.CoreML/weights/weight.bin",
        "LICENSE-WEIGHTS-CC-BY-4.0.txt",
        "NOTICE",
    ]
}

/// TinyASR's files from `TelegramMessenger/TinyASR`, stored there gzipped.
nonisolated enum TinyASRModel {
    static let repo = "TelegramMessenger/TinyASR"
    /// Pinned to a commit; the files must match the library in Vendor/TinyASR.
    static let revision = "0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239"
    /// The language pack. Four contain English; this one transcribes it best.
    static let pack = "en-ru-uk"
    static let language = "en"
    static let recognizer = "en-ru-uk.tzf"
    static let voiceDetector = "silero_vad.onnx"
    static let files = [recognizer, voiceDetector]
}

/// The post-processing language model. Its name and capitalization are
/// required by its license: "S1-mini" by "Superwhisper".
nonisolated enum FormatterModel {
    static let name = "S1-mini"
    static let author = "Superwhisper"
    static let repo = "superwhisper/s1-mini"
    /// Pinned to a commit so the weights and prompt format can't change
    /// underneath the app (the repo has no release tags).
    static let revision = "88f6b15896c73bbb13a3b596e0afe8ea0d5150b4"
    static let files = [
        "config.json",
        "generation_config.json",
        "tokenizer.json",
        "tokenizer_config.json",
        "vocab.json",
        "merges.txt",
        "model.safetensors",
        "LICENSE",
        "NOTICE",
    ]
    static let downloadSize = "1.5 GB"
}

/// Where Kaze stores the models it downloads itself.
nonisolated enum StorageLocations {
    static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Kaze", isDirectory: true)
    }

    /// Serial, so quick successive saves land in order.
    static let writes = DispatchQueue(label: "com.fayazahmed.Kaze.storage", qos: .utility)

    static var whisperModels: URL { root.appendingPathComponent("Whisper", isDirectory: true) }
    static var phononModels: URL { root.appendingPathComponent("Phonon", isDirectory: true) }
    static var tinyASRModels: URL { root.appendingPathComponent("TinyASR", isDirectory: true) }
    static var formatterModel: URL { root.appendingPathComponent("S1-mini", isDirectory: true) }
    static var history: URL { root.appendingPathComponent("history.json") }
    static var vocabulary: URL { root.appendingPathComponent("vocabulary.json") }

    static func ensure(_ url: URL) -> URL {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

extension FileManager {
    /// Total allocated size of a directory tree, in bytes.
    nonisolated func allocatedSize(of url: URL) -> Int64 {
        guard let enumerator = enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            let values = try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey])
            total += Int64(values?.totalFileAllocatedSize ?? values?.fileAllocatedSize ?? 0)
        }
        return total
    }
}
