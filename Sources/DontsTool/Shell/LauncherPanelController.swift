import AppKit
import Combine
import DontsToolCore
import SwiftUI

/// 启动器面板的 AppKit 壳层：窗口行为、焦点、键盘路由与显隐动效。
/// 界面内容全部由 SwiftUI 的 LauncherPanelView 承载。
@MainActor
final class LauncherPanelController: NSObject, NSWindowDelegate, OperationProgressReporting {
    var onOpenSettings: (() -> Void)?
    var onOpenPluginsSettings: (() -> Void)?
    var onRescanApps: (() -> Void)?
    var onDidShow: (() -> Void)?
    var onOpenUpdate: (() -> Void)?
    var onDismissUpdate: (() -> Void)?

    private let model: LauncherPanelModel
    private let registry: ToolRegistry
    private let settings: SettingsStore
    private let toast: FeedbackProviding
    private let panel: LauncherPanel
    private let searchField = SearchField()
    private let fieldEditor = LauncherFieldEditor()
    private let transitionDriver = PanelTransitionDriver()
    private let entranceState = LauncherEntranceState()
    private var previousApp: NSRunningApplication?
    private var isVisible = false
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var layoutCancellable: AnyCancellable?
    private var heightUpdateScheduled = false
    private var anchoredTopY: CGFloat?

    isolated deinit {
        if let globalClickMonitor { NSEvent.removeMonitor(globalClickMonitor) }
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor) }
    }

    init(
        registry: ToolRegistry,
        coordinator: SearchCoordinator,
        toast: FeedbackProviding,
        hotKeyDisplay: String,
        settings: SettingsStore,
        contentProvider: ContentActionProvider
    ) {
        self.registry = registry
        self.settings = settings
        self.model = LauncherPanelModel(coordinator: coordinator, hotKeyDisplay: hotKeyDisplay, contentProvider: contentProvider)
        self.toast = toast
        panel = LauncherPanel(size: Metrics.panelSize)
        super.init()
        panel.delegate = self
        fieldEditor.isFieldEditor = true
        fieldEditor.onPasteContent = { [weak self] text in self?.receiveContent(text) ?? false }
        fieldEditor.onPasteImage = { [weak self] pasteboard in self?.receiveImage(from: pasteboard) ?? false }
        fieldEditor.canPasteImage = { pasteboard in ClipboardImageReader.hasImage(on: pasteboard) }
        fieldEditor.onCompositionChange = { [weak self] marked, text in
            guard let self else { return }
            if marked { model.suspendSearchForComposition() }
            else {
                if searchField.stringValue != text { searchField.stringValue = text }
                refreshSearch()
            }
        }
        installContent()
        wireSearchField()
        observeLayoutChanges()
    }

    func updateHotKeyDisplay(_ display: String) {
        model.updateHotKeyDisplay(display)
    }

    func updateAvailableUpdateVersion(_ version: String?) {
        model.updateAvailableUpdateVersion(version)
    }

    func toggle() {
        if isVisible { hide() } else { show() }
    }

    func show() {
        guard !isVisible else { return }
        model.closeActionPanel()
        if let frontmost = NSWorkspace.shared.frontmostApplication,
           frontmost.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApp = frontmost
        }
        let interval = Performance.begin("panel.show")
        model.clearContent()
        searchField.stringValue = ""
        searchField.setContentMode(false)
        updatePanelHeight(animated: false)
        let origin = panelOrigin()
        anchoredTopY = origin.y + panel.frame.height

        refreshSearch()
        isVisible = true
        entranceState.prepare()
        transitionDriver.show(panel: panel, at: origin)
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(searchField)
        startMonitoringOutsideClicks()
        Performance.end(interval)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.entranceState.settle()
            self.onDidShow?()
        }
    }

    func hide(restorePreviousApp: Bool = true) {
        guard isVisible else { return }
        FogDropdownCoordinator.dismissActive()
        stopMonitoringOutsideClicks()
        model.closeActionPanel()
        isVisible = false
        anchoredTopY = nil
        transitionDriver.hide(panel: panel) { [weak self] in
            guard let self, !self.isVisible else { return }
            let shouldRestore = restorePreviousApp && self.panel.isKeyWindow
            self.panel.orderOut(nil)
            self.model.clearContent()
            if shouldRestore {
                self.previousApp?.activate()
            }
            self.previousApp = nil
        }
    }

    func clearQuery() {
        searchField.stringValue = ""
        panel.makeFirstResponder(searchField)
        refreshSearch()
    }

    func refreshSearch() {
        guard !searchField.isComposing else { model.suspendSearchForComposition(); return }
        let query = searchField.stringValue
        model.updateQueryText(query)
        model.updateQueryRoute(model.attachedContent == nil ? keywordRoute(for: query) : nil)
        model.submit(query, frontmostBundleID: previousApp?.bundleIdentifier)
    }

    func windowWillReturnFieldEditor(_ sender: NSWindow, to client: Any?) -> Any? {
        (client as? SearchField) === searchField ? fieldEditor : nil
    }

    private func receiveContent(_ text: String) -> Bool {
        guard text.utf8.count <= ToolOperations.textByteLimit else {
            model.showToast("内容过大，请直接在工具窗口中打开")
            return true
        }
        guard model.attachContent(text) else { return false }
        searchField.stringValue = ""
        if !fieldEditor.string.isEmpty {
            fieldEditor.string = ""
        }
        searchField.setContentMode(true)
        return true
    }

    private func receiveImage(from pasteboard: NSPasteboard) -> Bool {
        guard let image = ClipboardImageReader.readImage(from: pasteboard) else { return false }
        guard model.attachImage(image) else {
            model.showToast("图片过大（上限 12 MB）")
            return true
        }
        searchField.stringValue = ""
        if !fieldEditor.string.isEmpty {
            fieldEditor.string = ""
        }
        searchField.setContentMode(true)
        return true
    }

    private func clearContent() {
        model.clearContent()
        searchField.setContentMode(false)
        clearQuery()
    }

    private func startMonitoringOutsideClicks() {
        stopMonitoringOutsideClicks()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            self?.hide(restorePreviousApp: false)
        }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            guard let self else { return event }
            if let window = event.window,
               window !== self.panel,
               self.panel.childWindows?.contains(window) != true {
                self.hide(restorePreviousApp: false)
            }
            return event
        }
    }

    private func stopMonitoringOutsideClicks() {
        if let globalClickMonitor { NSEvent.removeMonitor(globalClickMonitor) }
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor) }
        globalClickMonitor = nil
        localClickMonitor = nil
    }

    // MARK: 进度（翻译等长任务）

    func begin(_ message: String) {
        model.beginProgress(message)
    }

    func end() {
        model.endProgress()
    }

    // MARK: 内部

    private func installContent() {
        let view = LauncherPanelView(
            model: model,
            searchField: searchField,
            settings: settings,
            entranceState: entranceState,
            onOpenSettings: { [weak self] in
                guard let self else { return }
                self.hide(restorePreviousApp: false)
                self.onOpenSettings?()
            },
            onOpenPluginsSettings: { [weak self] in
                guard let self else { return }
                self.hide(restorePreviousApp: false)
                if let onOpenPluginsSettings = self.onOpenPluginsSettings {
                    onOpenPluginsSettings()
                } else {
                    self.onOpenSettings?()
                }
            },
            onPrefillExample: { [weak self] query in
                self?.prefill(query)
            },
            onRetrySearch: { [weak self] in
                self?.refreshSearch()
            },
            onExecute: { [weak self] index, secondary in
                self?.execute(at: index, secondary: secondary)
            },
            onExecutePinned: { [weak self] index in
                self?.executePinned(at: index)
            },
            onExecuteAction: { [weak self] index in
                self?.executeAction(at: index)
            },
            onClearQuery: { [weak self] in
                self?.clearQuery()
            },
            onClearContent: { [weak self] in self?.clearContent() },
            onToggleContentPreview: { [weak self] in self?.model.toggleContentPreview() },
            onShowActions: { [weak self] in self?.model.toggleActionPanel() },
            onCopyFilePath: { [weak self] index in _ = self?.copyFilePath(at: index) },
            onOpenUpdate: { [weak self] in
                guard let self else { return }
                self.hide(restorePreviousApp: false)
                self.onOpenUpdate?()
            },
            onDismissUpdate: { [weak self] in
                self?.onDismissUpdate?()
            }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.sizingOptions = []
        hosting.autoresizingMask = [.width, .height]
        hosting.frame = NSRect(origin: .zero, size: panel.frame.size)
        panel.contentView = hosting
    }

    private func observeLayoutChanges() {
        layoutCancellable = model.objectWillChange.sink { [weak self] _ in
            guard let self, !self.heightUpdateScheduled else { return }
            self.heightUpdateScheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.heightUpdateScheduled = false
                self.updatePanelHeight()
            }
        }
    }

    private func updatePanelHeight(animated: Bool = true) {
        // 慢速插件刚进入作用域等待结果期间保持当前窗口高度稳定，避免先猛缩至 172pt 再弹回结果高度。
        if isVisible, case .loading = model.emptyPresentation {
            return
        }
        let visibleHeight = targetScreen()?.visibleFrame.height
        let targetHeight = LauncherPanelLayout.preferredHeight(
            for: model,
            currentHeight: panel.frame.height,
            visibleFrameHeight: visibleHeight
        )
        let currentFrame = panel.frame
        let deltaHeight = targetHeight - currentFrame.height
        let isEntering = transitionDriver.isDisplayLinked
        let topY = anchoredTopY ?? currentFrame.maxY
        let targetOriginY = isEntering ? (currentFrame.origin.y - deltaHeight) : (topY - targetHeight)
        let deltaY = targetOriginY - currentFrame.origin.y
        guard abs(deltaHeight) >= 1 || (!isEntering && abs(deltaY) >= 1) else { return }
        // 入场位移期间按 deltaHeight 等量调整；入场完成后始终锚定顶部边缘（anchoredTopY），
        // 即便连续高度动画中途被打断也不会导致搜索框纵向漂移。
        let nextFrame = NSRect(
            x: currentFrame.origin.x,
            y: targetOriginY,
            width: Metrics.panelSize.width,
            height: targetHeight
        )
        transitionDriver.adjustOrigin(deltaY: isEntering ? -deltaHeight : deltaY)
        if animated && isVisible && !Motion.reduceMotion && !isEntering {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Motion.panelHeightMorph
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
                context.allowsImplicitAnimation = false
                panel.animator().setFrame(nextFrame, display: true)
            }
        } else {
            panel.setFrame(nextFrame, display: true, animate: false)
            panel.contentView?.frame = NSRect(origin: .zero, size: nextFrame.size)
        }
    }

    private func wireSearchField() {
        searchField.onCompositionBegin = { [weak self] in self?.model.suspendSearchForComposition() }
        searchField.onTextChange = { [weak self] _ in self?.refreshSearch() }
        searchField.onMoveUp = { [weak self] in
            guard let self else { return }
            if self.model.isActionPanelOpen {
                self.model.moveActionSelection(by: -1)
            } else {
                self.model.moveVertical(by: -1)
            }
        }
        searchField.onMoveDown = { [weak self] in
            guard let self else { return }
            if self.model.isActionPanelOpen {
                self.model.moveActionSelection(by: 1)
            } else {
                self.model.moveVertical(by: 1)
            }
        }
        searchField.onMoveHorizontal = { [weak self] delta in
            guard let self else { return false }
            guard self.searchField.stringValue.isEmpty else { return false }
            return self.model.moveHorizontal(by: delta)
        }
        searchField.onJumpSection = { [weak self] delta in
            self?.model.jumpSection(by: delta)
        }
        searchField.onQuickShortcut = { [weak self] number in
            guard let self else { return false }
            if self.model.isActionPanelOpen {
                guard let actionIndex = self.model.quickActionIndex(forShortcutNumber: number) else {
                    return false
                }
                self.executeAction(at: actionIndex)
                return true
            }
            guard let listIndex = self.model.quickListIndex(forShortcutNumber: number) else {
                return false
            }
            self.execute(at: listIndex, secondary: false)
            return true
        }
        searchField.onExitKeywordScopeOnBackspace = { [weak self] in
            guard let self, self.model.isInEmptyArgumentKeywordScope else { return false }
            self.clearQuery()
            return true
        }
        searchField.onConfirm = { [weak self] in
            guard let self else { return }
            if self.model.isActionPanelOpen {
                self.executeSelectedAction()
            } else {
                self.executeSelected(secondary: false)
            }
        }
        searchField.onSecondaryConfirm = { [weak self] in
            guard let self else { return }
            if self.model.isActionPanelOpen {
                self.executeSelectedAction()
            } else {
                self.executeSelected(secondary: true)
            }
        }
        searchField.onCancel = { [weak self] in
            guard let self else { return }
            switch self.model.handleEscape() {
            case .closedActionPanel, .collapsedContentPreview:
                break
            case .clearedAttachmentFilterQuery, .clearedQuery:
                self.resetSearchFieldText(contentMode: self.model.attachedContent != nil)
            case .clearedAttachment:
                self.resetSearchFieldText(contentMode: false)
            case .dismissPanel:
                self.hide()
            }
        }
        searchField.onPopToRoot = { [weak self] in
            guard let self else { return }
            self.model.popToRoot()
            self.resetSearchFieldText(contentMode: false)
        }
        searchField.onOpenSettings = { [weak self] in
            guard let self else { return }
            self.hide(restorePreviousApp: false)
            self.onOpenSettings?()
        }
        searchField.onRescan = { [weak self] in self?.onRescanApps?() }
        searchField.onShowActions = { [weak self] in self?.model.toggleActionPanel() }
        searchField.onCopyFilePath = { [weak self] in
            guard let self, !self.model.isActionPanelOpen else { return false }
            guard let item = self.model.selectedItem else { return false }
            return self.copyFilePath(for: item)
        }
        let tabHandler: () -> Bool = { [weak self] in
            guard let self else { return false }
            switch self.model.handleTab() {
            case .toggledContentPreview:
                return true
            case .prefillKeyword(let keywordQuery):
                self.prefill(keywordQuery)
                return true
            case .none:
                return false
            }
        }
        searchField.onTab = tabHandler
        searchField.onToggleContentPreview = tabHandler
    }

    private func resetSearchFieldText(contentMode: Bool) {
        searchField.stringValue = ""
        if !fieldEditor.string.isEmpty {
            fieldEditor.string = ""
        }
        searchField.setContentMode(contentMode)
        panel.makeFirstResponder(searchField)
    }

    private func keywordRoute(for query: String) -> KeywordRoute? {
        let routes = registry.enabledKeywordRoutes()
        let context = QueryParser.parse(query, routes: routes, frontmostBundleID: nil)
        if case .keyword(let providerID, let keyword, _) = context.mode {
            return KeywordRoute(providerID: providerID, keyword: keyword)
        }
        return nil
    }

    private func executeSelected(secondary: Bool) {
        guard let item = model.selectedItem else { return }
        execute(item: item, secondary: secondary)
    }

    private func executePinned(at index: Int) {
        guard let item = model.pinnedApp(at: index) else { return }
        execute(item: item, secondary: false)
    }

    private func executeSelectedAction() {
        guard let action = model.selectedAction else { return }
        execute(action)
    }

    private func executeAction(at index: Int) {
        model.selectAction(index: index)
        guard let action = model.selectedAction else { return }
        execute(action)
    }

    private func execute(at index: Int, secondary: Bool) {
        guard let item = model.item(at: index) else { return }
        execute(item: item, secondary: secondary)
    }

    private func execute(item: SearchItem, secondary: Bool) {
        guard let action = secondary ? item.resolvedSecondaryAction : item.primaryAction else { return }
        execute(action)
    }

    private func copyFilePath(at index: Int) -> Bool {
        guard let item = model.item(at: index) else { return false }
        return copyFilePath(for: item)
    }

    private func copyFilePath(for item: SearchItem) -> Bool {
        guard let action = item.copyTargetAction else {
            return false
        }
        execute(action)
        return true
    }

    private func execute(_ action: ItemAction) {
        model.closeActionPanel()
        switch action.presentation {
        case .openWindow:
            // Hide synchronously before activation; a delayed dismissal must not steal focus.
            FogDropdownCoordinator.dismissActive()
            stopMonitoringOutsideClicks()
            isVisible = false
        anchoredTopY = nil
            transitionDriver.cancel()
            panel.orderOut(nil)
            model.clearContent()
            previousApp = nil
            run(action)
        case .dismissThenRun:
            hide(restorePreviousApp: false)
            run(action)
        case .keepPanelUntilComplete:
            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    try await action.run()
                    self.hide()
                } catch {
                    self.toast.show(error.localizedDescription)
                }
            }
        case .keepPanelOpen:
            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    try await action.run()
                    if self.isVisible,
                       self.model.attachedContent == nil,
                       action.refreshesResults,
                       !action.handlesRefreshInternally {
                        self.refreshSearch()
                    }
                } catch {
                    self.toast.show(error.localizedDescription)
                }
            }
        }
    }

    private func run(_ action: ItemAction) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await action.run()
            } catch {
                self.toast.show(error.localizedDescription)
            }
        }
    }

    private func targetScreen() -> NSScreen? {
        if isVisible, let screen = panel.screen {
            return screen
        }
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func panelOrigin() -> NSPoint {
        guard let visible = targetScreen()?.visibleFrame else { return panel.frame.origin }
        let size = panel.frame.size
        let origin = NSPoint(
            x: visible.midX - size.width / 2,
            y: visible.maxY - visible.height * 0.16 - size.height
        )
        return origin
    }

}

extension LauncherPanelController: QueryPrefilling {
    func prefill(_ query: String) {
        searchField.stringValue = query
        panel.makeFirstResponder(searchField)
        if let editor = searchField.currentEditor() {
            editor.selectedRange = NSRange(location: query.utf16.count, length: 0)
        }
        refreshSearch()
    }

    func showAndPrefill(_ query: String) {
        if !isVisible {
            show()
        } else {
            NSApp.activate()
            panel.makeKeyAndOrderFront(nil)
        }
        prefill(query)
    }
}
