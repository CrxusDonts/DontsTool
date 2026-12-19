import AppKit
import SwiftUI

/// Fog Stack 动效令牌：每次读取均遵循当前系统的“减弱动态效果”设置。
enum Motion {
    static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static func duration(_ milliseconds: Double) -> Double {
        reduceMotion ? 0.001 : milliseconds / 1000
    }

    // MARK: - 时长令牌（ms -> s）

    static var panelEnter: Double { duration(230) }
    static var panelExit: Double { duration(140) }
    static var panelEnterOffset: CGFloat { reduceMotion ? 0 : 16 }
    static var panelExitOffset: CGFloat { reduceMotion ? 0 : 10 }
    static var panelHeightMorph: Double { duration(160) }
    static var pinnedStripCollapse: Double { duration(150) }
    static var selectionChange: Double { duration(130) }
    static var drawerRise: Double { duration(180) }
    static var pressTactile: Double { duration(90) }
    static var rowHover: Double { duration(90) }
    static var listUpdate: Double { duration(120) }
    static var toastIn: Double { duration(180) }
    static var toastOut: Double { duration(140) }
    static let toastHold = 1.4
    static var settingsSwitch: Double { duration(160) }
    static var spinnerPeriod: Double { duration(800) }

    // MARK: - 缓动与物理弹簧

    static var enterEasing: Animation {
        .timingCurve(0.2, 0.8, 0.2, 1, duration: panelEnter)
    }

    static var exitEasing: Animation {
        .timingCurve(0.4, 0, 1, 1, duration: panelExit)
    }

    static var heightMorphEasing: Animation {
        reduceMotion
            ? .linear(duration: 0.001)
            : .spring(response: 0.22, dampingFraction: 0.88)
    }

    static var pinnedStripEasing: Animation {
        .easeOut(duration: pinnedStripCollapse)
    }

    static var selectionGlide: Animation {
        .timingCurve(0.2, 0.8, 0.2, 1, duration: selectionChange)
    }

    static var drawerEasing: Animation {
        reduceMotion
            ? .linear(duration: 0.001)
            : .spring(response: 0.24, dampingFraction: 0.86)
    }

    static var pressEasing: Animation {
        .easeOut(duration: pressTactile)
    }

    static var paletteEasing: Animation {
        drawerEasing
    }

    static var easeOut: Animation { .easeOut(duration: selectionChange) }
    static var listEasing: Animation { .easeOut(duration: listUpdate) }

    static var switchEasing: Animation {
        .timingCurve(0.22, 1, 0.36, 1, duration: settingsSwitch)
    }

    static var contentEasing: Animation { .easeOut(duration: listUpdate) }
    static var hoverEasing: Animation { .easeOut(duration: rowHover) }

    /// 与面板进出场曲线同步（CADisplayLink 驱动）：
    /// 入场位移动画采用平滑指数减速曲线（1 - (1 - t)^3.2），在 120Hz 下全程可见柔和上浮落位；
    /// 退场采用平滑加速（t^2）。
    static func panelProgress(_ progress: Double, dismissing: Bool) -> Double {
        let x = min(1, max(0, progress))
        if dismissing { return x * x }
        return 1 - pow(1 - x, 3.2)
    }

    /// 入场透明度比位移略快浮现（1 - (1 - t)^5），且严格在完整结束帧才触达 1.0，避免位移中段半透明发虚。
    static func panelAlphaProgress(_ progress: Double, dismissing: Bool) -> Double {
        let x = min(1, max(0, progress))
        if dismissing { return x * x }
        let inverse = 1 - x
        let sq = inverse * inverse
        return 1 - sq * sq * inverse
    }
}

/// 统一全应用独立窗口（AI 快问 / OCR / 工具工作台 / 便笺 / 设置 / 引导页）的 Fog Stack 入场动效：
/// 仅在窗口首次展示或从隐藏态唤出时执行 160ms `alpha 0→1` + `6pt` 上浮，与主启动器 `PanelTransitionDriver` 保持同一物理曲线；
/// 已可见窗口仅置前不重复闪烁，并严格遵循系统「减少动态效果」。
@MainActor
enum FogWindowMotion {
    static func present(_ window: NSWindow, rise: CGFloat = 12, makeKey: Bool = true) {
        let wasVisible = window.isVisible
        if wasVisible || Motion.reduceMotion {
            window.alphaValue = 1
            if makeKey {
                window.makeKeyAndOrderFront(nil)
            } else {
                window.orderFront(nil)
            }
            return
        }

        let targetFrame = window.frame
        var startFrame = targetFrame
        startFrame.origin.y -= rise
        window.setFrame(startFrame, display: false)
        window.alphaValue = 0
        if makeKey {
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderFront(nil)
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Motion.duration(210)
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
            context.allowsImplicitAnimation = false
            window.animator().alphaValue = 1
            window.animator().setFrame(targetFrame, display: true)
        }, completionHandler: { [weak window] in
            Task { @MainActor in
                window?.alphaValue = 1
            }
        })
    }
}
