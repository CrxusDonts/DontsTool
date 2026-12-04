import AppKit
import CoreGraphics
import DontsToolCore
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers

@Suite("OCR 启动器贴图与双栏工作台", .serialized)
@MainActor
struct OCRPresentationTests {
    @Test func pastingScreenshotImageAttachesWithoutTextAndRendersPreviews() async throws {
        _ = NSApplication.shared
        let pngData = try makeSampleScreenshotPNG()
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setData(pngData, forType: .png)

        let editor = LauncherFieldEditor()
        editor.isFieldEditor = true
        editor.pasteboardForPaste = { pasteboard }
        var pastedAttachment: AIImageAttachment?
        editor.onPasteImage = { pb in
            pastedAttachment = ClipboardImageReader.readImage(from: pb)
            return pastedAttachment != nil
        }
        editor.paste(nil)

        let image = try #require(pastedAttachment)
        #expect(image.pixelWidth == 960)
        #expect(image.pixelHeight == 540)
        #expect(editor.string.isEmpty)

        // 渲染启动器粘贴截图（折叠态 + Tab 展开大图态）
        let defaultsName = "dontstool.ocr.preview.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: defaultsName)!
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let settings = SettingsStore(defaults: defaults)
        let contentProvider = ContentActionProvider(
            settings: settings,
            toolOpener: StubOCRTools(),
            urlOpener: StubOCRURLs(),
            feedback: StubOCRFeedback(),
            openAI: { _ in },
            openOCR: { _ in }
        )
        let coordinator = SearchCoordinator(registry: ToolRegistry(providers: []), slowDelay: .zero)
        let model = LauncherPanelModel(coordinator: coordinator, hotKeyDisplay: "⌥⌥", contentProvider: contentProvider)
        #expect(model.attachImage(image))
        #expect(model.items.count == 5)

        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("build/launcher-previews")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let field = SearchField()
        field.setContentMode(true)
        try captureView(
            LauncherPanelView(
                model: model,
                searchField: field,
                settings: settings,
                onOpenSettings: {},
                onExecute: { _, _ in },
                onExecuteAction: { _ in },
                onClearQuery: {},
                onClearContent: {},
                onShowActions: {}
            ),
            size: NSSize(width: Metrics.panelSize.width, height: LauncherPanelLayout.preferredHeight(for: model)),
            appearance: .darkAqua,
            to: folder.appendingPathComponent("launcher-image-paste-dark.png")
        )

        model.toggleContentPreview()
        try captureView(
            LauncherPanelView(
                model: model,
                searchField: field,
                settings: settings,
                onOpenSettings: {},
                onExecute: { _, _ in },
                onExecuteAction: { _ in },
                onClearQuery: {},
                onClearContent: {},
                onShowActions: {}
            ),
            size: NSSize(width: Metrics.panelSize.width, height: LauncherPanelLayout.preferredHeight(for: model)),
            appearance: .darkAqua,
            to: folder.appendingPathComponent("launcher-image-paste-expanded-dark.png")
        )

        // 渲染双栏融合顶栏 OCR 识图工作台（深色 & 浅色）
        let ai = StubOCRPreviewAI()
        let clipboard = StubOCRClipboard()
        let session = OCRSession(
            engine: .ai,
            mode: .markdown,
            aiService: ai,
            localOCR: StubOCRPreviewLocal(),
            clipboard: clipboard
        )
        session.applyImage(image, engine: .ai, mode: .markdown, autoRecognize: true)
        await session.waitForCompletion()
        #expect(session.didAutoCopy)
        #expect(clipboard.lastWritten?.contains("DontsTool OCR") == true)

        try captureView(
            OCRWindowView(
                session: session,
                onPasteFromClipboard: {},
                onCaptureRegion: {},
                onDropImageFile: { _ in },
                onOpenQuickAI: {},
                onOpenSettings: {}
            ),
            size: NSSize(width: 900, height: 580),
            appearance: .darkAqua,
            to: folder.appendingPathComponent("ocr-studio-dark.png")
        )
        try captureView(
            OCRWindowView(
                session: session,
                onPasteFromClipboard: {},
                onCaptureRegion: {},
                onDropImageFile: { _ in },
                onOpenQuickAI: {},
                onOpenSettings: {}
            ),
            size: NSSize(width: 900, height: 580),
            appearance: .aqua,
            to: folder.appendingPathComponent("ocr-studio-light.png")
        )
    }

    private func captureView<V: View>(
        _ rootView: V,
        size: NSSize,
        appearance: NSAppearance.Name,
        to destination: URL
    ) throws {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let hosting = NSHostingView(rootView: rootView)
        hosting.sizingOptions = []
        window.contentView = hosting
        window.appearance = NSAppearance(named: appearance)
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        hosting.layoutSubtreeIfNeeded()
        let bitmap = try #require(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: destination)
        window.contentView = nil
    }

    private func makeSampleScreenshotPNG() throws -> Data {
        let width = 960
        let height = 540
        let context = try #require(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 0.11, green: 0.12, blue: 0.14, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        context.setFillColor(CGColor(red: 0.16, green: 0.18, blue: 0.22, alpha: 1))
        context.fill(CGRect(x: 48, y: 60, width: 864, height: 420))

        let font = CTFontCreateWithName("Menlo-Bold" as CFString, 32, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: "DontsTool OCR Studio · 2026",
            attributes: [
                .font: font,
                .foregroundColor: CGColor(red: 0.94, green: 0.96, blue: 0.98, alpha: 1)
            ]
        ))
        context.textPosition = CGPoint(x: 96, y: 260)
        CTLineDraw(line, context)

        let cgImage = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, cgImage, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}

@MainActor private final class StubOCRTools: ToolOpening { func openTool(_ request: ToolOpenRequest) {} }
@MainActor private final class StubOCRURLs: URLOpening { func open(_ url: URL) throws {} }
@MainActor private final class StubOCRFeedback: FeedbackProviding { func show(_ message: String) {} }
@MainActor private final class StubOCRClipboard: ClipboardProviding {
    var lastWritten: String?
    func readString() -> String? { lastWritten }
    func writeString(_ string: String) { lastWritten = string }
}
@MainActor private final class StubOCRPreviewLocal: LocalOCRServicing {
    func recognizeText(from imageData: Data) async throws -> String { "DontsTool OCR Studio · 2026" }
}
@MainActor private final class StubOCRPreviewAI: AIChatServicing {
    var isConfigured: Bool { true }
    var activeModelDisplay: String { "gemini-2.5-flash" }
    var activeFormat: AIAPIFormat { .gemini }
    var activeProfileName: String? { "Gemini Vision" }
    func complete(messages: [AIChatMessage], systemPrompt: String?) async throws -> String { "" }
    func stream(messages: [AIChatMessage], systemPrompt: String?) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            continuation.yield("""
            ### DontsTool OCR 基准

            | 引擎 | 耗时 | 适用场景 |
            | --- | --- | --- |
            | AI 视觉 | 1.8s | 表格、LaTeX 公式、代码块、翻译 |
            | 本地 Vision | 0.15s | 离线秒出、隐私截图 |

            ```swift
            let text = try await ocr.recognize(image)
            ```
            """)
            continuation.finish()
        }
    }
}
