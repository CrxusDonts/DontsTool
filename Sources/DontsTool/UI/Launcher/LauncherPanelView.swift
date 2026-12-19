import AppKit
import DontsToolCore
import SwiftUI

/// 启动器唤起时的内部层次入场状态：默认 `isSettled = true`，确保静态预览与无障碍“减弱动态效果”下零延迟落位。
@MainActor
final class LauncherEntranceState: ObservableObject {
    @Published var isSettled = true

    func prepare() {
        guard !Motion.reduceMotion else {
            isSettled = true
            return
        }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isSettled = false
        }
    }

    func settle() {
        isSettled = true
    }
}

/// 启动器面板内容（骨架 `A · fog-pinned-list`）：
/// 54pt 搜索头 + Home 态顶部常用应用胶囊条 / 附着态预览卡 + 纯单列分组流 + ⌘K 叠卡抽屉 + 30pt 底栏 + Toast。
struct LauncherPanelView: View {
    @ObservedObject var model: LauncherPanelModel
    let searchField: SearchField
    @ObservedObject var settings: SettingsStore
    @ObservedObject var entranceState: LauncherEntranceState = LauncherEntranceState()
    let onOpenSettings: () -> Void
    var onOpenPluginsSettings: (() -> Void)? = nil
    var onPrefillExample: ((String) -> Void)? = nil
    var onRetrySearch: (() -> Void)? = nil
    let onExecute: (_ index: Int, _ secondary: Bool) -> Void
    var onExecutePinned: ((Int) -> Void)? = nil
    let onExecuteAction: (Int) -> Void
    let onClearQuery: () -> Void
    let onClearContent: () -> Void
    var onToggleContentPreview: (() -> Void)? = nil
    let onShowActions: () -> Void
    var onCopyFilePath: ((Int) -> Void)? = nil
    var onOpenUpdate: (() -> Void)? = nil
    var onDismissUpdate: (() -> Void)? = nil
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(spacing: 0) {
            SearchHeaderView(
                field: searchField,
                hotKeyDisplay: model.hotKeyDisplay,
                badge: model.queryBadge,
                hasQuery: !model.queryText.isEmpty,
                onClearQuery: onClearQuery,
                onOpenSettings: onOpenSettings
            )

            VStack(spacing: 0) {
                if model.isDefaultList, !model.pinnedApps.isEmpty {
                    PinnedAppStripView(
                        apps: model.pinnedApps,
                        focusTarget: model.focusTarget,
                        settings: settings,
                        onExecute: { index in
                            if let onExecutePinned {
                                onExecutePinned(index)
                            } else if let action = model.pinnedApp(at: index)?.primaryAction {
                                Task { @MainActor in try? await action.run() }
                            }
                        }
                    )
                    .transition(.opacity)
                    .offset(y: entranceState.isSettled || Motion.reduceMotion ? 0 : 7)
                    .scaleEffect(entranceState.isSettled || Motion.reduceMotion ? 1 : 0.985, anchor: .top)
                    .opacity(entranceState.isSettled || Motion.reduceMotion ? 1 : 0.18)
                    .animation(
                        Motion.reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84),
                        value: entranceState.isSettled
                    )
                }

                if let content = model.attachedContent {
                    ContentAttachmentView(
                        content: content,
                        attachedImage: model.attachedImage,
                        isExpanded: model.isContentPreviewExpanded,
                        expandedPreview: model.expandedContentPreview,
                        onToggleExpand: {
                            if let onToggleContentPreview {
                                onToggleContentPreview()
                            } else {
                                model.toggleContentPreview()
                            }
                        },
                        onClear: onClearContent
                    )
                    .transition(.opacity.combined(with: .offset(y: Motion.reduceMotion ? 0 : -6)))
                }

                resultList
                    .offset(y: entranceState.isSettled || Motion.reduceMotion ? 0 : 12)
                    .opacity(entranceState.isSettled || Motion.reduceMotion ? 1 : 0.16)
                    .animation(
                        Motion.reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.86).delay(0.025),
                        value: entranceState.isSettled
                    )
            }
            .clipped()
            .frame(maxHeight: .infinity)
            .scaleEffect(model.isActionPanelOpen && !Motion.reduceMotion ? 0.985 : 1)
            .opacity(model.isActionPanelOpen ? 0.55 : 1)
            .overlay {
                if model.isActionPanelOpen {
                    Theme.scrimDim
                        .contentShape(Rectangle())
                        .onTapGesture {
                            model.closeActionPanel()
                        }
                }
            }

            PanelFooterView(
                statusText: model.statusText,
                isWarning: model.statusIsWarning,
                isSearching: model.status.isSearching,
                isActionPanelOpen: model.isActionPanelOpen,
                onShowActions: onShowActions,
                hasActions: !model.actionItems.isEmpty,
                selectedItem: model.selectedItem,
                availableUpdateVersion: model.availableUpdateVersion,
                onOpenUpdate: onOpenUpdate,
                onDismissUpdate: onDismissUpdate,
                isComposing: model.isComposing,
                isDefaultList: model.isDefaultList,
                isInEmptyArgumentKeywordScope: model.isInEmptyArgumentKeywordScope,
                hasAttachment: model.attachedContent != nil,
                isPreviewExpanded: model.isContentPreviewExpanded
            )
        }
        .frame(width: Metrics.panelSize.width)
        .frame(maxHeight: .infinity)
        .background(panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.panelCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Metrics.panelCornerRadius, style: .continuous)
                .strokeBorder(reduceTransparency ? Theme.hairline : Theme.cardBorder, lineWidth: 1)
        )
        .overlay(alignment: .bottom) {
            if model.isActionPanelOpen {
                ActionPaletteView(
                    itemTitle: model.selectedItem?.title ?? "",
                    itemIcon: model.selectedItem?.icon,
                    actions: model.actionItems,
                    selectedIndex: model.selectedActionIndex,
                    onExecute: onExecuteAction
                )
                .padding(.horizontal, 8)
                .padding(.bottom, Metrics.footerHeight + 8)
                .transition(
                    .opacity.combined(with: .offset(y: Motion.reduceMotion ? 0 : 16))
                )
            }
        }
        .animation(Motion.paletteEasing, value: model.isActionPanelOpen)
        .animation(Motion.pinnedStripEasing, value: model.isDefaultList)
        .animation(Motion.contentEasing, value: model.attachedContent)
        .animation(Motion.contentEasing, value: model.isContentPreviewExpanded)
        .overlay(alignment: .bottom) { toast }
    }

    private var panelBackground: some View {
        ZStack {
            if !reduceTransparency {
                RoundedRectangle(cornerRadius: Metrics.panelCornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
            }
            RoundedRectangle(cornerRadius: Metrics.panelCornerRadius, style: .continuous)
                .fill(reduceTransparency ? Theme.card : Theme.cardFrost)
        }
    }

    private var resultList: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                if model.emptyPresentation != .none {
                    emptyPresentationView(model.emptyPresentation)
                } else {
                    VStack(spacing: Metrics.listSpacing) {
                        ForEach(Array(model.sections.enumerated()), id: \.element.id) { sectionIndex, section in
                            sectionHeader(section)
                                .padding(.top, sectionIndex == 0 ? 4 : 10)
                                .id("section-\(section.group.rawValue)")

                            ForEach(Array(section.items.enumerated()), id: \.element.id) { offset, item in
                                let index = section.startIndex + offset
                                ResultRowView(
                                    item: item,
                                    keyword: item.keyword,
                                    shortcutNumber: index < 9 ? index + 1 : nil,
                                    isSelected: model.focusTarget == .list(index),
                                    drawsSelection: false,
                                    onExecute: { onExecute(index, false) },
                                    onSecondaryExecute: { onExecute(index, true) },
                                    onCopyFilePath: onCopyFilePath.map { action in { action(index) } }
                                )
                                .id(item.id)
                                .anchorPreference(key: SelectionBoundsKey.self, value: .bounds) { [item.id: $0] }
                            }
                        }
                    }
                    .padding(.horizontal, Metrics.listHorizontalInset)
                    .padding(.vertical, Metrics.listVerticalInset)
                    .backgroundPreferenceValue(SelectionBoundsKey.self) { bounds in
                        GeometryReader { geometry in
                            if case .list(let listIndex) = model.focusTarget,
                               let id = model.item(at: listIndex)?.id,
                               let anchor = bounds[id] {
                                let frame = geometry[anchor]
                                LauncherSelectionSurface()
                                    .frame(width: frame.width, height: frame.height)
                                    .offset(x: frame.minX, y: frame.minY)
                                    .animation(Motion.selectionGlide, value: model.focusTarget)
                            }
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .onChange(of: model.focusTarget) { _, target in
                guard case .list(let index) = target,
                      let id = model.item(at: index)?.id else { return }
                withAnimation(Motion.listEasing) {
                    proxy.scrollTo(id)
                }
            }
            .onChange(of: model.scrollResetToken) { _, _ in
                guard let first = model.sections.first else { return }
                proxy.scrollTo("section-\(first.group.rawValue)", anchor: .top)
            }
            .onChange(of: model.listRefreshToken) { _, _ in
                guard !model.shouldResetScrollToTop,
                      case .list(let index) = model.focusTarget,
                      let id = model.item(at: index)?.id else { return }
                // 原地刷新（如 keepPanelOpen 杀进程/关标签）保持当前视口位置，不跳回顶部。
                proxy.scrollTo(id)
            }
        }
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    private func sectionHeader(_ section: LauncherPanelModel.Section) -> some View {
        if model.attachedContent != nil {
            FogSectionHeader(prefix: "actions", title: "可用操作")
                .padding(.horizontal, Metrics.captionHorizontalInset)
                .padding(.vertical, Metrics.captionVerticalInset)
        } else {
            GroupHeader(group: section.group, isDefaultList: model.isDefaultList)
        }
    }

    @ViewBuilder
    private func emptyPresentationView(_ presentation: LauncherEmptyPresentation) -> some View {
        switch presentation {
        case .none:
            EmptyView()
        case .loading(let providerName):
            loadingPlaceholderView(providerName: providerName)
        case .emptyQueryHint(let hint):
            emptyQueryHintView(hint)
        case .error(let notice):
            pluginErrorView(notice)
        case .noMatches:
            noMatchesView
        }
    }

    private func loadingPlaceholderView(providerName: String?) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在查询 \(providerName ?? "插件")…")
                    .font(Theme.bodyFont)
                    .foregroundStyle(Theme.secondary)
            }
            Text("继续输入可中断当前查询")
                .font(Theme.rowSubtitleFont)
                .foregroundStyle(Theme.tertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 88)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func emptyQueryHintView(_ hint: EmptyQueryHint) -> some View {
        VStack(spacing: 10) {
            FogOrganicSwatchCard(
                swatch: hint.tint.organicSwatch ?? .mist,
                symbol: hint.symbol ?? "magnifyingglass",
                symbolSize: 18,
                cornerRadius: Metrics.organicInsetRadius
            )
            .frame(width: 40, height: 40)

            VStack(spacing: 3) {
                Text(hint.title)
                    .font(Theme.rowTitleFont)
                    .foregroundStyle(Theme.ink)
                if let subtitle = hint.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
            }

            if !hint.examples.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(hint.examples.prefix(3)), id: \.self) { example in
                        Button {
                            if let onPrefillExample {
                                onPrefillExample(example)
                            } else {
                                model.submit(example)
                            }
                        } label: {
                            FogPillBadge(
                                "试试：\(example)",
                                systemImage: "arrow.turn.down.right",
                                style: .frost,
                                compact: true
                            )
                        }
                        .buttonStyle(LauncherPressStyle())
                        .accessibilityLabel("尝试示例查询：\(example)")
                    }
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 144)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func pluginErrorView(_ notice: ProviderStatusNotice) -> some View {
        let isPermissionOrConfig = notice.kind == .permissionOrConfig
        let title: String = switch notice.kind {
        case .timeout: "插件响应超时"
        case .error: "无法获取插件结果"
        case .permissionOrConfig: "需要权限或配置"
        case .info: "暂无可用结果"
        }

        return VStack(spacing: 10) {
            FogOrganicSwatchCard(
                swatch: isPermissionOrConfig ? .oat : .blush,
                symbol: isPermissionOrConfig ? "hand.raised" : "exclamationmark.triangle",
                symbolSize: 18,
                cornerRadius: Metrics.organicInsetRadius
            )
            .frame(width: 40, height: 40)

            VStack(spacing: 3) {
                Text(title)
                    .font(Theme.rowTitleFont)
                    .foregroundStyle(Theme.ink)
                Text(notice.message)
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                Button("重新查询") {
                    if let onRetrySearch {
                        onRetrySearch()
                    } else {
                        model.submit(model.queryText)
                    }
                }
                .buttonStyle(FogSecondaryButtonStyle(compact: true))

                if notice.providerID?.hasPrefix("plugin.") == true || isPermissionOrConfig {
                    Button("插件设置") {
                        if let onOpenPluginsSettings {
                            onOpenPluginsSettings()
                        } else {
                            onOpenSettings()
                        }
                    }
                    .buttonStyle(FogSecondaryButtonStyle(compact: true))
                }
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, minHeight: 148)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var noMatchesView: some View {
        VStack(spacing: 10) {
            FogOrganicSwatchCard(
                swatch: model.attachedContent != nil ? .oat : .mist,
                symbol: model.attachedContent != nil ? "line.3.horizontal.decrease" : "magnifyingglass",
                symbolSize: 18,
                cornerRadius: Metrics.organicInsetRadius
            )
            .frame(width: 40, height: 40)

            VStack(spacing: 3) {
                Text(model.attachedContent != nil ? "没有匹配的操作" : "没有找到匹配结果")
                    .font(Theme.rowTitleFont)
                    .foregroundStyle(Theme.ink)
                Text(model.attachedContent != nil ? "清空筛选词，或在设置中启用相关工具" : "试试应用名称、算式、拼音，或 json 等关键词")
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 128)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var toast: some View {
        if let message = model.toastMessage {
            ToastView(message: message)
                .padding(.bottom, Metrics.toastBottomInset)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .animation(Motion.enterEasing, value: model.toastMessage)
        }
    }
}

private struct SelectionBoundsKey: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]

    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

/// 首页顶部常用应用胶囊条（5–6 颗）：支持手动固定 pin 标点 + Frecency 智能常用排序切换。
private struct PinnedAppStripView: View {
    let apps: [SearchItem]
    let focusTarget: LauncherFocusTarget
    @ObservedObject var settings: SettingsStore
    let onExecute: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("常用应用")
                    .font(Theme.groupCaptionFont)
                    .foregroundStyle(Theme.tertiary)

                Text("·")
                    .font(Theme.groupCaptionFont)
                    .foregroundStyle(Theme.tertiary)

                FogDropdownMenu(
                    alignment: .leading,
                    minWidth: 144,
                    accessibilityLabel: "应用排序：\(settings.applicationSortOrder.displayName)",
                    items: {
                        SettingsStore.ApplicationSortOrder.allCases.map { order in
                            .action(
                                id: order.rawValue,
                                title: order.displayName,
                                isSelected: settings.applicationSortOrder == order
                            ) {
                                settings.setApplicationSortOrder(order)
                            }
                        }
                    }
                ) { isOpen in
                    HStack(spacing: 3) {
                        Text(settings.applicationSortOrder.displayName)
                            .font(Theme.groupCaptionFont)
                        Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8.5, weight: .medium))
                    }
                    .foregroundStyle(isOpen ? Theme.ink : Theme.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        isOpen ? Theme.rowSelected : Color.clear,
                        in: Capsule()
                    )
                    .contentShape(Capsule())
                }
                .fixedSize()

                Spacer(minLength: 8)
            }
            .frame(height: Metrics.pinnedStripHeaderHeight)
            .padding(.horizontal, 4)

            HStack(spacing: Metrics.pinnedPillSpacing) {
                ForEach(Array(apps.enumerated()), id: \.element.id) { index, item in
                    PinnedAppPillView(
                        item: item,
                        isSelected: focusTarget == .pinned(index),
                        isExpandedWidth: apps.count >= 4,
                        onExecute: { onExecute(index) }
                    )
                }
                if apps.count < 4 {
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, Metrics.panelHorizontalInset)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }
}

/// 54pt 搜索头：`//` 品牌标尺 + 17pt SearchField + 清空 / 作用域胶囊 / 热键帽 / 设置按钮。
struct SearchHeaderView: View {
    let field: SearchField
    let hotKeyDisplay: String
    let badge: String?
    let hasQuery: Bool
    let onClearQuery: () -> Void
    let onOpenSettings: () -> Void

    @State private var isSettingsHovered = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.tertiary)
                .accessibilityHidden(true)

            SearchFieldRepresentable(field: field)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 6) {
                if hasQuery {
                    Button(action: onClearQuery) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.tertiary)
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("清空")
                    .accessibilityLabel("清空搜索词")
                }
                if let badge {
                    FogPillBadge(badge, style: .organic(.mist), compact: true)
                }
                FogKeyCap(hotKeyDisplay)
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(Theme.secondary)
                        .frame(width: Metrics.gearButtonSize, height: Metrics.gearButtonSize)
                        .background(
                            isSettingsHovered ? Theme.rowHover : .clear,
                            in: RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isSettingsHovered = $0 }
                .animation(Motion.hoverEasing, value: isSettingsHovered)
                .help("设置")
                .accessibilityLabel("打开设置")
            }
            .padding(.leading, 10)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(Theme.hairline)
                    .frame(width: 0.5, height: 18)
            }
        }
        .padding(.horizontal, Metrics.panelHorizontalInset)
        .frame(height: Metrics.headerHeight)
        .overlay(alignment: .bottom) {
            Theme.hairline.frame(height: 0.5)
        }
    }
}

/// ⌘V 粘贴附着态预览卡片：Sage / Oat / Mist 有机渐变嵌块 + 时间戳/Base64 原地解码微胶囊 + Tab 预览展开。
private struct ContentAttachmentView: View {
    let content: ContentDescriptor
    let attachedImage: AIImageAttachment?
    let isExpanded: Bool
    let expandedPreview: (text: String, truncated: Bool)?
    let onToggleExpand: () -> Void
    let onClear: () -> Void

    private var swatchSpec: (swatch: Theme.OrganicSwatch, symbol: String) {
        switch content.kind {
        case .json: (.oat, "curlybraces")
        case .url: (.mist, "link")
        case .timestamp: (.sage, "clock")
        case .image: (.mist, "photo")
        case .text:
            content.base64DecodedPreview != nil ? (.sage, "lock.open") : (.oat, "text.alignleft")
        }
    }

    private var usesMonospacedPreview: Bool {
        switch content.kind {
        case .json, .url, .timestamp: true
        case .image, .text: content.base64DecodedPreview != nil
        }
    }

    var body: some View {
        FogSurface(cornerRadius: Metrics.paneCornerRadius, showsShadow: false) {
            VStack(alignment: .leading, spacing: 8) {
                if content.kind == .image, let attachedImage, let nsImage = NSImage(data: attachedImage.data) {
                    imageAttachmentBody(nsImage: nsImage)
                } else {
                    textAttachmentBody
                }
            }
            .padding(12)
        }
        .padding(.horizontal, Metrics.panelHorizontalInset)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("已附加\(content.displayTitle)，\(content.summary)")
    }

    @ViewBuilder
    private func imageAttachmentBody(nsImage: NSImage) -> some View {
        HStack(spacing: 10) {
            Button(action: onToggleExpand) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 48, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Theme.cardBorder, lineWidth: 0.75)
                    )
            }
            .buttonStyle(.plain)
            .help("点击或按 Tab 展开大图预览")

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(content.displayTitle)
                        .font(Theme.rowTitleFont)
                        .foregroundStyle(Theme.ink)
                    Text(content.summary)
                        .font(Theme.monoCaptionFont)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                }
                Text(isExpanded ? "按 Tab 或 Esc 收起大图预览" : content.preview)
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.tertiary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            previewToggleButton
            clearButton
        }

        if isExpanded {
            Image(nsImage: nsImage)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .frame(height: 156)
                .padding(6)
                .background(Theme.fogDeep.opacity(0.65), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Theme.hairline, lineWidth: 0.5)
                )
        }
    }

    @ViewBuilder
    private var textAttachmentBody: some View {
        HStack(spacing: 10) {
            FogOrganicSwatchCard(
                swatch: swatchSpec.swatch,
                symbol: swatchSpec.symbol,
                symbolSize: 13,
                cornerRadius: 8
            )
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(content.displayTitle)
                        .font(Theme.rowTitleFont)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)

                    Text(content.summary)
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)

                    if let hint = content.timestampHint {
                        FogPillBadge("→ \(hint)", style: .organic(.sage), compact: true)
                    } else if let decoded = content.base64DecodedPreview {
                        FogPillBadge("→ \(decoded)", style: .organic(.sage), compact: true)
                            .frame(maxWidth: 220, alignment: .leading)
                    }
                }

                if !isExpanded {
                    Button(action: onToggleExpand) {
                        Text(content.preview)
                            .font(usesMonospacedPreview ? Theme.monoCaptionFont : Theme.rowSubtitleFont)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("点击或按 Tab 展开完整预览")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            previewToggleButton
            clearButton
        }

        if isExpanded, let expanded = expandedPreview {
            VStack(alignment: .leading, spacing: 4) {
                ScrollView(.vertical) {
                    Text(expanded.text)
                        .font(usesMonospacedPreview ? Theme.monoCaptionFont : Theme.bodyFont)
                        .foregroundStyle(Theme.ink)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                }
                .frame(height: 112)
                .background(Theme.fogDeep.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Theme.hairline, lineWidth: 0.5)
                )

                if expanded.truncated {
                    Text("已截取前 8,000 个字符用于预览，执行下方操作将在工具窗口中带入完整内容")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.tertiary)
                }
            }
        }
    }

    private var previewToggleButton: some View {
        Button(action: onToggleExpand) {
            HStack(spacing: 4) {
                Text(isExpanded ? "收起" : "预览")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                FogKeyCap("⇥")
            }
            .padding(.horizontal, 7)
            .frame(height: 24)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.controlFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Theme.controlSubtleBorder, lineWidth: 0.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(LauncherPressStyle())
        .help(isExpanded ? "收起内容预览（Tab / Esc）" : "展开查看完整预览（Tab）")
        .accessibilityLabel(isExpanded ? "收起内容预览" : "展开内容预览")
    }

    private var clearButton: some View {
        Button(action: onClear) {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 13.5))
                .foregroundStyle(Theme.tertiary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("移除内容（Esc）")
        .accessibilityLabel("移除附加内容")
    }
}

/// 复用已验证键盘/IME 行为的 AppKit 搜索框。
struct SearchFieldRepresentable: NSViewRepresentable {
    let field: SearchField

    func makeNSView(context: Context) -> SearchField {
        field
    }

    func updateNSView(_ nsView: SearchField, context: Context) {}
}

/// 根据当前展示的分组与屏幕可用高度计算启动器面板理想高度，保持顶部边缘固定、消除多余空白。
@MainActor
enum LauncherPanelLayout {
    static func preferredHeight(
        for model: LauncherPanelModel,
        currentHeight: CGFloat = Metrics.panelSize.height,
        visibleFrameHeight: CGFloat? = nil
    ) -> CGFloat {
        let maxAllowed = visibleFrameHeight.map { Metrics.launcherMaxHeight(for: $0) }
            ?? Metrics.currentLauncherMaxHeight()

        // 中文输入法组词期间保持窗口高度稳定，避免随 marked text 上下抖动。
        if model.isComposing {
            return clamped(currentHeight, maxHeight: maxAllowed)
        }

        let attachmentHeight: CGFloat = if let attached = model.attachedContent {
            if model.isContentPreviewExpanded {
                attached.kind == .image ? 226 : Metrics.attachmentExpandedHeight
            } else {
                Metrics.attachmentBarHeight
            }
        } else {
            0
        }

        let pinnedStripHeight: CGFloat = if model.isDefaultList, !model.pinnedApps.isEmpty {
            Metrics.pinnedStripHeaderHeight + Metrics.pinnedPillHeight + 20
        } else {
            0
        }

        let chromeHeight = Metrics.headerHeight
            + Metrics.footerHeight
            + attachmentHeight
            + pinnedStripHeight

        let bodyHeight: CGFloat
        switch model.emptyPresentation {
        case .loading:
            bodyHeight = 88
        case .emptyQueryHint:
            bodyHeight = 144
        case .error:
            bodyHeight = 148
        case .noMatches:
            bodyHeight = 152
        case .none:
            if model.sections.isEmpty {
                bodyHeight = 0
            } else {
                var total = Metrics.listVerticalInset * 2 + 4
                var childCount = 0
                for (sectionIndex, section) in model.sections.enumerated() {
                    total += sectionIndex == 0 ? 4 : 10
                    total += Metrics.sectionHeaderHeight
                    childCount += 1
                    total += CGFloat(section.items.count) * Metrics.rowHeight
                    childCount += section.items.count
                }
                if childCount > 1 {
                    total += CGFloat(childCount - 1) * Metrics.listSpacing
                }
                bodyHeight = total
            }
        }

        var requiredHeight = chromeHeight + bodyHeight

        if model.isActionPanelOpen && !model.actionItems.isEmpty {
            let visibleActionCount = min(9, model.actionItems.count)
            let rowsHeight = CGFloat(visibleActionCount) * Metrics.drawerRowHeight
                + CGFloat(max(0, visibleActionCount - 1)) * 2
            let drawerHeight = 42 + rowsHeight + 18
            let minForDrawer = Metrics.headerHeight + 20 + drawerHeight + Metrics.footerHeight + 8
            requiredHeight = max(requiredHeight, minForDrawer)
        }

        return clamped(ceil(requiredHeight), maxHeight: maxAllowed)
    }

    private static func clamped(_ height: CGFloat, maxHeight: CGFloat) -> CGFloat {
        min(maxHeight, max(Metrics.minPanelHeight, height))
    }
}
