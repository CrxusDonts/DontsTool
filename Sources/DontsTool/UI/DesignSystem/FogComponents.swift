import SwiftUI

// MARK: - FogSurface（磨砂白边表面）

/// Fog Stack 桌面端磨砂白边卡片容器：
/// 遵循系统的「减少透明度」设置，正常态叠加 `.ultraThinMaterial` + 雾面底色 + `1pt` 发光描边；
/// 开启「减少透明度」时自动退化为不透明 `Theme.card` + `Theme.hairline`。
struct FogSurface<Content: View>: View {
    let cornerRadius: CGFloat
    let elevated: Bool
    let showsShadow: Bool
    let shadowRadius: CGFloat
    let shadowY: CGFloat
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    init(
        cornerRadius: CGFloat = Metrics.paneCornerRadius,
        elevated: Bool = false,
        showsShadow: Bool = true,
        shadowRadius: CGFloat = 22,
        shadowY: CGFloat = 10,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.elevated = elevated
        self.showsShadow = showsShadow
        self.shadowRadius = shadowRadius
        self.shadowY = shadowY
        self.content = content
    }

    var body: some View {
        content()
            .background(surfaceBackground)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(reduceTransparency ? Theme.hairline : Theme.cardBorder, lineWidth: 1)
            )
            .shadow(
                color: showsShadow
                    ? Color.black.opacity(colorScheme == .dark ? 0.34 : 0.07)
                    : .clear,
                radius: showsShadow ? shadowRadius : 0,
                x: 0,
                y: showsShadow ? shadowY : 0
            )
    }

    @ViewBuilder
    private var surfaceBackground: some View {
        ZStack {
            if !reduceTransparency {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(elevated ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.ultraThinMaterial))
            }
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(reduceTransparency ? Theme.card : (elevated ? Theme.cardElevated : Theme.cardFrost))
        }
    }
}

private struct FogSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    let elevated: Bool
    let showsShadow: Bool
    let shadowRadius: CGFloat
    let shadowY: CGFloat

    func body(content: Content) -> some View {
        FogSurface(
            cornerRadius: cornerRadius,
            elevated: elevated,
            showsShadow: showsShadow,
            shadowRadius: shadowRadius,
            shadowY: shadowY
        ) {
            content
        }
    }
}

extension View {
    func fogSurface(
        cornerRadius: CGFloat = Metrics.paneCornerRadius,
        elevated: Bool = false,
        showsShadow: Bool = true,
        shadowRadius: CGFloat = 22,
        shadowY: CGFloat = 10
    ) -> some View {
        modifier(
            FogSurfaceModifier(
                cornerRadius: cornerRadius,
                elevated: elevated,
                showsShadow: showsShadow,
                shadowRadius: shadowRadius,
                shadowY: shadowY
            )
        )
    }
}

// MARK: - FogCardStack（物理叠卡容器）

/// Fog Stack 物理叠卡容器：前景主卡后方露出 1–2 层逐级缩小退淡的磨砂背卡边缘。
struct FogCardStack<Content: View>: View {
    let cornerRadius: CGFloat
    let backLabels: [String]
    let showsShadow: Bool
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme

    init(
        cornerRadius: CGFloat = Metrics.panelCornerRadius,
        backLabels: [String] = [],
        showsShadow: Bool = true,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.backLabels = Array(backLabels.prefix(2))
        self.showsShadow = showsShadow
        self.content = content
    }

    private var topReserve: CGFloat {
        switch backLabels.count {
        case 0: 0
        case 1: 14
        default: 26
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            if backLabels.count >= 2 {
                backCard(label: backLabels[1])
                    .scaleEffect(0.88, anchor: .top)
                    .opacity(0.35)
                    .offset(y: -26)
            }
            if backLabels.count >= 1 {
                backCard(label: backLabels[0])
                    .scaleEffect(0.94, anchor: .top)
                    .opacity(colorScheme == .dark ? 0.55 : 0.65)
                    .offset(y: -14)
            }
            FogSurface(cornerRadius: cornerRadius, showsShadow: showsShadow) {
                content()
            }
        }
        .padding(.top, topReserve)
    }

    private func backCard(label: String) -> some View {
        FogSurface(cornerRadius: cornerRadius, showsShadow: false) {
            HStack {
                if !label.isEmpty {
                    Text(label)
                        .font(Theme.monoCaptionFont)
                        .foregroundStyle(Theme.tertiary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.top, 9)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - FogGhostWord（超大裁切水印）

/// 超大背景幽灵字水印：仅用于引导页、独立空态大卡片，不参与无障碍树。
struct FogGhostWord: View {
    let text: String
    var size: CGFloat = 140

    init(_ text: String, size: CGFloat = 140) {
        self.text = text
        self.size = size
    }

    var body: some View {
        Text(text)
            .font(Theme.ghostWordFont(size: size))
            .tracking(-4.5)
            .lineSpacing(0)
            .foregroundStyle(Theme.ghost)
            .fixedSize()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - FogSlashMark & FogBrandHeader（// 品牌标尺）

/// 双斜杠品牌输入引导符 `//`。
struct FogSlashMark: View {
    var size: CGFloat = 15
    var color: Color = Theme.ink.opacity(0.85)

    var body: some View {
        Text("//")
            .font(.system(size: size, weight: .bold, design: .monospaced))
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}

/// 侧栏与页眉共用的品牌标题。
struct FogBrandHeader: View {
    var subtitle: String? = nil
    var trailing: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text("DontsTool")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                if let trailing {
                    Spacer(minLength: 4)
                    Text(trailing)
                        .font(Theme.monoCaptionFont)
                        .foregroundStyle(Theme.tertiary)
                }
            }
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.tertiary)
            }
        }
    }
}

/// 分区标题栏（优先展示中文 `title`，无 `title` 时回退 `prefix`）。
struct FogSectionHeader: View {
    let prefix: String
    var title: String? = nil
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            let displayText = (title?.isEmpty == false) ? title! : prefix
            Text(displayText)
                .font(Theme.groupCaptionFont)
                .foregroundStyle(Theme.tertiary)
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing)
                    .font(Theme.groupCaptionFont)
                    .foregroundStyle(Theme.tertiary)
            }
        }
    }
}

// MARK: - FogKeyCap（键帽）

/// 键盘键帽：正常态采用 `controlFill`，在实体墨水胶囊上可切换 `inverted: true`。
struct FogKeyCap: View {
    let text: String
    var inverted: Bool = false

    init(_ text: String, inverted: Bool = false) {
        self.text = text
        self.inverted = inverted
    }

    var body: some View {
        Text(text)
            .font(Theme.keycapFont)
            .foregroundStyle(inverted ? Theme.onInk : Theme.tertiary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                inverted ? Theme.onInk.opacity(0.18) : Theme.controlFill,
                in: RoundedRectangle(cornerRadius: Metrics.keycapCornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Metrics.keycapCornerRadius, style: .continuous)
                    .strokeBorder(
                        inverted ? Theme.onInk.opacity(0.24) : Theme.controlSubtleBorder,
                        lineWidth: 0.5
                    )
            )
    }
}

// MARK: - FogStatusDot & FogPillBadge（状态点与胶囊徽章）

/// `6pt` 语义状态圆点（Deep Sage / Muted Ochre / Muted Terracotta / Neutral）。
struct FogStatusDot: View {
    enum Tone: Sendable {
        case ready
        case warning
        case error
        case neutral

        var color: Color {
            switch self {
            case .ready: Theme.statusReady
            case .warning: Theme.statusWarning
            case .error: Theme.statusError
            case .neutral: Theme.tertiary
            }
        }
    }

    let tone: Tone
    var size: CGFloat = 6

    var body: some View {
        Circle()
            .fill(tone.color)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Fog Stack 胶囊徽章：支持纯墨水焦点态、磨砂静置态、深雾槽、有机低饱和色块与状态胶囊。
struct FogPillBadge: View {
    enum Style: Sendable {
        case ink
        case frost
        case fog
        case organic(Theme.OrganicSwatch)
        case statusReady
        case statusWarning
        case statusError
    }

    let title: String
    var systemImage: String? = nil
    var style: Style = .frost
    var compact: Bool = false
    var showsStatusDot: Bool = false

    init(
        _ title: String,
        systemImage: String? = nil,
        style: Style = .frost,
        compact: Bool = false,
        showsStatusDot: Bool = false
    ) {
        self.title = title
        self.systemImage = systemImage
        self.style = style
        self.compact = compact
        self.showsStatusDot = showsStatusDot
    }

    var body: some View {
        HStack(spacing: compact ? 4 : 5) {
            if showsStatusDot, let dotTone {
                FogStatusDot(tone: dotTone, size: compact ? 5 : 6)
            }
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: compact ? 10 : 11.5, weight: .medium))
            }
            Text(title)
                .font(compact ? Theme.monoCaptionFont : Theme.pillLabelFont)
                .lineLimit(1)
        }
        .foregroundStyle(foregroundColor)
        .padding(.horizontal, compact ? 8 : 11)
        .padding(.vertical, compact ? 3 : 5)
        .background(backgroundFill, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(borderColor, lineWidth: borderWidth)
        )
        .clipShape(Capsule())
    }

    private var dotTone: FogStatusDot.Tone? {
        switch style {
        case .statusReady: .ready
        case .statusWarning: .warning
        case .statusError: .error
        case .ink, .frost, .fog, .organic: nil
        }
    }

    private var foregroundColor: Color {
        switch style {
        case .ink: Theme.onInk
        case .frost, .fog, .organic: Theme.ink
        case .statusReady: Theme.statusReady
        case .statusWarning: Theme.statusWarning
        case .statusError: Theme.statusError
        }
    }

    private var backgroundFill: Color {
        switch style {
        case .ink: Theme.ink
        case .frost: Theme.pillIdleFill
        case .fog: Theme.fogDeep
        case .organic(let swatch): swatch.softFill
        case .statusReady: Theme.statusReady.opacity(0.12)
        case .statusWarning: Theme.statusWarning.opacity(0.12)
        case .statusError: Theme.statusError.opacity(0.12)
        }
    }

    private var borderColor: Color {
        switch style {
        case .ink: .clear
        case .frost: Theme.pillIdleBorder
        case .fog: Theme.hairline
        case .organic: Theme.cardBorder
        case .statusReady: Theme.statusReady.opacity(0.26)
        case .statusWarning: Theme.statusWarning.opacity(0.26)
        case .statusError: Theme.statusError.opacity(0.26)
        }
    }

    private var borderWidth: CGFloat {
        switch style {
        case .ink: 0
        case .frost, .fog, .organic, .statusReady, .statusWarning, .statusError: 0.75
        }
    }
}

// MARK: - FogOrganicSwatchCard（有机渐变内容嵌块）

/// Sage / Oat / Milk Tea / Blush / Mist 有机低饱和渐变嵌块（仅用于引导页、空态与指南图标底托）。
struct FogOrganicSwatchCard: View {
    let swatch: Theme.OrganicSwatch
    let symbol: String
    var symbolSize: CGFloat = 28
    var cornerRadius: CGFloat = Metrics.organicInsetRadius

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(swatch.gradient)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Theme.cardBorder, lineWidth: 0.75)
                )
            Image(systemName: symbol)
                .font(.system(size: symbolSize, weight: .regular))
                .foregroundStyle(swatch.symbolForeground)
        }
    }
}

// MARK: - Fog Button Styles & Segmented Control

/// Fog Stack 按压微缩反馈（尊重系统 Reduce Motion）。
struct FogPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !Motion.reduceMotion ? 0.985 : 1)
            .animation(Motion.pressEasing, value: configuration.isPressed)
    }
}

/// 主动作墨水实体胶囊按钮样式（Light #1C1D1F + #FFFFFF / Dark #F1F2F3 + #1C1D1F）。
struct FogInkButtonStyle: ButtonStyle {
    var compact: Bool = false
    var isEnabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? Theme.capsuleFont : Theme.pillLabelFont)
            .foregroundStyle(Theme.onInk)
            .padding(.horizontal, compact ? 11 : 15)
            .padding(.vertical, compact ? 5 : 7)
            .background(
                isEnabled ? Theme.ink : Theme.ink.opacity(0.35),
                in: Capsule()
            )
            .clipShape(Capsule())
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !Motion.reduceMotion ? 0.985 : 1)
            .animation(Motion.pressEasing, value: configuration.isPressed)
    }
}

/// 次级描边胶囊按钮样式。
struct FogSecondaryButtonStyle: ButtonStyle {
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? Theme.capsuleFont : Theme.pillLabelFont)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, compact ? 10 : 14)
            .padding(.vertical, compact ? 5 : 7)
            .background(Theme.controlFill, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 0.75))
            .clipShape(Capsule())
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !Motion.reduceMotion ? 0.985 : 1)
            .animation(Motion.pressEasing, value: configuration.isPressed)
    }
}

/// Fog Stack 紧凑复选胶囊样式（替代底栏与工具条中的 macOS 原生 `.checkbox`）。
struct FogCheckToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(Motion.hoverEasing) {
                configuration.isOn.toggle()
            }
        } label: {
            HStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(configuration.isOn ? Theme.ink : Theme.controlFill)
                        .frame(width: 13, height: 13)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(configuration.isOn ? Color.clear : Theme.controlBorder, lineWidth: 0.75)
                        .frame(width: 13, height: 13)
                    if configuration.isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Theme.onInk)
                    }
                }
                configuration.label
                    .font(Theme.monoCaptionFont)
                    .foregroundStyle(configuration.isOn ? Theme.ink : Theme.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(FogPressStyle())
    }
}

/// Fog Stack 分段胶囊控制器：`fogDeep` 轨道 + 实体 Ink 选中滑块（零系统蓝）。
struct FogSegmentedControl<Option: Hashable, Label: View>: View {
    let options: [Option]
    @Binding var selection: Option
    @ViewBuilder let label: (Option, Bool) -> Label

    @Namespace private var indicatorNamespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let isSelected = selection == option
                Button {
                    withAnimation(Motion.switchEasing) {
                        selection = option
                    }
                } label: {
                    label(option, isSelected)
                        .font(Theme.capsuleFont)
                        .foregroundStyle(isSelected ? Theme.onInk : Theme.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(Theme.ink)
                                    .matchedGeometryEffect(
                                        id: "fog-segment-active",
                                        in: indicatorNamespace,
                                        isSource: !Motion.reduceMotion
                                    )
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Theme.fogDeep, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 0.5))
    }
}
