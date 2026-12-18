import AppKit
import DontsToolCore
import Foundation
import Security
import SwiftUI

struct GeneralSettingsTabView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var login: LoginItemManager
    @ObservedObject var appIndex: AppIndex
    let onRescan: () -> Void
    let onHotKeyRecordingChanged: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsGroup(caption: "启动与快捷键") {
                SettingsRow(title: "呼出快捷键", subtitle: "在任意应用中呼出；也可双击 ⌘/⌥/⌃/⇧") {
                    HotKeyRecorder(
                        display: HotKeyFormatter.displayString(for: settings.hotKey)
                    ) { configuration in
                        settings.setHotKey(configuration)
                    } onRecordingChanged: { isRecording in
                        onHotKeyRecordingChanged(isRecording)
                    }
                }
                SettingsDivider()
                SettingsRow(title: "登录时启动", subtitle: "在登录 Mac 后自动运行") {
                    Toggle("", isOn: Binding(
                        get: { login.isEnabled },
                        set: { login.setEnabled($0) }
                    ))
                    .toggleStyle(FogToggleStyle())
                    .labelsHidden()
                }
                SettingsDivider()
                SettingsRow(title: "外观", subtitle: "跟随 macOS 系统外观") {
                    SettingsBadge(text: "跟随系统")
                }
            }

            pinnedAppsGroup

            SettingsGroup(caption: "系统偏好") {
                SettingsRow(
                    title: "首选终端",
                    subtitle: "用于快速打开以及外部插件（文件搜索、IDEA 项目、终端与访达等）的「在终端中打开」"
                ) {
                    let terminalOptions: [FogSelectOption<String>] = {
                        var list = [FogSelectOption("", title: "自动（优先当前运行终端）")]
                        list.append(contentsOf: installedTerminals.map { FogSelectOption($0.bundleID, title: $0.displayName) })
                        if let unavailablePreferredTerminal {
                            list.append(
                                FogSelectOption(
                                    unavailablePreferredTerminal.bundleID,
                                    title: "\(unavailablePreferredTerminal.displayName)（未安装）"
                                )
                            )
                        }
                        return list
                    }()
                    FogSelectField(
                        options: terminalOptions,
                        selection: Binding(
                            get: { settings.preferredTerminalBundleID },
                            set: { settings.setPreferredTerminalBundleID($0) }
                        ),
                        alignment: .trailing,
                        minMenuWidth: 210,
                        accessibilityLabel: "首选终端"
                    )
                    .frame(width: 210)
                }
                SettingsDivider()
                SettingsRow(
                    title: "已索引 \(appIndex.apps.count) 个应用",
                    subtitle: appIndex.lastError ?? (appIndex.isMonitoring
                        ? "安装、更新或移除应用后自动更新，也可手动重新扫描"
                        : "自动更新暂不可用，请手动重新扫描")
                ) {
                    HStack(spacing: 8) {
                        FogKeyCap("⌘R")
                        SettingsButton(title: "重新扫描", action: onRescan)
                    }
                }
            }

            SettingsPrivacyNote()
        }
    }

    // MARK: - 常用应用固定管理

    private var pinnedAppsGroup: some View {
        SettingsGroup(caption: "首页常用应用") {
            SettingsRow(
                title: "默认排序方式",
                subtitle: "未固定槽位按此规则自动补足至 \(SettingsStore.maxPinnedApps) 个；默认「智能常用」综合频率与近期使用"
            ) {
                FogSelectField(
                    options: SettingsStore.ApplicationSortOrder.allCases.map {
                        FogSelectOption($0, title: $0.displayName)
                    },
                    selection: Binding(
                        get: { settings.applicationSortOrder },
                        set: { settings.setApplicationSortOrder($0) }
                    ),
                    alignment: .trailing,
                    minMenuWidth: 160,
                    accessibilityLabel: "应用排序方式"
                )
                .frame(width: 160)
            }

            SettingsDivider()

            SettingsRow(
                title: "已固定应用（\(settings.pinnedAppBundleIDs.count)/\(SettingsStore.maxPinnedApps)）",
                subtitle: "固定项锁定在首页顶部常用应用最左侧，也可在启动器中选中应用按 ⌘K 固定或取消"
            ) {
                HStack(spacing: 8) {
                    if settings.canPinMoreApps && !unpinnedIndexedApps.isEmpty {
                        FogDropdownMenu(
                            alignment: .trailing,
                            minWidth: 200,
                            maxHeight: 280,
                            accessibilityLabel: "添加固定应用",
                            items: {
                                unpinnedIndexedApps.map { entry in
                                    let identifier = pinIdentifier(for: entry)
                                    return .action(id: identifier, title: entry.displayName) {
                                        _ = settings.pinApp(identifier)
                                    }
                                }
                            }
                        ) { isOpen in
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.system(size: 10.5, weight: .medium))
                                Text("添加固定")
                                    .font(Theme.capsuleFont)
                            }
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(isOpen ? Theme.rowSelected : Theme.controlFill, in: Capsule())
                            .overlay(Capsule().strokeBorder(isOpen ? Theme.ink.opacity(0.24) : Theme.cardBorder, lineWidth: 0.75))
                        }
                        .fixedSize()
                    }

                    if !settings.pinnedAppBundleIDs.isEmpty {
                        SettingsButton(title: "全部移除") {
                            settings.setPinnedAppBundleIDs([])
                        }
                    }
                }
            }

            if settings.pinnedAppBundleIDs.isEmpty {
                SettingsDivider()
                Text("尚未手动固定应用；启动器首页将按「\(settings.applicationSortOrder.displayName)」自动展示常用应用。")
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
            } else {
                ForEach(Array(settings.pinnedAppBundleIDs.enumerated()), id: \.element) { index, identifier in
                    SettingsDivider()
                    pinnedAppRow(index: index, identifier: identifier)
                }
            }
        }
    }

    private func pinnedAppRow(index: Int, identifier: String) -> some View {
        let entry = indexedApp(for: identifier)
        let title = entry?.displayName ?? fallbackDisplayName(for: identifier)

        return HStack(spacing: 10) {
            Text(String(format: "%02d", index + 1))
                .font(Theme.monoCaptionFont)
                .foregroundStyle(Theme.tertiary)
                .frame(width: 20, alignment: .leading)

            if let entry {
                Image(nsImage: FileIconImage.image(for: entry.url.path))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
            } else {
                Image(systemName: "app.dashed")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(Theme.tertiary)
                    .frame(width: 20, height: 20)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(Theme.rowTitleFont)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(identifier)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 5) {
                reorderButton(
                    systemImage: "arrow.up",
                    label: "上移 \(title)",
                    disabled: index == 0
                ) {
                    settings.movePinnedApp(identifier, by: -1)
                }

                reorderButton(
                    systemImage: "arrow.down",
                    label: "下移 \(title)",
                    disabled: index >= settings.pinnedAppBundleIDs.count - 1
                ) {
                    settings.movePinnedApp(identifier, by: 1)
                }

                reorderButton(
                    systemImage: "xmark",
                    label: "取消固定 \(title)",
                    disabled: false
                ) {
                    _ = settings.unpinApp(identifier)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
    }

    private func reorderButton(
        systemImage: String,
        label: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(disabled ? Theme.quaternary : Theme.ink)
                .frame(width: 24, height: 24)
                .background(Theme.controlFill, in: Circle())
                .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 0.5))
        }
        .buttonStyle(FogPressStyle())
        .disabled(disabled)
        .help(label)
        .accessibilityLabel(label)
    }

    private func pinIdentifier(for entry: AppEntry) -> String {
        if let bundleID = entry.bundleID?.trimmingCharacters(in: .whitespacesAndNewlines), !bundleID.isEmpty {
            return bundleID
        }
        return entry.id
    }

    private func indexedApp(for identifier: String) -> AppEntry? {
        appIndex.apps.first { entry in
            pinIdentifier(for: entry) == identifier || entry.id == identifier
        }
    }

    private func fallbackDisplayName(for identifier: String) -> String {
        if identifier.hasPrefix("/") {
            return URL(fileURLWithPath: identifier).deletingPathExtension().lastPathComponent
        }
        return identifier.split(separator: ".").last.map(String.init) ?? identifier
    }

    private var unpinnedIndexedApps: [AppEntry] {
        appIndex.apps
            .filter { entry in
                let pinID = pinIdentifier(for: entry)
                return !settings.isAppPinned(pinID) && !settings.isAppPinned(entry.id)
            }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    private var installedTerminals: [TerminalAppDescriptor] {
        SystemTerminalFinderService().installedTerminals()
    }

    private var unavailablePreferredTerminal: TerminalAppDescriptor? {
        let configured = settings.preferredTerminalBundleID
        guard !configured.isEmpty,
              !installedTerminals.contains(where: { $0.matches(bundleID: configured) }) else {
            return nil
        }
        return TerminalAppCatalog.descriptor(forBundleID: configured)
            ?? TerminalAppDescriptor(bundleID: configured, displayName: configured)
    }
}

// MARK: - 网址与搜索（Tab 2）

struct WebsitesAndSearchTabView: View {
    @Binding var section: WebsitesAndSearchSection
    @ObservedObject var websites: WebsiteShortcutStore
    @ObservedObject var searchEngines: SearchEngineStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                FogSegmentedControl(
                    options: WebsitesAndSearchSection.allCases,
                    selection: $section
                ) { item, _ in
                    Text(item.rawValue)
                }
                Spacer(minLength: 0)
            }

            switch section {
            case .websites:
                WebsiteShortcutsSettingsView(store: websites)
            case .searchEngines:
                SearchEnginesSettingsView(store: searchEngines, websites: websites)
            }
        }
    }
}

// MARK: - 工具与插件（Tab 3）

struct ToolsAndPluginsTabView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var pluginManager: PluginManager
    @ObservedObject var pluginSettings: PluginSettingsStore
    @ObservedObject var pluginSources: PluginSourceStore
    @ObservedObject var pluginInstaller: PluginInstaller
    let onReloadPlugins: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ToolsSettingsTabView(settings: settings)
            PluginsSettingsTabView(
                pluginManager: pluginManager,
                pluginSettings: pluginSettings,
                pluginSources: pluginSources,
                pluginInstaller: pluginInstaller,
                onReloadPlugins: onReloadPlugins
            )
        }
    }
}

// MARK: - AI 与翻译（Tab 4）

struct AIAndTranslationTabView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var aiConsumers: AIConsumerRegistry
    let secrets: SecretStoring
    let aiService: RemoteAIChatService
    @ObservedObject var selectionTranslation: SelectionTranslationController

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            AIModelsSettingsTabView(
                settings: settings,
                aiConsumers: aiConsumers,
                secrets: secrets,
                aiService: aiService
            )
            TranslationSettingsTabView(
                settings: settings,
                selectionTranslation: selectionTranslation,
                secrets: secrets
            )
        }
    }
}

// MARK: - 关于（Tab 7）

struct AboutSettingsTabView: View {
    @ObservedObject var updates: AppUpdateController

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            FogSurface(
                cornerRadius: Metrics.settingsGroupCornerRadius,
                showsShadow: true,
                shadowRadius: 8,
                shadowY: 2
            ) {
                ZStack(alignment: .bottomTrailing) {
                    FogGhostWord("DONTS", size: 104)
                        .offset(x: 14, y: 26)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("DontsTool")
                                .font(.system(size: 20, weight: .semibold))
                                .tracking(-0.3)
                                .foregroundStyle(Theme.ink)
                            Spacer(minLength: 4)
                            FogPillBadge("v\(appVersion)", style: .fog, compact: true)
                        }

                        Text("原生 macOS 效率启动器，支持本机搜索、常用工具、便笺与插件扩展。")
                            .font(Theme.bodyFont)
                            .foregroundStyle(Theme.secondary)

                        HStack(spacing: 8) {
                            FogPillBadge(
                                signingBadgeText,
                                systemImage: "checkmark.seal",
                                style: .organic(.sage),
                                compact: true
                            )
                            FogPillBadge("macOS 26+", style: .fog, compact: true)
                        }
                        .padding(.top, 2)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            SettingsGroup(caption: "应用更新") {
                SettingsRow(
                    title: "检查更新",
                    subtitle: updates.availableUpdateVersion.map { "发现新版本 \($0)，点击查看更新说明并安装" }
                        ?? "通过 Sparkle 在应用内下载、校验并重启更新"
                ) {
                    SettingsPrimaryButton(
                        title: updates.availableUpdateVersion.map { "更新到 \($0)…" } ?? "检查更新…",
                        isEnabled: updates.canCheckForUpdates
                    ) {
                        updates.checkForUpdates()
                    }
                }
                SettingsDivider()
                SettingsRow(title: "自动检查更新", subtitle: "每日首次打开启动器时静默检查一次，安装前由你确认") {
                    Toggle("自动检查更新", isOn: $updates.automaticallyChecksForUpdates)
                        .toggleStyle(FogToggleStyle())
                        .labelsHidden()
                }
            }

            SettingsGroup(caption: "隐私与安全边界") {
                SettingsRow(
                    title: "本地检索与离线便笺",
                    subtitle: "应用索引、Spotlight 文件搜索、网址配置与便笺正文均保存于本机"
                ) {
                    FogPillBadge("仅存本机", style: .organic(.mist), compact: true)
                }
                SettingsDivider()
                SettingsRow(
                    title: "钥匙串凭据隔离",
                    subtitle: "AI 模型 API 密钥与 Cloudflare 同步密钥存于登录钥匙串，不写入导出包或插件进程"
                ) {
                    FogPillBadge("钥匙串加密", style: .organic(.oat), compact: true)
                }
            }

            SettingsPrivacyNote()
        }
    }

    private var signingBadgeText: String {
        var code: SecCode?
        guard SecCodeCopySelf(SecCSFlags(), &code) == errSecSuccess, let code else {
            return "ad-hoc 签名"
        }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, SecCSFlags(), &staticCode) == errSecSuccess, let staticCode else {
            return "ad-hoc 签名"
        }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(), &info) == errSecSuccess,
              let dict = info as? [String: Any],
              let flags = (dict[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value else {
            return "ad-hoc 签名"
        }
        return (flags & SecCodeSignatureFlags.adhoc.rawValue) != 0 ? "ad-hoc 签名" : "Developer ID 签名"
    }
}

private struct SettingsPrivacyNote: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock")
                .font(.system(size: 11))
            Text("设置与使用记录仅保存在本机")
                .font(Theme.rowSubtitleFont)
        }
        .foregroundStyle(Theme.tertiary)
        .frame(maxWidth: .infinity, alignment: .center)
    }
}
