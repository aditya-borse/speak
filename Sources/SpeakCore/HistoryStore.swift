import Foundation
import Observation

public enum DictationTriggerMode: String, Codable, Sendable {
    case hold
    case handsFree
    case manual

    public var label: String {
        switch self {
        case .hold: return "Hold fn"
        case .handsFree: return "Hands-Free"
        case .manual: return "Manual"
        }
    }
}

public struct TranscriptionRecord: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let text: String
    public let language: String
    public let durationSeconds: Double
    public let createdAt: Date
    public let mode: DictationTriggerMode

    public var wordCount: Int {
        text.split { $0.isWhitespace }.count
    }

    public init(
        id: UUID = UUID(),
        text: String,
        language: String,
        durationSeconds: Double,
        createdAt: Date = Date(),
        mode: DictationTriggerMode
    ) {
        self.id = id
        self.text = text
        self.language = language
        self.durationSeconds = durationSeconds
        self.createdAt = createdAt
        self.mode = mode
    }
}

@Observable
public final class HistoryStore {
    public private(set) var items: [TranscriptionRecord] = []

    private let fileURL: URL
    private let maxItems: Int

    public init(fileURL: URL? = nil, maxItems: Int = 200) {
        self.maxItems = maxItems
        if let url = fileURL {
            self.fileURL = url
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.fileURL = appSupport
                .appendingPathComponent("Speak", isDirectory: true)
                .appendingPathComponent("history.json")
        }
        load()
    }

    public func add(_ record: TranscriptionRecord) {
        items.insert(record, at: 0)
        if items.count > maxItems {
            items.removeSubrange(maxItems..<items.count)
        }
        save()
    }

    public func delete(id: UUID) {
        items.removeAll { $0.id == id }
        save()
    }

    public func clear() {
        items.removeAll()
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([TranscriptionRecord].self, from: data) {
            items = decoded
        }
    }

    private func save() {
        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted]
            let data = try encoder.encode(items)
            try data.write(to: fileURL, options: .atomic)
        } catch {
        }
    }
}
