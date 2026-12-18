import AppKit
import DontsToolCore
import SwiftUI

// MARK: - 批量安装/更新模型

private enum BatchInstallMode {
    case installRecommended(sourceName: String)
    case updateAll

    var titlePrefix: String {
        switch self {
        case .installRecommended: "安装全部推荐插件"
        case .updateAll: "更新全部已安装插件"
        }
    }

    var subtitle: String {
        switch self {
        case .installRecommended(let sourceName): "来源：\(sourceName)"
        case .updateAll: "按顺序校验并热重载所有兼容版本更新"
        }
    }

    var swatch: Theme.OrganicSwatch {
        switch self {
        case .installRecommended: .sage
        case .updateAll: .oat
        }
    }

    var symbol: String {
        switch self {
        case .installRecommended: "square.stack.3d.down.right.fill"
        case .updateAll: "arrow.triangle.2.circlepath"
        }
    }

    var confirmVerb: String {
        switch self {
        case .installRecommended: "安装"
        case .updateAll: "更新"
        }
    }

    var listCaption: String {
        switch self {
        case .installRecommended: "items // 待安装列表"
        case .updateAll: "updates // 待更新列表"
        }
    }
}

private struct PendingBatchInstall: Identifiable {
    let id = UUID()
    let mode: BatchInstallMode
    let items: [StagedPluginInstall]
}

private enum StoreStatusFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case official = "官方推荐"
    case notInstalled = "未安装"
    case updatable = "可更新"

    var id: String { rawValue }
}

// MARK: - 「工具与插件」3 段 Fog Stack 主容器

struct ToolsAndPluginsWorkspaceView: View {
    @Binding var segment: PluginsSettingsSegment
    @ObservedObject var settings: SettingsStore
    let secrets: any SecretStoring
    @ObservedObject var pluginManager: PluginManager
    @ObservedObject var pluginSettings: PluginSettingsStore
    @ObservedObject var pluginSources: PluginSourceStore
    @ObservedObject var pluginInstaller: PluginInstaller
    let onReloadPlugins: () -> Void
    let onTryQuery: (String) -> Void

    var body: some View {
        PluginsSettingsTabView(
            segment: $segment,
            settings: settings,
            secrets: secrets,
            pluginManager: pluginManager,
            pluginSettings: pluginSettings,
            pluginSources: pluginSources,
            pluginInstaller: pluginInstaller,
            onReloadPlugins: onReloadPlugins,
            onTryQuery: onTryQuery,
            showsSegmentedHeader: true
        )
    }
}

// MARK: - 插件管理与插件市场主视图

struct PluginsSettingsTabView: View {
    @Binding private var segment: PluginsSettingsSegment
    private let settings: SettingsStore?
    private let secrets: (any SecretStoring)?
    @ObservedObject var pluginManager: PluginManager
    @ObservedObject var pluginSettings: PluginSettingsStore
    @ObservedObject var pluginSources: PluginSourceStore
    @ObservedObject var pluginInstaller: PluginInstaller
    let onReloadPlugins: () -> Void
    private let onTryQuery: ((String) -> Void)?
    private let showsSegmentedHeader: Bool

    @State private var installedSearchQuery = ""
    @State private var storeSearchQuery = ""
    @State private var storeStatusFilter: StoreStatusFilter = .all
    @State private var selectedCategoryFilter: String?
    @State private var expandedPluginID: String?
    @State private var isSourcesExpanded = true
    @State private var newSourceInput = ""
    @State private var statusMessage: String?
    @State private var statusIsError = false
    @State private var isCheckingUpdates = false
    @State private var isPreparingBatch = false
    @State private var hasAutoLoadedCatalogs = false
    @State private var secretRevision = 0
    @State private var pendingInstall: StagedPluginInstall?
    @State private var pendingBatchInstall: PendingBatchInstall?
    @State private var pendingUninstall: PluginLoadRecord?

    init(
        segment: Binding<PluginsSettingsSegment>,
        settings: SettingsStore?,
        secrets: (any SecretStoring)?,
        pluginManager: PluginManager,
        pluginSettings: PluginSettingsStore,
        pluginSources: PluginSourceStore,
        pluginInstaller: PluginInstaller,
        onReloadPlugins: @escaping () -> Void,
        onTryQuery: ((String) -> Void)?,
        showsSegmentedHeader: Bool = true
    ) {
        self._segment = segment
        self.settings = settings
        self.secrets = secrets
        self.pluginManager = pluginManager
        self.pluginSettings = pluginSettings
        self.pluginSources = pluginSources
        self.pluginInstaller = pluginInstaller
        self.onReloadPlugins = onReloadPlugins
        self.onTryQuery = onTryQuery
        self.showsSegmentedHeader = showsSegmentedHeader
    }

    /// 兼容既有 5 参数构造器（供旧聚合视图保持编译兼容）。
    init(
        pluginManager: PluginManager,
        pluginSettings: PluginSettingsStore,
        pluginSources: PluginSourceStore,
        pluginInstaller: PluginInstaller,
        onReloadPlugins: @escaping () -> Void
    ) {
        self._segment = .constant(.installed)
        self.settings = nil
        self.secrets = nil
        self.pluginManager = pluginManager
        self.pluginSettings = pluginSettings
        self.pluginSources = pluginSources
        self.pluginInstaller = pluginInstaller
        self.onReloadPlugins = onReloadPlugins
        self.onTryQuery = nil
        self.showsSegmentedHeader = false
    }

    // MARK: - 派生统计（仅读内存态，绝不主动联网）

    private var availableUpdates: [AvailablePluginUpdate] {
        pluginInstaller.availableUpdates
    }

    private var availableUpdateCount: Int {
        availableUpdates.count
    }

    private var loadedRecords: [PluginLoadRecord] {
        pluginManager.records.filter { $0.status == .loaded }
    }

    private var enabledLoadedCount: Int {
        loadedRecords.filter { pluginManager.isRecordEnabled($0) }.count
    }

    private var failedRecordsCount: Int {
        pluginManager.records.count - loadedRecords.count
    }

    private var missingConfigCount: Int {
        _ = secretRevision
        return loadedRecords.filter { record in
            guard let manifest = record.manifest else { return false }
            return pluginSettings.hasMissingRequiredPreferences(for: manifest, secrets: secrets)
        }.count
    }

    private var officialSource: PluginSource? {
        pluginSources.sources.first(where: \.isBuiltIn)
    }

    private var officialFetchedCatalog: FetchedPluginCatalog? {
        guard let officialSource else { return nil }
        return pluginInstaller.catalogsBySourceID[officialSource.id]
    }

    private var officialRecommendedEntries: [PluginCatalogEntry] {
        guard let fetched = officialFetchedCatalog else { return [] }
        let marked = fetched.catalog.plugins.filter { $0.official == true }
        return marked.isEmpty ? fetched.catalog.plugins : marked
    }

    private var pendingOfficialRecommendedEntries: [PluginCatalogEntry] {
        officialRecommendedEntries.filter { entry in
            guard pluginInstaller.isCompatible(entry: entry) else { return false }
            switch pluginInstaller.catalogEntryStatus(for: entry) {
            case .notInstalled, .updateAvailable:
                return true
            case .upToDate:
                return false
            }
        }
    }

    private var filteredInstalledRecords: [PluginLoadRecord] {
        let query = installedSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return pluginManager.records }
        let lower = query.lowercased()
        return pluginManager.records.filter { record in
            if record.name.lowercased().contains(lower)
                || record.id.lowercased().contains(lower)
                || (record.description?.lowercased().contains(lower) ?? false)
                || record.keywords.contains(where: { $0.lowercased().contains(lower) })
                || (record.category.map { PluginCategory.displayName(for: $0).lowercased().contains(lower) } ?? false)
            {
                return true
            }
            return FuzzyMatcher.score(query: query, candidate: record.name) != nil
                || FuzzyMatcher.score(query: query, candidate: record.id) != nil
        }
    }

    private var availableStoreCategories: [String] {
        let preferredOrder = ["ai", "developer", "system", "productivity", "example"]
        var found: Set<String> = []
        for fetched in pluginInstaller.catalogsBySourceID.values {
            for entry in fetched.catalog.plugins {
                if let cat = entry.normalizedCategory {
                    found.insert(cat)
                }
            }
        }
        let ordered = preferredOrder.filter { found.contains($0) }
        let extras = found.subtracting(preferredOrder).sorted()
        return ordered + extras
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsSegmentedHeader {
                segmentedHeader
            }

            if let statusMessage {
                statusBanner(message: statusMessage, isError: statusIsError)
            }

            switch segment {
            case .installed:
                installedSegmentView
            case .marketplace:
                marketplaceSegmentView
            case .builtinTools:
                if let settings {
                    ToolsSettingsTabView(settings: settings)
                }
            }
        }
        .onAppear {
            guard !hasAutoLoadedCatalogs else { return }
            hasAutoLoadedCatalogs = true
            if pluginInstaller.catalogsBySourceID.isEmpty {
                Task {
                    await pluginInstaller.refreshAllCatalogs(for: pluginSources.sources)
                }
            }
        }
        .sheet(item: $pendingInstall) { staged in
            PluginInstallConfirmationSheet(
                staged: staged,
                onConfirm: { allowSourceOverride in
                    try await pluginInstaller.commitInstall(staged, allowSourceOverride: allowSourceOverride)
                    let actionWord = staged.isUpdate ? "更新" : "安装"
                    showStatus("已\(actionWord)插件「\(staged.manifest.name)」v\(staged.manifest.version)", isError: false)
                },
                onCleanup: {
                    pluginInstaller.cleanupStagedInstall(staged)
                }
            )
        }
        .sheet(item: $pendingBatchInstall) { batch in
            BatchPluginInstallConfirmationSheet(
                mode: batch.mode,
                items: batch.items,
                onConfirm: { allowSourceOverride in
                    var succeededCount = 0
                    var failedNames: [String] = []
                    for item in batch.items {
                        do {
                            try await pluginInstaller.commitInstall(item, allowSourceOverride: allowSourceOverride)
                            succeededCount += 1
                        } catch {
                            pluginInstaller.cleanupStagedInstall(item)
                            failedNames.append("\(item.manifest.name)（\(error.localizedDescription)）")
                        }
                    }
                    let verb = batch.mode.confirmVerb
                    if failedNames.isEmpty {
                        showStatus("已成功\(verb) \(succeededCount) 个插件", isError: false)
                    } else {
                        showStatus(
                            "已\(verb) \(succeededCount) 个插件，\(failedNames.count) 个失败：\(failedNames.joined(separator: "；"))",
                            isError: true
                        )
                    }
                },
                onCleanup: {
                    for item in batch.items {
                        pluginInstaller.cleanupStagedInstall(item)
                    }
                }
            )
        }
        .alert(item: $pendingUninstall) { record in
            Alert(
                title: Text("卸载「\(record.name)」？"),
                message: Text("将从用户插件目录移除 \(record.id) 并立即停用其进程，已保存的插件偏好设置与钥匙串凭据不会被删除。"),
                primaryButton: .destructive(Text("卸载")) {
                    uninstall(record)
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }

    // MARK: - 顶层 3 段 Fog 分段控件

    private var segmentedHeader: some View {
        HStack {
            FogSegmentedControl(
                options: PluginsSettingsSegment.allCases,
                selection: $segment
            ) { item, isSelected in
                HStack(spacing: 4) {
                    Text(item.rawValue)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    if item == .installed, availableUpdateCount > 0 {
                        Text("· \(availableUpdateCount)")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(isSelected ? Theme.onInk.opacity(0.85) : Theme.statusWarning)
                            .fixedSize()
                    } else if item == .marketplace,
                              pluginManager.records.isEmpty,
                              !pendingOfficialRecommendedEntries.isEmpty {
                        Text("· \(pendingOfficialRecommendedEntries.count)")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(isSelected ? Theme.onInk.opacity(0.85) : Theme.tertiary)
                            .fixedSize()
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - 分段一：已安装插件

    private var installedSegmentView: some View {
        VStack(alignment: .leading, spacing: 12) {
            installedOverviewBar

            if pluginManager.records.isEmpty {
                installedEmptyStackState
            } else {
                FogInlineSearchBar(
                    placeholder: "搜索已安装插件名称、ID 或关键词…",
                    text: $installedSearchQuery,
                    matchCountText: installedSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? nil
                        : "\(filteredInstalledRecords.count)/\(pluginManager.records.count)"
                )

                if filteredInstalledRecords.isEmpty {
                    emptyFilterCard(
                        title: "未找到匹配的已安装插件",
                        subtitle: "尝试使用其他名称、插件 ID 或触发关键词",
                        resetTitle: "清空搜索"
                    ) {
                        installedSearchQuery = ""
                    }
                } else {
                    VStack(spacing: 8) {
                        ForEach(filteredInstalledRecords) { record in
                            installedPluginCard(for: record)
                        }
                    }
                }
            }
        }
    }

    private var overviewStatusTone: FogStatusDot.Tone {
        if failedRecordsCount > 0 { return .error }
        if availableUpdateCount > 0 || missingConfigCount > 0 { return .warning }
        return pluginManager.records.isEmpty ? .neutral : .ready
    }

    private var installedOverviewBar: some View {
        FogSurface(cornerRadius: Metrics.settingsGroupCornerRadius, showsShadow: true, shadowRadius: 8, shadowY: 2) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("本地插件")
                            .font(Theme.rowTitleFont)
                            .foregroundStyle(Theme.ink)
                        FogStatusDot(tone: overviewStatusTone, size: 6)
                    }

                    overviewMetricsSummary
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 6) {
                    if availableUpdateCount > 0 {
                        SettingsPrimaryButton(
                            title: isPreparingBatch ? "校验中…" : "更新全部 (\(availableUpdateCount))",
                            isEnabled: !isPreparingBatch && !isCheckingUpdates
                        ) {
                            beginUpdateAllInspect()
                        }
                    }

                    SettingsButton(title: isCheckingUpdates ? "检查中…" : "检查更新") {
                        checkForUpdates()
                    }
                    .disabled(isCheckingUpdates || !pluginInstaller.loadingSourceIDs.isEmpty)
                    .opacity((isCheckingUpdates || !pluginInstaller.loadingSourceIDs.isEmpty) ? 0.55 : 1)

                    SettingsButton(title: "重新加载") {
                        onReloadPlugins()
                        showStatus("已重新加载本地插件", isError: false)
                    }

                    Button {
                        openPluginsDirectory()
                    } label: {
                        Image(systemName: "folder")
                            .font(.system(size: 11.5, weight: .medium))
                            .frame(width: 14, height: 14)
                    }
                    .buttonStyle(FogSecondaryButtonStyle(compact: true))
                    .help("打开用户插件目录")
                    .accessibilityLabel("打开插件目录")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
    }

    private var overviewMetricsSummary: some View {
        HStack(spacing: 5) {
            Text("已加载 \(loadedRecords.count) · 已启用 \(enabledLoadedCount)")
                .foregroundStyle(Theme.secondary)
            if availableUpdateCount > 0 {
                Text("·")
                    .foregroundStyle(Theme.tertiary)
                Text("\(availableUpdateCount) 个可更新")
                    .foregroundStyle(Theme.statusWarning)
            }
            if missingConfigCount > 0 {
                Text("·")
                    .foregroundStyle(Theme.tertiary)
                Text("\(missingConfigCount) 个待配置")
                    .foregroundStyle(Theme.statusError)
            }
            if failedRecordsCount > 0 {
                Text("·")
                    .foregroundStyle(Theme.tertiary)
                Text("\(failedRecordsCount) 个异常")
                    .foregroundStyle(Theme.statusError)
            }
        }
        .font(Theme.monoCaptionFont)
        .lineLimit(1)
    }

    private var installedEmptyStackState: some View {
        HStack {
            Spacer(minLength: 0)
            FogCardStack(cornerRadius: 16, backLabels: ["01_official_suite"]) {
                VStack(spacing: 12) {
                    FogOrganicSwatchCard(
                        swatch: .sage,
                        symbol: "puzzlepiece.extension",
                        symbolSize: 22,
                        cornerRadius: 12
                    )
                    .frame(width: 48, height: 48)

                    VStack(spacing: 5) {
                        Text("尚未安装任何插件")
                            .font(Theme.cardTitleFont)
                            .foregroundStyle(Theme.ink)
                        Text("官方插件市场提供 7 个精选扩展（AI 快问、OCR 识图、Chrome、文件搜索、进程管理等），支持一键校验安装与即时热重载。")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(spacing: 10) {
                        SettingsPrimaryButton(title: "前往插件市场") {
                            withAnimation(Motion.switchEasing) {
                                segment = .marketplace
                            }
                        }
                        SettingsButton(title: "打开插件目录") {
                            openPluginsDirectory()
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 22)
                .frame(maxWidth: 440)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 16)
    }

    // MARK: - 已安装插件磨砂单卡（支持展开编辑偏好 / 权限 / 试用 / 卸载）

    @ViewBuilder
    private func installedPluginCard(for record: PluginLoadRecord) -> some View {
        let _ = secretRevision
        let metadata = pluginInstaller.installedMetadata(for: record.id)
        let sourcePill = resolvedSourceLabel(metadata: metadata, origin: record.origin)
        let versionLabel = record.version.map { "v\($0)" } ?? "未知版本"
        let updateInfo = pluginInstaller.availableUpdate(for: record.id)
        let isBusy = pluginInstaller.activePluginOperations.contains(record.id) || isPreparingBatch
        let isExpanded = expandedPluginID == record.id && record.status == .loaded
        let missingKeys: [String] = {
            guard let manifest = record.manifest else { return [] }
            return pluginSettings.missingRequiredPreferenceKeys(for: manifest, secrets: secrets)
        }()
        let hasMissingRequired = !missingKeys.isEmpty

        FogSurface(cornerRadius: Metrics.settingsGroupCornerRadius, showsShadow: true, shadowRadius: 6, shadowY: 2) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    // 左侧点击区域可展开/收起
                    HStack(alignment: .center, spacing: 12) {
                        PluginIconBadge(record: record)
                            .frame(width: 32, height: 32)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(record.name)
                                    .font(Theme.rowTitleFont)
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(1)
                                Text(versionLabel)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(Theme.tertiary)
                                    .fixedSize()
                                if let category = record.category {
                                    FogPillBadge(
                                        PluginCategory.shortLabel(for: category),
                                        style: .fog,
                                        compact: true
                                    )
                                }
                                sourceTagPill(sourcePill.text, isMonospaced: sourcePill.isMonospaced)
                                if let updateInfo {
                                    FogPillBadge(
                                        "可更新 v\(updateInfo.entry.version)",
                                        style: .organic(.oat),
                                        compact: true
                                    )
                                } else if hasMissingRequired {
                                    FogPillBadge(
                                        "待配置",
                                        style: .organic(.blush),
                                        compact: true
                                    )
                                }
                            }

                            switch record.status {
                            case .loaded:
                                HStack(spacing: 6) {
                                    if !record.keywords.isEmpty {
                                        HStack(spacing: 4) {
                                            ForEach(Array(record.keywords.prefix(4)), id: \.self) { keyword in
                                                ShortcutTag(keyword: keyword)
                                            }
                                            if record.keywords.count > 4 {
                                                Text("+\(record.keywords.count - 4)")
                                                    .font(Theme.keycapFont)
                                                    .foregroundStyle(Theme.tertiary)
                                            }
                                        }
                                    }
                                    if let description = record.description, !description.isEmpty {
                                        Text(description)
                                            .font(Theme.rowSubtitleFont)
                                            .foregroundStyle(Theme.secondary)
                                            .lineLimit(isExpanded ? 3 : 1)
                                    }
                                }
                            case .failed(let message):
                                Text("加载失败：\(message)")
                                    .font(Theme.rowSubtitleFont)
                                    .foregroundStyle(Theme.statusError)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard record.status == .loaded else { return }
                        withAnimation(Motion.switchEasing) {
                            expandedPluginID = (expandedPluginID == record.id) ? nil : record.id
                        }
                    }

                    // 右侧控件区
                    HStack(spacing: 8) {
                        if let updateInfo {
                            SettingsPrimaryButton(
                                title: isBusy ? "校验中…" : "更新",
                                isEnabled: !isBusy
                            ) {
                                beginInspect(
                                    entry: updateInfo.entry,
                                    source: updateInfo.source,
                                    catalogURL: updateInfo.catalogURL
                                )
                            }
                        }

                        switch record.status {
                        case .loaded:
                            Button {
                                withAnimation(Motion.switchEasing) {
                                    expandedPluginID = isExpanded ? nil : record.id
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    if !isExpanded && hasMissingRequired {
                                        FogStatusDot(tone: .error, size: 5)
                                    }
                                    if isExpanded {
                                        Text("收起")
                                        Image(systemName: "chevron.up")
                                            .font(.system(size: 9.5, weight: .medium))
                                    } else if record.hasPreferences {
                                        Image(systemName: "slider.horizontal.3")
                                            .font(.system(size: 10, weight: .medium))
                                        Text("配置")
                                    } else {
                                        Text("详情")
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 9.5, weight: .medium))
                                    }
                                }
                                .fixedSize()
                            }
                            .buttonStyle(FogSecondaryButtonStyle(compact: true))

                            Toggle("", isOn: Binding(
                                get: { pluginManager.isRecordEnabled(record) },
                                set: { pluginManager.setRecordEnabled(record, to: $0) }
                            ))
                            .toggleStyle(FogToggleStyle())
                            .labelsHidden()
                            .disabled(isBusy)

                        case .failed:
                            SettingsButton(title: "打开目录") {
                                NSWorkspace.shared.activateFileViewerSelecting([record.directoryURL])
                            }
                            if record.origin == .user {
                                destructiveOutlineButton(title: "卸载", isDisabled: isBusy) {
                                    pendingUninstall = record
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                if isExpanded, let manifest = record.manifest {
                    SettingsDivider()
                    installedPluginExpandedBody(
                        record: record,
                        manifest: manifest,
                        missingKeys: Set(missingKeys),
                        isBusy: isBusy
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func installedPluginExpandedBody(
        record: PluginLoadRecord,
        manifest: ResolvedPluginManifest,
        missingKeys: Set<String>,
        isBusy: Bool
    ) -> some View {
        let sortedPermissions = manifest.permissions.sorted { lhs, rhs in
            if lhs.isSensitive != rhs.isSensitive { return lhs.isSensitive && !rhs.isSensitive }
            return lhs.rawValue < rhs.rawValue
        }

        VStack(alignment: .leading, spacing: 12) {
            if manifest.hasPreferences {
                VStack(alignment: .leading, spacing: 7) {
                    FogSectionHeader(prefix: "preferences", title: "偏好设置", trailing: "即时生效")

                    VStack(spacing: 0) {
                        ForEach(Array(manifest.preferences.enumerated()), id: \.element.key) { index, spec in
                            if index > 0 { SettingsDivider() }
                            preferenceEditorRow(
                                spec: spec,
                                pluginID: manifest.id,
                                isMissing: missingKeys.contains(spec.key)
                            )
                        }
                    }
                    .background(
                        Theme.fogDeep.opacity(0.32),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Theme.hairline, lineWidth: 0.5)
                    )
                }
            }

            // 权限与运行元信息
            VStack(alignment: .leading, spacing: 7) {
                FogSectionHeader(prefix: "permissions", title: "已授予权限（\(sortedPermissions.count)）")

                if sortedPermissions.isEmpty {
                    FogPillBadge(
                        "无敏感宿主权限",
                        systemImage: "checkmark.shield",
                        style: .statusReady,
                        compact: true
                    )
                } else {
                    FogFlowLayout(spacing: 6) {
                        ForEach(sortedPermissions, id: \.self) { permission in
                            permissionCapsule(for: permission)
                        }
                    }
                }

                Text(runtimeMetadataSummary(for: manifest))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(Theme.tertiary)
                    .textSelection(.enabled)
                    .padding(.top, 2)
            }

            SettingsDivider()

            // 快捷操作底栏
            HStack(spacing: 8) {
                if let onTryQuery, let firstKeyword = record.keywords.first {
                    let canTry = pluginManager.isRecordEnabled(record)
                    Button {
                        onTryQuery("\(firstKeyword) ")
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 9, weight: .medium))
                            Text("在启动器中试用")
                        }
                        .fixedSize()
                    }
                    .buttonStyle(FogSecondaryButtonStyle(compact: true))
                    .disabled(!canTry)
                    .opacity(canTry ? 1 : 0.45)
                    .help(canTry ? "唤起启动器并预填 \(firstKeyword)" : "请先启用此插件")
                }

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([record.directoryURL])
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "folder")
                            .font(.system(size: 10, weight: .medium))
                        Text("在访达中显示目录")
                    }
                    .fixedSize()
                }
                .buttonStyle(FogSecondaryButtonStyle(compact: true))

                Spacer(minLength: 0)

                if record.origin == .user {
                    destructiveOutlineButton(title: "卸载", isDisabled: isBusy) {
                        pendingUninstall = record
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }

    // MARK: - 4 类 Preferences 编辑器

    @ViewBuilder
    private func preferenceEditorRow(
        spec: PluginPreferenceSpec,
        pluginID: String,
        isMissing: Bool
    ) -> some View {
        switch spec.resolvedKind {
        case .string:
            stringPreferenceRow(spec: spec, pluginID: pluginID, isMissing: isMissing)
        case .secret:
            PluginSecretPreferenceRow(
                spec: spec,
                pluginID: pluginID,
                pluginSettings: pluginSettings,
                secrets: secrets,
                isMissing: isMissing,
                onSecretChanged: { message in
                    secretRevision += 1
                    if let message {
                        showStatus(message, isError: false)
                    }
                }
            )
        case .boolean:
            booleanPreferenceRow(spec: spec, pluginID: pluginID)
        case .select:
            selectPreferenceRow(spec: spec, pluginID: pluginID, isMissing: isMissing)
        }
    }

    @ViewBuilder
    private func stringPreferenceRow(
        spec: PluginPreferenceSpec,
        pluginID: String,
        isMissing: Bool
    ) -> some View {
        let isCustom = pluginSettings.isCustomValue(for: spec, pluginID: pluginID)
        let binding = Binding<String>(
            get: { pluginSettings.effectiveValue(for: spec, pluginID: pluginID) },
            set: { newValue in
                if newValue == (spec.defaultValue ?? "") {
                    pluginSettings.resetPreferenceValue(pluginID: pluginID, key: spec.key)
                } else {
                    pluginSettings.setPreferenceValue(newValue, pluginID: pluginID, key: spec.key)
                }
            }
        )

        if spec.isMultiline {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 8) {
                    preferenceTitleBlock(spec: spec, isMissing: isMissing)
                    Spacer(minLength: 8)
                    if isCustom {
                        resetPreferenceButton(title: spec.title) {
                            pluginSettings.resetPreferenceValue(pluginID: pluginID, key: spec.key)
                        }
                    }
                }

                MultilinePreferenceEditor(
                    text: binding,
                    placeholder: spec.placeholder ?? spec.defaultValue ?? "输入配置内容…"
                )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        } else {
            HStack(alignment: .center, spacing: 12) {
                preferenceTitleBlock(spec: spec, isMissing: isMissing)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 6) {
                    if isCustom {
                        resetPreferenceButton(title: spec.title) {
                            pluginSettings.resetPreferenceValue(pluginID: pluginID, key: spec.key)
                        }
                    }
                    SettingsTextField(
                        placeholder: spec.placeholder ?? spec.defaultValue ?? "输入配置值",
                        text: binding,
                        width: 210
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
    }

    private func booleanPreferenceRow(
        spec: PluginPreferenceSpec,
        pluginID: String
    ) -> some View {
        let isCustom = pluginSettings.isCustomValue(for: spec, pluginID: pluginID)
        let binding = Binding<Bool>(
            get: { pluginSettings.boolValue(for: spec, pluginID: pluginID) },
            set: { newValue in
                pluginSettings.setBoolValue(newValue, pluginID: pluginID, key: spec.key)
            }
        )

        return HStack(alignment: .center, spacing: 12) {
            preferenceTitleBlock(spec: spec, isMissing: false)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                if isCustom {
                    resetPreferenceButton(title: spec.title) {
                        pluginSettings.resetPreferenceValue(pluginID: pluginID, key: spec.key)
                    }
                }
                Toggle("", isOn: binding)
                    .toggleStyle(FogToggleStyle())
                    .labelsHidden()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    @ViewBuilder
    private func selectPreferenceRow(
        spec: PluginPreferenceSpec,
        pluginID: String,
        isMissing: Bool
    ) -> some View {
        let validOptions = (spec.options ?? []).filter {
            !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let isCustom = pluginSettings.isCustomValue(for: spec, pluginID: pluginID)
        let currentValue = pluginSettings.selectValue(for: spec, pluginID: pluginID)
        let selectionBinding = Binding<String>(
            get: { currentValue },
            set: { newValue in
                if newValue == (spec.defaultValue ?? "") {
                    pluginSettings.resetPreferenceValue(pluginID: pluginID, key: spec.key)
                } else {
                    pluginSettings.setPreferenceValue(newValue, pluginID: pluginID, key: spec.key)
                }
            }
        )

        HStack(alignment: .center, spacing: 12) {
            preferenceTitleBlock(spec: spec, isMissing: isMissing)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                if isCustom {
                    resetPreferenceButton(title: spec.title) {
                        pluginSettings.resetPreferenceValue(pluginID: pluginID, key: spec.key)
                    }
                }

                if validOptions.count <= 3 {
                    FogSegmentedControl(
                        options: validOptions.map(\.value),
                        selection: selectionBinding
                    ) { value, _ in
                        let label = validOptions.first(where: { $0.value == value })?.label ?? value
                        Text(label)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
                } else {
                    let selectedLabel = validOptions.first(where: { $0.value == currentValue })?.label ?? currentValue
                    Menu {
                        ForEach(validOptions, id: \.value) { option in
                            Button {
                                selectionBinding.wrappedValue = option.value
                            } label: {
                                if option.value == currentValue {
                                    Label(option.label, systemImage: "checkmark")
                                } else {
                                    Text(option.label)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(selectedLabel)
                                .font(Theme.capsuleFont)
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(Theme.tertiary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Theme.controlFill,
                            in: RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous)
                                .strokeBorder(Theme.hairline, lineWidth: 0.75)
                        )
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private func preferenceTitleBlock(spec: PluginPreferenceSpec, isMissing: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text(spec.title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.ink)
                if spec.isRequired {
                    Text("*")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.statusError)
                }
                if isMissing {
                    FogPillBadge("必填", style: .organic(.blush), compact: true)
                }
            }
            if let description = spec.description, !description.isEmpty {
                Text(description)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func resetPreferenceButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Theme.tertiary)
                .frame(width: 22, height: 22)
                .background(Theme.controlFill, in: Circle())
        }
        .buttonStyle(.plain)
        .help("恢复默认值")
        .accessibilityLabel("恢复默认 \(title)")
    }

    private func permissionCapsule(for permission: PluginPermission) -> some View {
        let style: FogPillBadge.Style = {
            if permission == .secrets { return .organic(.blush) }
            if permission.isSensitive { return .organic(.oat) }
            return .fog
        }()
        let symbol: String? = {
            switch permission {
            case .secrets: "key"
            case .openAI: "sparkles"
            case .openTerminal: "terminal"
            case .openFile: "doc"
            case .openApplication: "app"
            default: nil
            }
        }()
        return FogPillBadge(permission.displayName, systemImage: symbol, style: style, compact: true)
            .help("\(permission.rawValue)：\(permission.summary)")
    }

    private func runtimeMetadataSummary(for manifest: ResolvedPluginManifest) -> String {
        var parts = [
            "id: \(manifest.id)",
            "mode: \(manifest.runtimeMode.rawValue)",
            "timeout: \(manifest.timeoutMilliseconds)ms"
        ]
        if let minHost = manifest.minHostVersion, !minHost.isEmpty {
            parts.append("min_host: v\(minHost)")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - 分段二：插件市场

    private var marketplaceSegmentView: some View {
        let hasActiveFilter = !storeSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || storeStatusFilter != .all
            || selectedCategoryFilter != nil

        return VStack(alignment: .leading, spacing: 12) {
            storeSearchAndFilterBar

            if !hasActiveFilter,
               let officialSource,
               let fetched = officialFetchedCatalog,
               !pendingOfficialRecommendedEntries.isEmpty {
                officialSuiteBannerCard(
                    source: officialSource,
                    fetched: fetched,
                    totalOfficialCount: officialRecommendedEntries.count,
                    pendingEntries: pendingOfficialRecommendedEntries
                )
            }

            let sourceBlocks = pluginSources.sources.map { source in
                (source: source, entries: filteredStoreEntries(for: source))
            }
            let totalMatchedEntries = sourceBlocks.reduce(0) { $0 + $1.entries.count }
            let anySourceLoading = !pluginInstaller.loadingSourceIDs.isEmpty

            if hasActiveFilter && totalMatchedEntries == 0 && !anySourceLoading {
                emptyFilterCard(
                    title: "没有符合当前筛选条件的插件",
                    subtitle: "尝试切换状态/分类筛选，或清空搜索关键词",
                    resetTitle: "重置筛选"
                ) {
                    storeSearchQuery = ""
                    storeStatusFilter = .all
                    selectedCategoryFilter = nil
                }
            } else {
                ForEach(sourceBlocks, id: \.source.id) { block in
                    let fetched = pluginInstaller.catalogsBySourceID[block.source.id]
                    let isLoading = pluginInstaller.loadingSourceIDs.contains(block.source.id)
                    let loadError = pluginInstaller.sourceErrors[block.source.id]
                    if !hasActiveFilter || !block.entries.isEmpty || isLoading || loadError != nil {
                        storeSourceCatalogSection(
                            source: block.source,
                            fetched: fetched,
                            entries: block.entries,
                            isLoading: isLoading,
                            loadError: loadError,
                            hasActiveFilter: hasActiveFilter
                        )
                    }
                }
            }

            sourceManagementSection
        }
    }

    private var storeSearchAndFilterBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            FogInlineSearchBar(
                placeholder: "搜索插件市场名称、简介、ID 或关键词…",
                text: $storeSearchQuery,
                matchCountText: nil
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(StoreStatusFilter.allCases) { filter in
                        let title: String = {
                            if filter == .updatable && availableUpdateCount > 0 {
                                return "\(filter.rawValue) \(availableUpdateCount)"
                            }
                            return filter.rawValue
                        }()
                        filterChip(title: title, isSelected: storeStatusFilter == filter) {
                            withAnimation(Motion.switchEasing) {
                                storeStatusFilter = filter
                            }
                        }
                    }

                    if availableStoreCategories.count >= 2 {
                        Theme.hairline
                            .frame(width: 0.5, height: 14)
                            .padding(.horizontal, 2)

                        ForEach(availableStoreCategories, id: \.self) { category in
                            let isSelected = selectedCategoryFilter == category
                            filterChip(
                                title: PluginCategory.displayName(for: category),
                                isSelected: isSelected
                            ) {
                                withAnimation(Motion.switchEasing) {
                                    selectedCategoryFilter = isSelected ? nil : category
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isSelected ? Theme.onInk : Theme.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(
                    isSelected ? Theme.ink : Theme.pillIdleFill,
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .strokeBorder(isSelected ? Color.clear : Theme.pillIdleBorder, lineWidth: 0.75)
                )
                .fixedSize()
        }
        .buttonStyle(FogPressStyle())
    }

    private func officialSuiteBannerCard(
        source: PluginSource,
        fetched: FetchedPluginCatalog,
        totalOfficialCount: Int,
        pendingEntries: [PluginCatalogEntry]
    ) -> some View {
        let isLoading = pluginInstaller.loadingSourceIDs.contains(source.id)

        return FogSurface(cornerRadius: Metrics.settingsGroupCornerRadius, showsShadow: true, shadowRadius: 8, shadowY: 2) {
            HStack(alignment: .center, spacing: 12) {
                FogOrganicSwatchCard(
                    swatch: .sage,
                    symbol: "square.stack.3d.up",
                    symbolSize: 18,
                    cornerRadius: 10
                )
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("官方精选插件套件")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(Theme.ink)
                        FogPillBadge("\(totalOfficialCount) 个官方推荐", style: .organic(.sage), compact: true)
                    }
                    Text("还有 \(pendingEntries.count) 个推荐插件待安装或可更新 · 全部经 SHA-256 校验与最小权限审查")
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                SettingsPrimaryButton(
                    title: isPreparingBatch ? "校验中…" : "一键安装全部推荐 (\(pendingEntries.count))",
                    isEnabled: !isPreparingBatch && !isLoading
                ) {
                    beginBatchInspect(
                        entries: pendingEntries,
                        source: source,
                        catalogURL: fetched.resolvedURL,
                        mode: .installRecommended(sourceName: source.name)
                    )
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
    }

    private func filteredStoreEntries(for source: PluginSource) -> [PluginCatalogEntry] {
        guard let fetched = pluginInstaller.catalogsBySourceID[source.id] else { return [] }
        let query = storeSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = query.lowercased()

        return fetched.catalog.plugins.filter { entry in
            switch storeStatusFilter {
            case .all:
                break
            case .official:
                guard entry.official == true else { return false }
            case .notInstalled:
                guard case .notInstalled = pluginInstaller.catalogEntryStatus(for: entry) else { return false }
            case .updatable:
                guard case .updateAvailable = pluginInstaller.catalogEntryStatus(for: entry),
                      pluginInstaller.isCompatible(entry: entry) else {
                    return false
                }
            }

            if let selectedCategoryFilter, entry.normalizedCategory != selectedCategoryFilter {
                return false
            }

            guard !query.isEmpty else { return true }
            if entry.name.lowercased().contains(lower)
                || entry.id.lowercased().contains(lower)
                || (entry.summary?.lowercased().contains(lower) ?? false)
                || entry.normalizedKeywords.contains(where: { $0.contains(lower) })
                || (entry.normalizedCategory.map { PluginCategory.displayName(for: $0).lowercased().contains(lower) } ?? false)
            {
                return true
            }
            return FuzzyMatcher.score(query: query, candidate: entry.name) != nil
                || FuzzyMatcher.score(query: query, candidate: entry.id) != nil
        }
    }

    private func storeSourceCatalogSection(
        source: PluginSource,
        fetched: FetchedPluginCatalog?,
        entries: [PluginCatalogEntry],
        isLoading: Bool,
        loadError: String?,
        hasActiveFilter: Bool
    ) -> some View {
        let prefix = source.isBuiltIn ? "official_source" : "custom_source"
        let trailing = fetched.map { _ in "\(entries.count) 个插件" }

        return VStack(alignment: .leading, spacing: 7) {
            FogSectionHeader(prefix: prefix, title: source.name, trailing: trailing)
                .padding(.horizontal, 4)

            FogSurface(cornerRadius: Metrics.settingsGroupCornerRadius, showsShadow: true, shadowRadius: 8, shadowY: 2) {
                VStack(spacing: 0) {
                    if let loadError {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.statusError)
                            Text("拉取目录失败：\(loadError)")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.statusError)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                            SettingsButton(title: "重试") {
                                refreshSource(source)
                            }
                            .disabled(isLoading)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                    } else if isLoading && fetched == nil {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text("正在拉取插件目录…")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else if let fetched {
                        if entries.isEmpty {
                            Text(hasActiveFilter ? "此源中无匹配当前条件的插件。" : "此插件源当前暂无可展示条目。")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.secondary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                                if index > 0 { SettingsDivider() }
                                storeEntryRow(entry: entry, source: source, catalogURL: fetched.resolvedURL)
                            }
                        }
                    } else {
                        HStack(spacing: 10) {
                            Text("尚未拉取 \(source.location) 的插件目录。")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            SettingsButton(title: "拉取目录") {
                                refreshSource(source)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func storeEntryRow(
        entry: PluginCatalogEntry,
        source: PluginSource,
        catalogURL: URL
    ) -> some View {
        let status = pluginInstaller.catalogEntryStatus(for: entry)
        let isCompatible = pluginInstaller.isCompatible(entry: entry)
        let isBusy = pluginInstaller.activePluginOperations.contains(entry.id) || isPreparingBatch
        let knownPermissions = entry.knownPermissions
        let rawPermCount = entry.permissions?.count ?? 0

        HStack(alignment: .center, spacing: 12) {
            PluginIconBadge(entry: entry)
                .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.name)
                        .font(Theme.rowTitleFont)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text("v\(entry.version)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.tertiary)
                        .fixedSize()
                    if entry.official == true {
                        FogPillBadge("官方推荐", style: .organic(.sage), compact: true)
                    }
                    if let category = entry.normalizedCategory {
                        FogPillBadge(PluginCategory.shortLabel(for: category), style: .fog, compact: true)
                    }
                }

                if let summary = entry.summary, !summary.isEmpty {
                    Text(summary)
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 6) {
                    if !entry.normalizedKeywords.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(Array(entry.normalizedKeywords.prefix(4)), id: \.self) { keyword in
                                ShortcutTag(keyword: keyword)
                            }
                            if entry.normalizedKeywords.count > 4 {
                                Text("+\(entry.normalizedKeywords.count - 4)")
                                    .font(Theme.keycapFont)
                                    .foregroundStyle(Theme.tertiary)
                            }
                        }
                    }

                    if entry.permissions != nil {
                        storePermissionPreviewPill(rawCount: rawPermCount, knownPermissions: knownPermissions)
                    }

                    if !isCompatible, let minHost = entry.minHostVersion, !minHost.isEmpty {
                        FogPillBadge(
                            "需 DontsTool ≥ v\(minHost)",
                            style: .statusError,
                            compact: true,
                            showsStatusDot: true
                        )
                    } else if let minHost = entry.minHostVersion, !minHost.isEmpty {
                        Text("≥ v\(minHost)")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Theme.tertiary)
                            .fixedSize()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // 右侧安装/更新/管理动作
            HStack(spacing: 8) {
                if !isCompatible {
                    SettingsButton(title: "不兼容") {}
                        .disabled(true)
                        .opacity(0.45)
                        .help("需升级 DontsTool 至 v\(entry.minHostVersion ?? "") 或更高版本（当前 v\(pluginInstaller.hostVersion)）")
                } else {
                    switch status {
                    case .notInstalled:
                        if entry.official == true {
                            SettingsPrimaryButton(
                                title: isBusy ? "校验中…" : "安装",
                                isEnabled: !isBusy
                            ) {
                                beginInspect(entry: entry, source: source, catalogURL: catalogURL)
                            }
                        } else {
                            SettingsButton(title: isBusy ? "校验中…" : "安装") {
                                beginInspect(entry: entry, source: source, catalogURL: catalogURL)
                            }
                            .disabled(isBusy)
                            .opacity(isBusy ? 0.55 : 1)
                        }

                    case let .updateAvailable(installedVersion, latestVersion):
                        VStack(alignment: .trailing, spacing: 4) {
                            FogPillBadge(
                                "v\(installedVersion) → v\(latestVersion)",
                                style: .organic(.oat),
                                compact: true
                            )
                            SettingsPrimaryButton(
                                title: isBusy ? "校验中…" : "更新",
                                isEnabled: !isBusy
                            ) {
                                beginInspect(entry: entry, source: source, catalogURL: catalogURL)
                            }
                        }

                    case .upToDate:
                        FogPillBadge("已安装", style: .statusReady, compact: true, showsStatusDot: true)
                        Button {
                            withAnimation(Motion.switchEasing) {
                                installedSearchQuery = ""
                                expandedPluginID = entry.id
                                segment = .installed
                            }
                        } label: {
                            Text("管理")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(Theme.secondary)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                        .help("在已安装插件中管理与配置")
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    @ViewBuilder
    private func storePermissionPreviewPill(
        rawCount: Int,
        knownPermissions: [PluginPermission]
    ) -> some View {
        if rawCount == 0 {
            FogPillBadge("无敏感权限", style: .statusReady, compact: true)
        } else {
            let hasSecret = knownPermissions.contains(.secrets)
            let hasSensitive = knownPermissions.contains(where: \.isSensitive)
            let style: FogPillBadge.Style = hasSecret ? .organic(.blush) : (hasSensitive ? .organic(.oat) : .fog)
            let tooltip = knownPermissions.isEmpty
                ? "此插件声明了 \(rawCount) 项权限，安装前会进行完整清单审查"
                : knownPermissions.map { "\($0.displayName)（\($0.rawValue)）" }.joined(separator: "、")
            FogPillBadge("\(rawCount) 项权限", style: style, compact: true)
                .help(tooltip)
        }
    }

    // MARK: - 插件源管理卡片（可折叠）

    private var sourceManagementSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Button {
                withAnimation(Motion.switchEasing) {
                    isSourcesExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Text("sources // 插件源管理")
                        .font(Theme.monoCaptionFont)
                        .foregroundStyle(Theme.secondary)
                    Spacer(minLength: 4)
                    Text("\(pluginSources.sources.count) 个插件源")
                        .font(Theme.monoCaptionFont)
                        .foregroundStyle(Theme.tertiary)
                    Image(systemName: isSourcesExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Theme.tertiary)
                }
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isSourcesExpanded {
                FogSurface(cornerRadius: Metrics.settingsGroupCornerRadius, showsShadow: true, shadowRadius: 8, shadowY: 2) {
                    VStack(spacing: 0) {
                        SettingsRow(
                            title: "添加自定义源",
                            subtitle: "支持 GitHub 单插件仓、合集仓（owner/repo）或 HTTPS catalog.json 链接"
                        ) {
                            let trimmed = newSourceInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            HStack(spacing: 8) {
                                SettingsTextField(
                                    placeholder: "owner/repo 或 https://…/catalog.json",
                                    text: $newSourceInput,
                                    width: 240,
                                    onSubmit: addSource
                                )
                                SettingsPrimaryButton(title: "添加源", isEnabled: !trimmed.isEmpty) {
                                    addSource()
                                }
                            }
                        }

                        ForEach(pluginSources.sources) { source in
                            SettingsDivider()
                            sourceManagementRow(source: source)
                        }
                    }
                }
            }
        }
    }

    private func sourceManagementRow(source: PluginSource) -> some View {
        let fetched = pluginInstaller.catalogsBySourceID[source.id]
        let isLoading = pluginInstaller.loadingSourceIDs.contains(source.id)
        let loadError = pluginInstaller.sourceErrors[source.id]

        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(source.name)
                        .font(Theme.rowTitleFont)
                        .foregroundStyle(Theme.ink)
                    if source.isBuiltIn {
                        FogPillBadge("官方", style: .statusReady, compact: true, showsStatusDot: true)
                    } else if fetched?.isSinglePluginFallback == true {
                        FogPillBadge("单插件仓", style: .fog, compact: true)
                    }
                    if let count = fetched?.catalog.plugins.count {
                        Text("\(count) 个插件")
                            .font(Theme.monoCaptionFont)
                            .foregroundStyle(Theme.tertiary)
                    }
                }
                Text(source.location)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let loadError {
                    Text("拉取失败：\(loadError)")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.statusError)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                SettingsButton(title: isLoading ? "刷新中…" : "刷新") {
                    refreshSource(source)
                }
                .disabled(isLoading)
                .opacity(isLoading ? 0.55 : 1)

                if !source.isBuiltIn {
                    destructiveOutlineButton(title: "移除", isDisabled: isLoading) {
                        if pluginSources.removeSource(id: source.id) {
                            showStatus("已移除插件源「\(source.name)」", isError: false)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - 通用小组件

    private func emptyFilterCard(
        title: String,
        subtitle: String,
        resetTitle: String,
        onReset: @escaping () -> Void
    ) -> some View {
        FogSurface(cornerRadius: Metrics.settingsGroupCornerRadius, showsShadow: false) {
            VStack(spacing: 8) {
                Text(title)
                    .font(Theme.rowTitleFont)
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.secondary)
                SettingsButton(title: resetTitle, action: onReset)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 22)
            .frame(maxWidth: .infinity)
        }
    }

    private func destructiveOutlineButton(
        title: String,
        isDisabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.capsuleFont)
                .foregroundStyle(Theme.statusError)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.statusError.opacity(0.08), in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.statusError.opacity(0.24), lineWidth: 0.75))
                .fixedSize()
        }
        .buttonStyle(FogPressStyle())
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.45 : 1)
    }

    private func resolvedSourceLabel(
        metadata: PluginInstallMetadata?,
        origin: PluginOrigin
    ) -> (text: String, isMonospaced: Bool) {
        if let repo = metadata?.sourceRepo.trimmingCharacters(in: .whitespacesAndNewlines), !repo.isEmpty {
            if repo.caseInsensitiveCompare(PluginSourceStore.officialRepoLocation) == .orderedSame {
                return ("官方", false)
            }
            return (repo, true)
        }
        return (origin == .bundled ? "官方预装" : "本地开发", false)
    }

    private func sourceTagPill(_ text: String, isMonospaced: Bool) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium, design: isMonospaced ? .monospaced : .default))
            .foregroundStyle(Theme.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Theme.fogDeep, in: Capsule())
    }

    private func statusBanner(message: String, isError: Bool) -> some View {
        let toneColor = isError ? Theme.statusError : Theme.statusReady
        return HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(toneColor)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(isError ? Theme.statusError : Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            Button {
                statusMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.tertiary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭提示")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            toneColor.opacity(0.08),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(toneColor.opacity(0.24), lineWidth: 0.75)
        )
    }

    // MARK: - Actions

    private func addSource() {
        let raw = newSourceInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        do {
            let added = try pluginSources.addSource(location: raw)
            newSourceInput = ""
            showStatus("已添加插件源「\(added.name)」，正在拉取目录…", isError: false)
            refreshSource(added)
        } catch {
            showStatus(error.localizedDescription, isError: true)
        }
    }

    private func refreshSource(_ source: PluginSource) {
        Task {
            do {
                let fetched = try await pluginInstaller.fetchCatalog(for: source)
                showStatus("已刷新「\(source.name)」，共 \(fetched.catalog.plugins.count) 个插件", isError: false)
            } catch {
                showStatus("刷新「\(source.name)」失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    private func checkForUpdates() {
        guard !isCheckingUpdates else { return }
        isCheckingUpdates = true
        Task {
            defer { isCheckingUpdates = false }
            await pluginInstaller.refreshAllCatalogs(for: pluginSources.sources)
            let count = pluginInstaller.availableUpdateCount
            if count > 0 {
                showStatus("发现 \(count) 个已安装插件有兼容新版本可用", isError: false)
            } else {
                showStatus("已检查全部插件源，当前已安装插件均为最新版本", isError: false)
            }
        }
    }

    private func beginInspect(entry: PluginCatalogEntry, source: PluginSource, catalogURL: URL?) {
        Task {
            do {
                let staged = try await pluginInstaller.inspectPackage(
                    entry: entry,
                    from: source,
                    catalogURL: catalogURL
                )
                pendingInstall = staged
            } catch {
                showStatus("下载或校验「\(entry.name)」失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    private func beginUpdateAllInspect() {
        let updates = pluginInstaller.availableUpdates
        guard !updates.isEmpty, !isPreparingBatch else { return }
        isPreparingBatch = true
        Task {
            defer { isPreparingBatch = false }
            var stagedList: [StagedPluginInstall] = []
            var failures: [String] = []
            for update in updates {
                do {
                    let staged = try await pluginInstaller.inspectPackage(
                        entry: update.entry,
                        from: update.source,
                        catalogURL: update.catalogURL
                    )
                    stagedList.append(staged)
                } catch {
                    failures.append("\(update.entry.name)：\(error.localizedDescription)")
                }
            }
            if !stagedList.isEmpty {
                pendingBatchInstall = PendingBatchInstall(mode: .updateAll, items: stagedList)
                if !failures.isEmpty {
                    showStatus("部分插件更新校验失败：\(failures.joined(separator: "；"))", isError: true)
                }
            } else if !failures.isEmpty {
                showStatus("无法准备插件更新：\(failures.joined(separator: "；"))", isError: true)
            }
        }
    }

    private func beginBatchInspect(
        entries: [PluginCatalogEntry],
        source: PluginSource,
        catalogURL: URL?,
        mode: BatchInstallMode
    ) {
        guard !entries.isEmpty, !isPreparingBatch else { return }
        isPreparingBatch = true
        Task {
            defer { isPreparingBatch = false }
            var stagedList: [StagedPluginInstall] = []
            var failures: [String] = []
            for entry in entries {
                do {
                    let staged = try await pluginInstaller.inspectPackage(
                        entry: entry,
                        from: source,
                        catalogURL: catalogURL
                    )
                    stagedList.append(staged)
                } catch {
                    failures.append("\(entry.name)：\(error.localizedDescription)")
                }
            }
            if !stagedList.isEmpty {
                pendingBatchInstall = PendingBatchInstall(mode: mode, items: stagedList)
                if !failures.isEmpty {
                    showStatus("部分推荐插件校验失败：\(failures.joined(separator: "；"))", isError: true)
                }
            } else if !failures.isEmpty {
                showStatus("无法准备推荐插件：\(failures.joined(separator: "；"))", isError: true)
            }
        }
    }

    private func uninstall(_ record: PluginLoadRecord) {
        Task {
            do {
                try await pluginInstaller.uninstall(pluginID: record.id)
                if expandedPluginID == record.id {
                    expandedPluginID = nil
                }
                showStatus("已卸载插件「\(record.name)」", isError: false)
            } catch {
                showStatus("卸载「\(record.name)」失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    private func openPluginsDirectory() {
        if let dir = try? pluginManager.ensureUserPluginsDirectoryExists() {
            NSWorkspace.shared.open(dir)
        }
    }

    private func showStatus(_ message: String, isError: Bool) {
        statusMessage = message
        statusIsError = isError
    }
}

// MARK: - 轻量搜索框

private struct FogInlineSearchBar: View {
    let placeholder: String
    @Binding var text: String
    var matchCountText: String?

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.tertiary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.ink)
                .focused($isFocused)
            if let matchCountText {
                Text(matchCountText)
                    .font(Theme.keycapFont)
                    .foregroundStyle(Theme.tertiary)
                    .fixedSize()
            }
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.tertiary)
                }
                .buttonStyle(.plain)
                .help("清空搜索")
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 32)
        .background(
            Theme.fogDeep.opacity(0.62),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isFocused ? Theme.controlBorder : Theme.hairline, lineWidth: isFocused ? 1 : 0.75)
        )
    }
}

// MARK: - 多行字符串偏好编辑器

private struct MultilinePreferenceEditor: View {
    @Binding var text: String
    let placeholder: String

    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Theme.ink)
                .scrollContentBackground(.hidden)
                .focused($isFocused)
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
            if text.isEmpty {
                Text(placeholder)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Theme.tertiary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: 64)
        .background(
            Theme.fogDeep.opacity(0.65),
            in: RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous)
                .strokeBorder(isFocused ? Theme.controlBorder : Theme.hairline, lineWidth: isFocused ? 1 : 0.75)
        )
    }
}

// MARK: - 钥匙串密钥偏好行

private struct PluginSecretPreferenceRow: View {
    let spec: PluginPreferenceSpec
    let pluginID: String
    let pluginSettings: PluginSettingsStore
    let secrets: (any SecretStoring)?
    let isMissing: Bool
    let onSecretChanged: (String?) -> Void

    @State private var draft = ""
    @State private var hasStored = false

    private var trimmedDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(spec.title)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Theme.ink)
                        if spec.isRequired {
                            Text("*")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Theme.statusError)
                        }
                        if isMissing {
                            FogPillBadge("必填", style: .organic(.blush), compact: true)
                        }
                    }

                    if let description = spec.description, !description.isEmpty {
                        Text(description)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(spacing: 5) {
                        if hasStored {
                            FogStatusDot(tone: .ready, size: 5)
                            Text("已存入钥匙串")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.statusReady)
                        } else if spec.isRequired {
                            FogStatusDot(tone: .error, size: 5)
                            Text("尚未配置")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.statusError)
                        } else {
                            Text("未设置")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.tertiary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 6) {
                    SettingsTextField(
                        placeholder: hasStored
                            ? "••••••••（留空保持不变）"
                            : (spec.placeholder ?? "输入密钥"),
                        text: $draft,
                        isSecure: true,
                        width: 170,
                        onSubmit: saveSecret
                    )

                    SettingsPrimaryButton(
                        title: "保存",
                        isEnabled: !trimmedDraft.isEmpty && secrets != nil
                    ) {
                        saveSecret()
                    }

                    if hasStored, secrets != nil {
                        Button {
                            clearSecret()
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Theme.statusError)
                                .frame(width: 24, height: 24)
                                .background(Theme.statusError.opacity(0.08), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help("从钥匙串清除密钥")
                        .accessibilityLabel("清除 \(spec.title)")
                    }
                }
            }

            Text("存于 macOS 登录钥匙串（plugin.\(pluginID).\(spec.key)），不写入导出包或日志")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Theme.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .onAppear {
            refreshStoredState()
        }
    }

    private func refreshStoredState() {
        guard let secrets else {
            hasStored = false
            return
        }
        hasStored = pluginSettings.hasStoredSecret(forPluginID: pluginID, key: spec.key, using: secrets)
    }

    private func saveSecret() {
        guard let secrets, !trimmedDraft.isEmpty else { return }
        pluginSettings.setSecret(trimmedDraft, forPluginID: pluginID, key: spec.key, using: secrets)
        draft = ""
        hasStored = true
        onSecretChanged("已将「\(spec.title)」安全写入 macOS 登录钥匙串")
    }

    private func clearSecret() {
        guard let secrets else { return }
        pluginSettings.setSecret(nil, forPluginID: pluginID, key: spec.key, using: secrets)
        draft = ""
        hasStored = false
        onSecretChanged("已清除「\(spec.title)」钥匙串凭据")
    }
}

// MARK: - 插件有机色块图标名片

private struct PluginIconBadge: View {
    private enum Mode {
        case image(NSImage)
        case swatch(Theme.OrganicSwatch, symbol: String)
    }

    private let mode: Mode
    private let cornerRadius: CGFloat
    private let symbolSize: CGFloat

    init(record: PluginLoadRecord, cornerRadius: CGFloat = 8, symbolSize: CGFloat = 15) {
        self.cornerRadius = cornerRadius
        self.symbolSize = symbolSize
        if case .failed = record.status {
            self.mode = .swatch(.blush, symbol: "exclamationmark.triangle")
            return
        }
        if let manifest = record.manifest {
            self.mode = Self.resolve(from: manifest)
        } else {
            self.mode = .swatch(.mist, symbol: "puzzlepiece.extension")
        }
    }

    init(manifest: ResolvedPluginManifest, cornerRadius: CGFloat = 8, symbolSize: CGFloat = 16) {
        self.cornerRadius = cornerRadius
        self.symbolSize = symbolSize
        self.mode = Self.resolve(from: manifest)
    }

    init(entry: PluginCatalogEntry, cornerRadius: CGFloat = 8, symbolSize: CGFloat = 15) {
        self.cornerRadius = cornerRadius
        self.symbolSize = symbolSize
        let swatch = entry.resolvedTint.organicSwatch ?? .mist
        let trimmedSymbol = entry.symbol?.trimmingCharacters(in: .whitespacesAndNewlines)
        let symbol = (trimmedSymbol?.isEmpty == false) ? trimmedSymbol! : "puzzlepiece.extension"
        self.mode = .swatch(swatch, symbol: symbol)
    }

    private static func resolve(from manifest: ResolvedPluginManifest) -> Mode {
        if let iconPath = manifest.iconPath, let image = NSImage(contentsOfFile: iconPath) {
            return .image(image)
        }
        if let homeIcon = manifest.homeEntry?.icon {
            switch homeIcon {
            case let .image(path):
                if let image = NSImage(contentsOfFile: path) {
                    return .image(image)
                }
            case let .symbol(name, tint):
                return .swatch(tint.organicSwatch ?? .mist, symbol: name)
            case let .glyph(_, tint):
                return .swatch(tint.organicSwatch ?? .mist, symbol: "puzzlepiece.extension")
            case .application, .file:
                break
            }
        }
        return .swatch(.mist, symbol: "puzzlepiece.extension")
    }

    var body: some View {
        switch mode {
        case .image(let image):
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Theme.cardBorder, lineWidth: 0.75)
                )
        case let .swatch(swatch, symbol):
            FogOrganicSwatchCard(
                swatch: swatch,
                symbol: symbol,
                symbolSize: symbolSize,
                cornerRadius: cornerRadius
            )
        }
    }
}

// MARK: - 流式换行布局（用于权限胶囊）

private struct FogFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            usedWidth = max(usedWidth, min(currentX - spacing, maxWidth))
        }
        return CGSize(width: usedWidth, height: currentY + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
        }
    }
}

// MARK: - 安装前权限确认 Sheet（单插件）

private struct PluginInstallConfirmationSheet: View {
    let staged: StagedPluginInstall
    let onConfirm: @MainActor (Bool) async throws -> Void
    let onCleanup: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var allowSourceOverride = false
    @State private var isCommitting = false
    @State private var didCommit = false
    @State private var errorMessage: String?

    private var sortedPermissions: [PluginPermission] {
        staged.manifest.permissions.sorted { lhs, rhs in
            if lhs.isSensitive != rhs.isSensitive { return lhs.isSensitive && !rhs.isSensitive }
            return lhs.rawValue < rhs.rawValue
        }
    }

    private var canConfirm: Bool {
        !isCommitting && (!staged.hasSourceConflict || allowSourceOverride)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                PluginIconBadge(manifest: staged.manifest, cornerRadius: 9, symbolSize: 16)
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(staged.isUpdate ? "确认更新插件" : "确认安装插件")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    Text("\(staged.manifest.name)（\(staged.manifest.id)）")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    SettingsGroup(caption: "meta // 插件信息") {
                        SettingsRow(title: "版本") {
                            if let existing = staged.existingVersion, staged.isUpdate {
                                FogPillBadge(
                                    "v\(existing) → v\(staged.manifest.version)",
                                    style: .organic(.oat),
                                    compact: true
                                )
                            } else {
                                Text("v\(staged.manifest.version)")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(Theme.ink)
                            }
                        }

                        SettingsDivider()
                        metaTextRow(title: "来源仓库", text: staged.sourceRepo)

                        SettingsDivider()
                        metaTextRow(
                            title: "运行模式",
                            text: staged.manifest.runtimeMode == .daemon ? "长驻进程（daemon）" : "单次调用（oneshot）"
                        )

                        if !staged.manifest.keywords.isEmpty {
                            SettingsDivider()
                            SettingsRow(title: "触发关键词") {
                                HStack(spacing: 4) {
                                    ForEach(Array(staged.manifest.keywords.prefix(5)), id: \.self) { keyword in
                                        ShortcutTag(keyword: keyword)
                                    }
                                }
                            }
                        }

                        if staged.manifest.hasPreferences {
                            SettingsDivider()
                            let count = staged.manifest.preferences.count
                            let desc = staged.manifest.hasSecretPreferences
                                ? "\(count) 项（含钥匙串密钥）"
                                : "\(count) 项，安装后可在卡片内配置"
                            metaTextRow(title: "可配置项", text: desc)
                        }

                        SettingsDivider()
                        SettingsRow(title: "SHA-256 校验") {
                            HStack(spacing: 6) {
                                Image(systemName: staged.sha256Verified ? "checkmark.shield.fill" : "exclamationmark.shield")
                                    .font(.system(size: 12))
                                    .foregroundStyle(staged.sha256Verified ? Theme.statusReady : Theme.statusWarning)
                                Text(staged.sha256Verified ? "校验通过" : "目录未提供哈希")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(staged.sha256Verified ? Theme.statusReady : Theme.statusWarning)
                                Text(String(staged.sha256.prefix(12)) + "…")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(Theme.tertiary)
                                    .help(staged.sha256)
                            }
                        }
                    }

                    SettingsGroup(caption: "permissions // 申请的宿主权限（\(sortedPermissions.count) 项）") {
                        if sortedPermissions.isEmpty {
                            HStack {
                                FogPillBadge(
                                    "此插件未申请敏感系统权限",
                                    systemImage: "checkmark.shield",
                                    style: .statusReady,
                                    compact: true
                                )
                                Spacer(minLength: 0)
                            }
                            .padding(12)
                        } else {
                            ForEach(Array(sortedPermissions.enumerated()), id: \.element) { index, permission in
                                if index > 0 { SettingsDivider() }
                                PermissionReviewRow(permission: permission)
                            }
                        }
                    }

                    if staged.hasSourceConflict {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(Theme.statusWarning)
                                    .padding(.top, 1)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("跨源同名插件冲突警告")
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(Theme.statusWarning)
                                    Text("已安装的「\(staged.manifest.id)」来自源「\(staged.existingSourceRepo ?? "未知来源")」，即将安装的包来自「\(staged.sourceRepo)」。请确认来源可信后再覆盖。")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(Theme.ink)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Toggle("我了解风险，确认覆盖来自其他源的同名插件", isOn: $allowSourceOverride)
                                .toggleStyle(.checkbox)
                                .font(.system(size: 12, weight: .medium))
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            Theme.statusWarning.opacity(0.10),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Theme.statusWarning.opacity(0.40), lineWidth: 1)
                        )
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.statusError)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxHeight: 340)

            HStack {
                Spacer()
                SettingsButton(title: "取消") {
                    dismiss()
                }
                .disabled(isCommitting)

                SettingsPrimaryButton(
                    title: isCommitting ? "处理中…" : (staged.isUpdate ? "确认更新" : "确认安装"),
                    isEnabled: canConfirm
                ) {
                    commit()
                }
            }
        }
        .padding(18)
        .frame(width: 480)
        .background(Theme.canvas)
        .tint(Theme.ink)
        .onDisappear {
            if !didCommit {
                onCleanup()
            }
        }
    }

    private func metaTextRow(title: String, text: String) -> some View {
        SettingsRow(title: title) {
            Text(text)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private func commit() {
        guard canConfirm else { return }
        isCommitting = true
        errorMessage = nil
        Task {
            defer { isCommitting = false }
            do {
                try await onConfirm(allowSourceOverride)
                didCommit = true
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - 批量推荐安装 / 全部更新权限确认 Sheet

private struct BatchPluginInstallConfirmationSheet: View {
    let mode: BatchInstallMode
    let items: [StagedPluginInstall]
    let onConfirm: @MainActor (Bool) async -> Void
    let onCleanup: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var allowSourceOverride = false
    @State private var isCommitting = false
    @State private var didCommit = false

    private var hasAnyConflict: Bool {
        items.contains(where: \.hasSourceConflict)
    }

    private var combinedPermissions: [PluginPermission] {
        var all = Set<PluginPermission>()
        for item in items {
            all.formUnion(item.manifest.permissions)
        }
        return all.sorted { lhs, rhs in
            if lhs.isSensitive != rhs.isSensitive { return lhs.isSensitive && !rhs.isSensitive }
            return lhs.rawValue < rhs.rawValue
        }
    }

    private var canConfirm: Bool {
        !isCommitting && (!hasAnyConflict || allowSourceOverride)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                FogOrganicSwatchCard(
                    swatch: mode.swatch,
                    symbol: mode.symbol,
                    symbolSize: 16,
                    cornerRadius: 9
                )
                .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(mode.titlePrefix)（\(items.count) 个）")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    Text(mode.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    SettingsGroup(caption: mode.listCaption) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { SettingsDivider() }
                            HStack(spacing: 10) {
                                PluginIconBadge(manifest: item.manifest, cornerRadius: 7, symbolSize: 13)
                                    .frame(width: 28, height: 28)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(item.manifest.name)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(Theme.ink)
                                        if let existing = item.existingVersion, item.isUpdate {
                                            FogPillBadge(
                                                "v\(existing) → v\(item.manifest.version)",
                                                style: .organic(.oat),
                                                compact: true
                                            )
                                        } else {
                                            Text("v\(item.manifest.version)")
                                                .font(.system(size: 11, design: .monospaced))
                                                .foregroundStyle(Theme.tertiary)
                                        }
                                    }
                                    Text(item.manifest.keywords.isEmpty ? item.manifest.id : item.manifest.keywords.joined(separator: " / "))
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(Theme.secondary)
                                }
                                Spacer()
                                Image(systemName: item.sha256Verified ? "checkmark.shield.fill" : "exclamationmark.shield")
                                    .font(.system(size: 12))
                                    .foregroundStyle(item.sha256Verified ? Theme.statusReady : Theme.statusWarning)
                                    .help(item.sha256Verified ? "已通过 SHA-256 校验" : "目录未提供 SHA-256")
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                        }
                    }

                    SettingsGroup(caption: "permissions // 合并申请的宿主权限（\(combinedPermissions.count) 项）") {
                        if combinedPermissions.isEmpty {
                            HStack {
                                FogPillBadge(
                                    "这些插件未申请敏感系统权限",
                                    systemImage: "checkmark.shield",
                                    style: .statusReady,
                                    compact: true
                                )
                                Spacer(minLength: 0)
                            }
                            .padding(12)
                        } else {
                            ForEach(Array(combinedPermissions.enumerated()), id: \.element) { index, permission in
                                if index > 0 { SettingsDivider() }
                                PermissionReviewRow(permission: permission)
                            }
                        }
                    }

                    if hasAnyConflict {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("检测到部分已安装插件来自其他源，覆盖安装前请显式确认。")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(Theme.statusWarning)
                            Toggle("我了解风险，确认覆盖来自其他源的同名插件", isOn: $allowSourceOverride)
                                .toggleStyle(.checkbox)
                                .font(.system(size: 12, weight: .medium))
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            Theme.statusWarning.opacity(0.10),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Theme.statusWarning.opacity(0.40), lineWidth: 1)
                        )
                    }
                }
            }
            .frame(maxHeight: 340)

            HStack {
                Spacer()
                SettingsButton(title: "取消") {
                    dismiss()
                }
                .disabled(isCommitting)

                SettingsPrimaryButton(
                    title: isCommitting ? "处理中…" : "确认\(mode.confirmVerb)（\(items.count)）",
                    isEnabled: canConfirm
                ) {
                    guard canConfirm else { return }
                    isCommitting = true
                    Task {
                        defer { isCommitting = false }
                        await onConfirm(allowSourceOverride)
                        didCommit = true
                        dismiss()
                    }
                }
            }
        }
        .padding(18)
        .frame(width: 500)
        .background(Theme.canvas)
        .tint(Theme.ink)
        .onDisappear {
            if !didCommit {
                onCleanup()
            }
        }
    }
}

// MARK: - 权限风险分级审查行

private struct PermissionReviewRow: View {
    let permission: PluginPermission

    private var iconName: String {
        if permission == .secrets { return "key.fill" }
        if permission.isSensitive { return "exclamationmark.shield" }
        return "checkmark.circle"
    }

    private var iconColor: Color {
        if permission == .secrets { return Theme.statusError }
        if permission.isSensitive { return Theme.statusWarning }
        return Theme.statusReady
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: iconName)
                .font(.system(size: 12))
                .foregroundStyle(iconColor)
                .frame(width: 14)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(permission.displayName)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    if permission == .secrets {
                        FogPillBadge("密钥", style: .organic(.blush), compact: true)
                    } else if permission.isSensitive {
                        FogPillBadge("敏感", style: .organic(.oat), compact: true)
                    }
                }
                Text(permission.summary)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(permission.rawValue)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(Theme.tertiary)
                .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}
