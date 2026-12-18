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

    static var panelEnter: Double { duration(180) }
    static var panelExit: Double { duration(120) }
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

    /// 与面板进出场曲线 `cubic-bezier(0.2, 0.8, 0.2, 1)` 同步（CADisplayLink 驱动）。
    static func panelProgress(_ progress: Double, dismissing: Bool) -> Double {
        let x = min(1, max(0, progress))
        if dismissing { return x * x }
        var lower = 0.0
        var upper = 1.0
        for _ in 0..<16 {
            let t = (lower + upper) / 2
            let inverse = 1 - t
            let curveX = 3 * inverse * inverse * t * 0.2 + 3 * inverse * t * t * 0.2 + t * t * t
            if curveX < x { lower = t } else { upper = t }
        }
        let t = (lower + upper) / 2
        let inverse = 1 - t
        return 3 * inverse * inverse * t * 0.8 + 3 * inverse * t * t + t * t * t
    }
}
