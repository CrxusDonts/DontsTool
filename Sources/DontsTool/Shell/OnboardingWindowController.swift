import AppKit
import DontsToolCore
import SwiftUI

/// 轻量欢迎窗口：480×380pt 透明无边框浮窗，支持 Esc 关闭与 ↵ 确认开始。
@MainActor
final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    private let onDismiss: () -> Void

    init(hotKeyDisplay: String, onOpenSettings: @escaping () -> Void, onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
        let window = OnboardingFloatingWindow(
            contentRect: NSRect(origin: .zero, size: Metrics.onboardingSize),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.setContentSize(Metrics.onboardingSize)
        window.center()
        window.contentView = NSHostingView(rootView: OnboardingView(
            hotKeyDisplay: hotKeyDisplay,
            onOpenSettings: onOpenSettings,
            onDismiss: { [weak window] in
                window?.close()
            }
        ))
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        if let window {
            FogWindowMotion.present(window, rise: 10)
        }
    }

    func windowWillClose(_ notification: Notification) {
        onDismiss()
    }
}

/// 透明无边框窗口必须显式允许成为 Key Window 并处理 Esc / ↵，否则 borderless `performClose` 无效。
private final class OnboardingFloatingWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown,
           !event.isARepeat,
           event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
            switch event.keyCode {
            case 53, 36, 76: // Esc, Return, Keypad Enter
                close()
                return
            default:
                break
            }
        }
        super.sendEvent(event)
    }

    override func cancelOperation(_ sender: Any?) {
        close()
    }
}
