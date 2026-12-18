import Foundation

@MainActor
public final class TextToolsProvider: ToolProvider {
    public let id = ProviderID.text.rawValue
    public let displayName = "文本工具"
    public let keywords = ToolKind.allCases.filter { $0 != .translation }.flatMap(\.keywords)
    public let priority = 200
    public let phase = SearchPhase.fast
    public var statusNotice: String? { nil }
    private let settings: SettingsStore
    private let toolOpener: ToolOpening
    private let clipboard: (any ClipboardProviding)?
    private let feedback: (any FeedbackProviding)?
    private let timeZone: TimeZone

    public var isEnabled: Bool {
        get { settings.isProviderEnabled(id) }
        set { settings.setProviderEnabled(id, to: newValue) }
    }

    public init(
        settings: SettingsStore,
        toolOpener: ToolOpening,
        clipboard: (any ClipboardProviding)? = nil,
        feedback: (any FeedbackProviding)? = nil,
        timeZone: TimeZone = .current
    ) {
        self.settings = settings
        self.toolOpener = toolOpener
        self.clipboard = clipboard
        self.feedback = feedback
        self.timeZone = timeZone
    }

    public func search(_ context: SearchContext) async -> [SearchItem] {
        guard isEnabled else { return [] }
        switch context.mode {
        case .keyword(let providerID, let keyword, _) where providerID == id:
            guard let tool = ToolKind.forKeyword(keyword), tool != .translation else { return [] }
            let trimmed = context.query.trimmingCharacters(in: .whitespacesAndNewlines)
            if tool == .timestamp, !trimmed.isEmpty,
               let detected = ToolOperations.detectTimestamp(in: trimmed, timeZone: timeZone) {
                return [
                    timestampDirectItem(rawInput: trimmed, detected: detected, keyword: keyword),
                    tool.entry(providerID: id, keyword: keyword, input: trimmed, opener: toolOpener)
                ]
            }
            return [tool.entry(providerID: id, keyword: keyword, input: context.query.isEmpty ? nil : context.query, opener: toolOpener)]
        case .global:
            var results: [SearchItem] = []
            let trimmed = context.query.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, let detected = ToolOperations.detectTimestamp(in: trimmed, timeZone: timeZone) {
                results.append(timestampDirectItem(rawInput: trimmed, detected: detected, keyword: nil))
            }
            results.append(contentsOf: ToolDocumentDiscovery.items(query: context.query, translation: false, opener: toolOpener))
            results.append(contentsOf: ToolKind.allCases.compactMap { kind -> SearchItem? in
                guard kind != .translation else { return nil }
                if context.query.isEmpty {
                    return kind.entry(providerID: id, opener: toolOpener)
                }
                guard let score = kind.matchScore(for: context.query) else { return nil }
                return kind.entry(providerID: id, score: score, opener: toolOpener)
            })
            return results
        default:
            return []
        }
    }

    private func timestampDirectItem(rawInput: String, detected: DetectedTimestamp, keyword: String?) -> SearchItem {
        let result = detected.result
        let relative = ToolOperations.relativeDescription(from: detected.date)
        let primaryValue = detected.kind.isUnixTimestamp ? result.compactLocalDateTime : result.seconds
        let primaryActionTitle = detected.kind.isUnixTimestamp ? "复制日期" : "复制秒级时间戳"
        let subtitle: String
        if detected.kind.isUnixTimestamp {
            subtitle = "\(detected.kind.displayName) · \(relative)\(result.weekday.isEmpty ? "" : " · \(result.weekday)") · ⌘↵ 打开窗口"
        } else {
            subtitle = "毫秒 \(result.milliseconds) · \(relative) · ⌘↵ 打开窗口"
        }

        let opener = toolOpener
        let clipboard = clipboard
        let feedback = feedback
        let openWindowAction = ItemAction(
            id: "timestamp.open",
            title: "在时间戳工具中打开",
            presentation: .openWindow,
            symbol: "clock"
        ) {
            opener.openTool(ToolOpenRequest(kind: .timestamp, mode: "format", input: rawInput))
        }

        var actions: [ItemAction] = []
        if let clipboard {
            actions.append(ItemAction(id: "timestamp.copy.primary", title: primaryActionTitle, symbol: "doc.on.doc") {
                clipboard.writeString(primaryValue)
                feedback?.show("已复制 \(primaryValue)")
            })
            actions.append(openWindowAction)
            if detected.kind.isUnixTimestamp {
                actions.append(ItemAction(id: "timestamp.copy.iso", title: "复制 ISO 8601 (UTC)", symbol: "globe") {
                    clipboard.writeString(result.iso8601UTC)
                    feedback?.show("已复制 \(result.iso8601UTC)")
                })
                actions.append(ItemAction(id: "timestamp.copy.seconds", title: "复制 Unix 秒", symbol: "clock") {
                    clipboard.writeString(result.seconds)
                    feedback?.show("已复制 \(result.seconds)")
                })
                actions.append(ItemAction(id: "timestamp.copy.ms", title: "复制 Unix 毫秒", symbol: "clock") {
                    clipboard.writeString(result.milliseconds)
                    feedback?.show("已复制 \(result.milliseconds)")
                })
            } else {
                actions.append(ItemAction(id: "timestamp.copy.ms", title: "复制毫秒时间戳", symbol: "doc.on.doc") {
                    clipboard.writeString(result.milliseconds)
                    feedback?.show("已复制 \(result.milliseconds)")
                })
                actions.append(ItemAction(id: "timestamp.copy.iso", title: "复制 ISO 8601 (UTC)", symbol: "globe") {
                    clipboard.writeString(result.iso8601UTC)
                    feedback?.show("已复制 \(result.iso8601UTC)")
                })
            }
        } else {
            actions.append(openWindowAction)
        }

        return SearchItem(
            providerID: id,
            group: .instant,
            title: primaryValue,
            subtitle: subtitle,
            icon: .symbol(name: "clock.arrow.circlepath", tint: .indigo),
            score: 2800,
            canonicalKey: "timestamp:direct:\(rawInput)",
            actions: actions,
            keyword: keyword ?? "ts"
        )
    }
}
