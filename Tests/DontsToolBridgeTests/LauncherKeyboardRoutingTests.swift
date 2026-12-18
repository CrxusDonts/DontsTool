import AppKit
@testable import DontsToolCore
import Testing

@Suite("启动器全键盘路由", .serialized)
@MainActor
struct LauncherKeyboardRoutingTests {
    @Test func horizontalArrowsMovePinnedAppsOnlyWhenQueryEmptyAndFocusedOnPinned() async throws {
        let fixture = try RoutingFixture()
        defer { fixture.close() }
        await fixture.waitForDefaultList()

        let editor = try #require(fixture.field.currentEditor() as? NSTextView)
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.moveRight(_:))))
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.moveRight(_:))))
        #expect(fixture.controller.debugExecutedActions.isEmpty)

        // Pressing Enter on pinned(2) executes the 3rd pinned app, not list(0).
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        try await until { fixture.controller.debugExecutedActions == ["pinned:2"] }

        // Move down into list(0), then right arrow must NOT be intercepted.
        fixture.controller.show()
        await fixture.waitForDefaultList()
        let activeEditor = try #require(fixture.field.currentEditor() as? NSTextView)
        #expect(fixture.field.control(fixture.field, textView: activeEditor, doCommandBy: #selector(NSResponder.moveDown(_:))))
        #expect(!fixture.field.control(fixture.field, textView: activeEditor, doCommandBy: #selector(NSResponder.moveRight(_:))))
        #expect(!fixture.field.control(fixture.field, textView: activeEditor, doCommandBy: #selector(NSResponder.moveLeft(_:))))

        // With non-empty query text, arrows return false so NSTextView moves the text caret.
        fixture.controller.prefill("app")
        await fixture.coordinator.waitForPendingSearch()
        #expect(!fixture.field.control(fixture.field, textView: activeEditor, doCommandBy: #selector(NSResponder.moveLeft(_:))))
        #expect(!fixture.field.control(fixture.field, textView: activeEditor, doCommandBy: #selector(NSResponder.moveRight(_:))))
    }

    @Test func controlNPAndCommandArrowJumpBetweenSectionsAndExecuteCommandNumbers() async throws {
        let fixture = try RoutingFixture()
        defer { fixture.close() }
        await fixture.waitForDefaultList()

        // ⌃N moves down from pinned(0) -> list(0), ⌃P moves back up.
        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("n", flags: .control, keyCode: 45)))
        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("n", flags: .control, keyCode: 45)))
        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("p", flags: .control, keyCode: 35)))

        let editor = try #require(fixture.field.currentEditor() as? NSTextView)
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        try await until { fixture.controller.debugExecutedActions == ["tool:0"] }

        // Reopen and use ⌘↓ twice to jump from pinned -> tools -> shortcuts.
        fixture.controller.show()
        await fixture.waitForDefaultList()
        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("", flags: .command, keyCode: 125)))
        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("", flags: .command, keyCode: 125)))
        let editor2 = try #require(fixture.field.currentEditor() as? NSTextView)
        #expect(fixture.field.control(fixture.field, textView: editor2, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        try await until { fixture.controller.debugExecutedActions.last == "shortcut:0" }

        // ⌘1–9 directly execute list items; out-of-range returns false.
        fixture.controller.show()
        await fixture.waitForDefaultList()
        #expect(!fixture.field.performKeyEquivalent(with: try keyEvent("9", flags: .command, keyCode: 25)))
        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("2", flags: .command, keyCode: 19)))
        try await until { fixture.controller.debugExecutedActions.last == "tool:1" }
    }

    @Test func commandNumberExecutesInsideActionDrawer() async throws {
        let fixture = try RoutingFixture()
        defer { fixture.close() }
        await fixture.waitForDefaultList()

        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("k", flags: .command, keyCode: 40)))
        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("2", flags: .command, keyCode: 19)))
        try await until { fixture.controller.debugExecutedActions == ["pinned:0:secondary"] }
    }

    @Test func tabPrefillsKeywordAndBackspaceExitsEmptyScopeOnlyAtEnd() async throws {
        let fixture = try RoutingFixture()
        defer { fixture.close() }
        await fixture.waitForDefaultList()

        let editor = try #require(fixture.field.currentEditor() as? NSTextView)
        // Move to list(0) which has keyword "demo".
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.moveDown(_:))))
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.insertTab(_:))))
        await fixture.coordinator.waitForPendingSearch()
        #expect(fixture.field.stringValue == "demo ")

        // Caret in the middle must not exit keyword scope.
        editor.selectedRange = NSRange(location: 2, length: 0)
        #expect(!fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.deleteBackward(_:))))
        #expect(fixture.field.stringValue == "demo ")

        // Selection must not exit keyword scope.
        editor.selectedRange = NSRange(location: 4, length: 1)
        #expect(!fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.deleteBackward(_:))))
        #expect(fixture.field.stringValue == "demo ")

        // Marked text must not exit keyword scope.
        editor.selectedRange = NSRange(location: 5, length: 0)
        editor.setMarkedText("a", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 5, length: 0))
        #expect(!fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.deleteBackward(_:))))
        editor.unmarkText()

        // Non-empty argument must not exit keyword scope.
        fixture.controller.prefill("demo arg")
        await fixture.coordinator.waitForPendingSearch()
        editor.selectedRange = NSRange(location: 8, length: 0)
        #expect(!fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.deleteBackward(_:))))

        // Empty argument at end exits scope in one Backspace.
        fixture.controller.prefill("demo ")
        await fixture.coordinator.waitForPendingSearch()
        editor.selectedRange = NSRange(location: 5, length: 0)
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.deleteBackward(_:))))
        await fixture.coordinator.waitForPendingSearch()
        #expect(fixture.field.stringValue.isEmpty)
    }

    @Test func escapeLayersSixStepsAndCommandEscapePopsToRoot() async throws {
        let fixture = try RoutingFixture()
        defer { fixture.close() }
        await fixture.waitForDefaultList()

        let editor = try #require(fixture.field.currentEditor() as? NSTextView)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("{\"hello\":\"world\"}", forType: .string)
        let fieldEditor = try #require(editor as? LauncherFieldEditor)
        fieldEditor.pasteboardForPaste = { pasteboard }
        #expect(fieldEditor.handlePasteShortcutIfNeeded())

        // Expand preview with Tab, filter attachment actions, and open ⌘K drawer.
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.insertTab(_:))))
        fixture.controller.prefill("json")
        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("k", flags: .command, keyCode: 40)))

        // 1. Esc closes drawer.
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        #expect(fixture.field.stringValue == "json")
        #expect(fixture.panel.isVisible)

        // 2. Esc clears attachment filter query.
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        #expect(fixture.field.stringValue.isEmpty)
        #expect(fixture.panel.isVisible)

        // 3. Esc collapses preview.
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        #expect(fixture.panel.isVisible)

        // 4. Esc clears attachment back to Home.
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        await fixture.waitForDefaultList()
        #expect(fixture.panel.isVisible)

        // 5. In search query state, Esc clears query back to Home without dismissing panel.
        fixture.controller.prefill("tool")
        await fixture.coordinator.waitForPendingSearch()
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        await fixture.waitForDefaultList()
        #expect(fixture.field.stringValue.isEmpty)
        #expect(fixture.panel.isVisible)

        // 6. Esc in Home empty state dismisses panel.
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        try await until { !fixture.panel.isVisible }

        // ⌘⎋ pops directly from nested attachment + filter + drawer to Home without closing.
        fixture.controller.show()
        await fixture.waitForDefaultList()
        let activeEditor = try #require(fixture.field.currentEditor() as? NSTextView)
        #expect((activeEditor as? LauncherFieldEditor)?.handlePasteShortcutIfNeeded() == true)
        fixture.controller.prefill("json")
        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("k", flags: .command, keyCode: 40)))
        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("", flags: .command, keyCode: 53)))
        await fixture.waitForDefaultList()
        #expect(fixture.field.stringValue.isEmpty)
        #expect(fixture.panel.isVisible)
    }

    @Test func composingIgnoresShortcutsAndKeepsCurrentHeightLocked() async throws {
        let fixture = try RoutingFixture()
        defer { fixture.close() }
        await fixture.waitForDefaultList()
        try await until { fixture.panel.alphaValue == 1 }

        let initialHeight = fixture.panel.frame.height
        let initialMaxY = fixture.panel.frame.maxY
        let editor = try #require(fixture.field.currentEditor() as? NSTextView)
        editor.setMarkedText("zhong", selectedRange: NSRange(location: 5, length: 0), replacementRange: NSRange(location: 0, length: 0))

        #expect(!fixture.field.performKeyEquivalent(with: try keyEvent("1", flags: .command, keyCode: 18)))
        #expect(!fixture.field.performKeyEquivalent(with: try keyEvent("n", flags: .control, keyCode: 45)))
        #expect(!fixture.field.performKeyEquivalent(with: try keyEvent("", flags: .command, keyCode: 125)))
        #expect(!fixture.field.performKeyEquivalent(with: try keyEvent("", flags: .command, keyCode: 53)))
        #expect(!fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.insertTab(_:))))
        #expect(!fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.moveLeft(_:))))

        try await Task.sleep(for: .milliseconds(50))
        #expect(fixture.panel.frame.height == initialHeight)
        #expect(fixture.panel.frame.maxY == initialMaxY)
        #expect(fixture.controller.debugExecutedActions.isEmpty)
        editor.unmarkText()
    }

    private func keyEvent(_ chars: String, flags: NSEvent.ModifierFlags, keyCode: UInt16) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: flags,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0,
            context: nil,
            characters: chars,
            charactersIgnoringModifiers: chars,
            isARepeat: false,
            keyCode: keyCode
        ))
    }

    private func until(_ condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !condition() {
            guard ContinuousClock.now < deadline else { throw RoutingError.timeout }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

private enum RoutingError: Error { case timeout }

@MainActor
private extension LauncherPanelController {
    var debugExecutedActions: [String] { RoutingProvider.executedActions }
}

@MainActor
private struct RoutingFixture {
    let controller: LauncherPanelController
    let coordinator: SearchCoordinator
    let panel: NSWindow
    let field: SearchField
    let provider = RoutingProvider()
    private let suiteName = "dontstool.routing.\(UUID().uuidString)"

    init() throws {
        _ = NSApplication.shared
        RoutingProvider.executedActions = []
        let defaults = UserDefaults(suiteName: suiteName)!
        let settings = SettingsStore(defaults: defaults)
        let registry = ToolRegistry(providers: [provider])
        coordinator = SearchCoordinator(registry: registry, slowDelay: .zero)
        let feedback = RoutingFeedback()
        let contentProvider = ContentActionProvider(
            settings: settings,
            toolOpener: RoutingTools(),
            urlOpener: RoutingURLs(),
            feedback: feedback
        )
        let launcherController = LauncherPanelController(
            registry: registry,
            coordinator: coordinator,
            toast: feedback,
            hotKeyDisplay: "⌥Space",
            settings: settings,
            contentProvider: contentProvider
        )
        self.controller = launcherController
        launcherController.show()
        let window = try #require(NSApp.windows.first { $0.delegate === launcherController })
        self.panel = window
        func find(_ view: NSView) -> SearchField? {
            (view as? SearchField) ?? view.subviews.lazy.compactMap(find).first
        }
        window.contentView?.layoutSubtreeIfNeeded()
        field = try #require(window.contentView.flatMap(find))
    }

    func waitForDefaultList() async {
        await coordinator.waitForPendingSearch()
        try? await Task.sleep(for: .milliseconds(30))
    }

    func close() {
        controller.hide(restorePreviousApp: false)
        panel.orderOut(nil)
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }
}

@MainActor
private final class RoutingProvider: ToolProvider {
    static var executedActions: [String] = []
    let id = "routing-test"
    let displayName = "RoutingTest"
    let keywords = ["demo"]
    let priority = 1
    var isEnabled = true

    func search(_ context: SearchContext) async -> [SearchItem] {
        switch context.mode {
        case .keyword(_, "demo", let arg):
            return [
                SearchItem(
                    providerID: id,
                    group: .tool,
                    title: "Demo Scope \(arg)",
                    subtitle: "Keyword scope active",
                    icon: .symbol(name: "terminal", tint: .sage),
                    score: 900,
                    canonicalKey: "demo-scope",
                    actions: [ItemAction(id: "demo.run", title: "执行") { Self.executedActions.append("demo:\(arg)") }]
                )
            ]
        case .global where context.query.isEmpty:
            let pinned = (0..<3).map { idx in
                SearchItem(
                    providerID: id,
                    group: .app,
                    title: "App \(idx)",
                    subtitle: "/Applications/App\(idx).app",
                    icon: .application(path: "/Applications/Safari.app"),
                    score: Double(1000 - idx),
                    canonicalKey: "app:\(idx)",
                    actions: [
                        ItemAction(id: "app.open", title: "打开") { Self.executedActions.append("pinned:\(idx)") },
                        ItemAction(id: "app.secondary", title: "固定") { Self.executedActions.append("pinned:\(idx):secondary") }
                    ],
                    isPinned: idx == 0
                )
            }
            let tools = (0..<2).map { idx in
                SearchItem(
                    providerID: id,
                    group: .tool,
                    title: "Tool \(idx)",
                    subtitle: "Tool subtitle \(idx)",
                    icon: .symbol(name: "wrench", tint: .oat),
                    score: Double(800 - idx),
                    canonicalKey: "tool:\(idx)",
                    actions: [ItemAction(id: "tool.open", title: "打开") { Self.executedActions.append("tool:\(idx)") }],
                    keyword: idx == 0 ? "demo" : "t\(idx)"
                )
            }
            let shortcuts = [
                SearchItem(
                    providerID: id,
                    group: .shortcut,
                    title: "Shortcut 0",
                    subtitle: "Shortcut subtitle",
                    icon: .symbol(name: "link", tint: .mist),
                    score: 700,
                    canonicalKey: "shortcut:0",
                    actions: [ItemAction(id: "shortcut.open", title: "进入") { Self.executedActions.append("shortcut:0") }],
                    keyword: "sc"
                )
            ]
            return pinned + tools + shortcuts
        default:
            return [
                SearchItem(
                    providerID: id,
                    group: .tool,
                    title: "Result for \(context.query)",
                    subtitle: "Query match",
                    icon: .symbol(name: "magnifyingglass", tint: .mist),
                    score: 500,
                    canonicalKey: "query:\(context.query)",
                    actions: [ItemAction(id: "query.open", title: "打开") { Self.executedActions.append("query:\(context.query)") }]
                )
            ]
        }
    }
}

@MainActor private final class RoutingFeedback: FeedbackProviding { func show(_ message: String) {} }
@MainActor private final class RoutingTools: ToolOpening { func openTool(_ request: ToolOpenRequest) {} }
@MainActor private final class RoutingURLs: URLOpening { func open(_ url: URL) throws {} }
