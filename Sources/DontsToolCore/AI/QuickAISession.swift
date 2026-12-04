import Combine
import Foundation

@MainActor
public final class QuickAISession: ObservableObject, Identifiable {
    public let id: UUID
    @Published public private(set) var conversationID: UUID

    @Published public var title: String
    @Published public var systemPrompt: String?
    @Published public private(set) var messages: [QuickAIMessage] = []
    @Published public var draftPrompt: String = ""
    @Published public var draftImages: [AIImageAttachment] = []
    @Published public private(set) var isStreaming: Bool = false
    @Published public var isPinned: Bool = false
    @Published public private(set) var lastError: String?

    public let consumerID: String?
    public var onSnapshotChange: (@MainActor (QuickAIConversationRecord) -> Void)?

    private let service: any AIChatServicing
    private var conversationCreatedAt: Date
    private var hasExplicitCustomTitle: Bool
    private var generation: UInt64 = 0
    private var streamTask: Task<Void, Never>?

    private static let genericTitles: Set<String> = ["", "AI 快问", "AI 对话", "新对话"]

    public init(
        id: UUID = UUID(),
        title: String = "AI 快问",
        systemPrompt: String? = nil,
        consumerID: String? = nil,
        service: any AIChatServicing
    ) {
        self.id = id
        self.conversationID = id
        self.title = title
        self.systemPrompt = systemPrompt
        self.consumerID = consumerID
        self.service = service
        self.conversationCreatedAt = Date()
        self.hasExplicitCustomTitle = !Self.genericTitles.contains(title.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    public var isConfigured: Bool {
        service.isConfigured
    }

    public var activeModelDisplay: String {
        service.activeModelDisplay
    }

    public var activeFormat: AIAPIFormat {
        service.activeFormat
    }

    public var activeProfileName: String? {
        service.activeProfileName
    }

    public var canRegenerate: Bool {
        !isStreaming && messages.contains(where: { $0.role == .user })
    }

    public var lastAssistantContent: String? {
        messages.last(where: { $0.role == .assistant && !$0.content.isEmpty })?.content
    }

    public func applyInitialRequest(_ request: QuickAIRequest) {
        stopStreaming()
        if let reqTitle = request.title?.trimmingCharacters(in: .whitespacesAndNewlines), !reqTitle.isEmpty {
            title = reqTitle
            hasExplicitCustomTitle = !Self.genericTitles.contains(reqTitle)
        }
        if let reqSystem = request.systemPrompt {
            let trimmedSystem = reqSystem.trimmingCharacters(in: .whitespacesAndNewlines)
            systemPrompt = trimmedSystem.isEmpty ? nil : trimmedSystem
        }
        let trimmedPrompt = request.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedPrompt.isEmpty && request.images.isEmpty {
            draftPrompt = ""
            draftImages = []
            return
        }
        if request.autoSend {
            draftPrompt = ""
            draftImages = []
            send(trimmedPrompt, images: request.images)
        } else {
            draftPrompt = trimmedPrompt
            draftImages = request.images
        }
    }

    public func send(_ text: String, images: [AIImageAttachment] = []) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !images.isEmpty else { return }

        stopStreaming()
        lastError = nil

        if messages.isEmpty, !hasExplicitCustomTitle {
            title = QuickAIConversationRecord.derivedTitle(
                from: trimmed.isEmpty ? "图片提问" : trimmed
            )
        }

        messages.append(QuickAIMessage(role: .user, content: trimmed, images: images))
        notifySnapshotChange()
        let history = buildRequestMessages()
        startStreamingResponse(history: history)
    }

    public func sendDraft() {
        let trimmed = draftPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let images = draftImages
        guard !trimmed.isEmpty || !images.isEmpty else { return }
        draftPrompt = ""
        draftImages = []
        send(trimmed, images: images)
    }

    public func attachDraftImage(_ image: AIImageAttachment) {
        guard draftImages.count < 4 else { return }
        draftImages.append(image)
    }

    public func removeDraftImage(id: UUID) {
        draftImages.removeAll { $0.id == id }
    }

    public func stopStreaming() {
        let wasStreaming = isStreaming
        generation &+= 1
        streamTask?.cancel()
        streamTask = nil
        if isStreaming {
            isStreaming = false
        }
        for index in messages.indices where messages[index].isStreaming {
            messages[index].isStreaming = false
        }
        if wasStreaming {
            notifySnapshotChange()
        }
    }

    public func regenerateLast() {
        stopStreaming()
        guard let lastUserIndex = messages.lastIndex(where: { $0.role == .user }) else {
            return
        }
        if lastUserIndex + 1 < messages.count {
            messages.removeSubrange((lastUserIndex + 1)..<messages.count)
        }
        lastError = nil
        let history = buildRequestMessages()
        startStreamingResponse(history: history)
    }

    public func startNewConversation(title: String = "AI 快问") {
        stopStreaming()
        conversationID = UUID()
        conversationCreatedAt = Date()
        self.title = title
        hasExplicitCustomTitle = !Self.genericTitles.contains(title.trimmingCharacters(in: .whitespacesAndNewlines))
        messages = []
        draftPrompt = ""
        draftImages = []
        lastError = nil
    }

    public func loadConversation(_ record: QuickAIConversationRecord) {
        stopStreaming()
        conversationID = record.id
        conversationCreatedAt = record.createdAt
        title = record.title
        hasExplicitCustomTitle = true
        systemPrompt = record.systemPrompt
        messages = record.messages.map { message in
            var copy = message
            copy.isStreaming = false
            return copy
        }
        draftPrompt = ""
        draftImages = []
        lastError = messages.last?.errorMessage
    }

    public func renameTitle(_ newTitle: String) {
        let trimmed = String(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        guard !trimmed.isEmpty else { return }
        title = trimmed
        hasExplicitCustomTitle = true
        notifySnapshotChange()
    }

    public func resetConversation() {
        startNewConversation(title: "AI 快问")
    }

    public func waitForCurrentStream() async {
        await streamTask?.value
    }

    // MARK: - Private

    private func notifySnapshotChange() {
        guard !messages.isEmpty else { return }
        let record = QuickAIConversationRecord(
            id: conversationID,
            title: title.isEmpty ? "AI 快问" : title,
            systemPrompt: systemPrompt,
            consumerID: consumerID,
            messages: messages,
            createdAt: conversationCreatedAt,
            updatedAt: Date()
        )
        onSnapshotChange?(record)
    }

    private func buildRequestMessages() -> [AIChatMessage] {
        messages.compactMap { message in
            let trimmed = message.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty || !message.images.isEmpty else { return nil }
            return AIChatMessage(role: message.role, content: message.content, images: message.images)
        }
    }

    private func startStreamingResponse(history: [AIChatMessage]) {
        let assistantMessage = QuickAIMessage(role: .assistant, content: "", isStreaming: true)
        let assistantID = assistantMessage.id
        messages.append(assistantMessage)

        generation &+= 1
        let activeGeneration = generation
        isStreaming = true

        let promptSystem = systemPrompt
        let stream = service.stream(messages: history, systemPrompt: promptSystem)

        streamTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                for try await delta in stream {
                    guard self.generation == activeGeneration, !Task.isCancelled else { return }
                    guard !delta.isEmpty,
                          let index = self.messages.firstIndex(where: { $0.id == assistantID }) else {
                        continue
                    }
                    self.messages[index].content.append(delta)
                }

                guard self.generation == activeGeneration else { return }
                self.isStreaming = false
                self.streamTask = nil
                if let index = self.messages.firstIndex(where: { $0.id == assistantID }) {
                    self.messages[index].isStreaming = false
                    if self.messages[index].content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       self.messages[index].errorMessage == nil {
                        let emptyMessage = AIChatError.emptyResponse.localizedDescription
                        self.messages[index].errorMessage = emptyMessage
                        self.lastError = emptyMessage
                    }
                }
                self.notifySnapshotChange()
            } catch is CancellationError {
                guard self.generation == activeGeneration else { return }
                self.isStreaming = false
                self.streamTask = nil
                if let index = self.messages.firstIndex(where: { $0.id == assistantID }) {
                    self.messages[index].isStreaming = false
                }
                self.notifySnapshotChange()
            } catch {
                guard self.generation == activeGeneration else { return }
                let errorMessage = error.localizedDescription
                self.isStreaming = false
                self.streamTask = nil
                self.lastError = errorMessage
                if let index = self.messages.firstIndex(where: { $0.id == assistantID }) {
                    self.messages[index].isStreaming = false
                    self.messages[index].errorMessage = errorMessage
                }
                self.notifySnapshotChange()
                Log.ai.error("Quick AI 流式回答失败：\(errorMessage, privacy: .public)")
            }
        }
    }
}
