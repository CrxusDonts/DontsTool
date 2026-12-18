import Foundation

@MainActor
public final class SearchCoordinator {
    public enum Status: Equatable, Sendable {
        case idle
        case searchingFiles
        case searchingPlugin(String)
        case message(String)

        public var isSearching: Bool {
            switch self {
            case .searchingFiles, .searchingPlugin: true
            case .idle, .message: false
            }
        }
    }

    public struct Update {
        public let items: [SearchItem]
        public let status: Status
        public let statusNotice: ProviderStatusNotice?
        public let keywordRoute: KeywordRoute?

        public init(
            items: [SearchItem],
            status: Status,
            statusNotice: ProviderStatusNotice? = nil,
            keywordRoute: KeywordRoute? = nil
        ) {
            self.items = items
            self.status = status
            self.statusNotice = statusNotice
            self.keywordRoute = keywordRoute
        }
    }

    public var onUpdate: ((Update) -> Void)?

    private let registry: ToolRegistry
    private let usage: UsageStore?
    private let slowDelay: Duration
    private var generation = 0
    private var searchTask: Task<Void, Never>?

    public init(registry: ToolRegistry, usage: UsageStore? = nil, slowDelay: Duration = .milliseconds(120)) {
        self.registry = registry
        self.usage = usage
        self.slowDelay = slowDelay
    }

    public func submit(_ rawQuery: String, frontmostBundleID: String? = nil) {
        generation += 1
        let currentGeneration = generation
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            guard let self else { return }
            await self.run(
                rawQuery: rawQuery,
                generation: currentGeneration,
                frontmostBundleID: frontmostBundleID
            )
        }
    }

    public func cancel() {
        generation += 1
        searchTask?.cancel()
        searchTask = nil
    }

    public func emptyQueryHint(for providerID: String) -> EmptyQueryHint? {
        registry.provider(for: providerID)?.emptyQueryHint
    }

    public static func inferNoticeKind(from message: String, isPlugin: Bool) -> ProviderStatusNoticeKind {
        let lowered = message.lowercased()
        if lowered.contains("超时") || lowered.contains("timed out") || lowered.contains("timeout") {
            return .timeout
        }
        let permissionKeywords = ["权限", "自动化", "完全磁盘访问", "未配置", "配置", "系统设置", "隐私与安全性"]
        if permissionKeywords.contains(where: { message.contains($0) }) {
            return .permissionOrConfig
        }
        return isPlugin ? .error : .info
    }

    func waitForPendingSearch() async {
        await searchTask?.value
    }

    private func run(rawQuery: String, generation: Int, frontmostBundleID: String?) async {
        let routes = registry.enabledKeywordRoutes()
        let context = QueryParser.parse(
            rawQuery,
            routes: routes,
            frontmostBundleID: frontmostBundleID
        )
        let activeRoute: KeywordRoute? = switch context.mode {
        case .keyword(let providerID, let keyword, _):
            KeywordRoute(providerID: providerID, keyword: keyword)
        case .global:
            nil
        }
        let enabled = registry.enabledProviders

        let selected: [ToolProvider]
        switch context.mode {
        case .keyword(let providerID, _, let argument):
            selected = enabled.filter {
                $0.id == providerID || (argument.isEmpty && $0.id == ProviderID.app.rawValue)
            }
        case .global:
            selected = enabled.filter(\.supportsGlobalSearch)
        }

        let fastProviders = selected.filter { $0.phase == .fast }
        let slowProviders: [ToolProvider]
        if context.query.isEmpty {
            if case .keyword = context.mode {
                slowProviders = selected.filter { $0.phase == .slow && $0.runsSlowSearchOnEmptyKeywordArgument }
            } else {
                slowProviders = []
            }
        } else {
            slowProviders = selected.filter { $0.phase == .slow }
        }

        var fastItems: [SearchItem] = []
        var fastNotice: ProviderStatusNotice?
        for provider in fastProviders {
            let items = await provider.search(context)
            guard isCurrent(generation) else { return }
            fastItems.append(contentsOf: items)
            if let providerNotice = provider.statusNotice {
                fastNotice = makeNotice(message: providerNotice, from: provider)
            }
        }
        if context.mode == .global, context.query.isEmpty {
            fastItems.append(contentsOf: enabled.compactMap { $0.homeToolEntry() })
        }

        let fastMerged = merge(fastItems, context: context, allowWeb: slowProviders.isEmpty)
        let pendingStatus: Status = if slowProviders.isEmpty {
            fastNotice.map { Status.message($0.message) } ?? .idle
        } else if slowProviders.allSatisfy({ $0.id.hasPrefix("plugin.") }) {
            .searchingPlugin(slowProviders[0].displayName)
        } else {
            .searchingFiles
        }
        publish(
            fastMerged,
            status: pendingStatus,
            statusNotice: slowProviders.isEmpty ? fastNotice : nil,
            keywordRoute: activeRoute,
            generation: generation
        )

        guard !slowProviders.isEmpty else { return }
        do {
            try await Task.sleep(for: slowDelay)
        } catch {
            return
        }
        guard isCurrent(generation) else { return }

        var slowItems: [SearchItem] = []
        var slowNotice: ProviderStatusNotice?
        for provider in slowProviders {
            let items = await provider.search(context)
            guard isCurrent(generation) else { return }
            slowItems.append(contentsOf: items)
            if let providerNotice = provider.statusNotice {
                slowNotice = makeNotice(message: providerNotice, from: provider)
            }
        }

        let merged = merge(fastItems + slowItems, context: context, allowWeb: true)
        let finalNotice = slowNotice ?? fastNotice
        publish(
            merged,
            status: finalNotice.map { Status.message($0.message) } ?? .idle,
            statusNotice: finalNotice,
            keywordRoute: activeRoute,
            generation: generation
        )
    }

    private func makeNotice(message: String, from provider: ToolProvider) -> ProviderStatusNotice {
        let kind = provider.statusNoticeKind
            ?? Self.inferNoticeKind(from: message, isPlugin: provider.id.hasPrefix("plugin."))
        return ProviderStatusNotice(
            kind: kind,
            message: message,
            providerID: provider.id,
            providerName: provider.displayName
        )
    }

    private func merge(_ items: [SearchItem], context: SearchContext, allowWeb: Bool) -> [SearchItem] {
        var bestByKey: [String: SearchItem] = [:]
        var order: [String] = []

        for item in items {
            if let existing = bestByKey[item.canonicalKey] {
                if item.score > existing.score {
                    bestByKey[item.canonicalKey] = item
                }
            } else {
                bestByKey[item.canonicalKey] = item
                order.append(item.canonicalKey)
            }
        }

        let isHomeState = context.mode == .global && context.query.isEmpty
        var merged = order.compactMap { bestByKey[$0] }

        // Three-stage Web Fallback in global mode:
        // - Empty query or slow phase pending: remove .web
        // - Zero local hits: keep .web (top)
        // - Weak hits only (no .instant and maxScore < 1200): keep 1 .web at bottom
        // - Strong hits (.instant or maxScore >= 1200): hide .web
        if case .global = context.mode {
            if isHomeState || !allowWeb {
                merged.removeAll { $0.group == .web }
            } else {
                let nonWeb = merged.filter { $0.group != .web }
                let hasInstant = nonWeb.contains { $0.group == .instant }
                let maxNonWebScore = nonWeb.map(\.score).max() ?? 0
                if !nonWeb.isEmpty && (hasInstant || maxNonWebScore >= 1200) {
                    merged.removeAll { $0.group == .web }
                }
            }
        }

        // Apply Frecency boost to .tool items in active global search
        // (.app and .shortcut already receive usage boost in their providers).
        if case .global = context.mode, !context.query.isEmpty, let usage {
            merged = merged.map { item in
                guard item.group == .tool else { return item }
                let boost = usage.boost(for: item.canonicalKey)
                guard boost > 0 else { return item }
                return SearchItem(
                    id: item.id,
                    providerID: item.providerID,
                    group: item.group,
                    title: item.title,
                    subtitle: item.subtitle,
                    icon: item.icon,
                    score: item.score + boost,
                    canonicalKey: item.canonicalKey,
                    actions: item.actions,
                    keyword: item.keyword,
                    badge: item.badge,
                    isPinned: item.isPinned
                )
            }
        }

        var homeToolUsage: [String: (boost: Double, record: UsageStore.Record)] = [:]
        if isHomeState, let usage {
            for item in merged where item.group == .tool {
                let key = item.canonicalKey
                guard let record = usage.record(for: key), record.count > 0 else { continue }
                homeToolUsage[key] = (usage.boost(for: key), record)
            }
        }

        let groupRanks = groupOrderRanks(for: merged, isHomeState: isHomeState)

        merged.sort {
            if $0.group != $1.group {
                let lhsRank = groupRanks[$0.group] ?? ($0.group.rawValue + 100)
                let rhsRank = groupRanks[$1.group] ?? ($1.group.rawValue + 100)
                if lhsRank != rhsRank { return lhsRank < rhsRank }
                return $0.group < $1.group
            }
            if isHomeState && $0.group == .tool {
                let lhsUsage = homeToolUsage[$0.canonicalKey]
                let rhsUsage = homeToolUsage[$1.canonicalKey]
                switch (lhsUsage, rhsUsage) {
                case let (lhs?, rhs?):
                    if lhs.boost != rhs.boost { return lhs.boost > rhs.boost }
                    if lhs.record.lastUsed != rhs.record.lastUsed { return lhs.record.lastUsed > rhs.record.lastUsed }
                    if lhs.record.count != rhs.record.count { return lhs.record.count > rhs.record.count }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    break
                }
            }
            if $0.score != $1.score { return $0.score > $1.score }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }

        let caps: [ResultGroup: Int] = [
            .instant: 20,
            .app: isHomeState ? SettingsStore.maxPinnedApps : 8,
            .shortcut: context.mode == .global ? (isHomeState ? 30 : 10) : 5000,
            .tool: context.mode == .global ? (isHomeState ? 30 : 12) : 30,
            .file: 30,
            .web: 1
        ]
        var counts: [ResultGroup: Int] = [:]
        return merged.filter { item in
            let count = counts[item.group, default: 0]
            guard count < caps[item.group, default: 0] else { return false }
            counts[item.group] = count + 1
            return true
        }
    }

    private func groupOrderRanks(for items: [SearchItem], isHomeState: Bool) -> [ResultGroup: Int] {
        if isHomeState {
            return [
                .instant: 0,
                .app: 1,
                .tool: 2,
                .shortcut: 3,
                .file: 4,
                .web: 5
            ]
        }

        let baseCoreOrder: [ResultGroup] = [.app, .shortcut, .tool]
        var maxScoreByCoreGroup: [ResultGroup: Double] = [:]
        for item in items where baseCoreOrder.contains(item.group) {
            maxScoreByCoreGroup[item.group] = max(maxScoreByCoreGroup[item.group] ?? -Double.infinity, item.score)
        }

        let exactCoreGroups = baseCoreOrder.filter { (maxScoreByCoreGroup[$0] ?? -Double.infinity) >= 2500 }
        let nonExactCoreGroups = baseCoreOrder.filter {
            guard let maxScore = maxScoreByCoreGroup[$0] else { return false }
            return maxScore < 2500
        }

        let orderedCore: [ResultGroup]
        if !exactCoreGroups.isEmpty,
           nonExactCoreGroups.allSatisfy({ (maxScoreByCoreGroup[$0] ?? 0) < 2000 }) {
            orderedCore = exactCoreGroups + baseCoreOrder.filter { !exactCoreGroups.contains($0) }
        } else {
            orderedCore = baseCoreOrder
        }

        var ranks: [ResultGroup: Int] = [.instant: 0]
        for (offset, group) in orderedCore.enumerated() {
            ranks[group] = offset + 1
        }
        ranks[.file] = orderedCore.count + 1
        ranks[.web] = orderedCore.count + 2
        return ranks
    }

    private func isCurrent(_ expected: Int) -> Bool {
        generation == expected && !Task.isCancelled
    }

    private func publish(
        _ items: [SearchItem],
        status: Status,
        statusNotice: ProviderStatusNotice?,
        keywordRoute: KeywordRoute?,
        generation: Int
    ) {
        guard isCurrent(generation) else { return }
        onUpdate?(Update(
            items: items,
            status: status,
            statusNotice: statusNotice,
            keywordRoute: keywordRoute
        ))
    }
}
