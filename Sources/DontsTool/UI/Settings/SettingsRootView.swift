import DontsToolCore
import SwiftUI

@MainActor
final class SettingsNavigationState: ObservableObject {
    @Published var tab: SettingsRootView.Tab = .general
    @Published var guideSearchQuery = ""
    @Published var websitesAndSearchSection: WebsitesAndSearchSection = .websites
    @Published var pluginsSegment: PluginsSettingsSegment = .installed
}

enum WebsitesAndSearchSection: String, CaseIterable, Identifiable {
    case websites = "网址快捷入口"
    case searchEngines = "搜索引擎"

    var id: String { rawValue }
}

enum PluginsSettingsSegment: String, CaseIterable, Identifiable {
    case installed = "已安装插件"
    case marketplace = "插件市场"
    case builtinTools = "内置工具"

    var id: String { rawValue }
}

/// 设置窗口内容：Fog Stack 188pt 磨砂侧边栏（7 Tab）+ 冷雾主画布。
struct SettingsRootView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case general = "通用"
        case websitesAndSearch = "网址与搜索"
        case toolsAndPlugins = "工具与插件"
        case aiAndTranslation = "AI 与翻译"
        case sync = "同步与备份"
        case guide = "使用指南"
        case about = "关于"

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .websitesAndSearch: "link"
            case .toolsAndPlugins: "square.stack.3d.up"
            case .aiAndTranslation: "sparkles"
            case .sync: "icloud"
            case .guide: "book.closed"
            case .about: "info.circle"
            }
        }

        var monoTag: String {
            switch self {
            case .general: "general_prefs"
            case .websitesAndSearch: "websites_&_search"
            case .toolsAndPlugins: "tools_&_plugins"
            case .aiAndTranslation: "ai_&_translation"
            case .sync: "sync_&_backup"
            case .guide: "user_guide"
            case .about: "about_dontstool"
            }
        }
    }

    @ObservedObject var updates: AppUpdateController
    @ObservedObject var settings: SettingsStore
    @ObservedObject var websites: WebsiteShortcutStore
    @ObservedObject var searchEngines: SearchEngineStore
    @ObservedObject var notes: LocalNoteStore
    @ObservedObject var sync: CloudSyncCoordinator
    @ObservedObject var login: LoginItemManager
    let secrets: SecretStoring
    let aiService: RemoteAIChatService
    @ObservedObject var aiConsumers: AIConsumerRegistry
    @ObservedObject var appIndex: AppIndex
    @ObservedObject var selectionTranslation: SelectionTranslationController
    @ObservedObject var pluginManager: PluginManager
    @ObservedObject var pluginSettings: PluginSettingsStore
    @ObservedObject var pluginSources: PluginSourceStore
    @ObservedObject var pluginInstaller: PluginInstaller
    @ObservedObject var navigation: SettingsNavigationState
    let onRescan: () -> Void
    let onReloadPlugins: () -> Void
    let onHotKeyRecordingChanged: (Bool) -> Void
    let onTryGuideQuery: (String) -> Void
    let prepareBackup: @MainActor () async -> Void
    let didRestoreBackup: @MainActor () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var hoveredTab: Tab?

    private var tab: Tab { navigation.tab }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Theme.hairline.frame(width: 0.5)
            content
        }
        .frame(width: Metrics.settingsSize.width, height: Metrics.settingsSize.height)
        .background(Theme.canvas)
        .tint(Theme.ink)
    }

    // MARK: 侧边栏（188pt 磨砂导航）

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 为 macOS 红黄绿交通灯留白
            Color.clear.frame(height: 28)

            FogBrandHeader(subtitle: "settings · local_only")
                .padding(.horizontal, 16)
                .padding(.bottom, 14)

            VStack(spacing: 3) {
                ForEach(Tab.allCases) { entry in
                    sidebarItem(entry)
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                FogKeyCap(HotKeyFormatter.displayString(for: settings.hotKey))
                Text("呼出启动器")
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { Theme.hairline.frame(height: 0.5) }
        }
        .frame(width: Metrics.settingsSidebarWidth)
        .background {
            if !reduceTransparency {
                Rectangle().fill(.ultraThinMaterial)
            }
            Rectangle().fill(reduceTransparency ? Theme.card : Theme.cardFrost.opacity(0.65))
        }
    }

    private func sidebarItem(_ entry: Tab) -> some View {
        let isSelected = tab == entry
        let isHovered = hoveredTab == entry

        return Button {
            withAnimation(Motion.switchEasing) {
                navigation.tab = entry
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: entry.symbol)
                    .font(.system(size: 12.5, weight: .medium))
                    .frame(width: 16)
                Text(entry.rawValue)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                Spacer(minLength: 4)
                if entry == .toolsAndPlugins {
                    let updateCount = pluginInstaller.availableUpdateCount
                    if updateCount > 0 {
                        Text("\(updateCount)")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(isSelected ? Theme.ink : Theme.statusWarning)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                isSelected ? Theme.onInk : Theme.statusWarning.opacity(0.16),
                                in: Capsule()
                            )
                            .accessibilityLabel("\(updateCount) 个插件可更新")
                    }
                }
                if entry == .sync && !sync.pendingConflicts.isEmpty {
                    Text("\(sync.pendingConflicts.count)")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(isSelected ? Theme.ink : Theme.statusWarning)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            isSelected ? Theme.onInk : Theme.statusWarning.opacity(0.16),
                            in: Capsule()
                        )
                        .accessibilityLabel("\(sync.pendingConflicts.count) 项同步冲突")
                }
            }
            .foregroundStyle(isSelected ? Theme.onInk : Theme.secondary)
            .padding(.horizontal, 11)
            .frame(height: 34)
            .background(
                isSelected ? Theme.ink : (isHovered ? Theme.rowHover : Color.clear),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .padding(.horizontal, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredTab = hovering ? entry : (hoveredTab == entry ? nil : hoveredTab)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: 内容区

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 10) {
                    Text(tab.rawValue)
                        .font(Theme.pageTitleFont)
                        .foregroundStyle(Theme.ink)
                    FogPillBadge(tab.monoTag, style: .frost, compact: true)
                    Spacer(minLength: 0)
                }

                switch tab {
                case .general:
                    GeneralSettingsTabView(
                        settings: settings,
                        login: login,
                        appIndex: appIndex,
                        onRescan: onRescan,
                        onHotKeyRecordingChanged: onHotKeyRecordingChanged
                    )
                case .websitesAndSearch:
                    WebsitesAndSearchTabView(
                        section: $navigation.websitesAndSearchSection,
                        websites: websites,
                        searchEngines: searchEngines
                    )
                case .toolsAndPlugins:
                    ToolsAndPluginsWorkspaceView(
                        segment: $navigation.pluginsSegment,
                        settings: settings,
                        secrets: secrets,
                        pluginManager: pluginManager,
                        pluginSettings: pluginSettings,
                        pluginSources: pluginSources,
                        pluginInstaller: pluginInstaller,
                        onReloadPlugins: onReloadPlugins,
                        onTryQuery: onTryGuideQuery
                    )
                case .aiAndTranslation:
                    AIAndTranslationTabView(
                        settings: settings,
                        aiConsumers: aiConsumers,
                        secrets: secrets,
                        aiService: aiService,
                        selectionTranslation: selectionTranslation
                    )
                case .sync:
                    CloudSyncSettingsView(
                        settings: settings,
                        websites: websites,
                        searchEngines: searchEngines,
                        notes: notes,
                        sync: sync,
                        secrets: secrets,
                        prepareBackup: prepareBackup,
                        didRestoreBackup: didRestoreBackup
                    )
                case .guide:
                    GuideSettingsTabView(
                        settings: settings,
                        searchQuery: $navigation.guideSearchQuery,
                        onTryQuery: onTryGuideQuery
                    )
                case .about:
                    AboutSettingsTabView(updates: updates)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 26)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.canvas)
    }
}
