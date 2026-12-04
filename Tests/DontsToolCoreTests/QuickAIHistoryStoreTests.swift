import Foundation
import Testing
@testable import DontsToolCore

@Suite("Quick AI 对话记录持久化")
@MainActor
struct QuickAIHistoryStoreTests {
    @Test func savesReloadsSearchesRenamesAndDeletesConversations() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("donts-quickai-history-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let fileURL = tempDir.appendingPathComponent("quick-ai-history.json")

        let store = QuickAIHistoryStore(storageURL: fileURL)
        #expect(store.conversations.isEmpty)

        let older = QuickAIConversationRecord(
            id: UUID(),
            title: "SQL 索引优化",
            systemPrompt: nil,
            consumerID: nil,
            messages: [
                QuickAIMessage(role: .user, content: "帮我优化联合索引"),
                QuickAIMessage(role: .assistant, content: "遵循最左前缀匹配原则")
            ],
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_100)
        )
        let newer = QuickAIConversationRecord(
            id: UUID(),
            title: "Swift 6 并发",
            systemPrompt: "简洁回答",
            consumerID: "plugin.com.donts.quick-ai",
            messages: [
                QuickAIMessage(role: .user, content: "Actor 隔离边界是什么？"),
                QuickAIMessage(role: .assistant, content: "Sendable 与 MainActor 协作")
            ],
            createdAt: Date(timeIntervalSince1970: 1_700_001_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_002_000)
        )

        store.save(older)
        store.save(newer)
        #expect(store.conversations.map(\.id) == [newer.id, older.id])

        // 空消息记录不落盘
        let empty = QuickAIConversationRecord(id: UUID(), title: "空对话", messages: [])
        store.save(empty)
        #expect(store.conversations.count == 2)

        // 重命名与检索
        store.rename(id: older.id, title: "MySQL 联合索引")
        #expect(store.search("最左前缀").map(\.id) == [older.id])
        #expect(store.search("Swift 6").map(\.id) == [newer.id])

        // 重新从磁盘加载
        let reloaded = QuickAIHistoryStore(storageURL: fileURL)
        #expect(reloaded.conversations.count == 2)
        #expect(reloaded.conversations[0].title == "Swift 6 并发")
        #expect(reloaded.conversations[1].title == "MySQL 联合索引")
        #expect(reloaded.conversations[1].messages.count == 2)
        #expect(!reloaded.conversations[0].messages[1].isStreaming)

        // 删除后同步持久化
        reloaded.delete(id: newer.id)
        let reloadedAfterDelete = QuickAIHistoryStore(storageURL: fileURL)
        #expect(reloadedAfterDelete.conversations.map(\.id) == [older.id])
    }

    @Test func sessionAutoPersistsAfterStreamAndLoadsHistoricalRecord() async {
        let store = QuickAIHistoryStore(storageURL: nil)
        let service = StubHistoryChatService(chunks: ["Swift ", "并发模型"])
        let session = QuickAISession(title: "AI 快问", service: service)
        session.onSnapshotChange = { record in
            store.save(record)
        }

        session.send("请解释 Swift 6 的 Sendable")
        await session.waitForCurrentStream()

        #expect(store.conversations.count == 1)
        let saved = store.conversations[0]
        #expect(saved.title == "请解释 Swift 6 的 Sendable")
        #expect(saved.messages.count == 2)
        #expect(saved.messages[1].content == "Swift 并发模型")

        // 开启新对话后，旧对话保留在历史记录中
        session.startNewConversation()
        #expect(session.messages.isEmpty)
        #expect(session.conversationID != saved.id)
        #expect(store.conversations.count == 1)

        // 切回历史对话完整恢复消息与标题
        session.loadConversation(saved)
        #expect(session.conversationID == saved.id)
        #expect(session.title == saved.title)
        #expect(session.messages.count == 2)
        #expect(session.messages[1].content == "Swift 并发模型")
    }
}

@MainActor
private final class StubHistoryChatService: AIChatServicing {
    let chunks: [String]
    var isConfigured: Bool { true }
    var activeModelDisplay: String { "Stub" }
    var activeFormat: AIAPIFormat { .openAIResponses }
    var activeProfileName: String? { "Stub" }

    init(chunks: [String]) { self.chunks = chunks }

    func complete(messages: [AIChatMessage], systemPrompt: String?) async throws -> String {
        chunks.joined()
    }

    func stream(messages: [AIChatMessage], systemPrompt: String?) -> AsyncThrowingStream<String, Error> {
        let chunks = self.chunks
        return AsyncThrowingStream { continuation in
            for chunk in chunks {
                continuation.yield(chunk)
            }
            continuation.finish()
        }
    }
}
