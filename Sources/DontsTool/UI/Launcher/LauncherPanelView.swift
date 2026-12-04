import AppKit
import DontsToolCore
import SwiftUI

/// 启动器面板内容：Liquid Glass 紧凑外壳 + 搜索头 + 分组结果 + 底栏 + Toast。
struct LauncherPanelView: View {
    @ObservedObject var model: LauncherPanelModel
    let searchField: SearchField
    @ObservedObject var settings: SettingsStore
    let onOpenSettings: () -> Void
    let onExecute: (_ index: Int, _ secondary: Bool) -> Void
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
            PanelFooterView(
                statusText: model.statusText,
                isWarning: model.statusIsWarning,
                isActionPanelOpen: model.isActionPanelOpen,
                onShowActions: onShowActions,
                hasActions: !model.actionItems.isEmpty,
                selectedItem: model.selectedItem,
                availableUpdateVersion: model.availableUpdateVersion,
                onOpenUpdate: onOpenUpdate,
                onDismissUpdate: onDismissUpdate
            )
        }
        .frame(width: Metrics.panelSize.width)
        .frame(maxHeight: .infinity)
        .background(panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.panelCornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Metrics.panelCornerRadius)
                .strokeBorder(Theme.panelBorder, lineWidth: 0.75)
        )
        .overlay(alignment: .bottomTrailing) {
            if model.isActionPanelOpen {
                ActionPaletteView(
                    itemTitle: model.selectedItem?.title ?? "",
                    actions: model.actionItems,
                    selectedIndex: model.selectedActionIndex,
                    onExecute: onExecuteAction
                )
                .padding(.trailing, 10)
                .padding(.bottom, Metrics.footerHeight + 8)
                .transition(.opacity.combined(with: .offset(y: Motion.reduceMotion ? 0 : 4))
                    .combined(with: .scale(scale: Motion.reduceMotion ? 1 : 0.985, anchor: .bottomTrailing)))
            }
        }
        .animation(Motion.paletteEasing, value: model.isActionPanelOpen)
        .animation(Motion.contentEasing, value: model.attachedContent)
        .animation(Motion.contentEasing, value: model.isContentPreviewExpanded)
        .overlay(alignment: .bottom) { toast }
    }

    private var panelBackground: some View {
        ZStack {
            if !reduceTransparency {
                RoundedRectangle(cornerRadius: Metrics.panelCornerRadius).fill(.ultraThinMaterial)
            }
            RoundedRectangle(cornerRadius: Metrics.panelCornerRadius)
                .fill(reduceTransparency ? Theme.panelSolid : Theme.panelBase)
        }
    }

    private var resultList: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                if model.showsEmptyState {
                    emptyState
                } else {
                    VStack(spacing: Metrics.listSpacing) {
                        ForEach(model.sections) { section in
                            sectionHeader(section)
                                .id("section-\(section.group.rawValue)")
                            if model.isDefaultList && section.group == .app {
                                HStack(spacing: 6) {
                                    ForEach(Array(section.items.enumerated()), id: \.element.id) { offset, item in
                                        let index = section.startIndex + offset
                                        AppDockTileView(
                                            item: item,
                                            isSelected: index == model.selectedIndex,
                                            onExecute: { onExecute(index, false) }
                                        )
                                        .id(item.id)
                                        .anchorPreference(key: SelectionBoundsKey.self, value: .bounds) { [item.id: $0] }
                                    }
                                }
                                .padding(.horizontal, 2)
                                .padding(.bottom, 6)
                            } else if model.isDefaultList && section.group == .tool {
                                LazyVGrid(
                                    columns: Array(repeating: GridItem(.flexible(), spacing: Metrics.toolGridSpacing), count: 4),
                                    spacing: Metrics.toolGridSpacing
                                ) {
                                    ForEach(Array(section.items.enumerated()), id: \.element.id) { offset, item in
                                        let index = section.startIndex + offset
                                        ToolGridTileView(
                                            item: item,
                                            isSelected: index == model.selectedIndex,
                                            onExecute: { onExecute(index, false) }
                                        )
                                        .id(item.id)
                                        .anchorPreference(key: SelectionBoundsKey.self, value: .bounds) { [item.id: $0] }
                                    }
                                }
                                .padding(.horizontal, 2)
                                .padding(.bottom, 4)
                            } else {
                                ForEach(Array(section.items.enumerated()), id: \.element.id) { offset, item in
                                    let index = section.startIndex + offset
                                    ResultRowView(
                                        item: item,
                                        keyword: item.keyword,
                                        isSelected: index == model.selectedIndex,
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
                    }
                    .padding(.horizontal, Metrics.listHorizontalInset)
                    .padding(.vertical, Metrics.listVerticalInset)
                    .backgroundPreferenceValue(SelectionBoundsKey.self) { bounds in
                        GeometryReader { geometry in
                            if let id = model.selectedItem?.id, let anchor = bounds[id] {
                                let frame = geometry[anchor]
                                LauncherSelectionSurface()
                                    .frame(width: frame.width, height: frame.height)
                                    .offset(x: frame.minX, y: frame.minY)
                                    .animation(Motion.selectionGlide, value: model.selectedIndex)
                            }
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .onChange(of: model.selectedIndex) { _, _ in
                guard let id = model.selectedItem?.id else { return }
                withAnimation(Motion.listEasing) {
                    proxy.scrollTo(id)
                }
            }
            .onChange(of: model.items.map(\.id)) { _, _ in
                guard let first = model.sections.first else { return }
                proxy.scrollTo("section-\(first.group.rawValue)", anchor: .top)
            }
        }
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    private func sectionHeader(_ section: LauncherPanelModel.Section) -> some View {
        if section.group == .app, model.isDefaultList {
            HStack {
                Menu {
                    ForEach(SettingsStore.ApplicationSortOrder.allCases) { order in
                        Button {
                            settings.setApplicationSortOrder(order)
                        } label: {
                            if settings.applicationSortOrder == order {
                                Label(order.displayName, systemImage: "checkmark")
                            } else { Text(order.displayName) }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(settings.applicationSortOrder.displayName)
                            .font(Theme.groupCaptionFont)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                    }
                    .foregroundStyle(Theme.tertiary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("应用排序：\(settings.applicationSortOrder.displayName)")
                Spacer()
            }
            .padding(.horizontal, Metrics.captionHorizontalInset)
            .padding(.vertical, Metrics.captionVerticalInset + 1)
        } else if model.attachedContent != nil {
            Text("可用操作").font(Theme.groupCaptionFont).foregroundStyle(Theme.tertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Metrics.captionHorizontalInset)
                .padding(.vertical, Metrics.captionVerticalInset + 1)
        } else { GroupHeader(group: section.group, isDefaultList: model.isDefaultList) }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: model.attachedContent == nil ? "magnifyingglass" : "line.3.horizontal.decrease")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Theme.tertiary)
            Text(model.attachedContent != nil ? "没有匹配的操作" : isBareFileQuery ? "输入文件名开始搜索" : "没有找到匹配结果")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Theme.ink)
            Text(model.attachedContent != nil ? "清空筛选词，或在设置中启用相关工具" : isFileSearchQuery ? "例如 file 报告，仅在此模式搜索文件名" : "试试应用名称、拼音，或 json 等关键词")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity).frame(minHeight: Metrics.emptyStateHeight).padding(20)
    }

    private var isBareFileQuery: Bool {
        isFileSearchQuery && model.queryText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "file"
    }

    private var isFileSearchQuery: Bool { model.queryRoute?.providerID == ProviderID.file.rawValue }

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

/// 紧凑搜索头：54pt 高度，放大镜 + 输入框 + 关键词胶囊 + 热键 + 设置按钮。
struct SearchHeaderView: View {
    let field: SearchField
    let hotKeyDisplay: String
    let badge: String?
    let hasQuery: Bool
    let onClearQuery: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(Theme.tertiary)
            SearchFieldRepresentable(field: field)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 6) {
                if hasQuery {
                    Button(action: onClearQuery) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help("清空")
                }
                if let badge {
                    ShortcutTag(keyword: badge)
                }
                KeyCap(text: hotKeyDisplay)
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(Theme.secondary)
                        .frame(width: Metrics.gearButtonSize, height: Metrics.gearButtonSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("设置")
                .accessibilityLabel("打开设置")
            }
            .padding(.leading, 10)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(Theme.separator)
                    .frame(width: 0.5, height: 20)
            }
        }
        .padding(.horizontal, Metrics.panelHorizontalInset)
        .frame(height: Metrics.headerHeight)
        .background(Theme.headerBase)
        .overlay(alignment: .bottom) {
            Theme.separator.frame(height: 0.5)
        }
    }
}

private struct ContentAttachmentView: View {
    let content: ContentDescriptor
    let attachedImage: AIImageAttachment?
    let isExpanded: Bool
    let expandedPreview: (text: String, truncated: Bool)?
    let onToggleExpand: () -> Void
    let onClear: () -> Void

    private var symbol: String {
        switch content.kind {
        case .json: "curlybraces"
        case .url: "link"
        case .timestamp: "clock"
        case .image: "photo"
        case .text: "text.alignleft"
        }
    }

    private var usesMonospacedPreview: Bool {
        switch content.kind {
        case .json, .url, .timestamp: true
        case .image, .text: false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if content.kind == .image, let attachedImage, let nsImage = NSImage(data: attachedImage.data) {
                imageAttachmentBody(nsImage: nsImage)
            } else {
                textAttachmentBody
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.controlBorder, lineWidth: 0.5))
        .padding(.horizontal, Metrics.panelHorizontalInset)
        .padding(.top, 8)
        .padding(.bottom, 2)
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
                    .frame(width: 54, height: 38)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.controlBorder, lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .help("点击或按 Tab 展开大图预览")

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(content.displayTitle)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(content.summary)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                }
                Text(isExpanded ? "按 Tab 或 Esc 收起大图预览" : content.preview)
                    .font(.system(size: 11))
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
                .frame(height: 146)
                .padding(6)
                .background(Theme.panelSolid.opacity(0.75), in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.separator, lineWidth: 0.5))
        }
    }

    @ViewBuilder
    private var textAttachmentBody: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 22, height: 22)
                .background(Theme.accentFill, in: RoundedRectangle(cornerRadius: 6))

            Text(content.displayTitle)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)

            Text(content.summary)
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)

            if let hint = content.timestampHint {
                Text("→ \(hint)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Theme.accentFill, in: RoundedRectangle(cornerRadius: 4))
            }

            Spacer(minLength: 6)

            previewToggleButton
            clearButton
        }

        if isExpanded, let expanded = expandedPreview {
            VStack(alignment: .leading, spacing: 4) {
                ScrollView(.vertical) {
                    Text(expanded.text)
                        .font(usesMonospacedPreview ? .system(size: 11.5, design: .monospaced) : .system(size: 12))
                        .foregroundStyle(Theme.ink)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                }
                .frame(height: 112)
                .background(Theme.panelSolid.opacity(0.65), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.separator, lineWidth: 0.5))

                if expanded.truncated {
                    Text("已截取前 8,000 个字符用于预览，执行下方操作将在工具窗口中带入完整内容")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.tertiary)
                }
            }
        } else {
            Button(action: onToggleExpand) {
                Text(content.preview)
                    .font(usesMonospacedPreview ? .system(size: 11.5, design: .monospaced) : .system(size: 12))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("点击或按 Tab 展开完整预览")
        }
    }

    private var previewToggleButton: some View {
        Button(action: onToggleExpand) {
            HStack(spacing: 4) {
                Text(isExpanded ? "收起" : "预览")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                KeyCap(text: "⇥")
            }
            .padding(.horizontal, 6)
            .frame(height: 22)
            .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.controlBorder, lineWidth: 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(LauncherPressStyle())
        .help(isExpanded ? "收起内容预览（Tab / Esc）" : "展开查看完整预览（Tab）")
        .accessibilityLabel(isExpanded ? "收起内容预览" : "展开内容预览")
    }

    private var clearButton: some View {
        Button(action: onClear) {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(Theme.tertiary)
                .frame(width: 22, height: 22)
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

/// 根据当前展示的分组与状态计算启动器面板理想高度，保持顶部边缘固定、消除多余空白。
@MainActor
enum LauncherPanelLayout {
    static func preferredHeight(
        for model: LauncherPanelModel,
        currentHeight: CGFloat = Metrics.panelSize.height
    ) -> CGFloat {
        // 中文输入法组词期间保持窗口高度稳定，避免随 marked text 上下抖动。
        if model.isComposing {
            return clamped(currentHeight)
        }

        let attachmentHeight: CGFloat = if let attached = model.attachedContent {
            if model.isContentPreviewExpanded {
                attached.kind == .image ? 222 : Metrics.attachmentExpandedHeight
            } else {
                Metrics.attachmentBarHeight
            }
        } else {
            0
        }
        let chromeHeight = Metrics.headerHeight
            + Metrics.footerHeight
            + attachmentHeight

        let bodyHeight: CGFloat
        if model.showsEmptyState || model.sections.isEmpty {
            bodyHeight = Metrics.emptyStateHeight
        } else {
            var total = Metrics.listVerticalInset * 2 + 4
            var childCount = 0
            for section in model.sections {
                let headerHeight = Metrics.sectionHeaderHeight + ((section.group == .app && model.isDefaultList) || model.attachedContent != nil ? 2 : 0)
                total += headerHeight
                childCount += 1

                if model.isDefaultList && section.group == .app {
                    total += Metrics.appDockTileHeight + 6
                    childCount += 1
                } else if model.isDefaultList && section.group == .tool {
                    let rows = max(1, (section.items.count + 3) / 4)
                    total += CGFloat(rows) * Metrics.toolGridTileHeight
                        + CGFloat(max(0, rows - 1)) * Metrics.toolGridSpacing
                        + 4
                    childCount += 1
                } else {
                    total += CGFloat(section.items.count) * Metrics.rowHeight
                    childCount += section.items.count
                }
            }
            if childCount > 1 {
                total += CGFloat(childCount - 1) * Metrics.listSpacing
            }
            bodyHeight = total
        }

        var requiredHeight = chromeHeight + bodyHeight

        if model.isActionPanelOpen && !model.actionItems.isEmpty {
            let paletteHeight = 42 + CGFloat(model.actionItems.count) * 30
            let minForPalette = Metrics.headerHeight + 12 + paletteHeight + Metrics.footerHeight + 8
            requiredHeight = max(requiredHeight, minForPalette)
        }

        return clamped(ceil(requiredHeight))
    }

    private static func clamped(_ height: CGFloat) -> CGFloat {
        min(Metrics.panelSize.height, max(Metrics.minPanelHeight, height))
    }
}
