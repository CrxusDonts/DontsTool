import AppKit
import DontsToolCore
import SwiftUI
import Testing

@Suite("FogDropdownMenu 渲染与浮窗生命周期")
@MainActor
struct FogDropdownMenuTests {
    @Test func dropdownCoordinatorAttachesChildPanelAndDismissesCleanly() {
        let hostWindow = NSWindow(
            contentRect: NSRect(x: 200, y: 200, width: 680, height: 420),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        hostWindow.appearance = NSAppearance(named: .darkAqua)
        let anchor = NSView(frame: NSRect(x: 96, y: 340, width: 72, height: 22))
        hostWindow.contentView?.addSubview(anchor)
        hostWindow.layoutIfNeeded()

        let coordinator = FogDropdownCoordinator()
        coordinator.anchorView = anchor

        let items: [FogMenuItem] = [
            .action(id: "frecency", title: "智能常用", isSelected: true) {},
            .action(id: "recent", title: "最近打开") {},
            .action(id: "frequency", title: "使用频率") {},
            .action(id: "name", title: "名称") {}
        ]

        coordinator.present(
            header: nil,
            items: items,
            alignment: .leading,
            minWidth: 144,
            maxWidth: 260,
            maxHeight: 280
        )

        #expect(coordinator.isPresented)
        #expect(hostWindow.childWindows?.count == 1)
        let child = hostWindow.childWindows?.first
        #expect(child?.isOpaque == false)
        #expect(child?.backgroundColor == .clear)
        #expect(child?.appearance?.name == .darkAqua)

        coordinator.dismiss()
        #expect(!coordinator.isPresented)
        #expect(hostWindow.childWindows?.isEmpty ?? true)
    }

    @Test func rendersFogDropdownMenuPreviews() throws {
        let state = FogDropdownMenuState()
        state.highlightedID = "recent"

        let items: [FogMenuItem] = [
            .action(id: "frecency", title: "智能常用", isSelected: true) {},
            .action(id: "recent", title: "最近打开") {},
            .action(id: "frequency", title: "使用频率") {},
            .action(id: "name", title: "名称") {},
            .divider(id: "sep"),
            .action(id: "clear", title: "清空固定", systemImage: "trash", isDestructive: true) {}
        ]

        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("build/launcher-previews", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", NSAppearance.Name.darkAqua)] {
            let canvas = ZStack {
                Theme.canvas
                FogDropdownContentView(
                    header: nil,
                    items: items,
                    minWidth: 168,
                    state: state,
                    onSelect: { _ in }
                )
            }
            .frame(width: 240, height: 260)

            let hosting = NSHostingView(rootView: canvas)
            hosting.appearance = NSAppearance(named: appearance)
            hosting.frame = NSRect(x: 0, y: 0, width: 240, height: 260)
            hosting.layoutSubtreeIfNeeded()

            guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
                Issue.record("无法生成 \(name) 模式位图")
                continue
            }
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
            let data = try #require(rep.representation(using: .png, properties: [:]))
            try data.write(to: root.appendingPathComponent("fog-dropdown-\(name).png"))
        }
    }
}
