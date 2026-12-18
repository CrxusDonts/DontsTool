import DontsToolCore
import SwiftUI

struct ShortcutJSONSheet: View {
    @Environment(\.dismiss) private var dismiss
    let original: String
    let current: WebsiteShortcutConfiguration
    let save: (WebsiteShortcutConfiguration) throws -> Void
    @State private var text = ""
    @State private var error: String?
    @State private var confirmDiscard = false
    @State private var validated: WebsiteShortcutConfiguration?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("JSON 配置")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Spacer()
                SettingsButton(title: "格式化") {
                    do { text = try WebsiteShortcutConfiguration.decode(text).json(); validate() }
                    catch { self.error = error.localizedDescription }
                }
            }
            Text("保存将替换全部网址配置。当前：\(current.groups.count) 个分组、\(current.itemCount) 个系统、\(current.pageCount) 个子页面、\(current.addressCount) 个地址。")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)

            FogSurface(cornerRadius: 10, showsShadow: false) {
                ToolTextEditor(text: $text, json: true, label: "网址 JSON 配置")
                    .padding(6)
            }
            .accessibilityLabel("网址 JSON 配置")
            .onChange(of: text) { _, _ in validate() }

            if let error {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.statusError)
                    .lineLimit(3)
            } else if let validated {
                Text("校验通过：\(validated.groups.count) 个分组、\(validated.itemCount) 个系统、\(validated.pageCount) 个子页面、\(validated.addressCount) 个地址")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.statusReady)
            }

            HStack {
                Spacer()
                SettingsButton(title: "取消") {
                    if text != original { confirmDiscard = true } else { dismiss() }
                }
                .keyboardShortcut(.cancelAction)

                SettingsPrimaryButton(title: "保存配置", isEnabled: validated != nil) {
                    do {
                        try save(WebsiteShortcutConfiguration.decode(text))
                        dismiss()
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 660, height: 520)
        .background(Theme.canvas)
        .tint(Theme.ink)
        .onAppear { text = original; validate() }
        .interactiveDismissDisabled()
        .confirmationDialog("放弃未保存的 JSON 修改？", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("放弃修改", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        }
    }

    private func validate() {
        do { validated = try WebsiteShortcutConfiguration.decode(text); error = nil }
        catch { validated = nil; self.error = error.localizedDescription }
    }
}
