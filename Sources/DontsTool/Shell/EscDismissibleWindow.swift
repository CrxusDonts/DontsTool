import AppKit

/// 支持按 Esc 退出、且避开输入法组词 / 查找栏 / 弹窗 / 录制态的统一独立窗口基类。
@MainActor
final class EscDismissibleWindow: NSWindow {
    var shouldAllowEscapeClose: (() -> Bool)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown,
           event.keyCode == 53,
           !event.isARepeat,
           event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
           canDismissWithEscape() {
            performClose(nil)
            return
        }
        super.sendEvent(event)
    }

    override func cancelOperation(_ sender: Any?) {
        if canDismissWithEscape() {
            performClose(sender)
            return
        }
        super.cancelOperation(sender)
    }

    func canDismissWithEscape() -> Bool {
        guard attachedSheet == nil else { return false }
        if hasVisiblePopoverOrAuxiliaryChild { return false }
        if hasActiveMarkedText { return false }
        if hasVisibleFindBar { return false }
        if shouldAllowEscapeClose?() == false { return false }
        return true
    }

    private var hasVisiblePopoverOrAuxiliaryChild: Bool {
        (childWindows ?? []).contains { child in
            guard child.isVisible else { return false }
            let typeName = String(describing: type(of: child))
            if typeName.contains("Popover") || typeName.contains("Menu") || typeName.contains("Sheet") {
                return true
            }
            return child is NSPanel
        }
    }

    private var hasActiveMarkedText: Bool {
        if let textClient = firstResponder as? NSTextInputClient, textClient.hasMarkedText() {
            return true
        }
        if let textView = firstResponder as? NSTextView, textView.hasMarkedText() {
            return true
        }
        return false
    }

    private var hasVisibleFindBar: Bool {
        if let view = firstResponder as? NSView {
            var current: NSView? = view
            while let candidate = current {
                if let scroll = candidate as? NSScrollView, scroll.isFindBarVisible {
                    return true
                }
                current = candidate.superview
            }
        }
        if let root = contentView {
            return Self.containsVisibleFindBar(in: root)
        }
        return false
    }

    private static func containsVisibleFindBar(in view: NSView) -> Bool {
        if let scroll = view as? NSScrollView, scroll.isFindBarVisible {
            return true
        }
        return view.subviews.contains { containsVisibleFindBar(in: $0) }
    }
}
