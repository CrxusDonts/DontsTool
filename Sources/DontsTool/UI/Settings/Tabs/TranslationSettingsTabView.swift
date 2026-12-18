import DontsToolCore
import SwiftUI

struct TranslationSettingsTabView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var selectionTranslation: SelectionTranslationController
    let secrets: SecretStoring

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsGroup(caption: "目标语言与划词翻译") {
                SettingsRow(title: "翻译绑定模型", subtitle: activeModelSubtitle) {
                    if isTranslationModelReady {
                        SettingsBadge(text: "已就绪", tone: .success)
                    } else {
                        SettingsBadge(text: "待配置模型", tone: .warning)
                    }
                }
                SettingsDivider()
                SettingsRow(title: "目标语言", subtitle: "翻译窗口与划词卡片的默认目标语言") {
                    FogSelectField(
                        options: targetLanguages.map { FogSelectOption($0.id, title: $0.name) },
                        selection: Binding(
                            get: { settings.translationTarget },
                            set: { settings.setTranslationTarget($0) }
                        ),
                        alignment: .trailing,
                        minMenuWidth: 160,
                        accessibilityLabel: "目标语言"
                    )
                    .frame(width: 160)
                }
                SettingsDivider()
                SettingsRow(title: "右键长按翻译", subtitle: "选中文字后，双指停留在妙控板上，或按住鼠标右键") {
                    Toggle("", isOn: Binding(
                        get: { settings.selectionTranslationEnabled },
                        set: { settings.setSelectionTranslationEnabled($0) }
                    ))
                    .toggleStyle(FogToggleStyle())
                    .labelsHidden()
                }
                SettingsDivider()
                SettingsRow(title: "唤起时间", subtitle: "双指停留和鼠标右键共用，修改后立即生效") {
                    FogSelectField(
                        options: SelectionHoldDelay.allCases.map { FogSelectOption($0, title: $0.label) },
                        selection: Binding(
                            get: { settings.selectionHoldDelay },
                            set: { settings.setSelectionHoldDelay($0) }
                        ),
                        alignment: .trailing,
                        minMenuWidth: 160,
                        accessibilityLabel: "唤起时间"
                    )
                    .frame(width: 160)
                }
                SettingsDivider()
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        SettingsBadge(
                            text: selectionTranslation.status,
                            tone: statusTone
                        )
                        Spacer(minLength: 0)
                    }
                    Text("最近操作：\(selectionTranslation.lastGestureDiagnostic)")
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.secondary)
                        .textSelection(.enabled)
                    Text("长按触发后，向源应用发送复制指令，读取本次复制的文字交给你配置的模型服务翻译。不主动清空剪贴板，复制的文字会保留在剪贴板。")
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.secondary)
                    Text("短按在松开时显示原有右键菜单；移动或滚动会取消长按。未返回新复制内容时不会使用已有剪贴板文字。")
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.secondary)
                    HStack(spacing: 8) {
                        if !selectionTranslation.accessibilityGranted {
                            SettingsPrimaryButton(title: "授权辅助功能") {
                                selectionTranslation.requestAccessibility()
                            }
                        }
                        SettingsButton(title: "重新检查") {
                            selectionTranslation.refresh()
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
    }

    private var isTranslationModelReady: Bool {
        let config = settings.resolvedAIConfiguration(for: .translation)
        return config.isEndpointComplete && settings.apiKey(for: config, secrets: secrets) != nil
    }

    private var activeModelSubtitle: String {
        let config = settings.resolvedAIConfiguration(for: .translation)
        let hasKey = settings.apiKey(for: config, secrets: secrets) != nil
        guard config.isEndpointComplete, hasKey else {
            return "请在上方「已配置模型」与「场景绑定」中配置接口地址、模型与密钥"
        }
        return config.displaySummary
    }

    private var statusTone: SettingsBadge.Tone {
        guard settings.selectionTranslationEnabled else { return .neutral }
        return selectionTranslation.accessibilityGranted ? .success : .warning
    }

    private var targetLanguages: [(id: String, name: String)] {
        [
            ("zh-Hans", "简体中文"),
            ("zh-Hant", "繁体中文"),
            ("en", "英语"),
            ("ja", "日语"),
            ("ko", "韩语"),
            ("fr", "法语"),
            ("de", "德语"),
            ("es", "西班牙语"),
            ("ru", "俄语")
        ]
    }
}
