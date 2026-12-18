import AppKit
import CoreGraphics

/// Fog Stack 桌面端尺寸令牌（基于 4pt 网格与连续圆角体系，macOS 26 适配）。
enum Metrics {
    // MARK: - 启动器面板

    static let panelSize = CGSize(width: 680, height: 620)
    static let maxPanelHeight: CGFloat = 620
    static let minPanelHeight: CGFloat = 168
    static let panelMaxScreenHeightRatio: CGFloat = 0.68
    static let panelCornerRadius: CGFloat = 22
    static let drawerCornerRadius: CGFloat = 18
    static let headerHeight: CGFloat = 54
    static let pinnedStripHeaderHeight: CGFloat = 24
    static let pinnedPillHeight: CGFloat = 36
    static let pinnedPillSpacing: CGFloat = 8
    static let pinnedMaxCount = 6
    static let attachmentBarHeight: CGFloat = 84
    static let attachmentExpandedHeight: CGFloat = 204
    static let footerHeight: CGFloat = 30
    static let emptyStateHeight: CGFloat = 168
    static let panelHorizontalInset: CGFloat = 16
    static let listHorizontalInset: CGFloat = 10
    static let listVerticalInset: CGFloat = 6
    static let listSpacing: CGFloat = 2

    /// 动态计算当前屏幕允许的最大启动器高度：`min(620pt, visibleFrame.height × 0.68)`。
    static func launcherMaxHeight(for visibleFrameHeight: CGFloat) -> CGFloat {
        guard visibleFrameHeight > 0 else { return maxPanelHeight }
        return max(minPanelHeight, min(maxPanelHeight, floor(visibleFrameHeight * panelMaxScreenHeightRatio)))
    }

    @MainActor
    static func currentLauncherMaxHeight(for screen: NSScreen? = nil) -> CGFloat {
        let target = screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let visibleHeight = target?.visibleFrame.height else { return maxPanelHeight }
        return launcherMaxHeight(for: visibleHeight)
    }

    // MARK: - 结果行与分组

    static let rowHeight: CGFloat = 42
    static let drawerRowHeight: CGFloat = 36
    static let appDockTileHeight: CGFloat = 36
    static let toolGridTileHeight: CGFloat = 42
    static let toolGridSpacing: CGFloat = 8
    static let sectionHeaderHeight: CGFloat = 26
    static let rowCornerRadius: CGFloat = 12
    static let rowHorizontalInset: CGFloat = 12
    static let rowIconSpacing: CGFloat = 12
    static let iconSize: CGFloat = 22
    static let iconCornerRadius: CGFloat = 6
    static let captionHorizontalInset: CGFloat = 10
    static let captionVerticalInset: CGFloat = 4

    // MARK: - 通用控件与卡片圆角

    static let paneCornerRadius: CGFloat = 14
    static let organicInsetRadius: CGFloat = 12
    static let floatingCardRadius: CGFloat = 18
    static let controlCornerRadius: CGFloat = 7
    static let keycapCornerRadius: CGFloat = 5
    static let capsuleCornerRadius: CGFloat = 9999
    static let gearButtonSize: CGFloat = 26
    static let toastCornerRadius: CGFloat = 12
    static let toastBottomInset: CGFloat = 40

    // MARK: - 独立工具工作台

    static let toolTopBarHeight: CGFloat = 40
    static let toolSubBarHeight: CGFloat = 34
    static let toolCardSpacing: CGFloat = 8
    static let workspaceSidebarWidth: CGFloat = 220

    // MARK: - 设置 / 引导 / 划词浮卡

    static let settingsSize = CGSize(width: 820, height: 580)
    static let settingsSidebarWidth: CGFloat = 188
    static let settingsGroupCornerRadius: CGFloat = 14
    static let onboardingSize = CGSize(width: 480, height: 380)
    static let translationCardSize = CGSize(width: 360, height: 310)
}
