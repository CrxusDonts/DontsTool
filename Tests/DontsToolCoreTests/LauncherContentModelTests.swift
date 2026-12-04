import Foundation
import Testing
@testable import DontsToolCore

@Suite("Launcher attached content")
@MainActor
struct LauncherContentModelTests {
    @Test func attachedContentFiltersActionsWithoutSubmittingSourceToSearch() async throws {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let tools = MockToolOpener()
        var searched: [String] = []
        let provider = MockProvider(id: "global", searchHandler: { context in
            searched.append(context.rawQuery)
            return []
        })
        let coordinator = SearchCoordinator(registry: ToolRegistry(providers: [provider]), slowDelay: .zero)
        let content = ContentActionProvider(settings: SettingsStore(defaults: defaults), toolOpener: tools,
            urlOpener: MockURLOpener(), feedback: MockFeedback())
        let model = LauncherPanelModel(coordinator: coordinator, hotKeyDisplay: "⌥⌥", contentProvider: content)
        let original = "  hello\nworld  "
        #expect(model.attachContent(original))
        #expect(model.attachedContent?.kind == .text)
        model.submit("b64d")
        await coordinator.waitForPendingSearch()
        #expect(searched.isEmpty)
        #expect(model.items.map(\.keyword) == ["b64d"])
        try await model.selectedItem?.primaryAction?.run()
        #expect(tools.requests.first?.input == original)
        #expect(model.clearContent())
        #expect(model.items.isEmpty)
        #expect(model.selectedItem == nil)
        #expect(model.actionItems.isEmpty)
        await coordinator.waitForPendingSearch()
        #expect(model.attachedContent == nil)
        #expect(searched == [""])
    }

    @Test func attachingContentCancelsOldResultsAndResetsActionSelection() async {
        let provider = MockProvider(id: "global", searchHandler: { _ in
            [SearchItem(providerID: "global", group: .app, title: "Old", icon: .symbol(name: "app", tint: .blue),
                score: 1, canonicalKey: "old", actions: [ItemAction(id: "open", title: "打开") {}])]
        })
        let coordinator = SearchCoordinator(registry: ToolRegistry(providers: [provider]), slowDelay: .zero)
        let content = ContentActionProvider(settings: SettingsStore(defaults: UserDefaults(suiteName: UUID().uuidString)!),
            toolOpener: MockToolOpener(), urlOpener: MockURLOpener(), feedback: MockFeedback())
        let model = LauncherPanelModel(coordinator: coordinator, hotKeyDisplay: "⌥⌥", contentProvider: content)
        model.submit("old")
        await coordinator.waitForPendingSearch()
        model.openActionPanel()
        #expect(model.isActionPanelOpen)
        model.submit("queued")
        #expect(model.attachContent("{\"answer\":42}"))
        await coordinator.waitForPendingSearch()
        #expect(model.items.map(\.keyword) == ["json"])
        #expect(!model.isActionPanelOpen)
        #expect(model.selectedIndex == 0)
        #expect(!model.isDefaultList)
    }

    @Test func attachedContentProvidesBoundedPreviewAndExpandToggle() async {
        let coordinator = SearchCoordinator(registry: ToolRegistry(providers: []), slowDelay: .zero)
        let content = ContentActionProvider(
            settings: SettingsStore(defaults: UserDefaults(suiteName: UUID().uuidString)!),
            toolOpener: MockToolOpener(),
            urlOpener: MockURLOpener(),
            feedback: MockFeedback()
        )
        let model = LauncherPanelModel(coordinator: coordinator, hotKeyDisplay: "⌥⌥", contentProvider: content)

        let multiLine = "第一行内容\n第二行内容\n第三行内容"
        #expect(model.attachContent(multiLine))
        #expect(model.attachedContent?.lineCount == 3)
        #expect(model.attachedContent?.characterCount == multiLine.count)
        #expect(model.attachedContent?.preview.contains("第一行内容") == true)
        #expect(model.attachedContent?.isTruncatedForCompactPreview == true)
        #expect(!model.isContentPreviewExpanded)

        model.toggleContentPreview()
        #expect(model.isContentPreviewExpanded)
        #expect(model.expandedContentPreview?.text == multiLine)
        #expect(model.expandedContentPreview?.truncated == false)

        model.collapseContentPreview()
        #expect(!model.isContentPreviewExpanded)

        // Large paste caps expanded preview text cleanly without stalling SwiftUI.
        let huge = String(repeating: "A", count: 12_000)
        #expect(model.attachContent(huge))
        #expect(!model.isContentPreviewExpanded)
        model.toggleContentPreview()
        let expanded = model.expandedContentPreview
        #expect(expanded?.truncated == true)
        #expect((expanded?.text.count ?? 0) <= 8_000)

        #expect(model.clearContent())
        #expect(!model.isContentPreviewExpanded)
        #expect(model.expandedContentPreview == nil)
    }

    @Test func moveSelectionWrapsAroundStartAndEnd() async {
        let items = (0..<3).map { index in
            SearchItem(
                providerID: "mock",
                group: .tool,
                title: "Item \(index)",
                icon: .symbol(name: "circle", tint: .gray),
                score: Double(10 - index),
                canonicalKey: "item-\(index)",
                actions: [ItemAction(id: "open-\(index)", title: "打开") {}]
            )
        }
        let provider = MockProvider(id: "mock", searchHandler: { _ in items })
        let coordinator = SearchCoordinator(registry: ToolRegistry(providers: [provider]), slowDelay: .zero)
        let model = LauncherPanelModel(coordinator: coordinator, hotKeyDisplay: "⌥⌥")
        model.submit("q")
        await coordinator.waitForPendingSearch()

        #expect(model.selectedIndex == 0)
        model.moveSelection(by: -1)
        #expect(model.selectedIndex == 2)
        model.moveSelection(by: 1)
        #expect(model.selectedIndex == 0)
        model.moveSelection(by: 1)
        #expect(model.selectedIndex == 1)
    }
}
