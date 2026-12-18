import Foundation

@MainActor
public final class AppProvider: ToolProvider {
    public let id = ProviderID.app.rawValue
    public let displayName = "应用"
    public let keywords: [String] = []
    public let priority = 100
    public let phase = SearchPhase.fast
    public var statusNotice: String? { nil }

    private let index: AppIndex
    private let settings: SettingsStore
    private let usage: UsageStore
    private let launcher: AppLaunching
    private let feedback: FeedbackProviding
    private let clipboard: ClipboardProviding
    private var indexedApps: [AppEntry] = []
    private var searchDocuments: [String: AppSearchDocument] = [:]

    public var isEnabled: Bool {
        get { settings.isProviderEnabled(id) }
        set { settings.setProviderEnabled(id, to: newValue) }
    }

    public init(
        index: AppIndex,
        settings: SettingsStore,
        usage: UsageStore,
        launcher: AppLaunching,
        feedback: FeedbackProviding,
        clipboard: ClipboardProviding = SystemClipboard()
    ) {
        self.index = index
        self.settings = settings
        self.usage = usage
        self.launcher = launcher
        self.feedback = feedback
        self.clipboard = clipboard
    }

    public func search(_ context: SearchContext) async -> [SearchItem] {
        guard isEnabled else { return [] }
        let input: String
        switch context.mode {
        case .global:
            input = context.query
        case .keyword(_, let keyword, let argument) where argument.isEmpty:
            input = keyword
        default:
            return []
        }
        if input.isEmpty {
            return commonApps().enumerated().map { offset, pair in
                makeItem(pair.entry, score: 1000 - Double(offset), isPinned: pair.isPinned)
            }
        }

        refreshSearchDocuments()
        let query = FuzzyMatcher.normalize(input)
        let compactQuery = query.components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
        let scored = index.apps.compactMap { entry -> (AppEntry, Double)? in
            guard let document = searchDocuments[entry.id],
                  context.mode == .global || document.matchesShortcut(query),
                  let match = document.score(normalizedQuery: query, compactQuery: compactQuery) else {
                return nil
            }
            return (entry, match + usage.boost(for: entry.id))
        }
        .sorted {
            if $0.1 != $1.1 { return $0.1 > $1.1 }
            return $0.0.displayName.localizedStandardCompare($1.0.displayName) == .orderedAscending
        }
        .prefix(8)

        return scored.map { makeItem($0.0, score: $0.1, isPinned: isEntryPinned($0.0)) }
    }

    private func refreshSearchDocuments() {
        guard indexedApps != index.apps else { return }
        var updated: [String: AppSearchDocument] = [:]
        updated.reserveCapacity(index.apps.count)
        for entry in index.apps {
            if let existing = searchDocuments[entry.id],
               existing.displayName == entry.displayName, existing.url == entry.url {
                updated[entry.id] = existing
            } else {
                updated[entry.id] = AppSearchDocument(entry: entry)
            }
        }
        searchDocuments = updated
        indexedApps = index.apps
    }

    private func pinIdentifier(for entry: AppEntry) -> String {
        if let bundleID = entry.bundleID?.trimmingCharacters(in: .whitespacesAndNewlines), !bundleID.isEmpty {
            return bundleID
        }
        return entry.id
    }

    private func isEntryPinned(_ entry: AppEntry) -> Bool {
        let pinID = pinIdentifier(for: entry)
        return settings.isAppPinned(pinID) || (pinID != entry.id && settings.isAppPinned(entry.id))
    }

    private func commonApps() -> [(entry: AppEntry, isPinned: Bool)] {
        let limit = SettingsStore.maxPinnedApps
        var selected: [(entry: AppEntry, isPinned: Bool)] = []
        var usedEntryIDs = Set<String>()

        for pinnedID in settings.pinnedAppBundleIDs {
            if let match = index.apps.first(where: { entry in
                !usedEntryIDs.contains(entry.id) && (pinIdentifier(for: entry) == pinnedID || entry.id == pinnedID)
            }) {
                selected.append((match, true))
                usedEntryIDs.insert(match.id)
                if selected.count >= limit { return selected }
            }
        }

        let remaining = index.apps.filter { !usedEntryIDs.contains($0.id) }
        let sortedRemaining = remaining.sorted { lhs, rhs in
            let left = usage.record(for: lhs.id)
            let right = usage.record(for: rhs.id)
            switch settings.applicationSortOrder {
            case .frecency:
                let leftBoost = usage.boost(for: lhs.id)
                let rightBoost = usage.boost(for: rhs.id)
                if leftBoost != rightBoost { return leftBoost > rightBoost }
                let leftDate = left?.lastUsed ?? .distantPast
                let rightDate = right?.lastUsed ?? .distantPast
                if leftDate != rightDate { return leftDate > rightDate }
                let leftCount = left?.count ?? 0
                let rightCount = right?.count ?? 0
                if leftCount != rightCount { return leftCount > rightCount }
            case .recent:
                let leftDate = (left?.count ?? 0) > 0 ? (left?.lastUsed ?? .distantPast) : .distantPast
                let rightDate = (right?.count ?? 0) > 0 ? (right?.lastUsed ?? .distantPast) : .distantPast
                let leftRecent = leftDate > .distantPast
                let rightRecent = rightDate > .distantPast
                if leftRecent != rightRecent { return leftRecent }
                if leftDate != rightDate { return leftDate > rightDate }
            case .frequency:
                let leftCount = left?.count ?? 0
                let rightCount = right?.count ?? 0
                if leftCount != rightCount { return leftCount > rightCount }
                let leftDate = left?.lastUsed ?? .distantPast
                let rightDate = right?.lastUsed ?? .distantPast
                if leftDate != rightDate { return leftDate > rightDate }
            case .name:
                break
            }
            if settings.applicationSortOrder != .name {
                let leftCold = Self.coldStartRank(for: lhs)
                let rightCold = Self.coldStartRank(for: rhs)
                if leftCold != rightCold { return leftCold < rightCold }
            }
            let order = lhs.displayName.localizedStandardCompare(rhs.displayName)
            if order != .orderedSame { return order == .orderedAscending }
            return lhs.id < rhs.id
        }

        for entry in sortedRemaining.prefix(limit - selected.count) {
            selected.append((entry, false))
        }
        return selected
    }

    private static let coldStartPreferredBundleIDs: [String: Int] = Dictionary(
        uniqueKeysWithValues: [
            "com.apple.finder",
            "com.apple.safari",
            "com.mitchellh.ghostty",
            "com.googlecode.iterm2",
            "com.apple.terminal",
            "com.apple.notes",
            "com.google.chrome",
            "com.microsoft.vscode",
            "com.todesktop.230313mzl4w4u92",
            "com.tencent.xinwechat",
            "com.apple.dt.xcode",
            "com.apple.systempreferences",
            "com.apple.ical",
            "com.apple.mail"
        ].enumerated().map { ($0.element, $0.offset) }
    )

    private static let coldStartPreferredFileNames: [String: Int] = Dictionary(
        uniqueKeysWithValues: [
            "finder", "safari", "ghostty", "iterm", "terminal", "notes",
            "google chrome", "visual studio code", "cursor", "wechat",
            "xcode", "system settings", "calendar", "mail"
        ].enumerated().map { ($0.element, $0.offset) }
    )

    private static func coldStartRank(for entry: AppEntry) -> Int {
        if let bundleID = entry.bundleID?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           let rank = coldStartPreferredBundleIDs[bundleID] {
            return rank
        }
        let appName = entry.url.deletingPathExtension().lastPathComponent.lowercased()
        if let rank = coldStartPreferredFileNames[appName] {
            return rank
        }
        return Int.max
    }

    private func makeItem(_ entry: AppEntry, score: Double, isPinned: Bool = false) -> SearchItem {
        let launcher = self.launcher
        let settings = self.settings
        let usage = self.usage
        let feedback = self.feedback
        let clipboard = self.clipboard
        let key = entry.id
        let pinID = pinIdentifier(for: entry)
        let currentlyPinned = isPinned || isEntryPinned(entry)

        return SearchItem(
            providerID: id,
            group: .app,
            title: entry.displayName,
            subtitle: PathDisplay.parentDirectory(of: entry.url),
            icon: .application(path: entry.url.path),
            score: score,
            canonicalKey: key,
            actions: [
                ItemAction(id: "app.open", title: "打开", symbol: "arrow.up.forward.app") {
                    do {
                        try await launcher.openApplication(at: entry.url)
                        usage.recordUse(of: key)
                    } catch {
                        feedback.show("无法打开应用")
                        Log.provider.error("打开应用失败: \(entry.url.path, privacy: .public), \(error.localizedDescription, privacy: .public)")
                    }
                },
                ItemAction(
                    id: "app.togglePin",
                    title: currentlyPinned ? "取消首页固定" : "固定到首页顶部",
                    presentation: .keepPanelOpen,
                    symbol: currentlyPinned ? "pin.slash" : "pin",
                    refreshesResults: true
                ) {
                    if currentlyPinned {
                        _ = settings.unpinApp(pinID)
                        if pinID != key { _ = settings.unpinApp(key) }
                        feedback.show("已取消首页固定")
                    } else if settings.pinApp(pinID) {
                        feedback.show("已固定到首页顶部")
                    } else {
                        feedback.show("最多可固定 \(SettingsStore.maxPinnedApps) 个常用应用")
                    }
                },
                ItemAction(id: "app.reveal", title: "在访达中显示", symbol: "folder") {
                    launcher.revealInFinder(entry.url)
                },
                ItemAction(id: "app.quit", title: "退出应用", symbol: "power") {
                    guard launcher.quitApplication(at: entry.url) else {
                        feedback.show("应用未在运行或无法退出")
                        return
                    }
                },
                ItemAction(id: "app.copyPath", title: "复制路径", symbol: "doc.on.doc") {
                    clipboard.writeString(entry.url.path)
                    feedback.show("已复制路径")
                }
            ],
            isPinned: currentlyPinned
        )
    }
}
