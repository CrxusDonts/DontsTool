import DontsToolCore
import SwiftUI

/// AI 快问左侧历史会话栏：对齐便笺侧栏风格（红黄绿平级顶栏 + 搜索 + 日期分组 + 右键管理）。
struct QuickAISidebarView: View {
    @ObservedObject var history: QuickAIHistoryStore
    let activeConversationID: UUID
    let onSelect: (QuickAIConversationRecord) -> Void
    let onNewChat: () -> Void
    let onToggleSidebar: () -> Void
    let onDelete: (UUID) -> Void
    let onRename: (UUID, String) -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var query = ""
    @State private var renamingRecord: QuickAIConversationRecord?
    @State private var renameDraft = ""
    @State private var hoveredID: UUID?

    private var filtered: [QuickAIConversationRecord] {
        history.search(query)
    }

    private var grouped: [(title: String, items: [QuickAIConversationRecord])] {
        let calendar = Calendar.current
        var today: [QuickAIConversationRecord] = []
        var yesterday: [QuickAIConversationRecord] = []
        var earlier: [QuickAIConversationRecord] = []
        for item in filtered {
            if calendar.isDateInToday(item.updatedAt) {
                today.append(item)
            } else if calendar.isDateInYesterday(item.updatedAt) {
                yesterday.append(item)
            } else {
                earlier.append(item)
            }
        }
        var sections: [(String, [QuickAIConversationRecord])] = []
        if !today.isEmpty { sections.append(("今天", today)) }
        if !yesterday.isEmpty { sections.append(("昨天", yesterday)) }
        if !earlier.isEmpty { sections.append(("更早", earlier)) }
        return sections
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Color.clear.frame(width: 70, height: 1)
                Spacer(minLength: 4)
                Button(action: onNewChat) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .help("新对话")
                .accessibilityLabel("新对话")

                Button(action: onToggleSidebar) {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13, weight: .regular))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .help("收起历史侧栏（⌘\\）")
                .accessibilityLabel("收起历史侧栏")
            }
            .buttonStyle(.plain)
            .foregroundStyle(ToolTheme.secondary)
            .padding(.trailing, 10)
            .frame(height: 40)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.tertiary)
                TextField("搜索对话…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Theme.fogDeep.opacity(0.75), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.75))
            .padding(.horizontal, 10)
            .padding(.bottom, 8)

            Theme.hairline.frame(height: 0.5)

            if filtered.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    FogOrganicSwatchCard(
                        swatch: query.isEmpty ? .milkTea : .mist,
                        symbol: query.isEmpty ? "bubble.left.and.bubble.right" : "magnifyingglass",
                        symbolSize: 18,
                        cornerRadius: Metrics.organicInsetRadius
                    )
                    .frame(width: 44, height: 44)
                    Text(query.isEmpty ? "暂无历史对话" : "未找到匹配对话")
                        .font(Theme.rowTitleFont)
                        .foregroundStyle(Theme.ink)
                    if query.isEmpty {
                        Text("发送消息后将自动保存在本机")
                            .font(Theme.rowSubtitleFont)
                            .foregroundStyle(Theme.tertiary)
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(12)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(grouped, id: \.title) { section in
                            Text(section.title)
                                .font(Theme.groupCaptionFont)
                                .foregroundStyle(Theme.tertiary)
                                .padding(.horizontal, 10)
                                .padding(.top, 10)
                                .padding(.bottom, 3)

                            ForEach(section.items) { item in
                                conversationRow(item)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 10)
                }
                .scrollIndicators(.hidden)
            }

            Theme.hairline.frame(height: 0.5)

            HStack {
                Text("\(history.conversations.count) 条对话")
                    .font(Theme.footerFont)
                    .monospacedDigit()
                    .foregroundStyle(Theme.tertiary)
                Spacer()
                if !history.conversations.isEmpty {
                    FogDropdownMenu(
                        alignment: .trailing,
                        minWidth: 148,
                        accessibilityLabel: "更多历史操作",
                        items: {
                            [
                                .action(id: "clear-all", title: "清空全部历史", systemImage: "trash", isDestructive: true) {
                                    history.clearAll()
                                }
                            ]
                        }
                    ) { isOpen in
                        Image(systemName: "ellipsis")
                            .font(.system(size: 11.5))
                            .foregroundStyle(isOpen ? Theme.ink : Theme.secondary)
                            .frame(width: 22, height: 20)
                            .background(
                                isOpen ? Theme.rowSelected : Color.clear,
                                in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                            )
                            .contentShape(Rectangle())
                    }
                    .fixedSize()
                    .help("更多历史操作")
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
        }
        .background {
            ZStack {
                Theme.canvas
                if !reduceTransparency {
                    Rectangle().fill(.ultraThinMaterial).opacity(0.6)
                }
            }
        }
        .popover(item: $renamingRecord) { target in
            VStack(alignment: .leading, spacing: 12) {
                Text("重命名对话")
                    .font(Theme.rowTitleFont)
                    .foregroundStyle(Theme.ink)
                TextField("对话标题", text: $renameDraft)
                    .textFieldStyle(.plain)
                    .font(Theme.bodyFont)
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Theme.fogDeep, in: RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.75))
                    .onSubmit { commitRename(target) }
                HStack {
                    Spacer()
                    Button("取消") { renamingRecord = nil }
                        .buttonStyle(FogSecondaryButtonStyle(compact: true))
                    Button("保存") { commitRename(target) }
                        .buttonStyle(FogInkButtonStyle(compact: true, isEnabled: !renameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                        .disabled(renameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(14)
            .frame(width: 260)
            .background(Theme.cardElevated)
        }
    }

    private func conversationRow(_ item: QuickAIConversationRecord) -> some View {
        let isSelected = item.id == activeConversationID
        let isHovered = hoveredID == item.id
        return HStack(alignment: .top, spacing: 6) {
            Button {
                onSelect(item)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(Theme.rowTitleFont)
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        if !isHovered {
                            Text(Self.shortTime(item.updatedAt))
                                .font(Theme.monoCaptionFont)
                                .monospacedDigit()
                                .foregroundStyle(Theme.tertiary)
                                .lineLimit(1)
                        }
                    }
                    if !item.previewText.isEmpty {
                        Text(item.previewText)
                            .font(Theme.rowSubtitleFont)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isHovered {
                Button {
                    onDelete(item.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("删除对话")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: Metrics.rowCornerRadius, style: .continuous)
                .fill(isSelected ? Theme.rowSelected : (isHovered ? Theme.rowHover : Color.clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Metrics.rowCornerRadius, style: .continuous)
                .strokeBorder(isSelected ? Theme.rowSelectedBorder : Color.clear, lineWidth: 1)
        )
        .onHover { hovering in
            hoveredID = hovering ? item.id : (hoveredID == item.id ? nil : hoveredID)
        }
        .contextMenu {
            Button("重命名") {
                renameDraft = item.title
                renamingRecord = item
            }
            Divider()
            Button("删除对话", role: .destructive) {
                onDelete(item.id)
            }
        }
    }

    private func commitRename(_ target: QuickAIConversationRecord) {
        let trimmed = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onRename(target.id, trimmed)
        renamingRecord = nil
    }

    private static func shortTime(_ date: Date) -> String {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        if calendar.isDateInToday(date) {
            formatter.dateFormat = "HH:mm"
        } else if calendar.isDateInYesterday(date) {
            return "昨天"
        } else {
            formatter.dateFormat = "MM-dd"
        }
        return formatter.string(from: date)
    }
}
