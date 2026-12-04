import AppKit
import DontsToolCore
import SwiftUI
import Testing

@Suite("工具工作台融合顶栏与渲染", .serialized)
@MainActor
struct ToolStudioPresentationTests {
    @Test func toolWindowsUseUnifiedTrafficLightChromeAndTailoredSizes() throws {
        _ = NSApplication.shared
        let suiteName = "dontstool.toolstudio.chrome.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = SettingsStore(defaults: defaults)
        let usage = UsageStore(defaults: defaults)
        let manager = ToolWindowManager(settings: settings, translator: StubStudioTranslator(), usage: usage)
        defer { manager.shutdown() }

        manager.openTool(ToolOpenRequest(kind: .timestamp, input: "1733327968000"))
        manager.openTool(ToolOpenRequest(kind: .json, input: #"{"app":"DontsTool","unified":true}"#))
        manager.openTool(ToolOpenRequest(kind: .base64, input: #"{"tool":"DontsTool"}"#))
        manager.openTool(ToolOpenRequest(kind: .hash, input: "hello world"))

        let windows = NSApp.windows.filter { $0 is EscDismissibleWindow && $0.isVisible }
        defer { windows.forEach { $0.orderOut(nil); $0.close() } }

        #expect(windows.count >= 4)
        for window in windows {
            #expect(window.styleMask.contains(.fullSizeContentView))
            #expect(window.titleVisibility == .hidden)
            #expect(window.titlebarAppearsTransparent)
        }

        let timestampWindow = try #require(windows.first { $0.title.contains("时间戳") })
        #expect(timestampWindow.contentRect(forFrameRect: timestampWindow.frame).size.width == 760)
        #expect(timestampWindow.contentRect(forFrameRect: timestampWindow.frame).size.height == 560)
    }

    @Test func rendersRedesignedToolsAndQuickAIHistoryPreviews() async throws {
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("build/launcher-previews")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let store = ToolDocumentStore(translator: StubStudioTranslator())

        // 1) Timestamp Studio (Dark & Light)
        let tsDoc = store.create(ToolOpenRequest(kind: .timestamp, input: "1733327968000"))
        let tsEditor = ToolDraftEditor(document: tsDoc)
        try capture(
            ToolWorkspaceView(document: tsDoc, documents: store, draftEditor: tsEditor, onOpenSettings: {}),
            size: NSSize(width: 760, height: 560),
            appearance: .darkAqua,
            to: folder.appendingPathComponent("tool-timestamp-dark.png")
        )
        try capture(
            ToolWorkspaceView(document: tsDoc, documents: store, draftEditor: tsEditor, onOpenSettings: {}),
            size: NSSize(width: 760, height: 560),
            appearance: .aqua,
            to: folder.appendingPathComponent("tool-timestamp-light.png")
        )

        // 2) JSON Studio with unified traffic-light header
        let jsonDoc = store.create(ToolOpenRequest(
            kind: .json,
            mode: "format",
            input: #"{"app":"DontsTool","version":"0.4.8","window":{"titleBar":"unified","escToClose":true}}"#
        ))
        let jsonEditor = ToolDraftEditor(document: jsonDoc)
        try capture(
            ToolWorkspaceView(document: jsonDoc, documents: store, draftEditor: jsonEditor, onOpenSettings: {}),
            size: NSSize(width: 1040, height: 640),
            appearance: .darkAqua,
            to: folder.appendingPathComponent("tool-json-unified-dark.png")
        )

        // 3) Base64 Live Dual-Pane Studio
        let b64Doc = store.create(ToolOpenRequest(kind: .base64, input: #"{"tool":"DontsTool","mode":"base64"}"#))
        let b64Editor = ToolDraftEditor(document: b64Doc)
        try capture(
            ToolWorkspaceView(document: b64Doc, documents: store, draftEditor: b64Editor, onOpenSettings: {}),
            size: NSSize(width: 880, height: 520),
            appearance: .darkAqua,
            to: folder.appendingPathComponent("tool-base64-dark.png")
        )

        // 4) Hash Multi-Digest Studio
        let hashDoc = store.create(ToolOpenRequest(kind: .hash, input: "DontsTool Native Studio"))
        let hashEditor = ToolDraftEditor(document: hashDoc)
        try capture(
            ToolWorkspaceView(document: hashDoc, documents: store, draftEditor: hashEditor, onOpenSettings: {}),
            size: NSSize(width: 780, height: 540),
            appearance: .darkAqua,
            to: folder.appendingPathComponent("tool-hash-dark.png")
        )

        // 5) Quick AI with History Sidebar
        let history = QuickAIHistoryStore(storageURL: nil)
        let savedA = QuickAIConversationRecord(
            title: "Swift 6 并发模型",
            messages: [
                QuickAIMessage(role: .user, content: "如何在自定义 Actor 中安全回到主线程更新 UI？"),
                QuickAIMessage(role: .assistant, content: "使用 `@MainActor` 标注 UI 状态，并在跨隔离域传递值类型 `Sendable` 快照。")
            ],
            updatedAt: Date()
        )
        let savedB = QuickAIConversationRecord(
            title: "SQL 联合索引最左前缀",
            messages: [
                QuickAIMessage(role: .user, content: "为什么范围查询会让后面的索引列失效？"),
                QuickAIMessage(role: .assistant, content: "B+ 树按最左列有序排列，范围条件后无法保证后续列局部有序。")
            ],
            updatedAt: Date().addingTimeInterval(-86_400)
        )
        history.save(savedB)
        history.save(savedA)
        let aiSession = QuickAISession(title: savedA.title, service: StubPreviewAIService())
        aiSession.loadConversation(savedA)
        let windowState = QuickAIWindowState(isSidebarVisible: true)
        try capture(
            QuickAIWindowView(
                session: aiSession,
                history: history,
                windowState: windowState,
                onOpenSettings: {},
                onNewWindow: {},
                onToggleSidebar: {},
                onCloseWindow: {}
            ),
            size: NSSize(width: 880, height: 600),
            appearance: .darkAqua,
            to: folder.appendingPathComponent("quick-ai-history-dark.png")
        )
    }

    private func capture<V: View>(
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
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        hosting.layoutSubtreeIfNeeded()
        let bitmap = try #require(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: destination)
        window.contentView = nil
    }
}

@MainActor
private final class StubStudioTranslator: TranslationServicing {
    var isConfigured: Bool { true }
    func translate(_ text: String, target: String) async throws -> String { text }
}

@MainActor
private final class StubPreviewAIService: AIChatServicing {
    var isConfigured: Bool { true }
    var activeModelDisplay: String { "Claude Sonnet · claude-sonnet-4" }
    var activeFormat: AIAPIFormat { .openAIResponses }
    var activeProfileName: String? { "Claude Sonnet" }
    func complete(messages: [AIChatMessage], systemPrompt: String?) async throws -> String { "" }
    func stream(messages: [AIChatMessage], systemPrompt: String?) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { $0.finish() }
    }
}
