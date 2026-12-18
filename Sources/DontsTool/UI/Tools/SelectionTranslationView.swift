import DontsToolCore
import SwiftUI

struct SelectionTranslationView: View {
    @ObservedObject var controller: SelectionTranslationController
    @ObservedObject var session: ToolSession

    private var targetLabel: String {
        Locale.current.localizedString(forIdentifier: session.target) ?? session.target
    }

    var body: some View {
        FogSurface(cornerRadius: Metrics.floatingCardRadius, showsShadow: false) {
            VStack(spacing: 0) {
                topBar
                Theme.hairline.frame(height: 0.5)
                contentArea
                Theme.hairline.frame(height: 0.5)
                bottomBar
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(width: Metrics.translationCardSize.width, height: Metrics.translationCardSize.height)
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                FogSlashMark(size: 13)
                Text(controller.gestureVerificationShown ? "hold" : "tr")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.ink)
            }

            if controller.gestureVerificationShown {
                FogPillBadge("长按验证", style: .organic(.sage), compact: true)
            } else {
                FogPillBadge(targetLabel, style: .organic(.mist), compact: true)
            }

            Spacer()

            Button {
                controller.pinned.toggle()
            } label: {
                Image(systemName: controller.pinned ? "pin.fill" : "pin")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(controller.pinned ? Theme.onInk : Theme.secondary)
                    .frame(width: 24, height: 24)
                    .background(
                        controller.pinned ? Theme.ink : Theme.controlFill,
                        in: Circle()
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(controller.pinned ? Color.clear : Theme.cardBorder, lineWidth: 0.5)
                    )
            }
            .buttonStyle(FogPressStyle())
            .help(controller.pinned ? "取消固定（⌘P）" : "固定窗口（⌘P）")
            .accessibilityLabel(controller.pinned ? "取消固定" : "固定窗口")

            Button {
                controller.dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 24, height: 24)
                    .background(Theme.controlFill, in: Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(Theme.cardBorder, lineWidth: 0.5)
                    )
            }
            .buttonStyle(FogPressStyle())
            .help("关闭（Esc）")
            .accessibilityLabel("关闭翻译卡片")
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
    }

    private var contentArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if controller.gestureVerificationShown {
                    Text("长按触发成功")
                        .font(.system(size: 19, weight: .regular))
                        .foregroundStyle(Theme.ink)
                    Text("已持续保持满 \(controller.holdDelayLabel)。")
                        .font(Theme.bodyFont)
                        .foregroundStyle(Theme.text)
                    Text("此模式只验证鼠标手势，不读取选中文字，也不发送翻译请求。")
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.secondary)
                } else {
                    Text("source // 原文")
                        .font(Theme.monoCaptionFont)
                        .foregroundStyle(Theme.tertiary)
                    Text(session.input)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(3)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Theme.hairline.frame(height: 0.5).padding(.vertical, 4)

                    Text("target // \(targetLabel)")
                        .font(Theme.monoCaptionFont)
                        .foregroundStyle(Theme.tertiary)

                    if session.isRunning {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("正在翻译…")
                        }
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.secondary)
                    } else if !session.translationConfigured {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("请在「设置 → AI 与翻译」中填写接口地址、模型和 API 密钥。")
                                .font(.system(size: 12.5))
                                .foregroundStyle(Theme.secondary)
                            Button("打开 AI 与翻译设置") {
                                controller.openSettings()
                            }
                            .buttonStyle(FogSecondaryButtonStyle(compact: true))
                        }
                    } else if let error = session.errorMessage {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(error)
                                .font(.system(size: 12.5))
                                .foregroundStyle(Theme.statusError)
                                .textSelection(.enabled)
                            Button("AI 与翻译设置") {
                                controller.openSettings()
                            }
                            .buttonStyle(FogSecondaryButtonStyle(compact: true))
                        }
                    } else if session.isFresh {
                        Text(session.output)
                            .font(.system(size: 14.5, weight: .regular))
                            .foregroundStyle(Theme.text)
                            .lineSpacing(4)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 6) {
            if !controller.gestureVerificationShown {
                HStack(spacing: 6) {
                    Button {
                        controller.editSource()
                    } label: {
                        HStack(spacing: 4) {
                            Text("编辑原文")
                            FogKeyCap("⌘E")
                        }
                    }
                    .buttonStyle(FogSecondaryButtonStyle(compact: true))

                    Button("重试") {
                        session.run()
                    }
                    .buttonStyle(FogSecondaryButtonStyle(compact: true))
                    .disabled(
                        controller.selectionReadInProgress
                            || session.input.isEmpty
                            || session.isRunning
                            || !session.translationConfigured
                    )
                    .opacity(
                        (controller.selectionReadInProgress
                            || session.input.isEmpty
                            || session.isRunning
                            || !session.translationConfigured) ? 0.45 : 1
                    )

                    Spacer()

                    if controller.copied {
                        FogPillBadge("已复制 ✓", style: .statusReady, compact: true, showsStatusDot: true)
                    } else {
                        Button {
                            controller.copyTranslation()
                        } label: {
                            HStack(spacing: 5) {
                                Text("复制译文")
                                FogKeyCap("⌘C", inverted: true)
                            }
                        }
                        .buttonStyle(FogInkButtonStyle(compact: true, isEnabled: session.canCopy))
                        .disabled(!session.canCopy)
                    }
                }
            }

            Text(
                controller.pinned
                    ? "pinned · ⌘P 取消固定 · esc 关闭"
                    : "hold \(controller.holdDelayLabel) · ⌘P 固定 · esc 关闭"
            )
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(Theme.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
