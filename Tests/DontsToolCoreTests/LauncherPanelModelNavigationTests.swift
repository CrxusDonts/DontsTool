import Foundation
import Testing
@testable import DontsToolCore

@Suite("LauncherPanelModel Fog Stack 导航与状态机")
@MainActor
struct LauncherPanelModelNavigationTests {
    private func makeHarness(
        withApps: Bool = true,
        withTools: Bool = true,
        withShortcuts: Bool = true
    ) -> (LauncherPanelModel, SearchCoordinator, ContentActionProvider, SettingsStore) {
        let suite = "dontstool.nav.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let settings = SettingsStore(defaults: defaults)
        var providers: [ToolProvider] = []

        if withApps {
            let apps = (0..<4).map { idx in
                SearchItem(
                    providerID: "app",
                    group: .app,
                    title: "App \(idx)",
                    icon: .symbol(name: "app", tint: .gray),
                    score: Double(1000 - idx),
                    canonicalKey: "app:\(idx)",
                    actions: [ItemAction(id: "app.open.\(idx)", title: "打开") {}],
                    isPinned: idx == 0
                )
            }
            providers.append(MockProvider(id: "app", searchHandler: { context in
                context.query.isEmpty ? apps : [apps[0]]
            }))
        }

        if withTools {
            let tools = [
                SearchItem(
                    providerID: "text",
                    group: .tool,
                    title: "JSON 工具",
                    icon: .glyph(text: "{}", tint: .amber),
                    score: 1000,
                    canonicalKey: "tool:json",
                    actions: [ItemAction(id: "tool.json", title: "打开", presentation: .openWindow) {}],
                    keyword: "json"
                ),
                SearchItem(
                    providerID: "notes",
                    group: .tool,
                    title: "便笺",
                    icon: .symbol(name: "note.text", tint: .amber),
                    score: 999,
                    canonicalKey: "notes:create",
                    actions: [ItemAction(id: "notes.create", title: "新建", presentation: .openWindow) {}],
                    keyword: "note"
                )
            ]
            providers.append(MockProvider(id: "tools", keywords: ["json", "note"], searchHandler: { _ in tools }))
        }

        if withShortcuts {
            let shortcuts = [
                SearchItem(
                    providerID: "website",
                    group: .shortcut,
                    title: "研发环境",
                    icon: .symbol(name: "link", tint: .teal),
                    score: 1000,
                    canonicalKey: "website-group:dev",
                    actions: [ItemAction(id: "website.prefill", title: "进入分组", presentation: .keepPanelOpen) {}],
                    keyword: "dev"
                )
            ]
            providers.append(MockProvider(id: "website", keywords: ["dev"], searchHandler: { _ in shortcuts }))
        }

        let coordinator = SearchCoordinator(registry: ToolRegistry(providers: providers), slowDelay: .zero)
        let contentProvider = ContentActionProvider(
            settings: settings,
            toolOpener: MockToolOpener(),
            urlOpener: MockURLOpener(),
            feedback: MockFeedback(),
            clipboard: MockClipboard()
        )
        let model = LauncherPanelModel(coordinator: coordinator, hotKeyDisplay: "⌥Space", contentProvider: contentProvider)
        return (model, coordinator, contentProvider, settings)
    }

    @Test func homeStateSeparatesPinnedAppsFromUnifiedListAndRemembersPinnedColumn() async {
        let (model, coordinator, _, _) = makeHarness()
        model.submit("")
        await coordinator.waitForPendingSearch()

        #expect(model.isDefaultList)
        #expect(model.pinnedApps.count == 4)
        #expect(model.items.map(\.group) == [.tool, .tool, .shortcut])
        #expect(model.focusTarget == .pinned(0))
        #expect(model.selectedIndex == -1)
        #expect(model.selectedItem?.canonicalKey == "app:0")

        // Horizontal movement in pinned strip wraps and remembers lastPinnedIndex
        #expect(model.moveHorizontal(by: -1))
        #expect(model.focusTarget == .pinned(3))
        #expect(model.lastPinnedIndex == 3)
        #expect(model.moveHorizontal(by: -1))
        #expect(model.focusTarget == .pinned(2))
        #expect(model.lastPinnedIndex == 2)

        // Vertical down enters list(0); horizontal movement in list returns false
        model.moveVertical(by: 1)
        #expect(model.focusTarget == .list(0))
        #expect(model.selectedIndex == 0)
        #expect(!model.moveHorizontal(by: 1))

        // Vertical up from list(0) restores pinned(lastPinnedIndex)
        model.moveVertical(by: -1)
        #expect(model.focusTarget == .pinned(2))

        // Vertical up from pinned wraps to list(last)
        model.moveVertical(by: -1)
        #expect(model.focusTarget == .list(2))

        // Vertical down from list(last) restores pinned(lastPinnedIndex)
        model.moveVertical(by: 1)
        #expect(model.focusTarget == .pinned(2))
    }

    @Test func homeStateWithoutPinnedAppsDefaultsFocusToFirstListItem() async {
        let (model, coordinator, _, _) = makeHarness(withApps: false)
        model.submit("")
        await coordinator.waitForPendingSearch()

        #expect(model.pinnedApps.isEmpty)
        #expect(model.focusTarget == .list(0))
        #expect(model.selectedIndex == 0)
        #expect(model.selectedItem?.canonicalKey == "tool:json")
    }

    @Test func activeSearchCollapsesPinnedStripAndSupportsSectionJumpsAndQuickNumbers() async {
        let (model, coordinator, _, _) = makeHarness()
        model.submit("")
        await coordinator.waitForPendingSearch()

        model.jumpSection(by: 1)
        #expect(model.focusTarget == .list(0))
        model.jumpSection(by: 1)
        #expect(model.focusTarget == .list(2))
        model.jumpSection(by: -1)
        #expect(model.focusTarget == .list(0))
        model.jumpSection(by: -1)
        #expect(model.focusTarget == .pinned(0))

        #expect(model.quickListIndex(forShortcutNumber: 1) == 0)
        #expect(model.quickListItem(forShortcutNumber: 3)?.canonicalKey == "website-group:dev")
        #expect(model.quickListIndex(forShortcutNumber: 9) == nil)
        #expect(model.quickListIndex(forShortcutNumber: 0) == nil)

        // Entering search collapses pinnedApps
        model.submit("json")
        await coordinator.waitForPendingSearch()
        #expect(!model.isDefaultList)
        #expect(model.pinnedApps.isEmpty)
        #expect(model.focusTarget == .list(0))
    }

    @Test func tabCompletesKeywordAndBackspaceScopeDetectionWorks() async {
        let (model, coordinator, _, _) = makeHarness()
        model.submit("")
        await coordinator.waitForPendingSearch()

        model.select(index: 0)
        #expect(model.handleTab() == .prefillKeyword("json "))

        model.updateQueryText("json ")
        model.updateQueryRoute(KeywordRoute(providerID: "text", keyword: "json"))
        #expect(model.isInEmptyArgumentKeywordScope)
        #expect(model.handleTab() == .none)

        model.updateQueryText("json {\"a\":1}")
        #expect(!model.isInEmptyArgumentKeywordScope)

        model.updateQueryText("json")
        #expect(!model.isInEmptyArgumentKeywordScope)
    }

    @Test func sixLevelEscapeAndPopToRoot() async {
        let (model, coordinator, _, _) = makeHarness()
        model.submit("")
        await coordinator.waitForPendingSearch()

        // Attachment + expanded preview + filter query + action panel
        #expect(model.attachContent("line1\nline2"))
        #expect(model.handleTab() == .toggledContentPreview(true))
        model.submit("b64")
        model.openActionPanel()
        #expect(model.isActionPanelOpen)
        #expect(model.quickActionIndex(forShortcutNumber: 1) == 0)

        // Level 1: close action panel
        #expect(model.handleEscape() == .closedActionPanel)
        #expect(!model.isActionPanelOpen)

        // Level 2: clear attachment filter query
        #expect(model.handleEscape() == .clearedAttachmentFilterQuery)
        #expect(model.queryText.isEmpty)
        #expect(model.attachedContent != nil)

        // Level 3: collapse preview
        #expect(model.handleEscape() == .collapsedContentPreview)
        #expect(!model.isContentPreviewExpanded)

        // Level 4: clear attachment
        #expect(model.handleEscape() == .clearedAttachment)
        await coordinator.waitForPendingSearch()
        #expect(model.attachedContent == nil)
        #expect(model.isDefaultList)

        // Level 5: clear active search query
        model.submit("json")
        await coordinator.waitForPendingSearch()
        #expect(model.handleEscape() == .clearedQuery)
        await coordinator.waitForPendingSearch()
        #expect(model.queryText.isEmpty)
        #expect(model.isDefaultList)

        // Level 6: dismiss panel when already at Home
        #expect(model.handleEscape() == .dismissPanel)

        // Pop to Root (⌘⎋) clears everything in one step
        #expect(model.attachContent("line1\nline2"))
        model.submit("b64")
        model.openActionPanel()
        model.popToRoot()
        await coordinator.waitForPendingSearch()
        #expect(!model.isActionPanelOpen)
        #expect(model.attachedContent == nil)
        #expect(model.queryText.isEmpty)
        #expect(model.isDefaultList)
    }

    @Test func suspendSearchForCompositionKeepsResultsAndFocusStable() async {
        let (model, coordinator, _, _) = makeHarness()
        model.submit("")
        await coordinator.waitForPendingSearch()
        model.select(index: 1)

        let pinnedCountBefore = model.pinnedApps.count
        let itemsBefore = model.items.map(\.canonicalKey)

        model.suspendSearchForComposition()
        #expect(model.isComposing)
        #expect(model.statusText == "输入完成后搜索")
        #expect(model.pinnedApps.count == pinnedCountBefore)
        #expect(model.items.map(\.canonicalKey) == itemsBefore)
        #expect(model.focusTarget == .list(1))
        #expect(!model.showsEmptyState)
    }

    @Test func websiteShortcutProviderRecordsAndBoostsWithUsageStore() async throws {
        let suite = "dontstool.website.usage.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = WebsiteShortcutStore(defaults: defaults)
        try store.importJSON("""
        {
          "version": 3,
          "groups": [
            {
              "keyword": "ops",
              "name": "运维",
              "items": [
                { "key": "grafana", "name": "Grafana", "url": "https://grafana.internal" },
                { "key": "gitlab", "name": "GitLab", "url": "https://gitlab.internal" }
              ]
            }
          ]
        }
        """)
        let usage = UsageStore(defaults: defaults)
        let opener = MockURLOpener()
        let provider = WebsiteShortcutProvider(
            store: store,
            opener: opener,
            feedback: MockFeedback(),
            prefill: MockPrefiller(),
            usage: usage
        )

        let initial = await provider.search(SearchContext(rawQuery: "g", mode: .global))
        let gitlab = try #require(initial.first { $0.canonicalKey == "website:ops:gitlab" })
        try await gitlab.primaryAction?.run()
        try await gitlab.primaryAction?.run()
        #expect((usage.record(for: "website:ops:gitlab")?.count ?? 0) == 2)
        #expect((usage.record(for: "website-group:ops")?.count ?? 0) == 2)

        let boosted = await provider.search(SearchContext(rawQuery: "g", mode: .global))
        let systemItems = boosted.filter { $0.canonicalKey.hasPrefix("website:ops:") }
        #expect(systemItems.first?.canonicalKey == "website:ops:gitlab")
        #expect(systemItems[0].score > systemItems[1].score)
    }
}
