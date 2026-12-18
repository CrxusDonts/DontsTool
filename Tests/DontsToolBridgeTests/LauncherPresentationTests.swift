import AppKit
import DontsToolCore
import SwiftUI
import Testing

@Suite("Native launcher presentation", .serialized)
@MainActor
struct LauncherPresentationTests {
    @Test func everyPasteCommandAttachesContentWithoutInsertingIntoQuery() {
        _ = NSApplication.shared
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let original = " \n{\"private\":true} \n"
        pasteboard.setString(original, forType: .string)
        let editor = LauncherFieldEditor()
        editor.isFieldEditor = true
        editor.pasteboardForPaste = { pasteboard }
        var attached: [String] = []
        editor.onPasteContent = { attached.append($0); return true }
        editor.paste(nil)
        editor.pasteAsPlainText(nil)
        editor.pasteAsRichText(nil)
        #expect(attached == [original, original, original])
        #expect(editor.string.isEmpty)
    }

    @Test func rendersBothAppearancesAttachedContentAndActions() async throws {
        _ = NSApplication.shared
        let defaultsName = "dontstool.launcher.preview.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: defaultsName)!
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let settings = SettingsStore(defaults: defaults)
        let content = ContentActionProvider(settings: settings, toolOpener: PresentationTools(),
            urlOpener: PresentationURLs(), feedback: PresentationFeedback(), clipboard: PresentationClipboard())
        let provider = PresentationProvider()
        let coordinator = SearchCoordinator(registry: ToolRegistry(providers: [provider]), slowDelay: .zero)
        let model = LauncherPanelModel(coordinator: coordinator, hotKeyDisplay: "⌥⌥", contentProvider: content)
        model.submit("")
        try await until { model.pinnedApps.count == 4 && model.items.count == 2 }
        let field = SearchField()
        try capture(model, field: field, settings: settings, name: "launcher-dark", appearance: .darkAqua)
        try capture(model, field: field, settings: settings, name: "launcher-light", appearance: .aqua)
        model.moveVertical(by: 1)
        model.openActionPanel()
        try capture(model, field: field, settings: settings, name: "launcher-actions", appearance: .darkAqua)
        #expect(model.attachContent("{\"name\": \"DontsTool\", \"ready\": true}"))
        field.setContentMode(true)
        try capture(model, field: field, settings: settings, name: "launcher-content", appearance: .darkAqua)
        model.toggleContentPreview()
        try capture(model, field: field, settings: settings, name: "launcher-content-expanded", appearance: .darkAqua)
        #expect(model.attachContent("SGVsbG8sIERvbnRzVG9vbCE="))
        #expect(model.attachedContent?.base64DecodedPreview == "Hello, DontsTool!")
        try capture(model, field: field, settings: settings, name: "launcher-content-base64", appearance: .aqua)
        model.clearContent()
        field.setContentMode(false)
        field.stringValue = "file README"
        model.updateQueryText("file README")
        model.updateQueryRoute(KeywordRoute(providerID: ProviderID.file.rawValue, keyword: "file"))
        model.submit("file-preview")
        try await until { model.items.first?.canonicalKey == "file-preview" }
        try capture(model, field: field, settings: settings, name: "launcher-file-dark", appearance: .darkAqua)
        try capture(model, field: field, settings: settings, name: "launcher-file-light", appearance: .aqua)

        // Render Fog Stack plugin scope states (kill / chrome / hint / error / loading).
        let killProvider = PluginKillPreviewProvider()
        let killCoordinator = SearchCoordinator(registry: ToolRegistry(providers: [killProvider]), slowDelay: .zero)
        let killModel = LauncherPanelModel(coordinator: killCoordinator, hotKeyDisplay: "⌥Space")
        let killField = SearchField()
        killField.stringValue = "kill :3000"
        killModel.updateQueryText("kill :3000")
        killModel.updateQueryRoute(KeywordRoute(providerID: killProvider.id, keyword: "kill"))
        killModel.submit("kill :3000")
        try await until { killModel.items.count == 4 }
        killModel.showToast("已结束 vite（PID 4610）")
        let killHeight = LauncherPanelLayout.preferredHeight(for: killModel, visibleFrameHeight: 1000)
        try capture(killModel, field: killField, settings: settings, name: "launcher-plugin-kill-dark", appearance: .darkAqua, height: killHeight)
        try capture(killModel, field: killField, settings: settings, name: "launcher-plugin-kill-light", appearance: .aqua, height: killHeight)

        let chromeProvider = PluginChromePreviewProvider()
        let chromeCoordinator = SearchCoordinator(registry: ToolRegistry(providers: [chromeProvider]), slowDelay: .zero)
        let chromeModel = LauncherPanelModel(coordinator: chromeCoordinator, hotKeyDisplay: "⌥Space")
        let chromeField = SearchField()
        chromeField.stringValue = "chrome "
        chromeModel.updateQueryText("chrome ")
        chromeModel.updateQueryRoute(KeywordRoute(providerID: chromeProvider.id, keyword: "chrome"))
        chromeModel.submit("chrome ")
        try await until { chromeModel.items.count == 3 }
        let chromeHeight = LauncherPanelLayout.preferredHeight(for: chromeModel, visibleFrameHeight: 1000)
        try capture(chromeModel, field: chromeField, settings: settings, name: "launcher-plugin-chrome-dark", appearance: .darkAqua, height: chromeHeight)
        try capture(chromeModel, field: chromeField, settings: settings, name: "launcher-plugin-chrome-light", appearance: .aqua, height: chromeHeight)

        let hintProvider = PluginEmptyAndErrorPreviewProvider()
        let hintCoordinator = SearchCoordinator(registry: ToolRegistry(providers: [hintProvider]), slowDelay: .zero)
        let hintModel = LauncherPanelModel(coordinator: hintCoordinator, hotKeyDisplay: "⌥Space")
        let hintField = SearchField()
        hintField.stringValue = "file "
        hintModel.updateQueryText("file ")
        hintModel.updateQueryRoute(KeywordRoute(providerID: hintProvider.id, keyword: "file"))
        hintModel.submit("file ")
        try await until {
            if case .emptyQueryHint = hintModel.emptyPresentation { return true }
            return false
        }
        let hintHeight = LauncherPanelLayout.preferredHeight(for: hintModel, visibleFrameHeight: 1000)
        try capture(hintModel, field: hintField, settings: settings, name: "launcher-plugin-hint-dark", appearance: .darkAqua, height: hintHeight)
        try capture(hintModel, field: hintField, settings: settings, name: "launcher-plugin-hint-light", appearance: .aqua, height: hintHeight)

        hintField.stringValue = "file timeout"
        hintModel.updateQueryText("file timeout")
        hintModel.submit("file timeout")
        try await until {
            if case .error = hintModel.emptyPresentation { return true }
            return false
        }
        let errorHeight = LauncherPanelLayout.preferredHeight(for: hintModel, visibleFrameHeight: 1000)
        try capture(hintModel, field: hintField, settings: settings, name: "launcher-plugin-error-dark", appearance: .darkAqua, height: errorHeight)
        try capture(hintModel, field: hintField, settings: settings, name: "launcher-plugin-error-light", appearance: .aqua, height: errorHeight)

        let slowProvider = PluginSlowPreviewProvider()
        let slowCoordinator = SearchCoordinator(registry: ToolRegistry(providers: [slowProvider]), slowDelay: .zero)
        let slowModel = LauncherPanelModel(coordinator: slowCoordinator, hotKeyDisplay: "⌥Space")
        let slowField = SearchField()
        slowField.stringValue = "file report"
        slowModel.updateQueryText("file report")
        slowModel.updateQueryRoute(KeywordRoute(providerID: slowProvider.id, keyword: "file"))
        slowModel.submit("file report")
        try await until {
            if case .loading = slowModel.emptyPresentation { return true }
            return false
        }
        let loadingHeight = LauncherPanelLayout.preferredHeight(for: slowModel, visibleFrameHeight: 1000)
        try capture(slowModel, field: slowField, settings: settings, name: "launcher-plugin-loading-dark", appearance: .darkAqua, height: loadingHeight)
        slowCoordinator.cancel()
    }

    @Test func reopeningCannotRunAnOlderDismissalCompletion() async throws {
        _ = NSApplication.shared
        let panel = NSPanel(contentRect: NSRect(x: 100, y: 100, width: 320, height: 100),
            styleMask: .borderless, backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        let driver = PanelTransitionDriver()
        defer { driver.cancel(); panel.close() }
        let origin = NSPoint(x: 180, y: 180)
        var oldDismissalCompleted = false
        driver.show(panel: panel, at: origin)
        driver.hide(panel: panel) { oldDismissalCompleted = true }
        let completedBeforeReopening = oldDismissalCompleted
        #expect(completedBeforeReopening == Motion.reduceMotion)
        driver.show(panel: panel, at: origin)
        try await until { panel.alphaValue == 1 && panel.frame.origin == origin }
        #expect(panel.isVisible)
        #expect(oldDismissalCompleted == completedBeforeReopening)
    }

    @Test func rendersWebsiteEnvironmentCandidatesInBothAppearances() async throws {
        _ = NSApplication.shared
        let defaultsName = "dontstool.website.preview.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: defaultsName)!
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let store = WebsiteShortcutStore(defaults: defaults)
        try store.importJSON("""
        {"version":2,"groups":[{"keyword":"ops","name":"公司系统","items":[
          {"key":"orders","name":"订单后台","aliases":["订单"],"environments":[
            {"key":"test","name":"测试","url":"https://orders.test.company.example"},
            {"key":"prod","name":"生产","url":"https://orders.company.example"}
          ]}
        ]}]}
        """)
        let provider = WebsiteShortcutProvider(store: store, opener: PresentationURLs(),
            feedback: PresentationFeedback(), prefill: PresentationPrefill())
        let model = LauncherPanelModel(coordinator: SearchCoordinator(registry: ToolRegistry(providers: [provider]), slowDelay: .zero), hotKeyDisplay: "⌥⌥")
        let settings = SettingsStore(defaults: defaults)
        let field = SearchField()
        field.stringValue = "ops 订单"
        model.updateQueryText(field.stringValue)
        model.submit(field.stringValue)
        try await until { model.items.count == 2 }
        #expect(Set(model.items.compactMap { $0.badge?.text }) == ["TEST", "PROD"])
        #expect(Set(model.items.map(\.id)).count == 2)
        try capture(model, field: field, settings: settings, name: "website-environments-dark", appearance: .darkAqua)
        try capture(model, field: field, settings: settings, name: "website-environments-light", appearance: .aqua)
        for (name, appearance) in [("dark", NSAppearance.Name.darkAqua), ("light", .aqua)] {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 520), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            let view = NSHostingView(rootView: ScrollView { WebsiteShortcutsSettingsView(store: store).padding(24) }.background(Theme.panelSolid))
            window.contentView = view
            window.appearance = NSAppearance(named: appearance)
            view.frame = NSRect(x: 0, y: 0, width: 620, height: 520)
            view.layoutSubtreeIfNeeded()
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let png = try #require(bitmap.representation(using: .png, properties: [:]))
            let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("build/launcher-previews")
            try png.write(to: folder.appendingPathComponent("website-settings-\(name).png"))
        }
    }

    @Test func transitionUsesTheWindowsDisplayAndReleasesItsFrameSource() async throws {
        _ = NSApplication.shared
        let panel = NSPanel(contentRect: NSRect(x: 100, y: 100, width: 320, height: 100),
            styleMask: .borderless, backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        let driver = PanelTransitionDriver()
        defer { driver.cancel(); panel.close() }
        panel.animationBehavior = .utilityWindow
        driver.show(panel: panel, at: NSPoint(x: 180, y: 180))
        #expect(panel.animationBehavior == .none)
        if !Motion.reduceMotion {
            #expect(driver.isDisplayLinked)
        }
        try await until { panel.alphaValue == 1 }
        #expect(!driver.isDisplayLinked)
        var completed = false
        driver.hide(panel: panel) { completed = true; panel.orderOut(nil) }
        try await until { completed }
        #expect(!driver.isDisplayLinked)
        #expect(!panel.isVisible)
    }

    @Test func releasingADriverInvalidatesItsSourceWithoutWaitingForAnotherFrame() {
        _ = NSApplication.shared
        let panel = NSPanel(contentRect: NSRect(x: 100, y: 100, width: 320, height: 100),
            styleMask: .borderless, backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        defer { panel.close() }
        var driver: PanelTransitionDriver? = PanelTransitionDriver()
        driver?.show(panel: panel, at: NSPoint(x: 180, y: 180))
        weak let source = driver?.displayLink
        panel.orderOut(nil)
        driver = nil
        #expect(source == nil)
    }

    @Test func adaptivePanelHeightFitsDefaultHomePreservesCompositionAndExpandsForActions() async throws {
        _ = NSApplication.shared
        let defaultsName = "dontstool.launcher.height.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: defaultsName)!
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let settings = SettingsStore(defaults: defaults)
        let provider = HomeHeightPreviewProvider()
        let coordinator = SearchCoordinator(registry: ToolRegistry(providers: [provider]), slowDelay: .zero)
        let model = LauncherPanelModel(coordinator: coordinator, hotKeyDisplay: "⌥⌥")
        let field = SearchField()

        model.submit("")
        try await until { model.pinnedApps.count == 4 && model.items.count == 8 }
        let homeHeight = LauncherPanelLayout.preferredHeight(for: model, visibleFrameHeight: 1000)
        #expect(homeHeight >= Metrics.minPanelHeight)
        #expect(homeHeight <= Metrics.maxPanelHeight)
        #expect(homeHeight > 420)
        #expect(LauncherPanelLayout.preferredHeight(for: model, visibleFrameHeight: 700) == 476)

        try capture(model, field: field, settings: settings, name: "launcher-home-compact-light", appearance: .aqua, height: homeHeight)
        try capture(model, field: field, settings: settings, name: "launcher-home-compact-dark", appearance: .darkAqua, height: homeHeight)

        // Composing Chinese IME keeps current height and preserves items/pinnedApps instead of bouncing.
        model.suspendSearchForComposition()
        #expect(LauncherPanelLayout.preferredHeight(for: model, currentHeight: homeHeight, visibleFrameHeight: 1000) == homeHeight)
        #expect(model.pinnedApps.count == 4)
        #expect(model.items.count == 8)

        // Opening Action Stack drawer on a single-row result expands height using 36pt per action row.
        model.submit("compact-drawer")
        try await until { model.items.count == 1 }
        let compactResultHeight = LauncherPanelLayout.preferredHeight(for: model, visibleFrameHeight: 1000)
        model.openActionPanel()
        let paletteHeight = LauncherPanelLayout.preferredHeight(for: model, currentHeight: compactResultHeight, visibleFrameHeight: 1000)
        #expect(paletteHeight > compactResultHeight)
        #expect(paletteHeight >= Metrics.headerHeight + 20 + 42 + 6 * Metrics.drawerRowHeight + Metrics.footerHeight)
        #expect(paletteHeight <= Metrics.maxPanelHeight)
        model.closeActionPanel()

        // Large search result lists cap cleanly at Metrics.maxPanelHeight (620pt).
        model.submit("many")
        try await until { model.items.count == 14 }
        #expect(LauncherPanelLayout.preferredHeight(for: model, visibleFrameHeight: 1000) == Metrics.maxPanelHeight)
    }

    @Test func transitionDriverAdjustOriginShiftsDestinationWhileInFlight() async throws {
        _ = NSApplication.shared
        let panel = NSPanel(contentRect: NSRect(x: 100, y: 100, width: 660, height: 420),
            styleMask: .borderless, backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        let driver = PanelTransitionDriver()
        defer { driver.cancel(); panel.close() }
        let initialOrigin = NSPoint(x: 180, y: 200)
        driver.show(panel: panel, at: initialOrigin)
        let deltaY: CGFloat = 140
        driver.adjustOrigin(deltaY: deltaY)
        panel.setFrame(NSRect(x: initialOrigin.x, y: panel.frame.origin.y + deltaY, width: 660, height: 280), display: false)
        try await until { panel.alphaValue == 1 && !driver.isDisplayLinked }
        #expect(panel.frame.origin == NSPoint(x: initialOrigin.x, y: initialOrigin.y + deltaY))
        #expect(panel.frame.maxY == initialOrigin.y + 420)
    }

    private func until(_ condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !condition() {
            guard ContinuousClock.now < deadline else { throw PresentationError.timeout }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    private func capture(_ model: LauncherPanelModel, field: SearchField, settings: SettingsStore,
                         name: String, appearance: NSAppearance.Name, height: CGFloat = Metrics.panelSize.height) throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/launcher-previews")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let size = NSSize(width: Metrics.panelSize.width, height: height)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let view = NSHostingView(rootView: LauncherPanelView(model: model, searchField: field, settings: settings,
            onOpenSettings: {}, onExecute: { _, _ in }, onExecuteAction: { _ in }, onClearQuery: {},
            onClearContent: {}, onShowActions: {}, onCopyFilePath: { _ in }))
        window.contentView = view
        window.appearance = NSAppearance(named: appearance)
        view.frame = NSRect(origin: .zero, size: size)
        view.layoutSubtreeIfNeeded()
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: folder.appendingPathComponent(name + ".png"))
        // A field editor cannot belong to multiple hosting hierarchies at once.
        window.contentView = nil
    }
}

@MainActor private final class HomeHeightPreviewProvider: ToolProvider {
    let id = "home-preview"
    let displayName = "HomePreview"
    let keywords: [String] = []
    let priority = 1
    var isEnabled = true

    func search(_ context: SearchContext) async -> [SearchItem] {
        if context.query == "many" {
            return (1...14).map { i in
                SearchItem(providerID: id, group: .file, title: "Result \(i)", subtitle: "/tmp/file-\(i)",
                    icon: .symbol(name: "doc", tint: .gray), score: Double(100 - i), canonicalKey: "many:\(i)",
                    actions: [ItemAction(id: "open.\(i)", title: "打开") {}])
            }
        }
        if context.query == "compact-drawer" {
            return [
                SearchItem(providerID: id, group: .app, title: "Safari", subtitle: "/Applications",
                    icon: .application(path: "/Applications/Safari.app"), score: 500, canonicalKey: "compact-drawer",
                    actions: (1...6).map { idx in
                        ItemAction(id: "drawer.\(idx)", title: "操作 \(idx)", symbol: "circle") {}
                    })
            ]
        }
        let apps: [(String, String)] = [
            ("Antigravity", "/Applications/Safari.app"),
            ("Devin", "/System/Applications/Utilities/Terminal.app"),
            ("Developer", "/Applications/Xcode.app"),
            ("信息", "/System/Applications/Messages.app")
        ]
        let appItems = apps.enumerated().map { idx, entry in
            SearchItem(providerID: id, group: .app, title: entry.0, subtitle: entry.1,
                icon: .application(path: entry.1), score: Double(200 - idx), canonicalKey: "app:\(idx)",
                actions: [
                    ItemAction(id: "open", title: "打开", symbol: "arrow.up.forward.app") {},
                    ItemAction(id: "reveal", title: "在访达中显示", symbol: "folder") {},
                    ItemAction(id: "quit", title: "退出应用", symbol: "xmark.circle") {},
                    ItemAction(id: "copy", title: "复制路径", symbol: "doc.on.doc") {},
                    ItemAction(id: "extra1", title: "更多操作 1", symbol: "ellipsis") {},
                    ItemAction(id: "extra2", title: "更多操作 2", symbol: "ellipsis") {}
                ])
        }
        let tools: [(String, ItemIcon, String)] = [
            ("便笺", .symbol(name: "note.text", tint: .amber), "note"),
            ("JSON 工具", .glyph(text: "{}", tint: .amber), "json"),
            ("Base64 编解码", .glyph(text: "64", tint: .purple), "b64"),
            ("URL 编解码", .symbol(name: "link", tint: .teal), "url"),
            ("时间戳转换", .symbol(name: "clock", tint: .indigo), "ts"),
            ("UUID 生成器", .symbol(name: "tag", tint: .indigo), "uuid"),
            ("哈希计算", .symbol(name: "number.square", tint: .gray), "md5"),
            ("翻译", .symbol(name: "character.bubble", tint: .teal), "tr")
        ]
        let toolItems = tools.enumerated().map { idx, entry in
            SearchItem(providerID: id, group: .tool, title: entry.0, subtitle: entry.0,
                icon: entry.1, score: Double(100 - idx), canonicalKey: "tool:\(idx)",
                actions: [ItemAction(id: "tool.\(idx)", title: "打开") {}], keyword: entry.2)
        }
        return appItems + toolItems
    }
}

private enum PresentationError: Error { case timeout }
@MainActor private final class PresentationTools: ToolOpening { func openTool(_ request: ToolOpenRequest) {} }
@MainActor private final class PresentationURLs: URLOpening { func open(_ url: URL) throws {} }
@MainActor private final class PresentationFeedback: FeedbackProviding { func show(_ message: String) {} }
@MainActor private final class PresentationClipboard: ClipboardProviding {
    func readString() -> String? { nil }
    func writeString(_ string: String) {}
}
@MainActor private final class PresentationPrefill: QueryPrefilling { func prefill(_ query: String) {} }

@MainActor private final class PresentationProvider: ToolProvider {
    let id = "preview"
    let displayName = "Preview"
    let keywords: [String] = []
    let priority = 1
    var isEnabled = true
    func search(_ context: SearchContext) async -> [SearchItem] {
        if context.query == "file-preview" {
            let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("README.md")
            return [SearchItem(providerID: id, group: .file, title: "README.md",
                subtitle: PathDisplay.parentDirectory(of: url), icon: .file(path: url.path),
                score: 1, canonicalKey: "file-preview", actions: [
                    ItemAction(id: "file.open", title: "打开", symbol: "arrow.up.forward.app") {},
                    ItemAction(id: "file.reveal", title: "在访达中显示", symbol: "folder", fileAction: .reveal) {},
                    ItemAction(id: "file.copy", title: "复制路径", symbol: "doc.on.doc", fileAction: .copyPath) {}
                ])]
        }
        let apps: [(String, String)] = [("Visual Studio Code", "/Applications/Visual Studio Code.app"),
            ("终端", "/System/Applications/Utilities/Terminal.app"), ("微信", "/Applications/WeChat.app"),
            ("Figma", "/Applications/Figma.app")]
        return apps.map { title, path in
            SearchItem(providerID: id, group: .app, title: title, subtitle: PathDisplay.parentDirectory(of: URL(fileURLWithPath: path)),
                icon: .application(path: path), score: 1, canonicalKey: path, actions: [
                    ItemAction(id: "open", title: "打开", symbol: "arrow.up.forward.app") {},
                    ItemAction(id: "reveal", title: "在访达中显示", symbol: "folder") {},
                    ItemAction(id: "copy", title: "复制路径", symbol: "doc.on.doc") {}
                ])
        } + [
            SearchItem(providerID: id, group: .tool, title: "JSON 工作台", subtitle: "格式化、校验与结构对比", icon: .glyph(text: "{}", tint: .teal), score: 1, canonicalKey: "json", actions: [ItemAction(id: "json", title: "打开") {}], keyword: "json"),
            SearchItem(providerID: id, group: .tool, title: "Base64", subtitle: "文本编码与解码", icon: .glyph(text: "64", tint: .amber), score: 1, canonicalKey: "base64", actions: [ItemAction(id: "b64", title: "打开") {}], keyword: "b64")
        ]
    }
}

@MainActor private final class PluginKillPreviewProvider: ToolProvider {
    let id = "plugin.com.donts.kill-process"
    let displayName = "结束进程"
    let keywords = ["kill"]
    let priority = 90
    var isEnabled = true

    func search(_ context: SearchContext) async -> [SearchItem] {
        [
            SearchItem(
                providerID: id, group: .instant, title: "node",
                subtitle: "PID 4821 · CPU 12.4% · ~/Projects/web-app/node_modules/.bin/vite --port 3000",
                icon: .symbol(name: "terminal", tint: .mist), score: 3200, canonicalKey: "pid:4821",
                actions: [
                    ItemAction(id: "kill.term", title: "结束进程", presentation: .keepPanelOpen, symbol: "xmark.circle", refreshesResults: true) {},
                    ItemAction(id: "kill.force", title: "强制结束", presentation: .keepPanelOpen, symbol: "bolt.circle", refreshesResults: true) {}
                ],
                badge: SearchItemBadge(text: ":3000 · 428 MB", tint: .mist)
            ),
            SearchItem(
                providerID: id, group: .tool, title: "Google Chrome Helper",
                subtitle: "PID 3912 · CPU 84.2% · /Applications/Google Chrome.app/Contents/...",
                icon: .application(path: "/Applications/Google Chrome.app"), score: 2100, canonicalKey: "pid:3912",
                actions: [
                    ItemAction(id: "kill.term", title: "结束进程", presentation: .keepPanelOpen, symbol: "xmark.circle", refreshesResults: true) {},
                    ItemAction(id: "kill.force", title: "强制结束", presentation: .keepPanelOpen, symbol: "bolt.circle", refreshesResults: true) {}
                ],
                badge: SearchItemBadge(text: "1.42 GB", tint: .blush)
            ),
            SearchItem(
                providerID: id, group: .tool, title: "IntelliJ IDEA",
                subtitle: "PID 2104 · CPU 9.1% · /Applications/IntelliJ IDEA.app/...",
                icon: .symbol(name: "chevron.left.forwardslash.chevron.right", tint: .oat), score: 1900, canonicalKey: "pid:2104",
                actions: [ItemAction(id: "kill.term", title: "结束进程", presentation: .keepPanelOpen, refreshesResults: true) {}],
                badge: SearchItemBadge(text: "680 MB", tint: .oat)
            ),
            SearchItem(
                providerID: id, group: .tool, title: "python3",
                subtitle: "PID 5109 · CPU 1.2% · ~/Scripts/dev-server.py",
                icon: .symbol(name: "cpu", tint: .gray), score: 1700, canonicalKey: "pid:5109",
                actions: [ItemAction(id: "kill.term", title: "结束进程", presentation: .keepPanelOpen, refreshesResults: true) {}],
                badge: SearchItemBadge(text: "96 MB", tint: .gray)
            )
        ]
    }
}

@MainActor private final class PluginChromePreviewProvider: ToolProvider {
    let id = "plugin.com.donts.chrome"
    let displayName = "Google Chrome"
    let keywords = ["chrome"]
    let priority = 90
    var isEnabled = true

    func search(_ context: SearchContext) async -> [SearchItem] {
        [
            SearchItem(
                providerID: id, group: .tool, title: "DontsTool · Fog Stack Design System",
                subtitle: "https://github.com/CrxusDonts/DontsTool",
                icon: .symbol(name: "globe", tint: .sage), score: 2600, canonicalKey: "tab:1",
                actions: [
                    ItemAction(id: "chrome.switch", title: "切换标签页", presentation: .openWindow) {},
                    ItemAction(id: "chrome.tab.close", title: "关闭标签页", presentation: .keepPanelOpen, refreshesResults: true) {},
                    ItemAction(id: "chrome.copyURL", title: "复制网址", presentation: .dismissThenRun, fileAction: .copyURL) {}
                ],
                badge: SearchItemBadge(text: "当前", tint: .sage)
            ),
            SearchItem(
                providerID: id, group: .tool, title: "Swift Package Index — DontsTool",
                subtitle: "https://swiftpackageindex.com",
                icon: .symbol(name: "globe", tint: .mist), score: 2400, canonicalKey: "tab:2",
                actions: [
                    ItemAction(id: "chrome.switch", title: "切换标签页", presentation: .openWindow) {},
                    ItemAction(id: "chrome.tab.close", title: "关闭标签页", presentation: .keepPanelOpen, refreshesResults: true) {}
                ],
                badge: SearchItemBadge(text: "标签页", tint: .mist)
            ),
            SearchItem(
                providerID: id, group: .tool, title: "Fog Stack Reference",
                subtitle: "Bookmarks Bar · https://stringers.io/styles/cards/fog-stack.md",
                icon: .symbol(name: "bookmark", tint: .oat), score: 2100, canonicalKey: "bm:1",
                actions: [ItemAction(id: "chrome.open", title: "在 Chrome 打开", presentation: .openWindow) {}],
                badge: SearchItemBadge(text: "书签", tint: .oat)
            )
        ]
    }
}

@MainActor private final class PluginEmptyAndErrorPreviewProvider: ToolProvider {
    let id = "plugin.com.donts.file-search"
    let displayName = "文件搜索"
    let keywords = ["file"]
    let priority = 50
    var isEnabled = true
    private(set) var statusNotice: String?
    private(set) var statusNoticeKind: ProviderStatusNoticeKind?
    let emptyQueryHint: EmptyQueryHint? = EmptyQueryHint(
        title: "输入文件名开始搜索",
        subtitle: "通过本机 Spotlight 检索本地文件，支持 ⌘↵ 访达定位与 ⌘⇧C 复制路径",
        examples: ["file 报告"],
        symbol: "doc.text.magnifyingglass",
        tint: .mist
    )

    func search(_ context: SearchContext) async -> [SearchItem] {
        if context.query == "timeout" {
            statusNotice = "Spotlight 检索响应超时，请稍后重试或检查插件配置"
            statusNoticeKind = .timeout
        } else {
            statusNotice = nil
            statusNoticeKind = nil
        }
        return []
    }
}

@MainActor private final class PluginSlowPreviewProvider: ToolProvider {
    let id = "plugin.com.donts.file-search"
    let displayName = "文件搜索"
    let keywords = ["file"]
    let phase = SearchPhase.slow
    let priority = 50
    var isEnabled = true

    func search(_ context: SearchContext) async -> [SearchItem] {
        try? await Task.sleep(for: .seconds(5))
        return []
    }
}
