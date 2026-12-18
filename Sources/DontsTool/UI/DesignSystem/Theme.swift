import AppKit
import DontsToolCore
import SwiftUI

/// Fog Stack 桌面端设计令牌：冷雾灰画布（#E9EBEC / #17181A）、磨砂透光白边叠卡与纯墨水单焦点（#1C1D1F / #F1F2F3）。
/// 全局废除系统蓝作为焦点或主按钮色，所有界面颜色必须从这里取，禁止在视图里写死色值。
enum Theme {
    /// 6 位 RGB，不透明。
    static func hexColor(_ rgb: UInt32) -> NSColor {
        NSColor(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }

    static func rgba(_ rgb: UInt32, _ alpha: UInt32) -> NSColor {
        hexColor(rgb).withAlphaComponent(CGFloat(alpha) / 255)
    }

    static func dynamic(_ light: NSColor, _ dark: NSColor) -> Color {
        Color(nsColor: dynamicNS(light, dark))
    }

    static func dynamicNS(_ light: NSColor, _ dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> NSColor {
        dynamicNS(hexColor(light), hexColor(dark))
    }

    // MARK: - Fog Stack 核心画布与表面令牌

    /// 主画布底色（工作台外壳、设置底色、便笺底布）：Light #E9EBEC / Dark #17181A
    static let canvasNS = adaptive(0xE9EBEC, 0x17181A)
    static let canvas = Color(nsColor: canvasNS)

    /// 深雾凹槽（输入框底、未选中槽底、进度槽、空态圆点）：Light #D9DDDE / Dark #202224
    static let fogDeepNS = adaptive(0xD9DDDE, 0x202224)
    static let fogDeep = Color(nsColor: fogDeepNS)

    /// 纯实卡片底（Reduce Transparency 回退色、代码块底）：Light #FFFFFF / Dark #26282B
    static let cardNS = adaptive(0xFFFFFF, 0x26282B)
    static let card = Color(nsColor: cardNS)

    /// 磨砂卡片底（启动器面板、叠卡抽屉、工具内嵌卡、引导卡）：Light #FFFFFF @ 72% / Dark #26282B @ 72%
    static let cardFrost = dynamic(rgba(0xFFFFFF, 0xB8), rgba(0x26282B, 0xB8))

    /// 高不透明度浮层（Toast、⌘K 抽屉、右键/Popover 浮窗）：Light #FFFFFF @ 90% / Dark #26282B @ 92%
    static let cardElevated = dynamic(rgba(0xFFFFFF, 0xE6), rgba(0x26282B, 0xEB))

    /// 发光白边 / 暗夜微光边（所有磨砂卡片 1pt 外描边）：Light #FFFFFF / Dark #FFFFFF @ 12%
    static let cardBorder = dynamic(hexColor(0xFFFFFF), rgba(0xFFFFFF, 0x1F))

    /// 内部分隔线（Header/Footer 线、列表行分隔、设置行线）：Light #E3E5E6 / Dark #2F3235
    static let hairlineNS = adaptive(0xE3E5E6, 0x2F3235)
    static let hairline = Color(nsColor: hairlineNS)

    // MARK: - Fog Stack 墨水与文本层级

    /// 主墨水（主标题、焦点实体胶囊填充、数字指标、// 符号）：Light #1C1D1F / Dark #F1F2F3
    static let inkNS = adaptive(0x1C1D1F, 0xF1F2F3)
    static let ink = Color(nsColor: inkNS)

    /// 墨水胶囊反白文字/图标（用于 Ink 实体底之上，对比度 > 12:1）：Light #FFFFFF / Dark #1C1D1F
    static let onInkNS = adaptive(0xFFFFFF, 0x1C1D1F)
    static let onInk = Color(nsColor: onInkNS)

    /// 正文 prose（长文本、AI 回答正文、Markdown 正文、划词译文）：Light #3A3C3F / Dark #D3D5D7
    static let textNS = adaptive(0x3A3C3F, 0xD3D5D7)
    static let text = Color(nsColor: textNS)

    /// 可读次级文本（WCAG AA 校准 ≥ 5.0:1）：Light #5E6266 / Dark #8D9195
    static let secondaryNS = adaptive(0x5E6266, 0x8D9195)
    static let secondary = Color(nsColor: secondaryNS)

    /// 标尺与装饰性弱提示（小写 SF Mono 分区头、键帽、占位符）：Light #8C9093 / Dark #62666A
    static let tertiaryNS = adaptive(0x8C9093, 0x62666A)
    static let tertiary = Color(nsColor: tertiaryNS)

    /// 极弱装饰线 / 禁用态占位：Light #AEB2B5 / Dark #4A4D52
    static let quaternary = dynamic(hexColor(0xAEB2B5), hexColor(0x4A4D52))

    /// 超大背景幽灵字（Ghost Word 水印）：Light #1C1D1F @ 8% / Dark #FFFFFF @ 6%
    static let ghost = dynamic(rgba(0x1C1D1F, 0x14), rgba(0xFFFFFF, 0x0F))

    // MARK: - Fog Stack 交互与选中态令牌

    /// 列表行 / 按钮悬停底：Light #1C1D1F @ 5% / Dark #F1F2F3 @ 7%
    static let rowHover = dynamic(rgba(0x1C1D1F, 0x0D), rgba(0xF1F2F3, 0x12))

    /// 列表行键盘选中底（漂浮白边卡片面）：Light #FFFFFF @ 92% / Dark #2F3236 @ 95%
    static let rowSelected = dynamic(rgba(0xFFFFFF, 0xEB), rgba(0x2F3236, 0xF2))

    /// 列表行键盘选中描边：Light #FFFFFF / Dark #FFFFFF @ 12%
    static let rowSelectedBorder = dynamic(hexColor(0xFFFFFF), rgba(0xFFFFFF, 0x1F))

    /// 顶部常用应用胶囊未选中底 / 静态胶囊底：Light #FFFFFF @ 58% / Dark #26282B @ 65%
    static let pillIdleFill = dynamic(rgba(0xFFFFFF, 0x94), rgba(0x26282B, 0xA6))

    /// 未选中胶囊描边：Light #FFFFFF @ 95% / Dark #FFFFFF @ 14%
    static let pillIdleBorder = dynamic(rgba(0xFFFFFF, 0xF2), rgba(0xFFFFFF, 0x24))

    /// 唯一主焦点 / 主动作：实体墨水胶囊填充（Light #1C1D1F / Dark #F1F2F3）
    static let pillActiveFill = ink

    /// 墨水胶囊上的文字与图标（Light #FFFFFF / Dark #1C1D1F）
    static let pillActiveText = onInk

    /// 键帽、输入井、次级静音按钮底：Light #1C1D1F @ 5% / Dark #FFFFFF @ 8%
    static let controlFill = dynamic(rgba(0x1C1D1F, 0x0D), rgba(0xFFFFFF, 0x14))

    /// 输入框聚焦描边（35% Ink，替代原系统蓝）
    static let controlBorder = dynamic(rgba(0x1C1D1F, 0x59), rgba(0xF1F2F3, 0x59))

    /// 键帽 / 次级边框（克制微边）
    static let controlSubtleBorder = dynamic(rgba(0x1C1D1F, 0x22), rgba(0xFFFFFF, 0x24))

    /// ⌘K 叠卡抽屉开启时主列表层压暗遮罩：Light #1C1D1F @ 16% / Dark #000000 @ 45%
    static let scrimDim = dynamic(rgba(0x1C1D1F, 0x29), rgba(0x000000, 0x73))

    // MARK: - Fog Stack 状态指示与工程语法色（禁止作为全局 UI 主色）

    /// Deep Sage 状态就绪点（6pt 圆点、复制成功瞬态）
    static let statusReady = dynamic(hexColor(0x4E7A61), hexColor(0x8FB39E))
    static let statusReadyNS = adaptive(0x4E7A61, 0x8FB39E)

    /// Muted Ochre 警告点（缺失密钥、时钟暂停、同步冲突）
    static let statusWarning = dynamic(hexColor(0x9C7434), hexColor(0xD9B675))
    static let statusWarningNS = adaptive(0x9C7434, 0xD9B675)

    /// Muted Terracotta 错误点（JSON 语法错误、解码报错）
    static let statusError = dynamic(hexColor(0xA34848), hexColor(0xD98A82))
    static let statusErrorNS = adaptive(0xA34848, 0xD98A82)

    /// JSON 低饱和工程语法色
    static let syntaxKeyNS = adaptive(0x2D5D7B, 0x8BB8D6)
    static let syntaxStringNS = adaptive(0x3B6E52, 0x86C4A1)
    static let syntaxNumberNS = adaptive(0x9A6324, 0xE0B472)
    static let syntaxBooleanNS = adaptive(0x6B4E8A, 0xBCA3D9)
    static let syntaxNullNS = adaptive(0x9E475B, 0xDF96A6)
    static let syntaxPunctuationNS = adaptive(0x8C9093, 0x74787D)

    static let syntaxKey = Color(nsColor: syntaxKeyNS)
    static let syntaxString = Color(nsColor: syntaxStringNS)
    static let syntaxNumber = Color(nsColor: syntaxNumberNS)
    static let syntaxBoolean = Color(nsColor: syntaxBooleanNS)
    static let syntaxNull = Color(nsColor: syntaxNullNS)
    static let syntaxPunctuation = Color(nsColor: syntaxPunctuationNS)

    static let diffAddedNS = adaptive(0x3B6E52, 0x86C4A1)
    static let diffRemovedNS = adaptive(0xA34848, 0xD98A82)
    static let diffModifiedNS = adaptive(0x9C7434, 0xD9B675)

    static let diffAdded = Color(nsColor: diffAddedNS)
    static let diffRemoved = Color(nsColor: diffRemovedNS)
    static let diffModified = Color(nsColor: diffModifiedNS)

    static let diffAddedLineNS = dynamicNS(rgba(0x3B6E52, 0x1A), rgba(0x86C4A1, 0x21))
    static let diffRemovedLineNS = dynamicNS(rgba(0xA34848, 0x1A), rgba(0xD98A82, 0x21))
    static let diffModifiedLineNS = dynamicNS(rgba(0x9C7434, 0x1A), rgba(0xD9B675, 0x21))

    // MARK: - Fog Stack 有机低饱和色块（仅内容嵌块与环境徽章）

    enum OrganicSwatch: String, CaseIterable, Sendable {
        case sage
        case oat
        case milkTea
        case blush
        case mist

        var gradientStart: Color {
            switch self {
            case .sage: Theme.dynamic(Theme.hexColor(0xC9D8CF), Theme.hexColor(0x2B3831))
            case .oat: Theme.dynamic(Theme.hexColor(0xEFE6D8), Theme.hexColor(0x3A332A))
            case .milkTea: Theme.dynamic(Theme.hexColor(0xE8DCCF), Theme.hexColor(0x3B3128))
            case .blush: Theme.dynamic(Theme.hexColor(0xF1E2DE), Theme.hexColor(0x3C2E2C))
            case .mist: Theme.dynamic(Theme.hexColor(0xE4EAEE), Theme.hexColor(0x2A3238))
            }
        }

        var gradientEnd: Color {
            switch self {
            case .sage: Theme.dynamic(Theme.hexColor(0x9FB5A8), Theme.hexColor(0x1F2924))
            case .oat: Theme.dynamic(Theme.hexColor(0xD8C6AC), Theme.hexColor(0x2B251E))
            case .milkTea: Theme.dynamic(Theme.hexColor(0xB99A7E), Theme.hexColor(0x2B231C))
            case .blush: Theme.dynamic(Theme.hexColor(0xD7B9B1), Theme.hexColor(0x2C2120))
            case .mist: Theme.dynamic(Theme.hexColor(0xB9C6CF), Theme.hexColor(0x1F252A))
            }
        }

        var gradient: LinearGradient {
            LinearGradient(
                colors: [gradientStart, gradientEnd],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }

        /// 用于嵌块内部悬浮白色/柔白图标：Light #FFFFFF @ 85% / Dark 对应亮色 @ 80%
        var symbolForeground: Color {
            switch self {
            case .sage: Theme.dynamic(Theme.rgba(0xFFFFFF, 0xD9), Theme.rgba(0xC9D8CF, 0xCC))
            case .oat: Theme.dynamic(Theme.rgba(0xFFFFFF, 0xD9), Theme.rgba(0xEFE6D8, 0xCC))
            case .milkTea: Theme.dynamic(Theme.rgba(0xFFFFFF, 0xD9), Theme.rgba(0xE8DCCF, 0xCC))
            case .blush: Theme.dynamic(Theme.rgba(0xFFFFFF, 0xD9), Theme.rgba(0xF1E2DE, 0xCC))
            case .mist: Theme.dynamic(Theme.rgba(0xFFFFFF, 0xD9), Theme.rgba(0xE4EAEE, 0xCC))
            }
        }

        /// 柔淡消息/徽章底色
        var softFill: Color {
            switch self {
            case .sage: Theme.dynamic(Theme.rgba(0xC9D8CF, 0x73), Theme.rgba(0x2B3831, 0x80))
            case .oat: Theme.dynamic(Theme.rgba(0xEFE6D8, 0x73), Theme.rgba(0x3A332A, 0x80))
            case .milkTea: Theme.dynamic(Theme.rgba(0xE8DCCF, 0x73), Theme.rgba(0x3B3128, 0x80))
            case .blush: Theme.dynamic(Theme.rgba(0xF1E2DE, 0x73), Theme.rgba(0x3C2E2C, 0x80))
            case .mist: Theme.dynamic(Theme.rgba(0xE4EAEE, 0x73), Theme.rgba(0x2A3238, 0x80))
            }
        }
    }

    // MARK: - Fog Stack 字体令牌（克制字重，最高 Medium；仅 Ghost Word 与 // 使用重字重）

    static func ghostWordFont(size: CGFloat = 140) -> Font {
        .system(size: size, weight: .black)
    }

    static let pageTitleFont = Font.system(size: 24, weight: .regular)
    static let windowTitleFont = Font.system(size: 14, weight: .medium)
    static let searchInputFont = Font.system(size: 17, weight: .regular)
    static let cardTitleFont = Font.system(size: 15, weight: .medium)
    static let rowTitleFont = Font.system(size: 13, weight: .medium)
    static let pillLabelFont = Font.system(size: 12.5, weight: .medium)
    static let bodyFont = Font.system(size: 13.5, weight: .regular)
    static let rowSubtitleFont = Font.system(size: 11.5, weight: .regular)
    static let monoCaptionFont = Font.system(size: 11, weight: .regular, design: .monospaced)
    static let keycapFont = Font.system(size: 10.5, weight: .medium, design: .monospaced)
    static let brandSlashFont = Font.system(size: 15, weight: .bold, design: .monospaced)

    static func monoFigureFont(size: CGFloat = 14) -> Font {
        .system(size: size, weight: .medium, design: .monospaced).monospacedDigit()
    }

    // MARK: - 向后兼容别名（迁移至 Fog Stack 语义，供分阶段集成期持续编译）

    static let panelSolid = card
    static let panelBase = cardFrost
    static let headerBase = dynamic(rgba(0xFFFFFF, 0x24), rgba(0xFFFFFF, 0x05))
    static let footerBase = canvas
    static let popoverBase = cardElevated
    static let glassCardFill = cardFrost
    static let glassCardBorder = cardBorder
    static let selection = rowSelected
    static let selectionBorder = rowSelectedBorder
    static let separator = hairline
    static let panelBorder = cardBorder
    static let panelHighlight = cardBorder

    /// 已去蓝：主动作全面切至单色墨水胶囊（Ink + onInk）
    static let accent = ink
    static let accentNS = inkNS
    static let onAccent = onInk
    static let onSelectionAccent = onInk
    static let accentFill = dynamic(rgba(0x1C1D1F, 0x0E), rgba(0xF1F2F3, 0x14))
    static let accentBorder = dynamic(rgba(0x1C1D1F, 0x24), rgba(0xF1F2F3, 0x28))

    static let success = statusReady
    static let warning = statusWarning
    static let error = statusError

    static let toastBackground = cardElevated
    static let toastBorder = cardBorder

    static let searchFont = searchInputFont
    static let groupCaptionFont = Font.system(size: 11.5, weight: .medium)
    static let footerFont = Font.system(size: 11, weight: .regular)
    static let capsuleFont = Font.system(size: 11.5, weight: .medium)
    static let settingsTitleFont = pageTitleFont
    static let sectionCaptionFont = groupCaptionFont
    static let settingTitleFont = rowTitleFont
    static let settingSubtitleFont = rowSubtitleFont
}

struct IconTintStyle {
    let background: Color
    let foreground: Color
    let border: Color
}

extension IconTint {
    /// Fog Stack 有机低饱和语义映射：彻底去除系统蓝/霓虹高饱和色，映射到 Sage / Oat / Milk Tea / Blush / Mist。
    var organicSwatch: Theme.OrganicSwatch? {
        switch self {
        case .blue, .sky, .indigo: .mist
        case .teal, .green: .sage
        case .amber: .oat
        case .orange: .milkTea
        case .red, .purple: .blush
        case .gray: nil
        }
    }

    var style: IconTintStyle {
        func make(
            lightBG: UInt32, lightAlpha: UInt32, lightFG: UInt32,
            darkBG: UInt32, darkAlpha: UInt32, darkFG: UInt32
        ) -> IconTintStyle {
            IconTintStyle(
                background: Theme.dynamic(
                    Theme.rgba(lightBG, lightAlpha),
                    Theme.rgba(darkBG, darkAlpha)
                ),
                foreground: Theme.dynamic(
                    Theme.hexColor(lightFG),
                    Theme.hexColor(darkFG)
                ),
                border: Theme.dynamic(
                    Theme.rgba(lightFG, 0x26),
                    Theme.rgba(darkFG, 0x2E)
                )
            )
        }
        switch self {
        case .blue, .sky, .indigo: // Mist 雾蓝灰
            return make(lightBG: 0xE4EAEE, lightAlpha: 0xCC, lightFG: 0x394D5C,
                        darkBG: 0x2A3238, darkAlpha: 0xCC, darkFG: 0xC6D5E0)
        case .teal, .green: // Sage 鼠尾草
            return make(lightBG: 0xC9D8CF, lightAlpha: 0xB8, lightFG: 0x2F523E,
                        darkBG: 0x2B3831, darkAlpha: 0xCC, darkFG: 0xB8D0C2)
        case .amber: // Oat 燕麦
            return make(lightBG: 0xEFE6D8, lightAlpha: 0xCC, lightFG: 0x6B5335,
                        darkBG: 0x3A332A, darkAlpha: 0xCC, darkFG: 0xE5D5BC)
        case .orange: // Milk Tea 奶茶
            return make(lightBG: 0xE8DCCF, lightAlpha: 0xCC, lightFG: 0x6A4E37,
                        darkBG: 0x3B3128, darkAlpha: 0xCC, darkFG: 0xDEC9B4)
        case .red, .purple: // Blush 浅绯
            return make(lightBG: 0xF1E2DE, lightAlpha: 0xCC, lightFG: 0x7A423C,
                        darkBG: 0x3C2E2C, darkAlpha: 0xCC, darkFG: 0xE8C8C1)
        case .gray: // Neutral Fog
            return make(lightBG: 0xD9DDDE, lightAlpha: 0xA8, lightFG: 0x5E6266,
                        darkBG: 0x26282B, darkAlpha: 0xCC, darkFG: 0xB0B4B8)
        }
    }
}
