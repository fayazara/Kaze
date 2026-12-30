import Foundation
import Observation

struct HistoryItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    /// What was pasted.
    var text: String
    /// The engine's transcript before formatting, when it differed.
    var rawText: String?
    var model: SpeechModel
    var appName: String?
    var appBundleID: String?
    /// Seconds of audio recorded.
    var duration: TimeInterval
    /// Seconds from releasing the shortcut to the paste.
    var latency: TimeInterval
    /// A voice edit: `rawText` is the spoken instruction, `text` the result.
    var isVoiceEdit: Bool? = nil

    var wordCount: Int {
        text.split(whereSeparator: \.isWhitespace).count
    }
}

/// Recent dictations, kept on disk so they survive relaunches and can be
/// re-copied if a paste lands in the wrong place.
@Observable
final class HistoryStore {
    private(set) var items: [HistoryItem] = []
    private let url: URL
    private static let limit = 500

    /// Totals for everything ever dictated; `items` only keeps the most recent.
    private(set) var totalWords: Int { didSet { UserDefaults.standard.set(totalWords, forKey: "v1.totalWords") } }
    private(set) var totalDuration: TimeInterval { didSet { UserDefaults.standard.set(totalDuration, forKey: "v1.totalDuration") } }

    init(url: URL = StorageLocations.history) {
        self.url = url
        totalWords = 0
        totalDuration = 0
        if let data = try? Data(contentsOf: url) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            items = (try? decoder.decode([HistoryItem].self, from: data)) ?? []
        }
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "v1.totalWords") != nil {
            totalWords = defaults.integer(forKey: "v1.totalWords")
            totalDuration = defaults.double(forKey: "v1.totalDuration")
        } else {
            let dictated = items.filter { $0.isVoiceEdit != true }
            totalWords = dictated.reduce(0) { $0 + $1.wordCount }
            totalDuration = dictated.reduce(0) { $0 + $1.duration }
        }
    }

    func add(_ item: HistoryItem) {
        items.insert(item, at: 0)
        // Voice edits are written by a model, not dictated.
        if item.isVoiceEdit != true {
            totalWords += item.wordCount
            totalDuration += item.duration
        }
        if items.count > Self.limit { items.removeLast(items.count - Self.limit) }
        save()
    }

    func delete(_ item: HistoryItem) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clear() {
        items.removeAll()
        totalWords = 0
        totalDuration = 0
        save()
    }

    private func save() {
        let items = items
        let url = url
        StorageLocations.writes.async {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            _ = StorageLocations.ensure(url.deletingLastPathComponent())
            if let data = try? encoder.encode(items) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }
}
