import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import DontsToolCore

@Suite("多模态 AI 与 OCR 核心")
@MainActor
struct MultimodalAndOCRTests {
    @Test func multimodalRequestsEncodeImagesAcrossAllThreeFormats() async throws {
        let samplePNG = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let image = AIImageAttachment(mimeType: "image/png", data: samplePNG, pixelWidth: 100, pixelHeight: 60)

        for format in AIAPIFormat.allCases {
            let defaults = UserDefaults(suiteName: "dontstool.mm.\(format.rawValue).\(UUID())")!
            let settings = SettingsStore(defaults: defaults)
            let secrets = MemorySecretStore()
            let profile = AIModelProfile(
                name: "Vision",
                format: format,
                baseURL: format.defaultBaseURLPlaceholder,
                model: format.defaultModelPlaceholder
            )
            settings.upsertAIModelProfile(profile, makeDefault: true)
            settings.saveAPIKey("sk-test", for: profile, secrets: secrets)

            let mockHTTP = CapturingHTTPClient(format: format)
            let service = RemoteAIChatService(settings: settings, secrets: secrets, http: mockHTTP)
            let reply = try await service.complete(
                messages: [AIChatMessage(role: .user, content: "提取文字", images: [image])],
                systemPrompt: "直接输出"
            )
            #expect(reply == "OK")

            let bodyData = try #require(mockHTTP.lastRequest?.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
            switch format {
            case .openAIResponses:
                let input = try #require(json["input"] as? [[String: Any]])
                let content = try #require(input.first?["content"] as? [[String: Any]])
                #expect(content.contains { ($0["type"] as? String) == "input_image" && ($0["image_url"] as? String) == image.dataURL })
                #expect(content.contains { ($0["type"] as? String) == "input_text" && ($0["text"] as? String) == "提取文字" })
            case .gemini:
                let contents = try #require(json["contents"] as? [[String: Any]])
                let parts = try #require(contents.first?["parts"] as? [[String: Any]])
                let inlineData = try #require(parts.compactMap { $0["inlineData"] as? [String: String] }.first)
                #expect(inlineData["mimeType"] == "image/png")
                #expect(inlineData["data"] == samplePNG.base64EncodedString())
            case .openAIChatCompletions:
                let messages = try #require(json["messages"] as? [[String: Any]])
                let userMessage = try #require(messages.last)
                let content = try #require(userMessage["content"] as? [[String: Any]])
                let imagePart = try #require(content.first { ($0["type"] as? String) == "image_url" })
                let imageURL = try #require(imagePart["image_url"] as? [String: String])
                #expect(imageURL["url"] == image.dataURL)
            }
        }
    }

    @Test func ocrSessionStreamsAIAndAutoCopiesAndCancelsStaleRun() async {
        let clipboard = MockClipboard()
        let ai = StubOCRChatService(chunks: ["第一行\n", "第二行"])
        let local = StubLocalOCRService(result: "本地结果")
        let session = OCRSession(aiService: ai, localOCR: local, clipboard: clipboard)
        let image = AIImageAttachment(mimeType: "image/png", data: Data([1, 2, 3]), pixelWidth: 320, pixelHeight: 180)

        session.applyImage(image, engine: .ai, mode: .markdown, autoRecognize: true)
        await session.waitForCompletion()

        #expect(session.output == "第一行\n第二行")
        #expect(session.didAutoCopy)
        #expect(clipboard.written.last == "第一行\n第二行")
        #expect(ai.lastMessages.first?.images.count == 1)

        // 切本地引擎识别并自动复制
        session.engine = .local
        session.recognize()
        await session.waitForCompletion()
        #expect(session.output == "本地结果")
        #expect(clipboard.written.last == "本地结果")
    }

    @Test func appleVisionRecognizesRenderedTextImage() async throws {
        let pngData = try renderTextPNG("DontsTool OCR 2026")
        let service = AppleVisionOCRService()
        let text = try await service.recognizeText(from: pngData)
        let compact = text.replacingOccurrences(of: " ", with: "")
        #expect(compact.contains("DontsTool"))
        #expect(text.contains("OCR"))
        #expect(text.contains("2026"))
    }

    @Test func launcherImageAttachmentAndPluginOpenOCREffectWork() async throws {
        let defaults = UserDefaults(suiteName: "dontstool.ocr.launcher.\(UUID())")!
        let settings = SettingsStore(defaults: defaults)
        var capturedOCR: [OCRRequest] = []
        var capturedAI: [QuickAIRequest] = []

        let contentProvider = ContentActionProvider(
            settings: settings,
            toolOpener: MockToolOpener(),
            urlOpener: MockURLOpener(),
            feedback: MockFeedback(),
            openAI: { capturedAI.append($0) },
            clipboard: MockClipboard(),
            openOCR: { capturedOCR.append($0) }
        )
        let coordinator = SearchCoordinator(registry: ToolRegistry(providers: []), slowDelay: .zero)
        let model = LauncherPanelModel(coordinator: coordinator, hotKeyDisplay: "⌥⌥", contentProvider: contentProvider)

        let png = try renderTextPNG("OCR Image")
        let attachment = AIImageAttachment(mimeType: "image/png", data: png, pixelWidth: 640, pixelHeight: 160)
        #expect(model.attachImage(attachment))
        #expect(model.attachedContent?.kind == .image)
        #expect(model.attachedImage == attachment)
        #expect(model.items.count == 5)
        #expect(model.items[0].title == "AI 识图提取文字")
        #expect(model.items[1].title == "本地快速识字（离线）")

        try await model.items[0].primaryAction?.run()
        #expect(capturedOCR.last?.engine == .ai)
        #expect(capturedOCR.last?.mode == .text)

        try await model.items[4].primaryAction?.run()
        #expect(capturedAI.last?.images.count == 1)

        // 筛选词过滤图片动作
        model.submit("markdown")
        #expect(model.items.map(\.title) == ["AI 还原 Markdown"])

        // 插件 openOCR effect 校验权限并正确路由
        let hostContext = PluginHostContext(
            settings: settings,
            pluginSettings: PluginSettingsStore(defaults: defaults),
            openOCR: { capturedOCR.append($0) }
        )
        let manifest = ResolvedPluginManifest(
            id: "com.donts.ocr",
            name: "OCR 识图",
            version: "1.0.0",
            description: nil,
            minHostVersion: nil,
            origin: .user,
            directoryURL: FileManager.default.temporaryDirectory,
            keywords: ["ocr"],
            supportsGlobalSearch: false,
            globalAliases: [],
            phase: .fast,
            runsOnEmptyArgument: true,
            priority: 45,
            iconPath: nil,
            legacyProviderID: nil,
            homeEntry: nil,
            runtimeMode: .daemon,
            executableURL: URL(fileURLWithPath: "/usr/bin/true"),
            arguments: [],
            timeout: .seconds(1),
            idleTimeout: .seconds(60),
            permissions: [.openAI],
            preferences: [],
            uiEntryURL: nil
        )
        try await hostContext.apply(
            effect: PluginActionEffectDTO(
                kind: "openOCR",
                options: ["source": "clipboard", "engine": "ai", "mode": "markdown", "autoCopy": "true"]
            ),
            toast: nil,
            refresh: nil,
            recordUsageKey: nil,
            manifest: manifest
        )
        #expect(capturedOCR.last?.source == .clipboard)
        #expect(capturedOCR.last?.mode == .markdown)
        #expect(capturedOCR.last?.consumerID == "plugin.com.donts.ocr")
    }

    private func renderTextPNG(_ text: String) throws -> Data {
        let width = 640
        let height = 160
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = try #require(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 46, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: CGColor(red: 0, green: 0, blue: 0, alpha: 1)
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let line = CTLineCreateWithAttributedString(attributed)
        context.textPosition = CGPoint(x: 40, y: 60)
        CTLineDraw(line, context)

        let cgImage = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, cgImage, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}

private final class CapturingHTTPClient: HTTPRequesting, @unchecked Sendable {
    let format: AIAPIFormat
    var lastRequest: URLRequest?
    init(format: AIAPIFormat) { self.format = format }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lastRequest = request
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        let body: String
        switch format {
        case .openAIResponses:
            body = #"{"output":[{"type":"message","content":[{"type":"output_text","text":"OK"}]}]}"#
        case .gemini:
            body = #"{"candidates":[{"content":{"parts":[{"text":"OK"}]}}]}"#
        case .openAIChatCompletions:
            body = #"{"choices":[{"message":{"content":"OK"}}]}"#
        }
        return (Data(body.utf8), response)
    }

    func bytes(for request: URLRequest) async throws -> (AsyncThrowingStream<UInt8, Error>, URLResponse) {
        lastRequest = request
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        return (AsyncThrowingStream { $0.finish() }, response)
    }
}

@MainActor
private final class StubOCRChatService: AIChatServicing {
    let chunks: [String]
    var lastMessages: [AIChatMessage] = []
    var isConfigured: Bool { true }
    var activeModelDisplay: String { "Gemini Flash" }
    var activeFormat: AIAPIFormat { .gemini }
    var activeProfileName: String? { "Gemini Flash" }

    init(chunks: [String]) { self.chunks = chunks }

    func complete(messages: [AIChatMessage], systemPrompt: String?) async throws -> String {
        lastMessages = messages
        return chunks.joined()
    }

    func stream(messages: [AIChatMessage], systemPrompt: String?) -> AsyncThrowingStream<String, Error> {
        lastMessages = messages
        let chunks = self.chunks
        return AsyncThrowingStream { continuation in
            for chunk in chunks { continuation.yield(chunk) }
            continuation.finish()
        }
    }
}

@MainActor
private final class StubLocalOCRService: LocalOCRServicing {
    let result: String
    init(result: String) { self.result = result }
    func recognizeText(from imageData: Data) async throws -> String { result }
}
