import AppKit
import SwiftUI

/// 独立工具窗口与编辑器配色：全面对齐 Fog Stack（冷雾画布 #E9EBEC / #17181A、白边卡片、纯墨水焦点、零系统蓝）。
/// 作为 `Theme` 的工具域语义别名，保持单一数据源并向后兼容现有引用。
enum ToolTheme {
    static func adaptive(_ light: UInt32, _ dark: UInt32) -> NSColor {
        Theme.adaptive(light, dark)
    }

    static func dynamicNS(_ light: NSColor, _ dark: NSColor) -> NSColor {
        Theme.dynamicNS(light, dark)
    }

    // MARK: - 表面（AppKit，对接 Fog Stack 画布与卡片）

    static let shellNS = Theme.canvasNS
    static let toolbarNS = Theme.canvasNS
    static let workspaceNS = Theme.canvasNS
    static let editorNS = Theme.cardNS
    static let gutterNS = Theme.adaptive(0xF6F7F8, 0x202224)
    static let inkNS = Theme.inkNS
    static let secondaryNS = Theme.secondaryNS
    static let borderNS = Theme.hairlineNS
    /// 已去蓝：与 `Theme.accentNS` 一致指向单色墨水 `Theme.inkNS`
    static let accentNS = Theme.inkNS

    // MARK: - 6 色 JSON 工程语法高亮（DESIGN.md §2.4 低饱和雾感校色）

    static let keyNS = Theme.syntaxKeyNS
    static let stringNS = Theme.syntaxStringNS
    static let numberNS = Theme.syntaxNumberNS
    static let booleanNS = Theme.syntaxBooleanNS
    static let nullNS = Theme.syntaxNullNS
    static let punctuationNS = Theme.syntaxPunctuationNS
    static let modifiedNS = Theme.adaptive(0xEFE6D8, 0x3A332A)

    // MARK: - 编辑器辅助线、折叠胶囊与 Diff 行高亮（全单色墨水/雾面，零蓝色）

    static let activeLineNS = Theme.dynamicNS(Theme.rgba(0x1C1D1F, 0x09), Theme.rgba(0xF1F2F3, 0x0A))
    static let indentGuideNS = Theme.dynamicNS(Theme.rgba(0x1C1D1F, 0x0D), Theme.rgba(0xF1F2F3, 0x0D))
    static let foldHoverFillNS = Theme.dynamicNS(Theme.rgba(0x1C1D1F, 0x0D), Theme.rgba(0xF1F2F3, 0x14))
    static let foldCollapsedFillNS = Theme.dynamicNS(Theme.rgba(0x1C1D1F, 0x0E), Theme.rgba(0xF1F2F3, 0x16))
    static let foldCollapsedBorderNS = Theme.dynamicNS(Theme.rgba(0x1C1D1F, 0x24), Theme.rgba(0xF1F2F3, 0x28))
    static let foldCollapsedTextNS = Theme.inkNS

    static let diffAddedLineNS = Theme.diffAddedLineNS
    static let diffAddedBarNS = Theme.diffAddedNS
    static let diffRemovedLineNS = Theme.diffRemovedLineNS
    static let diffRemovedBarNS = Theme.diffRemovedNS
    static let diffModifiedLineNS = Theme.diffModifiedLineNS
    static let diffModifiedBarNS = Theme.diffModifiedNS

    // MARK: - SwiftUI 表面与语义令牌

    static let shell = Theme.canvas
    static let toolbar = Theme.canvas
    static let workspace = Theme.canvas
    static let editor = Theme.card
    static let gutter = Color(nsColor: gutterNS)
    static let fogDeep = Theme.fogDeep
    static let cardFrost = Theme.cardFrost
    static let cardBorder = Theme.cardBorder
    static let ink = Theme.ink
    static let text = Theme.text
    static let secondary = Theme.secondary
    static let tertiary = Theme.tertiary
    static let border = Theme.hairline
    static let accent = Theme.ink
    static let onAccent = Theme.onInk
    static let selection = Theme.rowSelected

    static let syntaxKey = Theme.syntaxKey
    static let syntaxString = Theme.syntaxString
    static let syntaxNumber = Theme.syntaxNumber
    static let syntaxBoolean = Theme.syntaxBoolean
    static let syntaxNull = Theme.syntaxNull
    static let syntaxPunctuation = Theme.syntaxPunctuation

    static let foldHoverFill = Color(nsColor: foldHoverFillNS)
    static let foldCollapsedFill = Color(nsColor: foldCollapsedFillNS)
    static let foldCollapsedBorder = Color(nsColor: foldCollapsedBorderNS)
    static let foldCollapsedText = Color(nsColor: foldCollapsedTextNS)

    static let diffAdded = Theme.diffAdded
    static let diffRemoved = Theme.diffRemoved
    static let diffModified = Theme.diffModified
}
