import Foundation

public struct QuickAIConversationRecord: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var systemPrompt: String?
    public var consumerID: String?
    public var messages: [QuickAIMessage]
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        systemPrompt: String? = nil,
        consumerID: String? = nil,
        messages: [QuickAIMessage],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.systemPrompt = systemPrompt
        self.consumerID = consumerID
        self.messages = messages
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var previewText: String {
        let candidate = messages.reversed().first {
            !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }?.content ?? ""
        let collapsed = candidate
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
        if collapsed.count > 80 {
            return String(collapsed.prefix(80)) + "…"
        }
        return collapsed
    }

    public static func derivedTitle(from firstUserPrompt: String, fallback: String = "AI 快问") -> String {
        let collapsed = firstUserPrompt
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collapsed.isEmpty else { return fallback }
        if collapsed.count > 26 {
            return String(collapsed.prefix(26)) + "…"
        }
        return collapsed
    }
}

/// 本地 AI 快问历史会话存储：按时间倒序维护，原子 JSON 落盘，纯本机不上传。
@MainActor
public final class QuickAIHistoryStore: ObservableObject {
    @Published public private(set) var conversations: [QuickAIConversationRecord] = []

    private let storageURL: URL?
    private let maxConversations: Int

    public init(storageURL: URL? = nil, maxConversations: Int = 200) {
        self.storageURL = storageURL
        self.maxConversations = max(1, maxConversations)
        loadFromDisk()
    }

    public static func defaultStorageURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("DontsTool", isDirectory: true)
            .appendingPathComponent("quick-ai-history.json", isDirectory: false)
    }

    public func record(id: UUID) -> QuickAIConversationRecord? {
        conversations.first { $0.id == id }
    }

    public func save(_ record: QuickAIConversationRecord) {
        guard !record.messages.isEmpty else { return }
        var normalized = record
        normalized.messages = record.messages.map { message in
            var copy = message
            copy.isStreaming = false
            return copy
        }
        if let index = conversations.firstIndex(where: { $0.id == normalized.id }) {
            conversations[index] = normalized
        } else {
            conversations.insert(normalized, at: 0)
        }
        conversations.sort { $0.updatedAt > $1.updatedAt }
        if conversations.count > maxConversations {
            conversations = Array(conversations.prefix(maxConversations))
        }
        persistToDisk()
    }

    public func rename(id: UUID, title: String) {
        let trimmed = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        guard !trimmed.isEmpty, let index = conversations.firstIndex(where: { $0.id == id }) else { return }
        conversations[index].title = trimmed
        persistToDisk()
    }

    public func delete(id: UUID) {
        let before = conversations.count
        conversations.removeAll { $0.id == id }
        guard conversations.count != before else { return }
        persistToDisk()
    }

    public func clearAll() {
        guard !conversations.isEmpty else { return }
        conversations.removeAll()
        persistToDisk()
    }

    public func search(_ query: String) -> [QuickAIConversationRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return conversations }
        return conversations.filter { record in
            record.title.localizedStandardContains(trimmed)
                || record.messages.contains { $0.content.localizedStandardContains(trimmed) }
        }
    }

    private func loadFromDisk() {
        guard let storageURL, FileManager.default.fileExists(atPath: storageURL.path) else { return }
        do {
            let data = try Data(contentsOf: storageURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode([QuickAIConversationRecord].self, from: data)
            conversations = decoded.sorted { $0.updatedAt > $1.updatedAt }
        } catch {
            Log.ai.error("加载 Quick AI 历史记录失败：\(error.localizedDescription, privacy: .public)")
        }
    }

    private func persistToDisk() {
        guard let storageURL else { return }
        do {
            let directory = storageURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(conversations)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            Log.ai.error("保存 Quick AI 历史记录失败：\(error.localizedDescription, privacy: .public)")
        }
    }
}
