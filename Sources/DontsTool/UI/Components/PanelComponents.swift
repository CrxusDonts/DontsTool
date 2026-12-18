import AppKit
import DontsToolCore
import SwiftUI

struct LauncherPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !Motion.reduceMotion ? 0.985 : 1)
            .animation(Motion.pressEasing, value: configuration.isPressed)
    }
}

/// 键盘键帽：↑↓、↵、esc 等，委托至 FogKeyCap。
struct KeyCap: View {
    let text: String
    var inverted: Bool = false

    var body: some View {
        FogKeyCap(text, inverted: inverted)
    }
}

/// 结果行右侧的主动作提示：Fog Stack 纯墨水实体胶囊（Light #1C1D1F / Dark #F1F2F3）。
struct ActionCapsule: View {
    let title: String
    var shortcut: String = "↵"
    var isPrimaryInk: Bool = true

    var body: some View {
        HStack(spacing: 5) {
            Text(title)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(title)
                .font(Theme.capsuleFont)
                .foregroundStyle(isPrimaryInk ? Theme.pillActiveText : Theme.secondary)
            FogKeyCap(shortcut, inverted: isPrimaryInk)
        }
        .padding(.horizontal, isPrimaryInk ? 9 : 6)
        .padding(.vertical, isPrimaryInk ? 4 : 2)
        .background {
            if isPrimaryInk {
                Capsule().fill(Theme.pillActiveFill)
            } else {
                Capsule()
                    .fill(Theme.controlFill)
                    .overlay(Capsule().strokeBorder(Theme.controlSubtleBorder, lineWidth: 0.5))
            }
        }
        .fixedSize()
    }
}

/// 关键词工具的等宽小写标签：json、tr 等，雾面胶囊质感。
struct ShortcutTag: View {
    let keyword: String

    var body: some View {
        Text(keyword)
            .font(Theme.keycapFont)
            .foregroundStyle(Theme.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Theme.controlFill, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Theme.controlSubtleBorder, lineWidth: 0.5)
            )
            .fixedSize()
    }
}

/// 22pt 克制图标：应用/文件用真实图标，内置工具符号配极淡 fogDeep 圆角底托（单色线形，零强裁剪）。
struct IconTile: View {
    let icon: ItemIcon
    var size: CGFloat = Metrics.iconSize
    var symbolSize: CGFloat = 12.5
    var glyphSize: CGFloat = 10

    var body: some View {
        Group {
            switch icon {
            case .application(let path), .file(let path):
                Image(nsImage: FileIconImage.image(for: path))
                    .resizable()
                    .scaledToFit()
            case .symbol(let name, _):
                ZStack {
                    RoundedRectangle(cornerRadius: Metrics.iconCornerRadius, style: .continuous)
                        .fill(Theme.fogDeep.opacity(0.65))
                    Image(systemName: name)
                        .font(.system(size: symbolSize, weight: .medium))
                        .foregroundStyle(Theme.ink.opacity(0.84))
                }
            case .glyph(let text, _):
                ZStack {
                    RoundedRectangle(cornerRadius: Metrics.iconCornerRadius, style: .continuous)
                        .fill(Theme.fogDeep.opacity(0.65))
                    Text(text)
                        .font(.system(size: glyphSize, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.ink.opacity(0.84))
                }
            case .image(let path):
                if let image = FileIconImage.pluginImage(for: path) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.iconCornerRadius, style: .continuous))
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: Metrics.iconCornerRadius, style: .continuous)
                            .fill(Theme.fogDeep.opacity(0.65))
                        Image(systemName: "puzzlepiece.extension")
                            .font(.system(size: symbolSize, weight: .medium))
                            .foregroundStyle(Theme.ink.opacity(0.84))
                    }
                }
            }
        }
        .frame(width: size, height: size)
    }
}

/// 分组标题：小写 SF Mono + `//` 印刷标尺。
struct GroupHeader: View {
    let group: ResultGroup
    let isDefaultList: Bool

    var body: some View {
        FogSectionHeader(prefix: registration.prefix, title: registration.title)
            .padding(.horizontal, Metrics.captionHorizontalInset)
            .padding(.vertical, Metrics.captionVerticalInset)
    }

    private var registration: (prefix: String, title: String) {
        switch group {
        case .instant:
            ("instant", "即时结果")
        case .app:
            ("apps", "应用")
        case .tool:
            ("tools", isDefaultList ? "工具与入口" : "工具")
        case .shortcut:
            ("shortcuts", "快捷入口")
        case .file:
            ("files", "文件")
        case .web:
            ("web", "网页搜索")
        }
    }
}

/// 30pt 底栏：品牌名 + 动态状态/更新胶囊 + 上下文键位图例。
struct PanelFooterView: View {
    let statusText: String?
    let isWarning: Bool
    var isSearching: Bool = false
    let isActionPanelOpen: Bool
    var onShowActions: (() -> Void)? = nil
    var hasActions = true
    var selectedItem: SearchItem? = nil
    var availableUpdateVersion: String? = nil
    var onOpenUpdate: (() -> Void)? = nil
    var onDismissUpdate: (() -> Void)? = nil
    var isComposing: Bool = false
    var isDefaultList: Bool = true
    var isInEmptyArgumentKeywordScope: Bool = false
    var hasAttachment: Bool = false
    var isPreviewExpanded: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                Text("DontsTool")
                    .font(Theme.footerFont.weight(.medium))
                    .foregroundStyle(Theme.tertiary)
                    .fixedSize()
                if isActionPanelOpen {
                    footerSeparator
                    Text("操作")
                        .font(Theme.footerFont)
                        .foregroundStyle(Theme.tertiary)
                } else if isComposing {
                    footerSeparator
                    Text("输入完成后搜索")
                        .font(Theme.footerFont)
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                } else if isSearching {
                    footerSeparator
                    FogSearchingPulseDot()
                    Text(statusText ?? "正在搜索…")
                        .font(Theme.footerFont)
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else if let statusText {
                    footerSeparator
                    Text(statusText)
                        .font(Theme.footerFont)
                        .foregroundStyle(isWarning ? Theme.statusWarning : Theme.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else if let availableUpdateVersion {
                    updatePill(version: availableUpdateVersion)
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                if isActionPanelOpen {
                    legend(keys: ["↑↓"], label: "选择")
                    spacerDot
                    legend(keys: ["⌘1–9"], label: "直达")
                    spacerDot
                    legend(keys: ["↵"], label: "执行")
                    spacerDot
                    legend(keys: ["esc"], label: "收起")
                } else if hasAttachment {
                    legend(keys: ["tab"], label: isPreviewExpanded ? "收起" : "预览")
                    spacerDot
                    legend(keys: ["↵"], label: "执行")
                    spacerDot
                    legend(keys: ["⌘⎋"], label: "首页")
                    spacerDot
                    legend(keys: ["esc"], label: "返回")
                } else if isInEmptyArgumentKeywordScope,
                          let item = selectedItem,
                          item.resolvedSecondaryAction != nil || item.copyTargetAction != nil {
                    dynamicSelectionLegends(for: item, trailingExitKey: "⌫", trailingExitLabel: "返回")
                } else if isInEmptyArgumentKeywordScope, let item = selectedItem {
                    legend(keys: ["↵"], label: Self.compactActionLabel(item.primaryAction?.title, fallback: "执行"))
                    spacerDot
                    actionDrawerButton
                    spacerDot
                    legend(keys: ["⌫"], label: "退回首页")
                } else if isInEmptyArgumentKeywordScope {
                    legend(keys: ["⌫"], label: "退回首页")
                    spacerDot
                    legend(keys: ["⌘⎋"], label: "首页")
                    spacerDot
                    legend(keys: ["esc"], label: "清空")
                } else if selectedItem?.fileAction(.copyPath) != nil {
                    legend(keys: ["↵"], label: "打开")
                    if selectedItem?.fileAction(.reveal) != nil {
                        spacerDot
                        legend(keys: ["⌘↵"], label: "定位")
                    }
                    spacerDot
                    legend(keys: ["⌘⇧C"], label: "复制路径")
                    spacerDot
                    actionDrawerButton
                } else if !isDefaultList,
                          let item = selectedItem,
                          item.resolvedSecondaryAction != nil || item.copyTargetAction != nil {
                    dynamicSelectionLegends(for: item)
                } else if isDefaultList {
                    legend(keys: ["←→"], label: "应用")
                    spacerDot
                    legend(keys: ["↑↓"], label: "选择")
                    spacerDot
                    legend(keys: ["⌘1–9"], label: "直达")
                    spacerDot
                    actionDrawerButton
                    spacerDot
                    legend(keys: ["esc"], label: "关闭")
                } else {
                    legend(keys: ["↑↓"], label: "选择")
                    spacerDot
                    legend(keys: ["↵"], label: "执行")
                    spacerDot
                    actionDrawerButton
                    spacerDot
                    legend(keys: ["esc"], label: "清空")
                }
            }
            .layoutPriority(1)
        }
        .padding(.horizontal, Metrics.panelHorizontalInset)
        .frame(height: Metrics.footerHeight)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 0.5) }
    }

    @ViewBuilder
    private func dynamicSelectionLegends(
        for item: SearchItem,
        trailingExitKey: String = "esc",
        trailingExitLabel: String = "清空"
    ) -> some View {
        let primaryLabel = Self.compactActionLabel(item.primaryAction?.title, fallback: "执行")
        let secondary = item.resolvedSecondaryAction
        let copyTarget = item.copyTargetAction
        let showsDistinctCopyTarget = copyTarget != nil && copyTarget?.id != secondary?.id

        legend(keys: ["↵"], label: primaryLabel)
        if let secondary {
            spacerDot
            legend(keys: ["⌘↵"], label: Self.compactActionLabel(secondary.title, fallback: "次动作"))
        }
        if showsDistinctCopyTarget, let copyTarget {
            spacerDot
            legend(keys: ["⌘⇧C"], label: copyTarget.isCopyURLAction ? "复制网址" : "复制路径")
        }
        spacerDot
        actionDrawerButton
        spacerDot
        legend(keys: [trailingExitKey], label: trailingExitLabel)
    }

    static func compactActionLabel(_ raw: String?, fallback: String) -> String {
        guard let raw else { return fallback }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallback }
        let normalized = trimmed
            .replacingOccurrences(of: "（", with: "(")
            .split(separator: "(").first.map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? trimmed
        let mappings: [String: String] = [
            "在访达中显示": "访达显示",
            "结束进程": "结束",
            "关闭标签页": "关闭标签",
            "切换标签页": "切换",
            "发送给 AI": "发送",
            "预填暂不发送": "预填",
            "复制当前路径": "复制路径",
            "在默认浏览器打开": "打开",
            "打开链接": "打开",
            "在终端中打开": "终端打开",
            "用 IDEA 打开": "IDEA 打开",
            "用 OpenIDEA 打开": "OpenIDEA"
        ]
        if let mapped = mappings[normalized] {
            return mapped
        }
        if (normalized.hasPrefix("在") || normalized.hasPrefix("用")) && normalized.hasSuffix("打开") {
            return "打开"
        }
        if normalized.count <= 4 {
            return normalized
        }
        return String(normalized.prefix(4))
    }

    private var footerSeparator: some View {
        Text("·")
            .font(Theme.monoCaptionFont)
            .foregroundStyle(Theme.tertiary)
    }

    private var spacerDot: some View {
        Text("·")
            .font(Theme.monoCaptionFont)
            .foregroundStyle(Theme.tertiary.opacity(0.5))
    }

    private var actionDrawerButton: some View {
        Button { onShowActions?() } label: {
            legend(keys: ["⌘K"], label: "操作")
        }
        .buttonStyle(.plain)
        .disabled(!hasActions)
        .help("查看当前结果的所有操作（⌘K）")
        .accessibilityLabel("查看所有操作")
    }

    private func updatePill(version: String) -> some View {
        HStack(spacing: 4) {
            Button {
                onOpenUpdate?()
            } label: {
                HStack(spacing: 4) {
                    FogStatusDot(tone: .ready, size: 5)
                    Text("v\(version) 可更新")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("发现新版本 \(version)，点击查看更新并安装")
            .accessibilityLabel("发现新版本 \(version)，点击查看更新")

            Button {
                onDismissUpdate?()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(Theme.tertiary)
                    .frame(width: 14, height: 14)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("暂时隐藏此版本更新提示")
            .accessibilityLabel("暂时隐藏新版本 \(version) 提示")
        }
        .padding(.leading, 7)
        .padding(.trailing, 3)
        .padding(.vertical, 2)
        .background(Theme.fogDeep, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 0.5))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func legend(keys: [String], label: String) -> some View {
        HStack(spacing: 4) {
            HStack(spacing: 2) {
                ForEach(keys, id: \.self) { FogKeyCap($0) }
            }
            Text(label)
                .font(Theme.footerFont)
                .foregroundStyle(Theme.tertiary)
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// ⌘K 底部升起磨砂白边叠卡动作抽屉（18pt 圆角 + 顶部 6pt 半透明背卡边缘）。
struct ActionPaletteView: View {
    let itemTitle: String
    var itemIcon: ItemIcon? = nil
    let actions: [ItemAction]
    let selectedIndex: Int
    let onExecute: (Int) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack(alignment: .top) {
            // 后方露出 6pt 半透明叠卡边缘，暗示抽屉叠于主列表之上。
            FogSurface(cornerRadius: Metrics.drawerCornerRadius, elevated: false, showsShadow: false) {
                Color.clear.frame(height: 44)
            }
            .scaleEffect(0.95, anchor: .top)
            .opacity(colorScheme == .dark ? 0.5 : 0.6)
            .offset(y: -6)
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            FogSurface(
                cornerRadius: Metrics.drawerCornerRadius,
                elevated: true,
                showsShadow: true,
                shadowRadius: 24,
                shadowY: 8
            ) {
                VStack(alignment: .leading, spacing: 0) {
                    drawerHeader
                    Theme.hairline.frame(height: 0.5)
                    actionList
                        .padding(6)
                }
            }
        }
        .padding(.top, 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("操作抽屉：\(itemTitle)")
    }

    private var drawerHeader: some View {
        HStack(spacing: 8) {
            Text("操作")
                .font(Theme.groupCaptionFont)
                .foregroundStyle(Theme.tertiary)
            if let itemIcon {
                IconTile(icon: itemIcon, size: 16, symbolSize: 10.5, glyphSize: 8.5)
            }
            if !itemTitle.isEmpty {
                Text(itemTitle)
                    .font(Theme.windowTitleFont)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 8)
            FogKeyCap("⌘K")
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
    }

    @ViewBuilder
    private var actionList: some View {
        if actions.count > 9 {
            ScrollView(.vertical) {
                actionRows
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: 9 * Metrics.drawerRowHeight + 16)
        } else {
            actionRows
        }
    }

    private var actionRows: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(actions.enumerated()), id: \.offset) { index, action in
                ActionPaletteRow(
                    action: action,
                    index: index,
                    nativeShortcut: nativeShortcut(for: action, at: index),
                    isSelected: index == selectedIndex,
                    onExecute: { onExecute(index) }
                )
            }
        }
    }

    private func nativeShortcut(for action: ItemAction, at index: Int) -> String? {
        if index == 0 { return "↵" }
        if action.fileAction == .reveal { return "⌘↵" }
        if action.isCopyTargetAction { return "⌘⇧C" }
        if index == 1, !actions.contains(where: { $0.fileAction == .reveal }) {
            return "⌘↵"
        }
        return nil
    }
}

private struct ActionPaletteRow: View {
    let action: ItemAction
    let index: Int
    let nativeShortcut: String?
    let isSelected: Bool
    let onExecute: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: onExecute) {
            HStack(spacing: 10) {
                Image(systemName: action.symbol ?? "arrow.up.forward.app")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 18)
                    .foregroundStyle(isSelected ? Theme.pillActiveText : Theme.secondary)
                Text(action.title)
                    .font(Theme.rowTitleFont)
                    .foregroundStyle(isSelected ? Theme.pillActiveText : Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    if action.refreshesResults {
                        Text("↻")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(isSelected ? Theme.pillActiveText.opacity(0.75) : Theme.tertiary)
                            .help("执行后保持面板并原地刷新")
                    }
                    if index < 9 {
                        FogKeyCap("⌘\(index + 1)", inverted: isSelected)
                    }
                    if let nativeShortcut {
                        FogKeyCap(nativeShortcut, inverted: isSelected)
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: Metrics.drawerRowHeight)
            .background(rowBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(LauncherPressStyle())
        .onHover { isHovered = $0 }
        .animation(Motion.hoverEasing, value: isHovered)
        .animation(Motion.paletteEasing, value: isSelected)
        .accessibilityLabel(action.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var rowBackground: Color {
        if isSelected { return Theme.pillActiveFill }
        if isHovered { return Theme.rowHover }
        return .clear
    }
}

/// 复制/执行反馈 Toast：Fog Stack 高不透明度磨砂胶囊。
struct ToastView: View {
    let message: String

    var body: some View {
        FogSurface(
            cornerRadius: Metrics.toastCornerRadius,
            elevated: true,
            showsShadow: true,
            shadowRadius: 12,
            shadowY: 5
        ) {
            HStack(spacing: 7) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.statusReady)
                Text(message)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message)
        .accessibilityAddTraits(.isStaticText)
    }
}

/// 翻译/搜索进行中的转圈指示。
struct ProgressSpinner: View {
    var body: some View {
        ProgressView()
            .controlSize(.small)
    }
}

/// 独立隔离的搜索脉冲圆点：将 `repeatForever` 动画作用域锁在圆点自身，避免污染底栏文本与键帽布局事务。
private struct FogSearchingPulseDot: View {
    @State private var isDimmed = false

    var body: some View {
        Circle()
            .fill(Theme.tertiary)
            .frame(width: 5, height: 5)
            .opacity(isDimmed && !Motion.reduceMotion ? 0.35 : 1)
            .animation(
                Motion.reduceMotion
                    ? nil
                    : .easeInOut(duration: 0.7).repeatForever(autoreverses: true),
                value: isDimmed
            )
            .onAppear {
                if !Motion.reduceMotion {
                    isDimmed = true
                }
            }
            .onDisappear {
                isDimmed = false
            }
    }
}
