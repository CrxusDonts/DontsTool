import Foundation

public enum LauncherFocusTarget: Equatable, Sendable {
    case pinned(Int)
    case list(Int)
}

public enum TabActionResult: Equatable, Sendable {
    case toggledContentPreview(Bool)
    case prefillKeyword(String)
    case none
}

public enum EscapeOutcome: Equatable, Sendable {
    case closedActionPanel
    case clearedAttachmentFilterQuery
    case collapsedContentPreview
    case clearedAttachment
    case clearedQuery
    case dismissPanel
}

public enum LauncherEmptyPresentation: Equatable, Sendable {
    case none
    case loading(providerName: String?)
    case emptyQueryHint(EmptyQueryHint)
    case error(ProviderStatusNotice)
    case noMatches
}

/// 启动器面板的交互状态：顶部常用应用胶囊、单列结果分组、跨区键盘焦点、状态栏与 Toast。
/// 视图只读取这里的发布状态，窗口行为仍由 AppKit 壳层负责。
@MainActor
public final class LauncherPanelModel: ObservableObject {
    public struct Section: Identifiable {
        public let group: ResultGroup
        public let startIndex: Int
        public let items: [SearchItem]

        public var id: ResultGroup { group }
    }

    @Published public private(set) var pinnedApps: [SearchItem] = []
    @Published public private(set) var items: [SearchItem] = []
    @Published public private(set) var status: SearchCoordinator.Status = .idle
    @Published public private(set) var statusNotice: ProviderStatusNotice?
    @Published public private(set) var isComposing = false
    @Published public private(set) var focusTarget: LauncherFocusTarget = .list(0)
    @Published public private(set) var lastPinnedIndex = 0
    @Published public private(set) var selectedIndex = 0
    /// 仅当本次列表更新由新查询焦点重置或从空列表首次填充触发时为 `true`；
    /// `keepPanelOpen` 原地刷新（如杀进程/关标签）时为 `false`，UI 据此保持视口不跳回顶部。
    @Published public private(set) var shouldResetScrollToTop = true
    /// 每次需要滚回列表顶部时自增，便于视图精准监听重置事件。
    @Published public private(set) var scrollResetToken = 0
    /// 每次结果列表替换完成时自增，便于视图结合 `shouldResetScrollToTop` 与 `selectedItem?.id` 处理滚动锚定。
    @Published public private(set) var listRefreshToken = 0
    @Published public private(set) var progressMessage: String?
    @Published public private(set) var toastMessage: String?
    @Published public private(set) var queryRoute: KeywordRoute?
    public var queryBadge: String? { queryRoute?.keyword }
    /// 空查询且无附着内容的默认列表（Home 态）。
    @Published public private(set) var isDefaultList = true
    /// 当前输入文本，用于头部清除按钮与作用域识别。
    @Published public private(set) var queryText = ""
    /// 头部显示的实际呼出快捷键。
    @Published public private(set) var hotKeyDisplay: String
    /// 当前结果的动作面板是否展开（⌘K）。
    @Published public private(set) var isActionPanelOpen = false
    @Published public private(set) var selectedActionIndex = 0
    @Published public private(set) var attachedContent: ContentDescriptor?
    @Published public private(set) var attachedImage: AIImageAttachment?
    @Published public private(set) var isContentPreviewExpanded = false
    @Published public private(set) var availableUpdateVersion: String?

    private static let expandedPreviewCharacterLimit = 8_000

    private let coordinator: SearchCoordinator
    private var toastTask: Task<Void, Never>?
    private var searchInterval: Performance.Interval?
    private var submittedQuery: String?
    private var shouldResetFocus = true
    private var resolvedKeywordRoute: KeywordRoute?
    private let contentProvider: ContentActionProvider?
    private var contentText: String?

    public init(
        coordinator: SearchCoordinator,
        hotKeyDisplay: String,
        toastHold: Duration = .seconds(1.6),
        contentProvider: ContentActionProvider? = nil
    ) {
        self.coordinator = coordinator
        self.hotKeyDisplay = hotKeyDisplay
        self.contentProvider = contentProvider
        self.toastHold = toastHold
        coordinator.onUpdate = { [weak self] update in
            self?.apply(update)
        }
    }

    private let toastHold: Duration

    public var sections: [Section] {
        var result: [Section] = []
        var seenGroups = Set<ResultGroup>()
        var index = 0
        while index < items.count {
            let group = items[index].group
            var end = index + 1
            while end < items.count, items[end].group == group {
                end += 1
            }
            if seenGroups.insert(group).inserted {
                result.append(Section(group: group, startIndex: index, items: Array(items[index..<end])))
            } else if let existingIndex = result.firstIndex(where: { $0.group == group }) {
                let existing = result[existingIndex]
                result[existingIndex] = Section(
                    group: group,
                    startIndex: existing.startIndex,
                    items: existing.items + Array(items[index..<end])
                )
            }
            index = end
        }
        return result
    }

    public var selectedItem: SearchItem? {
        item(for: focusTarget)
    }

    public var actionItems: [ItemAction] {
        selectedItem?.actions ?? []
    }

    public var selectedAction: ItemAction? {
        actionItems.indices.contains(selectedActionIndex) ? actionItems[selectedActionIndex] : nil
    }

    public var showsEmptyState: Bool {
        !isComposing && items.isEmpty && pinnedApps.isEmpty && !status.isSearching
    }

    public var showsLoadingPlaceholder: Bool {
        !isComposing && items.isEmpty && pinnedApps.isEmpty && status.isSearching
    }

    public var searchingProviderName: String? {
        switch status {
        case .searchingPlugin(let name):
            name
        case .searchingFiles:
            "文件搜索"
        case .idle, .message:
            nil
        }
    }

    /// 当前关键词作用域（参数为空，如 `file` 或 `file `）对应 Provider 声明的空参数引导。
    public var activeEmptyQueryHint: EmptyQueryHint? {
        guard !isComposing, attachedContent == nil,
              let route = queryRoute ?? resolvedKeywordRoute else {
            return nil
        }
        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard trimmed == route.keyword.lowercased() else {
            return nil
        }
        return coordinator.emptyQueryHint(for: route.providerID)
    }

    /// 列表为空且非搜索态时的插件/工具错误或超时状态，用于渲染 Blush/Oat 错误空态卡。
    public var pluginErrorNotice: ProviderStatusNotice? {
        guard showsEmptyState, attachedContent == nil,
              case .message(let message) = status else {
            return nil
        }
        if let statusNotice {
            return statusNotice
        }
        let route = queryRoute ?? resolvedKeywordRoute
        return ProviderStatusNotice(
            kind: SearchCoordinator.inferNoticeKind(
                from: message,
                isPlugin: route?.providerID.hasPrefix("plugin.") == true
            ),
            message: message,
            providerID: route?.providerID
        )
    }

    /// 统一的空列表呈现状态：区分慢速加载占位、声明式空参引导、插件错误/超时与普通无匹配。
    public var emptyPresentation: LauncherEmptyPresentation {
        guard !isComposing, items.isEmpty, pinnedApps.isEmpty else {
            return .none
        }
        if status.isSearching {
            return .loading(providerName: searchingProviderName)
        }
        if attachedContent != nil {
            return .noMatches
        }
        if let notice = pluginErrorNotice {
            return .error(notice)
        }
        if let hint = activeEmptyQueryHint {
            return .emptyQueryHint(hint)
        }
        return .noMatches
    }

    /// 光标处于「关键词 + 空白」作用域空参数态时，Backspace 可一步退回首页。
    public var isInEmptyArgumentKeywordScope: Bool {
        guard !isComposing, !isActionPanelOpen, attachedContent == nil, queryRoute != nil else {
            return false
        }
        let trimmedLeft = queryText.drop(while: \.isWhitespace)
        guard let firstWhitespace = trimmedLeft.firstIndex(where: \.isWhitespace) else {
            return false
        }
        return trimmedLeft[firstWhitespace...].allSatisfy(\.isWhitespace)
    }

    /// 底栏状态文本：进行中的进度优先，其次是搜索状态提示。
    public var statusText: String? {
        if isComposing { return "输入完成后搜索" }
        if let progressMessage { return progressMessage }
        switch status {
        case .idle:
            return nil
        case .searchingFiles:
            return "正在搜索文件…"
        case .searchingPlugin(let name):
            return "正在运行 \(name)…"
        case .message(let message):
            return message
        }
    }

    public var statusIsWarning: Bool {
        !isComposing && progressMessage == nil && status != .idle && !status.isSearching
    }

    public func item(at index: Int) -> SearchItem? {
        items.indices.contains(index) ? items[index] : nil
    }

    public func pinnedApp(at index: Int) -> SearchItem? {
        pinnedApps.indices.contains(index) ? pinnedApps[index] : nil
    }

    public func item(for target: LauncherFocusTarget) -> SearchItem? {
        switch target {
        case .pinned(let index):
            pinnedApp(at: index)
        case .list(let index):
            item(at: index)
        }
    }

    public func quickListIndex(forShortcutNumber number: Int) -> Int? {
        guard (1...9).contains(number) else { return nil }
        let index = number - 1
        return items.indices.contains(index) ? index : nil
    }

    public func quickListItem(forShortcutNumber number: Int) -> SearchItem? {
        quickListIndex(forShortcutNumber: number).flatMap { item(at: $0) }
    }

    public func quickActionIndex(forShortcutNumber number: Int) -> Int? {
        guard isActionPanelOpen, (1...9).contains(number) else { return nil }
        let index = number - 1
        return actionItems.indices.contains(index) ? index : nil
    }

    public func submit(_ query: String, frontmostBundleID: String? = nil) {
        isComposing = false
        queryText = query
        if submittedQuery != query {
            submittedQuery = query
            shouldResetFocus = true
            closeActionPanel()
        }
        let isEmptyQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        isDefaultList = attachedContent == nil && isEmptyQuery
        if let attachedImage, let contentProvider {
            coordinator.cancel()
            isDefaultList = false
            replaceResults(
                pinned: [],
                list: contentProvider.items(for: attachedImage, matching: query),
                status: .idle,
                resetFocus: shouldResetFocus
            )
            shouldResetFocus = false
            return
        }
        if let contentText, let contentProvider {
            coordinator.cancel()
            isDefaultList = false
            replaceResults(
                pinned: [],
                list: contentProvider.items(for: contentText, matching: query),
                status: .idle,
                resetFocus: shouldResetFocus
            )
            shouldResetFocus = false
            return
        }
        if let searchInterval {
            Performance.end(searchInterval)
        }
        searchInterval = Performance.begin("search.fast")
        coordinator.submit(query, frontmostBundleID: frontmostBundleID)
    }

    /// 中文 IME 组词期间保持当前列表与焦点稳定不清空，仅更新底栏提示。
    public func suspendSearchForComposition() {
        coordinator.cancel()
        if let searchInterval { Performance.end(searchInterval); self.searchInterval = nil }
        isComposing = true
        closeActionPanel()
        status = .idle
        statusNotice = nil
    }

    public var expandedContentPreview: (text: String, truncated: Bool)? {
        guard let contentText, attachedContent != nil else { return nil }
        if contentText.count > Self.expandedPreviewCharacterLimit {
            return (String(contentText.prefix(Self.expandedPreviewCharacterLimit)), true)
        }
        return (contentText, false)
    }

    public func toggleContentPreview() {
        guard attachedContent != nil else { return }
        isContentPreviewExpanded.toggle()
    }

    public func collapseContentPreview() {
        guard isContentPreviewExpanded else { return }
        isContentPreviewExpanded = false
    }

    @discardableResult
    public func attachContent(_ text: String) -> Bool {
        guard contentProvider != nil, let descriptor = ContentDescriptor(text: text) else { return false }
        coordinator.cancel()
        if let searchInterval { Performance.end(searchInterval); self.searchInterval = nil }
        closeActionPanel()
        attachedContent = descriptor
        attachedImage = nil
        isContentPreviewExpanded = false
        contentText = text
        queryText = ""
        queryRoute = nil
        resolvedKeywordRoute = nil
        submittedQuery = nil
        shouldResetFocus = true
        submit("")
        return true
    }

    @discardableResult
    public func attachImage(_ image: AIImageAttachment) -> Bool {
        guard contentProvider != nil, let descriptor = ContentDescriptor(image: image) else { return false }
        coordinator.cancel()
        if let searchInterval { Performance.end(searchInterval); self.searchInterval = nil }
        closeActionPanel()
        attachedContent = descriptor
        attachedImage = image
        isContentPreviewExpanded = false
        contentText = nil
        queryText = ""
        queryRoute = nil
        resolvedKeywordRoute = nil
        submittedQuery = nil
        shouldResetFocus = true
        submit("")
        return true
    }

    @discardableResult
    public func clearContent() -> Bool {
        guard attachedContent != nil else { return false }
        attachedContent = nil
        attachedImage = nil
        isContentPreviewExpanded = false
        contentText = nil
        queryText = ""
        queryRoute = nil
        resolvedKeywordRoute = nil
        submittedQuery = nil
        shouldResetFocus = true
        closeActionPanel()
        // Drop closures retaining the source before starting asynchronous search.
        replaceResults(pinned: [], list: [], status: .idle, statusNotice: nil, resetFocus: true)
        submit("")
        return true
    }

    public func updateQueryText(_ text: String) {
        guard queryText != text else { return }
        queryText = text
    }

    public func updateQueryRoute(_ route: KeywordRoute?) {
        guard queryRoute != route else { return }
        queryRoute = route
        if route == nil {
            resolvedKeywordRoute = nil
        }
    }

    public func updateHotKeyDisplay(_ display: String) {
        guard hotKeyDisplay != display else { return }
        hotKeyDisplay = display
    }

    @discardableResult
    public func moveHorizontal(by delta: Int) -> Bool {
        guard delta != 0,
              isDefaultList,
              !isActionPanelOpen,
              !pinnedApps.isEmpty,
              case .pinned(let current) = focusTarget else {
            return false
        }
        let count = pinnedApps.count
        let next = ((current + delta) % count + count) % count
        applyFocusTarget(.pinned(next))
        return true
    }

    public func moveVertical(by delta: Int) {
        guard delta != 0, !isActionPanelOpen else { return }
        if !pinnedApps.isEmpty {
            guard !items.isEmpty else {
                applyFocusTarget(.pinned(clampedLastPinnedIndex))
                return
            }
            let step = delta > 0 ? 1 : -1
            let steps = abs(delta)
            for _ in 0..<steps {
                if step > 0 {
                    switch focusTarget {
                    case .pinned:
                        applyFocusTarget(.list(0))
                    case .list(let index):
                        if index + 1 < items.count {
                            applyFocusTarget(.list(index + 1))
                        } else {
                            applyFocusTarget(.pinned(clampedLastPinnedIndex))
                        }
                    }
                } else {
                    switch focusTarget {
                    case .pinned:
                        applyFocusTarget(.list(items.count - 1))
                    case .list(let index):
                        if index > 0 {
                            applyFocusTarget(.list(index - 1))
                        } else {
                            applyFocusTarget(.pinned(clampedLastPinnedIndex))
                        }
                    }
                }
            }
            return
        }

        guard !items.isEmpty else { return }
        let currentIndex: Int = switch focusTarget {
        case .list(let index): index
        case .pinned: 0
        }
        let count = items.count
        let next = ((currentIndex + delta) % count + count) % count
        applyFocusTarget(.list(next))
    }

    public func moveSelection(by delta: Int) {
        moveVertical(by: delta)
    }

    public func select(index: Int) {
        guard items.indices.contains(index), focusTarget != .list(index) else { return }
        applyFocusTarget(.list(index))
        if isActionPanelOpen {
            selectedActionIndex = 0
        }
    }

    public func selectPinned(index: Int) {
        guard pinnedApps.indices.contains(index), focusTarget != .pinned(index) else { return }
        applyFocusTarget(.pinned(index))
        if isActionPanelOpen {
            selectedActionIndex = 0
        }
    }

    public func jumpSection(by delta: Int) {
        guard delta != 0 else { return }
        if isActionPanelOpen {
            guard !actionItems.isEmpty else { return }
            selectedActionIndex = delta < 0 ? 0 : actionItems.count - 1
            return
        }

        let currentSections = sections
        let hasPinned = !pinnedApps.isEmpty

        if delta < 0 {
            switch focusTarget {
            case .pinned:
                applyFocusTarget(.pinned(clampedLastPinnedIndex))
            case .list(let index):
                guard let sectionIdx = currentSections.firstIndex(where: {
                    index >= $0.startIndex && index < $0.startIndex + $0.items.count
                }) else {
                    if hasPinned { applyFocusTarget(.pinned(clampedLastPinnedIndex)) }
                    return
                }
                let sectionStart = currentSections[sectionIdx].startIndex
                if index > sectionStart {
                    applyFocusTarget(.list(sectionStart))
                } else if sectionIdx > 0 {
                    applyFocusTarget(.list(currentSections[sectionIdx - 1].startIndex))
                } else if hasPinned {
                    applyFocusTarget(.pinned(clampedLastPinnedIndex))
                }
            }
        } else {
            switch focusTarget {
            case .pinned:
                if let firstSection = currentSections.first {
                    applyFocusTarget(.list(firstSection.startIndex))
                }
            case .list(let index):
                guard let sectionIdx = currentSections.firstIndex(where: {
                    index >= $0.startIndex && index < $0.startIndex + $0.items.count
                }) else { return }
                if sectionIdx + 1 < currentSections.count {
                    applyFocusTarget(.list(currentSections[sectionIdx + 1].startIndex))
                }
            }
        }
    }

    @discardableResult
    public func handleTab() -> TabActionResult {
        guard !isComposing, !isActionPanelOpen else { return .none }
        if attachedContent != nil {
            toggleContentPreview()
            return .toggledContentPreview(isContentPreviewExpanded)
        }
        guard let keyword = selectedItem?.keyword?.trimmingCharacters(in: .whitespacesAndNewlines),
              !keyword.isEmpty else {
            return .none
        }
        if let activeKeyword = queryRoute?.keyword,
           activeKeyword.caseInsensitiveCompare(keyword) == .orderedSame {
            return .none
        }
        return .prefillKeyword("\(keyword) ")
    }

    @discardableResult
    public func handleEscape() -> EscapeOutcome {
        if isActionPanelOpen {
            closeActionPanel()
            return .closedActionPanel
        }
        if attachedContent != nil {
            if !queryText.isEmpty {
                queryText = ""
                queryRoute = nil
                submittedQuery = nil
                shouldResetFocus = true
                submit("")
                return .clearedAttachmentFilterQuery
            }
            if isContentPreviewExpanded {
                collapseContentPreview()
                return .collapsedContentPreview
            }
            _ = clearContent()
            return .clearedAttachment
        }
        if !queryText.isEmpty {
            queryText = ""
            queryRoute = nil
            resolvedKeywordRoute = nil
            submittedQuery = nil
            shouldResetFocus = true
            submit("")
            return .clearedQuery
        }
        return .dismissPanel
    }

    public func popToRoot() {
        closeActionPanel()
        attachedContent = nil
        attachedImage = nil
        isContentPreviewExpanded = false
        contentText = nil
        queryText = ""
        queryRoute = nil
        resolvedKeywordRoute = nil
        submittedQuery = nil
        shouldResetFocus = true
        submit("")
    }

    public func toggleActionPanel() {
        if isActionPanelOpen {
            closeActionPanel()
        } else {
            openActionPanel()
        }
    }

    public func openActionPanel() {
        guard !actionItems.isEmpty else { return }
        selectedActionIndex = 0
        isActionPanelOpen = true
    }

    public func closeActionPanel() {
        guard isActionPanelOpen || selectedActionIndex != 0 else { return }
        isActionPanelOpen = false
        selectedActionIndex = 0
    }

    public func moveActionSelection(by delta: Int) {
        guard isActionPanelOpen, !actionItems.isEmpty else { return }
        let count = actionItems.count
        selectedActionIndex = ((selectedActionIndex + delta) % count + count) % count
    }

    public func selectAction(index: Int) {
        guard isActionPanelOpen, actionItems.indices.contains(index) else { return }
        selectedActionIndex = index
    }

    public func beginProgress(_ message: String) {
        progressMessage = message
    }

    public func endProgress() {
        progressMessage = nil
    }

    public func updateAvailableUpdateVersion(_ version: String?) {
        let normalized = version?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = (normalized?.isEmpty == false) ? normalized : nil
        guard availableUpdateVersion != resolved else { return }
        availableUpdateVersion = resolved
    }

    public func showToast(_ message: String) {
        toastMessage = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: self.toastHold)
            guard !Task.isCancelled else { return }
            self.toastMessage = nil
        }
    }

    private func apply(_ update: SearchCoordinator.Update) {
        guard attachedContent == nil else { return }
        if let searchInterval {
            Performance.end(searchInterval)
            self.searchInterval = nil
        }
        let previousRoute = resolvedKeywordRoute
        resolvedKeywordRoute = update.keywordRoute
        let reset = shouldResetFocus
        shouldResetFocus = false

        // 同查询原地刷新（!reset），或仍在同一插件/关键词作用域内继续键入过滤进入慢速阶段且 fast 结果为空时，
        // 保留既有列表，避免每次按键先清空成 loading 占位再弹回结果造成剧烈闪烁与窗口抽动。
        let sameKeywordProviderScope = previousRoute != nil
            && previousRoute?.providerID == update.keywordRoute?.providerID
        if update.status.isSearching, update.items.isEmpty, !self.items.isEmpty, (!reset || sameKeywordProviderScope) {
            if reset {
                // 延迟到慢速结果真正返回时再重置焦点并滚回顶部。
                shouldResetFocus = true
            }
            self.status = update.status
            self.statusNotice = nil
            return
        }

        if isDefaultList {
            let pinned = update.items.filter { $0.group == .app }
            let list = update.items.filter { $0.group != .app }
            replaceResults(
                pinned: pinned,
                list: list,
                status: update.status,
                statusNotice: update.statusNotice,
                resetFocus: reset
            )
        } else {
            replaceResults(
                pinned: [],
                list: update.items,
                status: update.status,
                statusNotice: update.statusNotice,
                resetFocus: reset
            )
        }
    }

    private func replaceResults(
        pinned: [SearchItem],
        list: [SearchItem],
        status: SearchCoordinator.Status,
        statusNotice: ProviderStatusNotice? = nil,
        resetFocus: Bool
    ) {
        let wasListEmpty = self.items.isEmpty
        self.pinnedApps = pinned
        self.items = list
        self.status = status
        self.statusNotice = (status == .idle || status.isSearching) ? nil : statusNotice

        let shouldScrollTop = resetFocus || (wasListEmpty && !list.isEmpty)
        self.shouldResetScrollToTop = shouldScrollTop
        if shouldScrollTop {
            self.scrollResetToken += 1
        }
        self.listRefreshToken += 1

        if resetFocus {
            if isDefaultList, !pinned.isEmpty {
                applyFocusTarget(.pinned(0))
            } else {
                applyFocusTarget(.list(0))
            }
        } else {
            switch focusTarget {
            case .pinned(let index):
                if isDefaultList, !pinned.isEmpty {
                    applyFocusTarget(.pinned(min(index, pinned.count - 1)))
                } else {
                    applyFocusTarget(.list(0))
                }
            case .list(let index):
                if list.indices.contains(index) {
                    applyFocusTarget(.list(index))
                } else if !list.isEmpty {
                    applyFocusTarget(.list(list.count - 1))
                } else if isDefaultList, !pinned.isEmpty {
                    applyFocusTarget(.pinned(clampedLastPinnedIndex))
                } else {
                    applyFocusTarget(.list(0))
                }
            }
        }

        if isActionPanelOpen {
            if actionItems.isEmpty {
                closeActionPanel()
            } else {
                selectedActionIndex = min(selectedActionIndex, actionItems.count - 1)
            }
        }
    }

    private var clampedLastPinnedIndex: Int {
        guard !pinnedApps.isEmpty else { return 0 }
        return max(0, min(lastPinnedIndex, pinnedApps.count - 1))
    }

    private func applyFocusTarget(_ target: LauncherFocusTarget) {
        focusTarget = target
        switch target {
        case .pinned(let index):
            lastPinnedIndex = index
            selectedIndex = -1
        case .list(let index):
            selectedIndex = index
        }
    }
}
