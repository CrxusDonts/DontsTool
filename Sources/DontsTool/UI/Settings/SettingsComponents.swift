import DontsToolCore
import SwiftUI

/// Fog Stack 开关样式：Light 纯黑槽 / Dark 柔白槽，彻底移除系统蓝。
struct FogToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(Motion.switchEasing) {
                configuration.isOn.toggle()
            }
        } label: {
            HStack(spacing: 0) {
                if configuration.isOn { Spacer(minLength: 0) }
                Circle()
                    .fill(configuration.isOn ? Theme.onInk : Theme.card)
                    .frame(width: 16, height: 16)
                    .shadow(color: Color.black.opacity(0.14), radius: 1.5, x: 0, y: 1)
                if !configuration.isOn { Spacer(minLength: 0) }
            }
            .padding(2)
            .frame(width: 36, height: 20)
            .background(
                configuration.isOn ? Theme.ink : Theme.fogDeep,
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .strokeBorder(configuration.isOn ? Color.clear : Theme.hairline, lineWidth: 0.75)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "已开启" : "已关闭")
    }
}

/// 设置分组：标题 + Fog Stack 磨砂白边圆角卡片。
struct SettingsGroup<Content: View>: View {
    let caption: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(caption)
                .font(Theme.groupCaptionFont)
                .foregroundStyle(Theme.secondary)
                .padding(.horizontal, 4)

            FogSurface(
                cornerRadius: Metrics.settingsGroupCornerRadius,
                showsShadow: true,
                shadowRadius: 8,
                shadowY: 2
            ) {
                VStack(spacing: 0) {
                    content
                }
            }
        }
    }
}

/// 设置行：左侧标题/说明，右侧控件。
struct SettingsRow<Control: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.settingTitleFont)
                    .foregroundStyle(Theme.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(Theme.settingSubtitleFont)
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// 行与行之间的极细分隔线。
struct SettingsDivider: View {
    var body: some View {
        Theme.hairline.frame(height: 0.5)
    }
}

/// 只读状态徽章：跟随系统、就绪、警告、异常等。
struct SettingsBadge: View {
    let text: String
    var tone: Tone = .neutral

    enum Tone {
        case neutral
        case success
        case warning
        case error
    }

    var body: some View {
        switch tone {
        case .neutral:
            FogPillBadge(text, style: .fog, compact: true)
        case .success:
            FogPillBadge(text, style: .statusReady, compact: true, showsStatusDot: true)
        case .warning:
            FogPillBadge(text, style: .statusWarning, compact: true, showsStatusDot: true)
        case .error:
            FogPillBadge(text, style: .statusError, compact: true, showsStatusDot: true)
        }
    }
}

/// 设置页文本输入框：深雾底槽 + 墨水聚焦描边（无系统蓝）。
struct SettingsTextField: View {
    let placeholder: String
    @Binding var text: String
    var isSecure = false
    var width: CGFloat = 260
    var onSubmit: (() -> Void)? = nil

    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if isSecure {
                SecureField(placeholder, text: $text)
            } else {
                TextField(placeholder, text: $text)
            }
        }
        .textFieldStyle(.plain)
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(Theme.ink)
        .focused($isFocused)
        .padding(.horizontal, 9)
        .padding(.vertical, 5.5)
        .background(
            Theme.fogDeep.opacity(0.65),
            in: RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous)
                .strokeBorder(isFocused ? Theme.controlBorder : Theme.hairline, lineWidth: isFocused ? 1 : 0.75)
        )
        .frame(width: width)
        .onSubmit { onSubmit?() }
    }
}

/// 设置页次级胶囊按钮。
struct SettingsButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .fixedSize()
        }
        .buttonStyle(FogSecondaryButtonStyle(compact: true))
    }
}

/// 设置页主动作墨水胶囊按钮。
struct SettingsPrimaryButton: View {
    let title: String
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .fixedSize()
        }
        .buttonStyle(FogInkButtonStyle(compact: true, isEnabled: isEnabled))
        .disabled(!isEnabled)
    }
}
