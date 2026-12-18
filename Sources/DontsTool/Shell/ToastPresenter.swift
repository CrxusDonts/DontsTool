import AppKit
import DontsToolCore
import SwiftUI

@MainActor
final class ToastPresenter: FeedbackProviding {
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?

    func show(_ message: String) {
        hideTask?.cancel()

        let hosting = NSHostingView(rootView: FogToastView(message: message))
        let size = hosting.fittingSize

        let toast = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        toast.isOpaque = false
        toast.backgroundColor = .clear
        toast.hasShadow = false
        toast.level = .statusBar
        toast.ignoresMouseEvents = true
        toast.collectionBehavior = [.canJoinAllSpaces, .transient]
        toast.contentView = hosting

        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            let targetX = screen.visibleFrame.midX - size.width / 2
            let targetY = screen.visibleFrame.minY + Metrics.toastBottomInset - FogToastView.shadowBottomPadding
            let startY = Motion.reduceMotion ? targetY : targetY - 6
            toast.setFrameOrigin(NSPoint(x: targetX, y: startY))
            toast.alphaValue = Motion.reduceMotion ? 1 : 0
            toast.orderFrontRegardless()
            if !Motion.reduceMotion {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = Motion.toastIn
                    context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    toast.animator().alphaValue = 1
                    toast.animator().setFrameOrigin(NSPoint(x: targetX, y: targetY))
                }
            }
        } else {
            toast.orderFrontRegardless()
        }

        panel?.orderOut(nil)
        panel = toast

        hideTask = Task { [weak self, weak toast] in
            try? await Task.sleep(for: .seconds(Motion.toastHold))
            guard !Task.isCancelled, let toast else { return }
            if !Motion.reduceMotion {
                NSAnimationContext.runAnimationGroup({ context in
                    context.duration = Motion.toastOut
                    context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    toast.animator().alphaValue = 0
                }, completionHandler: nil)
                try? await Task.sleep(for: .seconds(Motion.toastOut))
                guard !Task.isCancelled else { return }
            }
            toast.orderOut(nil)
            if self?.panel === toast {
                self?.panel = nil
            }
        }
    }
}

private struct FogToastView: View {
    static let shadowBottomPadding: CGFloat = 22

    let message: String

    var body: some View {
        FogSurface(
            cornerRadius: Metrics.toastCornerRadius,
            elevated: true,
            showsShadow: true,
            shadowRadius: 16,
            shadowY: 6
        ) {
            HStack(spacing: 8) {
                FogStatusDot(tone: .ready, size: 6)
                Text(message)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 9)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, Self.shadowBottomPadding)
    }
}
