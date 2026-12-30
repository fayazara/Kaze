import CTinyASR
import Foundation
import Synchronization
import os

/// Telegram's TinyASR: a 4-bit Zipformer small enough to run on the CPU while
/// you speak. Streams live text, re-reading each sentence with full context
/// before settling it.
final class TinyASREngine: SpeechEngine {
    let model: SpeechModel
    private var models: TinyASRModels?
    private var loading: Task<TinyASRModels, Error>?
    private let log = Logger(subsystem: "com.fayazahmed.Kaze", category: "TinyASR")

    init(model: SpeechModel) {
        precondition(model.family == .tinyASR)
        self.model = model
    }

    nonisolated static func directory(for model: SpeechModel) -> URL {
        StorageLocations.tinyASRModels.appendingPathComponent(TinyASRModel.pack, isDirectory: true)
    }

    nonisolated static func isInstalled(_ model: SpeechModel) -> Bool {
        let dir = directory(for: model)
        return TinyASRModel.files.allSatisfy { FileManager.default.fileExists(atPath: dir.appendingPathComponent($0).path) }
    }

    nonisolated static func download(_ model: SpeechModel, progress: @escaping @Sendable (Double) -> Void) async throws {
        let base = URL(string: "https://huggingface.co/\(TinyASRModel.repo)/resolve/\(TinyASRModel.revision)/models/")!
        let items = TinyASRModel.files.map { FileDownloader.Item(url: base.appendingPathComponent("\($0).gz"), fileName: "\($0).gz") }
        _ = StorageLocations.ensure(StorageLocations.tinyASRModels)
        let dir = directory(for: model)
        try await FileDownloader.download(items, to: dir, progress: progress)
        // `isInstalled` looks for the unpacked names, so stopping partway
        // through never looks like a finished install.
        for file in TinyASRModel.files {
            try Task.checkCancellation()
            try Gzip.unpack(dir.appendingPathComponent("\(file).gz"), to: dir.appendingPathComponent(file))
        }
    }

    func prepare() async throws {
        _ = try await loadedModels()
    }

    private func loadedModels() async throws -> TinyASRModels {
        if let models { return models }
        if let loading { return try await loading.value }

        let model = model
        guard Self.isInstalled(model) else { throw SpeechEngineError.modelNotInstalled(model) }
        let task = Task.detached(priority: .userInitiated) { () throws -> TinyASRModels in
            let dir = Self.directory(for: model)
            return try TinyASRModels(
                recognizer: dir.appendingPathComponent(TinyASRModel.recognizer),
                voiceDetector: dir.appendingPathComponent(TinyASRModel.voiceDetector)
            )
        }
        loading = task
        defer { loading = nil }
        let started = Date()
        let models = try await task.value
        self.models = models
        log.info("Loaded \(model.title, privacy: .public) in \(Date().timeIntervalSince(started), format: .fixed(precision: 2))s")
        return models
    }

    func makeSession(options: RecognitionOptions, onPartial: @escaping @Sendable (String) -> Void) throws -> any TranscriptionSession {
        let models = Task { try await self.loadedModels() }
        return TinyASRSession(models: models, vocabulary: options.vocabulary, onPartial: onPartial)
    }

    func unload() {
        loading?.cancel()
        loading = nil
        // A running session keeps its own reference until it ends.
        models = nil
    }
}

struct TinyASRError: LocalizedError {
    let reason: String
    var errorDescription: String? { "TinyASR: \(reason)" }
}

/// The loaded weights. Read-only once loaded, so sessions can share them.
nonisolated final class TinyASRModels: @unchecked Sendable {
    fileprivate let handle: OpaquePointer

    init(recognizer: URL, voiceDetector: URL) throws {
        handle = try withErrorBuffer { error, length in
            tinyasr_load_file(recognizer.path, voiceDetector.path, error, length)
        }
        // More threads than one performance cluster has makes each step slower.
        var cores: Int32 = 0
        var size = MemoryLayout<Int32>.size
        sysctlbyname("hw.perflevel0.physicalcpu", &cores, &size, nil, 0)
        tinyasr_set_threads(handle, UInt32(min(max(cores, 1), 4)))
    }

    deinit { tinyasr_free(handle) }
}

/// Calls `body` with a C error buffer, throwing its message on a NULL result.
private nonisolated func withErrorBuffer(_ body: (UnsafeMutablePointer<CChar>, Int) -> OpaquePointer?) throws -> OpaquePointer {
    try withUnsafeTemporaryAllocation(of: CChar.self, capacity: 512) { buffer in
        buffer.initialize(repeating: 0)
        guard let result = body(buffer.baseAddress!, buffer.count) else {
            throw TinyASRError(reason: String(cString: buffer.baseAddress!))
        }
        return result
    }
}

/// One live recognition. The C session isn't thread-safe, so everything that
/// touches it runs on `queue`. Audio collects in `inbox` and is taken all at
/// once, so speech captured while the model loads is never lost.
nonisolated final class TinyASRSession: TranscriptionSession, @unchecked Sendable {
    private struct Inbox {
        var samples: [Float] = []
        var isClosed = false
    }

    private let inbox = Mutex(Inbox())
    private let queue = DispatchQueue(label: "com.fayazahmed.Kaze.TinyASR", qos: .userInitiated)
    private let onPartial: @Sendable (String) -> Void
    private var setup: Task<Void, Error>!

    // Confined to `queue`.
    private var models: TinyASRModels?
    private var handle: OpaquePointer?
    private var transcript = TinyASRTranscript()

    init(models: Task<TinyASRModels, Error>, vocabulary: [String], onPartial: @escaping @Sendable (String) -> Void) {
        self.onPartial = onPartial
        setup = Task { [self] in
            let models = try await models.value
            try await onQueue {
                guard !self.inbox.withLock({ $0.isClosed }) else { return }
                try self.open(models, vocabulary: vocabulary)
                self.drain()
            }
        }
    }

    deinit { close() }

    func append(_ samples: [Float]) {
        let accepted = inbox.withLock { inbox in
            guard !inbox.isClosed else { return false }
            inbox.samples += samples
            return true
        }
        if accepted { queue.async { self.drain() } }
    }

    func finish(audio: [Float]) async throws -> String {
        try await setup.value
        return try await onQueue {
            guard let handle = self.handle else { throw CancellationError() }
            self.drain()
            self.inbox.withLock { $0.isClosed = true }
            self.receive(tinyasr_session_finish(handle))
            self.close()
            return self.transcript.final
        }
    }

    func cancel() {
        inbox.withLock { $0 = Inbox(isClosed: true) }
        queue.async { self.close() }
    }

    private func open(_ models: TinyASRModels, vocabulary: [String]) throws {
        let handle = try withErrorBuffer { error, length in
            tinyasr_session_new(models.handle, TinyASRModel.language, nil, 0, 0, error, length)
        }
        self.models = models
        self.handle = handle
        if !vocabulary.isEmpty {
            // The library also favors pairs of neighboring words. The
            // separator keeps it from pairing words of different entries.
            tinyasr_session_set_context(handle, vocabulary.joined(separator: " | "), nil, nil, 0)
        }
    }

    private func close() {
        if let handle { tinyasr_session_free(handle) }
        handle = nil
        models = nil
    }

    /// Feeds whatever has arrived since the last call.
    private func drain() {
        guard let handle else { return }
        let samples = inbox.withLock { inbox in
            defer { inbox.samples = [] }
            return inbox.samples
        }
        guard !samples.isEmpty else { return }
        receive(tinyasr_session_push(handle, samples, samples.count))
    }

    private func receive(_ json: UnsafePointer<CChar>?) {
        guard let json else { return }
        let data = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: json), count: strlen(json), deallocator: .none)
        if transcript.apply(data) { onPartial(transcript.live) }
    }

    private func onQueue<T: Sendable>(_ body: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result(catching: body)) }
        }
    }
}

/// Assembles the library's event stream into text.
nonisolated struct TinyASRTranscript {
    private struct Event: Decodable {
        var type: String
        var words: [Word]?
        var open: [Word]?
        var tail: [Word]?
    }

    private struct Word: Decodable {
        var text: String
        /// Written without a space before it.
        var join: Bool?
    }

    private var settled = ""
    private var pending = ""

    /// Everything heard so far, including words that may still change. The
    /// library closes every guess as if it were a whole sentence, so hold back
    /// that mark until the sentence settles.
    var live: String {
        var open = pending[...]
        while let last = open.last, ".?!".contains(last) { open.removeLast() }
        return settled + open
    }

    /// The library ends speech it thinks was cut off with "...". Letting go of
    /// the key mid-thought is normal in dictation, so end with a full stop.
    var final: String {
        let text = settled + pending
        guard text.hasSuffix("...") else { return text }
        return text.trimmingCharacters(in: CharacterSet(charactersIn: ".")) + "."
    }

    /// Applies a JSON array of events; returns whether the text changed.
    mutating func apply(_ json: Data) -> Bool {
        guard let events = try? JSONDecoder().decode([Event].self, from: json) else { return false }
        let before = live
        for event in events {
            switch event.type {
            case "commit":
                settled = Self.text(event.words ?? [], after: settled)
                pending = ""
            case "replace":
                settled = Self.text(event.words ?? [], after: "")
                pending = ""
            case "partial":
                let whole = Self.text((event.open ?? []) + (event.tail ?? []), after: settled)
                pending = String(whole.dropFirst(settled.count))
            default:
                break
            }
        }
        return live != before
    }

    private static func text(_ words: [Word], after prefix: String) -> String {
        words.reduce(into: prefix) { text, word in
            if !text.isEmpty, word.join != true { text += " " }
            text += word.text
        }
    }
}
