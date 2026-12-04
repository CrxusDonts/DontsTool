import AppKit
import Foundation
import Testing

@Suite("独立窗口 Esc 关闭与防误触", .serialized)
@MainActor
struct EscDismissibleWindowTests {
    @Test func escapeKeyPerformsCloseWhenIdle() throws {
        _ = NSApplication.shared
        let window = EscDismissibleWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let delegate = TrackingCloseDelegate()
        window.delegate = delegate
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }

        let esc = try makeKeyEvent(keyCode: 53, windowNumber: window.windowNumber)
        window.sendEvent(esc)
        #expect(delegate.shouldCloseCount == 1)
    }

    @Test func escapeIsBlockedDuringIMECompositionFindBarAndCustomGuard() throws {
        _ = NSApplication.shared
        let window = EscDismissibleWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 240),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let delegate = TrackingCloseDelegate()
        window.delegate = delegate

        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 400, height: 240))
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 240))
        textView.usesFindBar = true
        scroll.documentView = textView
        window.contentView = scroll
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(textView)
        defer { window.close() }

        // 1) IME 组词中不关闭窗口
        textView.setMarkedText("nihao", selectedRange: NSRange(location: 5, length: 0), replacementRange: NSRange(location: 0, length: 0))
        #expect(!window.canDismissWithEscape())
        textView.unmarkText()
        #expect(window.canDismissWithEscape())

        // 2) 自定义守卫（如热键录制）阻止关闭
        window.shouldAllowEscapeClose = { false }
        #expect(!window.canDismissWithEscape())
        window.sendEvent(try makeKeyEvent(keyCode: 53, windowNumber: window.windowNumber))
        #expect(delegate.shouldCloseCount == 0)

        // 3) 带修饰键的 Esc 不触发关闭
        window.shouldAllowEscapeClose = { true }
        window.sendEvent(try makeKeyEvent(keyCode: 53, modifiers: .command, windowNumber: window.windowNumber))
        #expect(delegate.shouldCloseCount == 0)

        // 4) 查找栏展开时不关闭窗口
        scroll.isFindBarVisible = true
        #expect(!window.canDismissWithEscape())
        scroll.isFindBarVisible = false
        #expect(window.canDismissWithEscape())
    }

    private func makeKeyEvent(
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags = [],
        windowNumber: Int
    ) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: windowNumber,
            context: nil,
            characters: "\u{1B}",
            charactersIgnoringModifiers: "\u{1B}",
            isARepeat: false,
            keyCode: keyCode
        ))
    }
}

@MainActor
private final class TrackingCloseDelegate: NSObject, NSWindowDelegate {
    var shouldCloseCount = 0
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        shouldCloseCount += 1
        return false
    }
}
