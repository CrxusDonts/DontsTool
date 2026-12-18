import DontsToolCore
import SwiftUI

/// 首次运行引导：Fog Stack 物理叠卡欢迎卡（2 张背卡边缘 + Sage 有机渐变嵌块 + 纯墨水主按钮）。
struct OnboardingView: View {
    let hotKeyDisplay: String
    let onOpenSettings: () -> Void
    let onDismiss: () -> Void

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var body: some View {
        FogCardStack(
            cornerRadius: Metrics.panelCornerRadius,
            backLabels: ["01_hotkey", "02_privacy"],
            showsShadow: true
        ) {
            ZStack(alignment: .topTrailing) {
                FogGhostWord("WELCOME", size: 92)
                    .offset(x: 24, y: 18)

                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 8) {
                        Text("// dontstool · welcome")
                            .font(Theme.monoCaptionFont)
                            .foregroundStyle(Theme.tertiary)
                        Spacer(minLength: 4)
                        FogPillBadge("v\(appVersion)", style: .fog, compact: true)
                    }

                    FogOrganicSwatchCard(
                        swatch: .sage,
                        symbol: "command",
                        symbolSize: 26,
                        cornerRadius: Metrics.organicInsetRadius
                    )
                    .frame(height: 58)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("欢迎使用 DontsTool")
                            .font(.system(size: 20, weight: .regular))
                            .tracking(-0.4)
                            .foregroundStyle(Theme.ink)

                        VStack(alignment: .leading, spacing: 5.5) {
                            bulletRow(prefix: "按", key: hotKeyDisplay, suffix: "或双击修饰键随时呼出，支持中文拼音；")
                            bulletRow(prefix: "空搜索框按", key: "⌘V", suffix: "粘贴文本或截图，自动匹配工具或 AI；")
                            bullet("应用与文件检索、模型密钥及便笺均本机运行与钥匙串存储；")
                            bullet("选中任意文字右键长按或双指停留，触发无打扰划词翻译。")
                        }
                    }

                    Theme.hairline.frame(height: 0.5)

                    HStack(spacing: 10) {
                        Button("打开设置", action: onOpenSettings)
                            .buttonStyle(FogSecondaryButtonStyle())

                        Spacer()

                        Button(action: onDismiss) {
                            HStack(spacing: 6) {
                                Text("开始使用")
                                FogKeyCap("↵", inverted: true)
                            }
                        }
                        .buttonStyle(FogInkButtonStyle())
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(18)
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 14)
        .padding(.bottom, 26)
        .frame(width: Metrics.onboardingSize.width, height: Metrics.onboardingSize.height)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(Theme.ink.opacity(0.65))
                .frame(width: 4, height: 4)
                .padding(.top, 6)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bulletRow(prefix: String, key: String, suffix: String) -> some View {
        HStack(alignment: .center, spacing: 5) {
            Circle()
                .fill(Theme.ink.opacity(0.65))
                .frame(width: 4, height: 4)
            HStack(spacing: 4) {
                Text(prefix)
                FogKeyCap(key)
                Text(suffix)
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.text)
            .lineLimit(1)
        }
    }
}
