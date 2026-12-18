import DontsToolCore
import SwiftUI

struct ShortcutFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var draft: ShortcutFormDraft
    let configuration: WebsiteShortcutConfiguration
    let save: (WebsiteShortcutConfiguration) throws -> Void
    @State private var error: String?
    @State private var confirmDiscard = false
    @State private var initial: ShortcutFormDraft?

    private var dirty: Bool { initial.map { draft != $0 } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(draft.isGroup ? "编辑网址分组" : "编辑系统")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.ink)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SettingsGroup(caption: draft.isGroup ? "分组信息" : "系统信息") {
                        SettingsRow(title: draft.isGroup ? "前缀" : "系统简称", subtitle: draft.isGroup ? "如 gh、ops，不含空格" : "如 订单、api") {
                            SettingsTextField(placeholder: draft.isGroup ? "ops" : "avatar", text: $draft.keyword, width: 320)
                        }
                        SettingsDivider()
                        SettingsRow(title: draft.isGroup ? "分组名称" : "显示名称") {
                            SettingsTextField(placeholder: draft.isGroup ? "业务系统" : "Avatar 系统", text: $draft.name, width: 320)
                        }
                        if draft.isGroup {
                            SettingsDivider()
                            Text("例如 gh 代码仓库。配置 gh 后接管内置 GitHub 搜索。")
                                .font(Theme.rowSubtitleFont)
                                .foregroundStyle(Theme.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                        } else {
                            SettingsDivider()
                            SettingsRow(title: "系统别名", subtitle: "可选，每行一个") {
                                aliasEditor($draft.aliases, height: 50, width: 320)
                            }
                            SettingsDivider()
                            SettingsRow(title: "网址类型") {
                                FogSegmentedControl(
                                    options: ShortcutAddressMode.allCases,
                                    selection: $draft.addressMode
                                ) { mode, _ in
                                    Text(mode.rawValue)
                                }
                                .accessibilityLabel("网址类型")
                            }
                            if draft.addressMode == .single {
                                SettingsDivider()
                                SettingsRow(title: "网址") {
                                    SettingsTextField(placeholder: "https://orders.company.example", text: $draft.url, width: 320)
                                }
                            }
                        }
                    }

                    if !draft.isGroup {
                        if draft.addressMode == .environments { environmentFields }
                        Text("支持 HTTP/HTTPS 内网域名、IP 和端口；别名可选，每行一个。")
                            .font(Theme.rowSubtitleFont)
                            .foregroundStyle(Theme.secondary)
                        pageFields
                    }
                }
                .padding(1)
            }
            .scrollBounceBehavior(.basedOnSize)

            if let error {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.statusError)
                    .textSelection(.enabled)
            }

            HStack {
                Spacer()
                SettingsButton(title: "取消", action: cancel)
                    .keyboardShortcut(.cancelAction)
                SettingsPrimaryButton(title: "保存", action: commit)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 600, height: draft.isGroup ? 280 : 590)
        .background(Theme.canvas)
        .tint(Theme.ink)
        .onAppear { if initial == nil { initial = draft } }
        .interactiveDismissDisabled()
        .confirmationDialog("放弃未保存的修改？", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("放弃修改", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        }
    }

    private var environmentFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("省略环境时列出所有候选地址，需明确选择后才会打开。")
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.secondary)
                Spacer()
                SettingsButton(title: "添加环境") {
                    withAnimation(Motion.hoverEasing) { draft.environments.append(.init()) }
                }
            }
            ForEach($draft.environments) { $environment in
                let environmentID = environment.id
                ShortcutEnvironmentEditor(draft: $environment) {
                    withAnimation(Motion.hoverEasing) {
                        draft.environments.removeAll { $0.id == environmentID }
                    }
                }
            }
        }
    }

    private var pageFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("子页面")
                    .font(Theme.rowTitleFont)
                    .foregroundStyle(Theme.ink)
                Text("可选 · \(draft.pages.count) 个")
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.secondary)
                Spacer()
                SettingsButton(title: "添加子页面") {
                    withAnimation(Motion.hoverEasing) { draft.pages.append(.init()) }
                }
            }
            Text("例如 management 配置 /management，可用 ops avatar management prod 打开。")
                .font(Theme.rowSubtitleFont)
                .foregroundStyle(Theme.secondary)
            ForEach($draft.pages) { $page in
                let pageID = page.id
                ShortcutPageEditor(
                    draft: $page,
                    environmentKeys: draft.addressMode == .environments ? draft.environments.map(\.key) : []
                ) {
                    withAnimation(Motion.hoverEasing) { draft.pages.removeAll { $0.id == pageID } }
                }
            }
        }
    }

    private func aliasEditor(_ text: Binding<String>, height: CGFloat, width: CGFloat) -> some View {
        TextEditor(text: text)
            .font(.system(size: 12, design: .monospaced))
            .scrollContentBackground(.hidden)
            .padding(6)
            .frame(width: width, height: height)
            .background(Theme.fogDeep.opacity(0.65), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.75))
            .accessibilityLabel("系统别名，每行一个")
    }

    private func cancel() { if dirty { confirmDiscard = true } else { dismiss() } }

    private func commit() {
        do { try save(draft.proposal(in: configuration)); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}

private struct ShortcutEnvironmentEditor: View {
    @Binding var draft: ShortcutEnvironmentDraft
    let remove: () -> Void

    var body: some View {
        FogSurface(cornerRadius: 10, showsShadow: false) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(draft.name.isEmpty ? (draft.key.isEmpty ? "新环境" : draft.key) : draft.name)
                        .font(Theme.rowTitleFont)
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    SettingsButton(title: "删除环境", action: remove)
                        .accessibilityLabel("删除\(draft.name.isEmpty ? draft.key : draft.name)环境")
                }

                VStack(spacing: 8) {
                    labeledField("环境简称", text: $draft.key, placeholder: "test、prod、staging")
                    labeledField("显示名称", text: $draft.name, placeholder: "可选，例如测试")
                    labeledField("网址", text: $draft.url, placeholder: "https://orders.test.company.example")
                    HStack(alignment: .top, spacing: 12) {
                        Text("环境别名")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondary)
                            .frame(width: 72, alignment: .leading)
                            .padding(.top, 4)
                        TextEditor(text: $draft.aliases)
                            .font(.system(size: 12, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .frame(height: 44)
                            .background(Theme.fogDeep.opacity(0.65), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.75))
                            .accessibilityLabel("\(draft.key)环境别名，每行一个")
                    }
                }
            }
            .padding(12)
        }
    }

    private func labeledField(_ title: String, text: Binding<String>, placeholder: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
                .frame(width: 72, alignment: .leading)
            SettingsTextField(placeholder: placeholder, text: text, width: 420)
        }
    }
}

private struct ShortcutPageEditor: View {
    @Binding var draft: ShortcutPageDraft
    let environmentKeys: [String]
    let remove: () -> Void

    private var currentKeys: [String] {
        ShortcutPageDraft.environmentKeys(environmentKeys)
    }

    private var unknownKeys: [String] { draft.urls.keys.filter { !currentKeys.contains($0) }.sorted() }

    var body: some View {
        FogSurface(cornerRadius: 10, showsShadow: false) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(draft.name.isEmpty ? (draft.key.isEmpty ? "新子页面" : draft.key) : draft.name)
                        .font(Theme.rowTitleFont)
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    SettingsButton(title: "删除子页面", action: remove)
                        .accessibilityLabel("删除\(draft.name.isEmpty ? draft.key : draft.name)子页面")
                }

                VStack(alignment: .leading, spacing: 8) {
                    labeledField("页面简称", text: $draft.key, placeholder: "management")
                    labeledField("显示名称", text: $draft.name, placeholder: "管理后台")
                    labeledField("路径或网址", text: $draft.path, placeholder: "/management")
                    Text("以 / 开头，从站点根目录访问；也可填完整 HTTP(S) 网址")
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.secondary)
                    HStack(alignment: .top, spacing: 12) {
                        Text("页面别名")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondary)
                            .frame(width: 72, alignment: .leading)
                            .padding(.top, 4)
                        TextEditor(text: $draft.aliases)
                            .font(.system(size: 12, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .frame(height: 38)
                            .background(Theme.fogDeep.opacity(0.65), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.75))
                            .accessibilityLabel("\(draft.key)子页面别名，每行一个")
                    }
                }

                DisclosureGroup("指定环境的完整网址（可选）") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("留空使用上面的路径或网址。仅在某个环境使用特殊完整网址时填写。")
                            .font(Theme.rowSubtitleFont)
                            .foregroundStyle(Theme.secondary)
                        if currentKeys.isEmpty && unknownKeys.isEmpty {
                            Text("先配置多个环境，即可按环境指定完整网址。")
                                .font(Theme.rowSubtitleFont)
                                .foregroundStyle(Theme.secondary)
                        }
                        ForEach(currentKeys, id: \.self) { key in
                            HStack(spacing: 12) {
                                Text(key)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(Theme.secondary)
                                    .frame(width: 72, alignment: .leading)
                                SettingsTextField(placeholder: "完整 HTTP(S) 网址", text: overrideBinding(key), width: 400)
                                    .accessibilityLabel("\(draft.key)子页面的\(key)环境完整网址")
                            }
                        }
                        if !unknownKeys.isEmpty {
                            Text("以下环境已移除或改名，请恢复环境简称，或明确删除这些指定网址后再保存。")
                                .font(Theme.rowSubtitleFont)
                                .foregroundStyle(Theme.statusWarning)
                            ForEach(unknownKeys, id: \.self) { key in
                                HStack {
                                    Text(key)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .frame(minWidth: 40, alignment: .leading)
                                    SettingsTextField(placeholder: "完整 HTTP(S) 网址", text: overrideBinding(key), width: 340)
                                        .accessibilityLabel("已移除环境\(key)的指定网址")
                                    SettingsButton(title: "删除") {
                                        draft.urls.removeValue(forKey: key)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.top, 8)
                }
                .font(.system(size: 11.5))

                if !unknownKeys.isEmpty {
                    Text("有 \(unknownKeys.count) 个指定网址对应的环境不存在，请展开检查。")
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.statusWarning)
                }
            }
            .padding(12)
        }
    }

    private func labeledField(_ title: String, text: Binding<String>, placeholder: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
                .frame(width: 72, alignment: .leading)
            SettingsTextField(placeholder: placeholder, text: text, width: 420)
        }
    }

    private func overrideBinding(_ key: String) -> Binding<String> {
        Binding(
            get: { draft.urls[key] ?? "" },
            set: { value in
                if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    draft.urls.removeValue(forKey: key)
                } else {
                    draft.urls[key] = value
                }
            }
        )
    }
}
