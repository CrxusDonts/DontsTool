import DontsToolCore
import SwiftUI

/// 单列结果行（42pt）：统一用于工具、应用搜索、网址快捷入口、文件、即时结果与内容操作。
/// 选中态采用漂浮雾白卡片面 + 右侧纯墨水动作胶囊（以及文件/内容次动作提示）。
struct ResultRowView: View {
    let item: SearchItem
    let keyword: String?
    var shortcutNumber: Int? = nil
    let isSelected: Bool
    var drawsSelection = true
    let onExecute: () -> Void
    var onSecondaryExecute: (() -> Void)? = nil
    var onCopyFilePath: (() -> Void)? = nil

    @State private var isHovered = false

    private var prefersInlineSubtitle: Bool {
        guard item.badge == nil else { return false }
        switch item.icon {
        case .symbol, .glyph:
            return true
        case .application, .file, .image:
            return false
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onExecute) {
                HStack(spacing: Metrics.rowIconSpacing) {
                    IconTile(icon: item.icon)

                    if prefersInlineSubtitle {
                        HStack(spacing: 8) {
                            Text(item.title)
                                .font(Theme.rowTitleFont)
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                                .layoutPriority(1)
                            if let subtitle = item.subtitle, !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(Theme.rowSubtitleFont)
                                    .foregroundStyle(Theme.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .help(subtitle)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(item.title)
                                    .font(Theme.rowTitleFont)
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .frame(minWidth: 36, alignment: .leading)
                                if let badge = item.badge {
                                    Text(badge.text)
                                        .font(.system(size: 10, weight: .medium))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                        .foregroundStyle(badge.tint.style.foreground)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .frame(maxWidth: 132)
                                        .fixedSize(horizontal: true, vertical: true)
                                        .background(badge.tint.style.background, in: Capsule())
                                        .overlay(Capsule().strokeBorder(badge.tint.style.border, lineWidth: 0.5))
                                        .layoutPriority(1)
                                        .help(badge.text)
                                        .accessibilityHidden(true)
                                }
                            }
                            if let subtitle = item.subtitle, !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(Theme.rowSubtitleFont)
                                    .foregroundStyle(Theme.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .help(subtitle)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    trailing
                        .layoutPriority(1)
                }
                .frame(height: Metrics.rowHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(LauncherPressStyle())
            .accessibilityLabel(accessibilityText)
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            if let action = item.fileAction(.reveal), let onSecondaryExecute {
                fileButton(action, title: "定位", shortcut: "⌘↵", execute: onSecondaryExecute)
            }
            if let action = item.fileAction(.copyPath), let onCopyFilePath {
                fileButton(action, title: "复制路径", shortcut: "⌘⇧C", execute: onCopyFilePath)
            }
        }
        .padding(.horizontal, Metrics.rowHorizontalInset)
        .frame(height: Metrics.rowHeight)
        .background { selectionBackground }
        .contentShape(RoundedRectangle(cornerRadius: Metrics.rowCornerRadius, style: .continuous))
        .onHover { isHovered = $0 }
        .animation(Motion.hoverEasing, value: isHovered)
        .accessibilityElement(children: .contain)
    }

    private func fileButton(_ action: ItemAction, title: String, shortcut: String, execute: @escaping () -> Void) -> some View {
        Button(action: execute) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                FogKeyCap(shortcut)
            }
            .fixedSize()
            .padding(.horizontal, 7)
            .frame(height: 24)
            .background(Theme.controlFill, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.controlSubtleBorder, lineWidth: 0.5))
            .clipShape(Capsule())
        }
        .buttonStyle(LauncherPressStyle())
        .help("\(action.title)（\(shortcut)）")
        .accessibilityLabel("\(action.title)：\(item.title)")
        .opacity(isSelected || isHovered ? 1 : 0)
        .allowsHitTesting(isSelected || isHovered)
        .accessibilityHidden(!isSelected && !isHovered)
    }

    @ViewBuilder
    private var trailing: some View {
        HStack(spacing: 6) {
            if isSelected || isHovered {
                if item.providerID == "content",
                   item.fileAction(.reveal) == nil,
                   let secondary = item.secondaryAction,
                   let onSecondaryExecute {
                    Button(action: onSecondaryExecute) {
                        HStack(spacing: 4) {
                            Text(secondary.title)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Theme.secondary)
                            FogKeyCap("⌘↵")
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Theme.controlFill, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.controlSubtleBorder, lineWidth: 0.5))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(LauncherPressStyle())
                    .fixedSize()
                    .help("\(secondary.title)（⌘↵）")
                }
                if let action = item.primaryAction {
                    ActionCapsule(title: action.title, shortcut: "↵", isPrimaryInk: true)
                        .transition(.opacity)
                }
                if let shortcutNumber {
                    FogKeyCap("⌘\(shortcutNumber)")
                }
            } else {
                if let keyword, !keyword.isEmpty {
                    ShortcutTag(keyword: keyword)
                }
                if let shortcutNumber {
                    FogKeyCap("⌘\(shortcutNumber)")
                }
            }
        }
    }

    private var accessibilityText: String {
        let action = item.primaryAction.map { "，\($0.title)" } ?? ""
        let badge = item.badge.map { "，环境：\($0.text)" } ?? ""
        return "\(item.title)\(badge)，\(item.subtitle ?? "")\(action)"
    }

    @ViewBuilder
    private var selectionBackground: some View {
        if isSelected, drawsSelection {
            LauncherSelectionSurface()
        } else if isHovered, !isSelected {
            RoundedRectangle(cornerRadius: Metrics.rowCornerRadius, style: .continuous)
                .fill(Theme.rowHover)
        }
    }
}

/// Fog Stack 单列键盘选中浮卡面（92% 雾白 + 1pt 亮边 + 轻投影）。
struct LauncherSelectionSurface: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        RoundedRectangle(cornerRadius: Metrics.rowCornerRadius, style: .continuous)
            .fill(Theme.rowSelected)
            .overlay(
                RoundedRectangle(cornerRadius: Metrics.rowCornerRadius, style: .continuous)
                    .strokeBorder(Theme.rowSelectedBorder, lineWidth: 1)
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.24 : 0.05),
                radius: 8,
                x: 0,
                y: 2
            )
    }
}

/// 首页顶部常用应用胶囊：18pt 真实图标 + 单行名称 + 已固定项微弱 pin 标点；选中切换纯墨水实体胶囊。
struct PinnedAppPillView: View {
    let item: SearchItem
    let isSelected: Bool
    let isExpandedWidth: Bool
    let onExecute: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onExecute) {
            HStack(spacing: 6) {
                IconTile(icon: item.icon, size: 18)
                Text(item.title)
                    .font(Theme.pillLabelFont)
                    .foregroundStyle(isSelected ? Theme.pillActiveText : Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if item.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(isSelected ? Theme.pillActiveText.opacity(0.75) : Theme.tertiary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: isExpandedWidth ? .infinity : 148)
            .frame(height: Metrics.pinnedPillHeight)
            .background(
                RoundedRectangle(cornerRadius: Metrics.pinnedPillHeight / 2, style: .continuous)
                    .fill(pillBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Metrics.pinnedPillHeight / 2, style: .continuous)
                    .strokeBorder(isSelected ? .clear : Theme.pillIdleBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: Metrics.pinnedPillHeight / 2, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Metrics.pinnedPillHeight / 2, style: .continuous))
        }
        .buttonStyle(LauncherPressStyle())
        .onHover { isHovered = $0 }
        .animation(Motion.hoverEasing, value: isHovered)
        .animation(Motion.selectionGlide, value: isSelected)
        .help(item.subtitle.map { "\(item.title)\n\($0)" } ?? item.title)
        .accessibilityLabel("\(item.title)\(item.isPinned ? "，已固定" : "")，打开")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var pillBackground: Color {
        if isSelected { return Theme.pillActiveFill }
        if isHovered { return Theme.rowHover }
        return Theme.pillIdleFill
    }
}
