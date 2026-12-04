import Combine
import Foundation

/// 单次 OCR 识图工作台会话：统一管理 AI 视觉流式识别与本地 Vision 离线识别、自动复制与取消。
@MainActor
public final class OCRSession: ObservableObject, Identifiable {
    public let id: UUID

    @Published public private(set) var image: AIImageAttachment?
    @Published public var engine: OCREngine
    @Published public var mode: OCRMode
    @Published public var targetLanguage: String
    @Published public var output: String = ""
    @Published public var autoCopy: Bool = true
    @Published public private(set) var isRunning: Bool = false
    @Published public var isPinned: Bool = false
    @Published public private(set) var didAutoCopy: Bool = false
    @Published public private(set) var lastDurationSeconds: Double?
    @Published public private(set) var errorMessage: String?

    public let consumerID: String?
    private let aiService: any AIChatServicing
    private let localOCR: any LocalOCRServicing
    private let clipboard: (any ClipboardProviding)?
    private var generation: UInt64 = 0
    private var runningTask: Task<Void, Never>?

    public init(
        id: UUID = UUID(),
        engine: OCREngine = .ai,
        mode: OCRMode = .text,
        targetLanguage: String = "zh-Hans",
        consumerID: String? = AIConsumerID.ocrPlugin,
        aiService: any AIChatServicing,
        localOCR: any LocalOCRServicing = AppleVisionOCRService(),
        clipboard: (any ClipboardProviding)? = nil
    ) {
        self.id = id
        self.engine = engine
        self.mode = mode
        self.targetLanguage = targetLanguage
        self.consumerID = consumerID
        self.aiService = aiService
        self.localOCR = localOCR
        self.clipboard = clipboard
    }

    public var isAIConfigured: Bool { aiService.isConfigured }
    public var activeModelDisplay: String { aiService.activeModelDisplay }
    public var hasOutput: Bool { !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public func applyImage(
        _ newImage: AIImageAttachment,
        engine: OCREngine? = nil,
        mode: OCRMode? = nil,
        autoRecognize: Bool = true
    ) {
        cancel()
        if let engine { self.engine = engine }
        if let mode { self.mode = mode }
        image = newImage
        output = ""
        errorMessage = nil
        didAutoCopy = false
        lastDurationSeconds = nil
        if autoRecognize {
            recognize()
        }
    }

    public func recognize() {
        guard let image else {
            errorMessage = "请先粘贴截图（⌘V）、框选截屏或拖入图片"
            return
        }
        cancel()
        generation &+= 1
        let activeGeneration = generation
        let selectedEngine = engine
        let selectedMode = mode
        let selectedTarget = targetLanguage
        let shouldAutoCopy = autoCopy

        isRunning = true
        output = ""
        errorMessage = nil
        didAutoCopy = false
        lastDurationSeconds = nil
        let startedAt = ContinuousClock.now

        runningTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                switch selectedEngine {
                case .local:
                    let recognized = try await self.localOCR.recognizeText(from: image.data)
                    guard self.generation == activeGeneration, !Task.isCancelled else { return }
                    self.output = recognized
                case .ai:
                    let message = AIChatMessage(
                        role: .user,
                        content: selectedMode.userPrompt(targetLanguage: selectedTarget),
                        images: [image]
                    )
                    let stream = self.aiService.stream(messages: [message], systemPrompt: selectedMode.systemPrompt)
                    for try await delta in stream {
                        guard self.generation == activeGeneration, !Task.isCancelled else { return }
                        if !delta.isEmpty {
                            self.output.append(delta)
                        }
                    }
                    guard self.generation == activeGeneration, !Task.isCancelled else { return }
                    if self.output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        throw AIChatError.emptyResponse
                    }
                }

                guard self.generation == activeGeneration else { return }
                let elapsed = startedAt.duration(to: .now)
                self.lastDurationSeconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
                self.isRunning = false
                self.runningTask = nil
                if shouldAutoCopy, self.hasOutput {
                    self.clipboard?.writeString(self.output)
                    self.didAutoCopy = true
                }
            } catch is CancellationError {
                guard self.generation == activeGeneration else { return }
                self.isRunning = false
                self.runningTask = nil
            } catch {
                guard self.generation == activeGeneration else { return }
                self.isRunning = false
                self.runningTask = nil
                self.errorMessage = error.localizedDescription
                Log.ai.error("OCR 识别失败：\(error.localizedDescription, privacy: .public)")
            }
        }
    }

    public func cancel() {
        generation &+= 1
        runningTask?.cancel()
        runningTask = nil
        isRunning = false
    }

    public func copyOutput() {
        guard hasOutput else { return }
        clipboard?.writeString(output)
    }

    public func buildQuickAIRequest() -> QuickAIRequest {
        let images = image.map { [$0] } ?? []
        let prompt = hasOutput ? "这是图片中识别出的内容，请帮我进一步分析：\n\n\(output)" : ""
        return QuickAIRequest(
            title: "带图问 AI",
            prompt: prompt,
            systemPrompt: nil,
            autoSend: false,
            consumerID: consumerID,
            images: images
        )
    }

    public func waitForCompletion() async {
        await runningTask?.value
    }
}
