import Foundation

public enum ProviderID: String, CaseIterable, Identifiable, Sendable {
    case app
    case file
    case text
    case web
    case translation
    case calculator
    case quickOpen = "quickOpen"
    case gemini
    case ideaProjects
    case notes
    case killProcess
    case chrome
    case terminalFinder

    public var id: String { rawValue }
}

public enum SearchMode: Equatable, Sendable {
    case global
    case keyword(providerID: String, keyword: String, argument: String)
}

public struct SearchContext: Equatable, Sendable {
    public let rawQuery: String
    public let mode: SearchMode
    public let frontmostBundleID: String?

    public init(rawQuery: String, mode: SearchMode, frontmostBundleID: String? = nil) {
        self.rawQuery = rawQuery
        self.mode = mode
        self.frontmostBundleID = frontmostBundleID
    }

    public var query: String {
        switch mode {
        case .global:
            rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        case .keyword(_, _, let argument):
            argument
        }
    }
}

public struct KeywordRoute: Equatable, Sendable {
    public let providerID: String
    public let keyword: String

    public init(providerID: String, keyword: String) {
        self.providerID = providerID
        self.keyword = keyword
    }
}

public enum ResultGroup: Int, CaseIterable, Comparable, Sendable {
    case instant = 0
    case app = 1
    case shortcut = 2
    case tool = 3
    case file = 4
    case web = 5

    public static func < (lhs: ResultGroup, rhs: ResultGroup) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public enum IconTint: String, CaseIterable, Sendable {
    case blue
    case sky
    case teal
    case green
    case amber
    case orange
    case red
    case purple
    case indigo
    case gray

    public static let sage: IconTint = .green
    public static let oat: IconTint = .amber
    public static let milkTea: IconTint = .orange
    public static let blush: IconTint = .red
    public static let mist: IconTint = .sky
}

public enum ItemIcon: Equatable, Sendable {
    case application(path: String)
    case file(path: String)
    case symbol(name: String, tint: IconTint)
    case glyph(text: String, tint: IconTint)
    case image(path: String)
}

public enum ActionPresentation: Sendable {
    case openWindow
    case dismissThenRun
    case keepPanelUntilComplete
    case keepPanelOpen
}

public enum FileActionKind: Sendable {
    case reveal
    case copyPath
    case copyURL
}

public struct ItemAction {
    public let id: String
    public let title: String
    public let presentation: ActionPresentation
    public let symbol: String?
    public let fileAction: FileActionKind?
    public let refreshesResults: Bool
    /// 当动作在 `run` 内部已自行处理刷新（如 Sidecar 插件由 `PluginHostContext.apply` 触发并受 `refresh` 权限校验）时为 `true`，
    /// 供启动器控制器避免在 `.keepPanelOpen` 完成后重复触发二次刷新。
    public let handlesRefreshInternally: Bool
    public let run: @MainActor () async throws -> Void

    public init(
        id: String,
        title: String,
        presentation: ActionPresentation = .dismissThenRun,
        symbol: String? = nil,
        fileAction: FileActionKind? = nil,
        refreshesResults: Bool = false,
        handlesRefreshInternally: Bool = false,
        run: @escaping @MainActor () async throws -> Void
    ) {
        self.id = id
        self.title = title
        self.presentation = presentation
        self.symbol = symbol
        self.fileAction = fileAction
        self.refreshesResults = refreshesResults
        self.handlesRefreshInternally = handlesRefreshInternally
        self.run = run
    }

    public var isCopyTargetAction: Bool {
        fileAction == .copyPath
            || fileAction == .copyURL
            || id == "app.copyPath"
            || id.hasSuffix(".copyPath")
            || id.hasSuffix(".copyURL")
    }

    public var isCopyURLAction: Bool {
        fileAction == .copyURL || id.hasSuffix(".copyURL")
    }
}

public struct SearchItemBadge: Equatable, Sendable {
    public let text: String
    public let tint: IconTint

    public init(text: String, tint: IconTint) {
        self.text = text
        self.tint = tint
    }
}

public struct SearchItem: Identifiable {
    public let id: String
    public let providerID: String
    public let group: ResultGroup
    public let title: String
    public let subtitle: String?
    public let icon: ItemIcon
    public let score: Double
    public let canonicalKey: String
    public let actions: [ItemAction]
    /// 行尾展示的关键词标签（json、tr 等），仅提示类结果使用。
    public let keyword: String?
    public let badge: SearchItemBadge?
    public let isPinned: Bool

    public init(
        id: String? = nil,
        providerID: String,
        group: ResultGroup,
        title: String,
        subtitle: String? = nil,
        icon: ItemIcon,
        score: Double,
        canonicalKey: String,
        actions: [ItemAction],
        keyword: String? = nil,
        badge: SearchItemBadge? = nil,
        isPinned: Bool = false
    ) {
        self.id = id ?? "\(providerID):\(canonicalKey)"
        self.providerID = providerID
        self.group = group
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.score = score
        self.canonicalKey = canonicalKey
        self.actions = actions
        self.keyword = keyword
        self.badge = badge
        self.isPinned = isPinned
    }

    public var primaryAction: ItemAction? { actions.first }
    public var secondaryAction: ItemAction? { actions.dropFirst().first }

    /// 通用 `⌘↵` 次动作：文件条目优先返回 `reveal`，其余回退第二动作。
    public var resolvedSecondaryAction: ItemAction? {
        fileAction(.reveal) ?? secondaryAction
    }

    /// 通用 `⌘⇧C` 复制动作：依次匹配文件 `copyPath`、`app.copyPath`、`.copyPath` 与 `.copyURL`。
    public var copyTargetAction: ItemAction? {
        fileAction(.copyPath) ?? actions.first(where: \.isCopyTargetAction)
    }

    public func fileAction(_ kind: FileActionKind) -> ItemAction? {
        guard case .file = icon else { return nil }
        return actions.first { $0.fileAction == kind }
    }
}

public struct EmptyQueryHint: Equatable, Sendable {
    public let title: String
    public let subtitle: String?
    public let examples: [String]
    public let symbol: String?
    public let tint: IconTint

    public var example: String? { examples.first }

    public init(
        title: String,
        subtitle: String? = nil,
        examples: [String] = [],
        symbol: String? = nil,
        tint: IconTint = .mist
    ) {
        self.title = title
        self.subtitle = subtitle
        self.examples = examples
        self.symbol = symbol
        self.tint = tint
    }
}

public enum ProviderStatusNoticeKind: Equatable, Sendable {
    case timeout
    case error
    case permissionOrConfig
    case info
}

public struct ProviderStatusNotice: Equatable, Sendable {
    public let kind: ProviderStatusNoticeKind
    public let message: String
    public let providerID: String?
    public let providerName: String?

    public init(
        kind: ProviderStatusNoticeKind,
        message: String,
        providerID: String? = nil,
        providerName: String? = nil
    ) {
        self.kind = kind
        self.message = message
        self.providerID = providerID
        self.providerName = providerName
    }

    public var isFailure: Bool {
        kind == .timeout || kind == .error
    }
}

public enum SearchPhase: Sendable {
    case fast
    case slow
}

@MainActor
public protocol ToolProvider: AnyObject {
    var id: String { get }
    var displayName: String { get }
    var keywords: [String] { get }
    var priority: Int { get }
    var isEnabled: Bool { get set }
    var phase: SearchPhase { get }
    var supportsGlobalSearch: Bool { get }
    var runsSlowSearchOnEmptyKeywordArgument: Bool { get }
    var statusNotice: String? { get }
    var statusNoticeKind: ProviderStatusNoticeKind? { get }
    var emptyQueryHint: EmptyQueryHint? { get }

    func search(_ context: SearchContext) async -> [SearchItem]
    /// 空查询首页展示的轻量工具入口（不得触发磁盘扫描或外部进程）；默认返回 nil。
    func homeToolEntry() -> SearchItem?
}

extension ToolProvider {
    public var phase: SearchPhase { .fast }
    public var supportsGlobalSearch: Bool { true }
    public var runsSlowSearchOnEmptyKeywordArgument: Bool { false }
    public var statusNotice: String? { nil }
    public var statusNoticeKind: ProviderStatusNoticeKind? { nil }
    public var emptyQueryHint: EmptyQueryHint? { nil }
    public func homeToolEntry() -> SearchItem? { nil }
}
