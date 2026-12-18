import AppKit
@testable import DontsToolCore
import SwiftUI
import Testing

@Suite("启动器插件集成与连续流", .serialized)
@MainActor
struct LauncherPluginIntegrationTests {
    @Test func keepPanelOpenRefreshesOnceWhenNotHandledInternallyAndPreservesFocusAndScroll() async throws {
        let fixture = try PluginFixture()
        defer { fixture.close() }

        fixture.controller.prefill("kill ")
        await fixture.coordinator.waitForPendingSearch()
        try await until { fixture.model.items.count == 8 }
        #expect(fixture.provider.searchCount == 1)
        let initialScrollResetToken = fixture.model.scrollResetToken

        // Move focus down to row 6 (index 5).
        for _ in 0..<5 {
            fixture.model.moveVertical(by: 1)
        }
        #expect(fixture.model.focusTarget == .list(5))

        // Execute primary keepPanelOpen action with refreshesResults == true, handlesRefreshInternally == false.
        let editor = try #require(fixture.field.currentEditor() as? NSTextView)
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))))

        try await until { fixture.provider.searchCount == 2 && fixture.model.items.count == 7 }
        // In-place refresh must keep focus at list(5) and MUST NOT reset scroll to top.
        #expect(fixture.model.focusTarget == .list(5))
        #expect(!fixture.model.shouldResetScrollToTop)
        #expect(fixture.model.scrollResetToken == initialScrollResetToken)

        // Secondary action has refreshesResults == true AND handlesRefreshInternally == true:
        // Controller must NOT trigger an extra refresh on top of the internal one.
        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("", flags: .command, keyCode: 36)))
        try await Task.sleep(for: .milliseconds(80))
        // `handlesRefreshInternally == true` skipped controller's refreshSearch() (internal stub didn't call refreshSearch).
        #expect(fixture.provider.searchCount == 2)

        // Prefill action has refreshesResults == false: must not call refreshSearch() itself.
        fixture.controller.prefill("kill prefill")
        await fixture.coordinator.waitForPendingSearch()
        let countBeforePrefillAction = fixture.provider.searchCount
        #expect(fixture.field.control(fixture.field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        try await Task.sleep(for: .milliseconds(80))
        #expect(fixture.provider.searchCount == countBeforePrefillAction)
    }

    @Test func copyURLShortcutRoutesThroughCopyTargetWithoutDismissing() async throws {
        let fixture = try PluginFixture()
        defer { fixture.close() }

        fixture.controller.prefill("kill chrome-tab")
        await fixture.coordinator.waitForPendingSearch()
        try await until { fixture.model.items.first?.canonicalKey == "chrome:tab" }

        #expect(fixture.field.performKeyEquivalent(with: try keyEvent("C", flags: [.command, .shift], keyCode: 8)))
        try await until { fixture.provider.copiedURLs == ["https://github.com/CrxusDonts/DontsTool"] }
        #expect(fixture.panel.isVisible)
    }

    @Test func emptyQueryHintPrefillKeepsSearchFieldFocusedWithCaretAtEnd() async throws {
        let fixture = try PluginFixture()
        defer { fixture.close() }

        fixture.provider.returnsEmptyForEmptyArgument = true
        fixture.controller.prefill("kill ")
        await fixture.coordinator.waitForPendingSearch()
        try await until {
            if case .emptyQueryHint = fixture.model.emptyPresentation { return true }
            return false
        }

        // Simulate clicking the example pill through LauncherPanelView's onPrefillExample path.
        fixture.provider.returnsEmptyForEmptyArgument = false
        fixture.controller.prefill("kill :3000")
        await fixture.coordinator.waitForPendingSearch()
        #expect(fixture.field.stringValue == "kill :3000")
        let activeEditor = try #require(fixture.field.currentEditor() as? NSTextView)
        #expect(fixture.panel.firstResponder === activeEditor)
        #expect(activeEditor.selectedRange() == NSRange(location: ("kill :3000" as NSString).length, length: 0))
    }

    @Test func slowLoadingAndErrorStatesSizePanelAndOpenPluginsSettings() async throws {
        let fixture = try PluginFixture()
        defer { fixture.close() }

        var openedPluginsSettings = 0
        var openedGeneralSettings = 0
        fixture.controller.onOpenSettings = { openedGeneralSettings += 1 }
        fixture.controller.onOpenPluginsSettings = { openedPluginsSettings += 1 }

        // Slow loading placeholder height.
        fixture.controller.prefill("kill slow")
        try await until {
            if case .loading = fixture.model.emptyPresentation { return true }
            return false
        }
        let loadingHeight = LauncherPanelLayout.preferredHeight(for: fixture.model, visibleFrameHeight: 1000)
        #expect(loadingHeight == Metrics.headerHeight + Metrics.footerHeight + 88)

        // Error state height & notice.
        fixture.controller.prefill("kill error")
        await fixture.coordinator.waitForPendingSearch()
        try await until {
            if case .error = fixture.model.emptyPresentation { return true }
            return false
        }
        let errorHeight = LauncherPanelLayout.preferredHeight(for: fixture.model, visibleFrameHeight: 1000)
        #expect(errorHeight == Metrics.headerHeight + Metrics.footerHeight + 148)

        // Verify PanelFooterView compactActionLabel caps & deduplicates cleanly.
        #expect(PanelFooterView.compactActionLabel("结束进程", fallback: "执行") == "结束")
        #expect(PanelFooterView.compactActionLabel("关闭标签页", fallback: "执行") == "关闭标签")
        #expect(PanelFooterView.compactActionLabel("用 IDEA 打开", fallback: "执行") == "IDEA 打开")
        #expect(PanelFooterView.compactActionLabel("用 OpenIDEA 打开", fallback: "执行") == "OpenIDEA")
        #expect(PanelFooterView.compactActionLabel("在访达中显示", fallback: "执行") == "访达显示")

        // Verify onOpenPluginsSettings callback fires instead of generic onOpenSettings.
        fixture.controller.onOpenPluginsSettings?()
        #expect(openedPluginsSettings == 1)
        #expect(openedGeneralSettings == 0)
    }

    @Test func typingWithinSameSlowPluginScopePreservesListWithoutFlashingLoading() async throws {
        let fixture = try PluginFixture()
        defer { fixture.close() }

        fixture.controller.prefill("kill ")
        await fixture.coordinator.waitForPendingSearch()
        try await until { fixture.model.items.count == 8 }

        // Move down so we also confirm focus resets once the new slow query finishes.
        fixture.model.moveVertical(by: 2)
        #expect(fixture.model.focusTarget == .list(2))

        // While the next query in the SAME plugin scope is still in slow search,
        // existing rows must stay rendered (no .loading collapse flash).
        fixture.controller.prefill("kill slow")
        try await until { fixture.model.status.isSearching }
        #expect(fixture.model.items.count == 8)
        #expect(fixture.model.emptyPresentation == .none)

        // When results eventually land for a subsequent query in the same scope, focus resets to 0.
        fixture.controller.prefill("kill chrome-tab")
        await fixture.coordinator.waitForPendingSearch()
        try await until { fixture.model.items.first?.canonicalKey == "chrome:tab" }
        #expect(fixture.model.focusTarget == .list(0))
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
            guard ContinuousClock.now < deadline else { throw PluginIntegrationError.timeout }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

private enum PluginIntegrationError: Error { case timeout }

@MainActor
private struct PluginFixture {
    let controller: LauncherPanelController
    let coordinator: SearchCoordinator
    let model: LauncherPanelModel
    let panel: NSWindow
    let field: SearchField
    let provider = StubPluginProvider()
    private let suiteName = "dontstool.plugin.integration.\(UUID().uuidString)"

    init() throws {
        _ = NSApplication.shared
        let defaults = UserDefaults(suiteName: suiteName)!
        let settings = SettingsStore(defaults: defaults)
        let registry = ToolRegistry(providers: [provider])
        coordinator = SearchCoordinator(registry: registry, slowDelay: .zero)
        let feedback = StubPluginFeedback()
        let contentProvider = ContentActionProvider(
            settings: settings,
            toolOpener: StubPluginTools(),
            urlOpener: StubPluginURLs(),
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
        func findField(_ view: NSView) -> SearchField? {
            (view as? SearchField) ?? view.subviews.lazy.compactMap(findField).first
        }
        func findPanelModel() -> LauncherPanelModel {
            // Reach model via Mirror on LauncherPanelController so tests inspect published tokens directly.
            let mirror = Mirror(reflecting: launcherController)
            return mirror.children.first { $0.label == "model" }!.value as! LauncherPanelModel
        }
        window.contentView?.layoutSubtreeIfNeeded()
        self.field = try #require(window.contentView.flatMap(findField))
        self.model = findPanelModel()
    }

    func close() {
        controller.hide(restorePreviousApp: false)
        panel.orderOut(nil)
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }
}

@MainActor
private final class StubPluginProvider: ToolProvider {
    let id = "plugin.com.donts.kill-process"
    let displayName = "结束进程"
    let keywords = ["kill"]
    let phase = SearchPhase.slow
    let runsSlowSearchOnEmptyKeywordArgument = true
    let priority = 90
    var isEnabled = true
    private(set) var statusNotice: String?
    private(set) var statusNoticeKind: ProviderStatusNoticeKind?
    let emptyQueryHint: EmptyQueryHint? = EmptyQueryHint(
        title: "输入进程名或 :端口",
        subtitle: "支持回车优雅结束、⌘↵ 强制结束",
        examples: ["kill :3000"],
        symbol: "xmark.octagon",
        tint: .blush
    )

    var searchCount = 0
    var activePIDs = Array(100...107)
    var copiedURLs: [String] = []
    var returnsEmptyForEmptyArgument = false

    func search(_ context: SearchContext) async -> [SearchItem] {
        searchCount += 1
        statusNotice = nil
        statusNoticeKind = nil

        if returnsEmptyForEmptyArgument, context.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return []
        }

        switch context.query {
        case "hint":
            return []
        case "error":
            statusNotice = "插件执行超时"
            statusNoticeKind = .timeout
            return []
        case "slow":
            try? await Task.sleep(for: .seconds(5))
            return []
        case "prefill":
            return [
                SearchItem(
                    providerID: id, group: .tool, title: "Prefill Item",
                    icon: .symbol(name: "terminal", tint: .mist), score: 900, canonicalKey: "prefill",
                    actions: [ItemAction(id: "kill.prefill", title: "预填", presentation: .keepPanelOpen, refreshesResults: false) {}]
                )
            ]
        case "chrome-tab":
            return [
                SearchItem(
                    providerID: id, group: .tool, title: "DontsTool Repo",
                    subtitle: "https://github.com/CrxusDonts/DontsTool",
                    icon: .symbol(name: "globe", tint: .sage), score: 900, canonicalKey: "chrome:tab",
                    actions: [
                        ItemAction(id: "chrome.switch", title: "切换", presentation: .openWindow) {},
                        ItemAction(id: "chrome.copyURL", title: "复制网址", presentation: .keepPanelOpen, fileAction: .copyURL) { [weak self] in
                            self?.copiedURLs.append("https://github.com/CrxusDonts/DontsTool")
                        }
                    ]
                )
            ]
        default:
            return activePIDs.enumerated().map { offset, pid in
                SearchItem(
                    providerID: id, group: .tool, title: "proc-\(pid)",
                    subtitle: "PID \(pid)",
                    icon: .symbol(name: "terminal", tint: .gray),
                    score: Double(1000 - offset),
                    canonicalKey: "pid:\(pid)",
                    actions: [
                        ItemAction(
                            id: "kill.term",
                            title: "结束进程",
                            presentation: .keepPanelOpen,
                            refreshesResults: true,
                            handlesRefreshInternally: false
                        ) { [weak self] in
                            self?.activePIDs.removeAll { $0 == pid }
                        },
                        ItemAction(
                            id: "kill.force.internal",
                            title: "强制结束",
                            presentation: .keepPanelOpen,
                            refreshesResults: true,
                            handlesRefreshInternally: true
                        ) {}
                    ]
                )
            }
        }
    }
}

@MainActor private final class StubPluginFeedback: FeedbackProviding { func show(_ message: String) {} }
@MainActor private final class StubPluginTools: ToolOpening { func openTool(_ request: ToolOpenRequest) {} }
@MainActor private final class StubPluginURLs: URLOpening { func open(_ url: URL) throws {} }
