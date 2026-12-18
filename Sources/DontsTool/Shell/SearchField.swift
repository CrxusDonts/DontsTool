import AppKit

final class SearchField: NSSearchField, NSSearchFieldDelegate {
    var onTextChange: ((String) -> Void)?
    var onCompositionBegin: (() -> Void)?
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onMoveHorizontal: ((Int) -> Bool)?
    var onJumpSection: ((Int) -> Void)?
    var onQuickShortcut: ((Int) -> Bool)?
    var onExitKeywordScopeOnBackspace: (() -> Bool)?
    var onConfirm: (() -> Void)?
    var onSecondaryConfirm: (() -> Void)?
    var onCancel: (() -> Void)?
    var onPopToRoot: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onRescan: (() -> Void)?
    var onShowActions: (() -> Void)?
    var onCopyFilePath: (() -> Bool)?
    var onTab: (() -> Bool)?
    var onToggleContentPreview: (() -> Bool)?

    private static let defaultPlaceholder = "搜索应用、工具、网址或直接输入算式…"
    private static let contentPlaceholder = "筛选可用操作…"

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        delegate = self
        placeholderAttributedString = NSAttributedString(
            string: Self.defaultPlaceholder,
            attributes: [
                .foregroundColor: Theme.tertiaryNS,
                .font: NSFont.systemFont(ofSize: 17, weight: .regular)
            ]
        )
        font = .systemFont(ofSize: 17, weight: .regular)
        textColor = Theme.inkNS
        isBezeled = false
        drawsBackground = false
        sendsWholeSearchString = false
        sendsSearchStringImmediately = true
        focusRingType = .none
        // 搜索与清除图标由外层 SwiftUI 搜索头统一提供。
        (cell as? NSSearchFieldCell)?.searchButtonCell = nil
        (cell as? NSSearchFieldCell)?.cancelButtonCell = nil
        setAccessibilityLabel("搜索")
        setAccessibilityHelp("输入应用名、算式或关键词；空查询左右键切换常用胶囊，Tab 补全关键词或展开预览，⌘1–9 直达执行，⌘K 查看操作，esc 分层返回")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setContentMode(_ enabled: Bool) {
        placeholderAttributedString = NSAttributedString(
            string: enabled ? Self.contentPlaceholder : Self.defaultPlaceholder,
            attributes: [.foregroundColor: Theme.tertiaryNS, .font: NSFont.systemFont(ofSize: 17)]
        )
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard !isComposing else { return super.performKeyEquivalent(with: event) }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let activeModifiers = flags.intersection([.command, .shift, .option, .control])

        if activeModifiers == [.command, .shift],
           event.charactersIgnoringModifiers?.lowercased() == "c",
           onCopyFilePath?() == true {
            return true
        }

        if activeModifiers == [.control] {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "n":
                onMoveDown?()
                return true
            case "p":
                onMoveUp?()
                return true
            default:
                break
            }
        }

        guard activeModifiers == [.command] || flags.contains(.command) else {
            return super.performKeyEquivalent(with: event)
        }

        if activeModifiers == [.command] {
            switch event.keyCode {
            case 126: // ⌘↑
                onJumpSection?(-1)
                return true
            case 125: // ⌘↓
                onJumpSection?(1)
                return true
            case 53: // ⌘⎋
                onPopToRoot?()
                return true
            case 36: // ⌘↵
                onSecondaryConfirm?()
                return true
            default:
                break
            }

            if let chars = event.charactersIgnoringModifiers,
               chars.count == 1,
               let number = Int(chars),
               (1...9).contains(number) {
                return onQuickShortcut?(number) == true
            }
        }

        switch event.charactersIgnoringModifiers?.lowercased() {
        case ",":
            onOpenSettings?()
            return true
        case "k":
            onShowActions?()
            return true
        case "r":
            onRescan?()
            return true
        case "v":
            if activeModifiers == [.command],
               let editor = currentEditor() as? LauncherFieldEditor,
               editor.handlePasteShortcutIfNeeded() {
                return true
            }
            return super.performKeyEquivalent(with: event)
        default:
            return super.performKeyEquivalent(with: event)
        }
    }

    override func keyDown(with event: NSEvent) {
        if isComposing {
            super.keyDown(with: event)
            return
        }

        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if modifiers == [.control] {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "n":
                onMoveDown?()
                return
            case "p":
                onMoveUp?()
                return
            default:
                break
            }
        }

        switch event.keyCode {
        case 123: // ←
            if modifiers.isEmpty, onMoveHorizontal?(-1) == true { return }
            super.keyDown(with: event)
        case 124: // →
            if modifiers.isEmpty, onMoveHorizontal?(1) == true { return }
            super.keyDown(with: event)
        case 126: // ↑ / ⌘↑
            if modifiers == [.command] {
                onJumpSection?(-1)
            } else {
                onMoveUp?()
            }
        case 125: // ↓ / ⌘↓
            if modifiers == [.command] {
                onJumpSection?(1)
            } else {
                onMoveDown?()
            }
        case 36: // Return
            if modifiers.contains(.command) {
                onSecondaryConfirm?()
            } else {
                onConfirm?()
            }
        case 53: // Esc / ⌘⎋
            if modifiers == [.command] {
                onPopToRoot?()
            } else {
                onCancel?()
            }
        case 51: // Backspace
            if modifiers.isEmpty, isCursorAtEndWithoutSelection, onExitKeywordScopeOnBackspace?() == true {
                return
            }
            super.keyDown(with: event)
        case 48: // Tab
            _ = handleTabAction()
        default:
            super.keyDown(with: event)
        }
    }

    func controlTextDidChange(_ obj: Notification) {
        if isComposing { onCompositionBegin?(); return }
        onTextChange?(stringValue)
    }

    var isComposing: Bool {
        (currentEditor() as? NSTextView)?.hasMarkedText() == true
            || (currentEditor() as? LauncherFieldEditor)?.isUpdatingComposition == true
    }

    private var isCursorAtEndWithoutSelection: Bool {
        guard let editor = currentEditor() as? NSTextView else { return true }
        guard !editor.hasMarkedText() else { return false }
        let selection = editor.selectedRange()
        return selection.length == 0 && selection.location == (editor.string as NSString).length
    }

    private func handleTabAction() -> Bool {
        if let onTab {
            return onTab()
        }
        return onToggleContentPreview?() == true
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard !textView.hasMarkedText(), !isComposing else { return false }
        let currentFlags = NSApp.currentEvent?.modifierFlags.intersection([.command, .shift, .option, .control]) ?? []
        switch commandSelector {
        case #selector(NSResponder.moveLeft(_:)):
            guard currentFlags.isEmpty else { return false }
            return onMoveHorizontal?(-1) == true
        case #selector(NSResponder.moveRight(_:)):
            guard currentFlags.isEmpty else { return false }
            return onMoveHorizontal?(1) == true
        case #selector(NSResponder.moveUp(_:)):
            onMoveUp?()
            return true
        case #selector(NSResponder.moveDown(_:)):
            onMoveDown?()
            return true
        case #selector(NSResponder.deleteBackward(_:)):
            let selection = textView.selectedRange()
            guard currentFlags.isEmpty,
                  selection.length == 0,
                  selection.location == (textView.string as NSString).length else {
                return false
            }
            return onExitKeywordScopeOnBackspace?() == true
        case #selector(NSResponder.insertNewline(_:)):
            if NSApp.currentEvent?.modifierFlags.contains(.command) == true {
                onSecondaryConfirm?()
            } else {
                onConfirm?()
            }
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            if currentFlags == [.command] {
                onPopToRoot?()
            } else {
                onCancel?()
            }
            return true
        case #selector(NSResponder.insertTab(_:)):
            _ = handleTabAction()
            return true
        default:
            return false
        }
    }
}

/// Only intercept an explicit paste into an empty launcher field. Other editing,
/// shortcuts and Chinese marked-text behaviour remain NSTextView's own.
final class LauncherFieldEditor: NSTextView {
    var onPasteContent: ((String) -> Bool)?
    var onPasteImage: ((NSPasteboard) -> Bool)?
    var canPasteImage: ((NSPasteboard) -> Bool)?
    var pasteboardForPaste: () -> NSPasteboard = { .general }
    var onCompositionChange: ((Bool, String) -> Void)?
    private var compositionEditDepth = 0
    var isUpdatingComposition: Bool { compositionEditDepth > 0 }

    override func setMarkedText(_ text: Any, selectedRange: NSRange, replacementRange: NSRange) {
        onCompositionChange?(true, string)
        compositionEditDepth += 1
        super.setMarkedText(text, selectedRange: selectedRange, replacementRange: replacementRange)
        finishCompositionEdit()
    }

    override func unmarkText() {
        guard hasMarkedText() || isUpdatingComposition else { super.unmarkText(); return }
        compositionEditDepth += 1
        super.unmarkText()
        finishCompositionEdit()
    }

    override func insertText(_ text: Any, replacementRange: NSRange) {
        guard hasMarkedText() || isUpdatingComposition else {
            super.insertText(text, replacementRange: replacementRange)
            return
        }
        compositionEditDepth += 1
        super.insertText(text, replacementRange: replacementRange)
        finishCompositionEdit()
    }

    private func finishCompositionEdit() {
        compositionEditDepth -= 1
        // AppKit may call unmarkText from inside insertText. Publish only after
        // the outer edit has applied the final candidate, never its intermediate text.
        if compositionEditDepth == 0 { onCompositionChange?(hasMarkedText(), string) }
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        let action = item.action
        if action == #selector(paste(_:))
            || action == #selector(pasteAsPlainText(_:))
            || action == #selector(pasteAsRichText(_:)) {
            if !hasMarkedText(), shouldAcceptImagePaste(from: pasteboardForPaste()) {
                return true
            }
        }
        return super.validateUserInterfaceItem(item)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard !hasMarkedText() else { return super.performKeyEquivalent(with: event) }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.intersection([.command, .shift, .option, .control]) == [.command],
           event.charactersIgnoringModifiers?.lowercased() == "v",
           handlePasteShortcutIfNeeded() {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    func handlePasteShortcutIfNeeded() -> Bool {
        attachPastedContent()
    }

    override func paste(_ sender: Any?) {
        if attachPastedContent() { return }
        super.paste(sender)
    }

    override func pasteAsPlainText(_ sender: Any?) {
        if attachPastedContent() { return }
        super.pasteAsPlainText(sender)
    }

    override func pasteAsRichText(_ sender: Any?) {
        if attachPastedContent() { return }
        super.pasteAsRichText(sender)
    }

    private func shouldAcceptImagePaste(from pasteboard: NSPasteboard) -> Bool {
        guard canPasteImage?(pasteboard) == true else { return false }
        // 搜索框为空时可直接贴图；剪贴板仅含图片（无纯文本，如系统截屏）时即使输入框有筛选词也直接贴图。
        return string.isEmpty || pasteboard.string(forType: .string) == nil
    }

    private func attachPastedContent() -> Bool {
        guard !hasMarkedText() else { return false }
        let pasteboard = pasteboardForPaste()
        if string.isEmpty || pasteboard.string(forType: .string) == nil {
            if onPasteImage?(pasteboard) == true { return true }
        }
        guard string.isEmpty, let text = pasteboard.string(forType: .string) else { return false }
        return onPasteContent?(text) == true
    }
}
