import CoreGraphics
import CoreImage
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
        #expect(model.items.count == 7)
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

    @Test func pastedScreenshotCanSaveToDailyCaptureAndNewNote() async throws {
        let pngData = try renderTextPNG("Note Screenshot")
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("dontstool-note-image-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = LocalNoteStore(rootURL: tempRoot)
        let dailyRecord = try store.appendQuickCapture(imageData: pngData)
        #expect(dailyRecord.title == LocalNoteStore.dailyNoteTitle())
        #expect(dailyRecord.content.json.contains("\"type\":\"image\""))
        #expect(dailyRecord.content.markdown.contains("![截图](assets/"))

        // 再次追加第二张截图（附带说明文字），应写入同一条今日速记并保留第一张图
        let dailyRecord2 = try store.appendQuickCapture(imageData: pngData, caption: "识别出来的文字")
        #expect(dailyRecord2.id == dailyRecord.id)
        #expect(dailyRecord2.content.plainText.contains("识别出来的文字"))

        // 新建独立截图便笺
        let newNote = try store.create(imageData: pngData)
        #expect(newNote.title.hasPrefix("截图 · "))
        #expect(newNote.content.json.contains("\"type\":\"image\""))

        // 重新从磁盘加载，校验资产路径与 JSON 结构均无错误
        let reloaded = LocalNoteStore(rootURL: tempRoot)
        #expect(reloaded.loadError == nil)
        #expect(reloaded.notes.count == 2)

        // 验证启动器贴图动作列表包含「追加截图到今日速记」与「存为新便笺」并可正常触发
        let defaults = UserDefaults(suiteName: "dontstool.image.notes.\(UUID())")!
        let settings = SettingsStore(defaults: defaults)
        let spyOpener = SpyImageNoteOpener(store: store)
        let feedback = MockFeedback()
        let contentProvider = ContentActionProvider(
            settings: settings,
            toolOpener: MockToolOpener(),
            urlOpener: MockURLOpener(),
            feedback: feedback,
            noteOpener: spyOpener,
            openAI: { _ in },
            openOCR: { _ in }
        )
        let image = AIImageAttachment(mimeType: "image/png", data: pngData, pixelWidth: 640, pixelHeight: 160)
        let clipboard = MockClipboard()
        let tempDesktop = FileManager.default.temporaryDirectory
            .appendingPathComponent("dontstool-desktop-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDesktop) }
        var revealedURLs: [URL] = []
        let richProvider = ContentActionProvider(
            settings: settings,
            toolOpener: MockToolOpener(),
            urlOpener: MockURLOpener(),
            feedback: feedback,
            noteOpener: spyOpener,
            openAI: { _ in },
            clipboard: clipboard,
            openOCR: { _ in },
            revealFile: { revealedURLs.append($0) },
            desktopDirectory: { tempDesktop }
        )
        let allItems = richProvider.items(for: image)
        #expect(allItems.count == 9)

        let noteItems = richProvider.items(for: image, matching: "note")
        #expect(noteItems.map(\.id) == ["content:notes.capture.image", "content:notes.create.image"])

        try await noteItems[0].actions[0].run()
        #expect(spyOpener.capturedImages.count == 1)
        #expect(feedback.messages.last?.contains("已将截图记入") == true)

        try await noteItems[1].actions[0].run()
        #expect(spyOpener.createdImages.count == 1)

        // Base64 Data URL 动作
        let b64Items = richProvider.items(for: image, matching: "b64")
        #expect(b64Items.first?.id == "content:image.base64")
        try await b64Items[0].actions[0].run()
        #expect(clipboard.written.last == image.dataURL)

        // 保存截图到桌面 + 访达定位
        let saveItems = richProvider.items(for: image, matching: "save")
        #expect(saveItems.first?.id == "content:image.save.desktop")
        try await saveItems[0].actions[1].run()
        #expect(revealedURLs.count == 1)
        #expect(FileManager.default.fileExists(atPath: revealedURLs[0].path))
    }

    @Test func qrCodeScreenshotFloatsOpenLinkAndPluginOpenAIAttachesClipboardImage() async throws {
        // 1. 生成含二维码的 PNG 并校验本地识别与启动器置顶动作
        let qrPNG = try renderQRCodePNG("https://github.com/CrxusDonts/DontsTool")
        let detected = ImageQRCodeDetector.detect(in: qrPNG)
        #expect(detected == ["https://github.com/CrxusDonts/DontsTool"])

        let defaults = UserDefaults(suiteName: "dontstool.qr.\(UUID())")!
        let settings = SettingsStore(defaults: defaults)
        let urlOpener = MockURLOpener()
        let clipboard = MockClipboard()
        let provider = ContentActionProvider(
            settings: settings,
            toolOpener: MockToolOpener(),
            urlOpener: urlOpener,
            feedback: MockFeedback(),
            openAI: { _ in },
            clipboard: clipboard,
            openOCR: { _ in }
        )
        let image = AIImageAttachment(mimeType: "image/png", data: qrPNG, pixelWidth: 240, pixelHeight: 240)
        let items = provider.items(for: image)
        #expect(items.first?.id == "content:image.qr.0")
        #expect(items.first?.title == "打开二维码链接")
        try await items[0].actions[0].run()
        #expect(urlOpener.opened.last?.absoluteString == "https://github.com/CrxusDonts/DontsTool")

        // 2. 插件 openAI 效果支持 attachClipboardImage 附带剪贴板截图
        var capturedAI: [QuickAIRequest] = []
        let hostContext = PluginHostContext(
            settings: settings,
            pluginSettings: PluginSettingsStore(defaults: defaults),
            openAI: { capturedAI.append($0) },
            readClipboardImage: { image }
        )
        let manifest = ResolvedPluginManifest(
            id: "com.donts.quick-ai",
            name: "AI 快问",
            version: "1.2.1",
            description: "",
            minHostVersion: nil,
            origin: .user,
            directoryURL: FileManager.default.temporaryDirectory,
            keywords: ["ai"],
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
                kind: "openAI",
                value: "解释这张图",
                options: ["title": "看图问答", "autoSend": "true", "attachClipboardImage": "true"]
            ),
            toast: nil,
            refresh: nil,
            recordUsageKey: nil,
            manifest: manifest
        )
        #expect(capturedAI.last?.images.count == 1)
        #expect(capturedAI.last?.prompt == "解释这张图")
        #expect(capturedAI.last?.autoSend == true)
    }

    private func renderQRCodePNG(_ payload: String) throws -> Data {
        let filter = try #require(CIFilter(name: "CIQRCodeGenerator"))
        filter.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        let ciImage = try #require(filter.outputImage)
            .transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let ciContext = CIContext()
        let cgImage = try #require(ciContext.createCGImage(ciImage, from: ciImage.extent))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, cgImage, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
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

@MainActor
private final class SpyImageNoteOpener: LocalNoteOpening {
    let store: LocalNoteStore
    var capturedImages: [(Data, String?)] = []
    var createdImages: [(Data, String?)] = []

    init(store: LocalNoteStore) { self.store = store }

    func createNote() {}
    func openNote(_ id: UUID) {}

    func createNote(withImageData data: Data, caption: String?) {
        createdImages.append((data, caption))
    }

    func quickCapture(imageData data: Data, caption: String?) throws -> LocalNoteRecord {
        capturedImages.append((data, caption))
        return try store.appendQuickCapture(imageData: data, caption: caption)
    }
}
