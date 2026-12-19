import AppKit
import SwiftUI

// MARK: - FogMenuItem

enum FogMenuItem: Identifiable {
    case action(
        id: String,
        title: String,
        subtitle: String? = nil,
        systemImage: String? = nil,
        isSelected: Bool = false,
        isDestructive: Bool = false,
        isDisabled: Bool = false,
        action: () -> Void
    )
    case section(id: String, title: String)
    case divider(id: String)

    var id: String {
        switch self {
        case .action(let id, _, _, _, _, _, _, _): id
        case .section(let id, _): id
        case .divider(let id): id
        }
    }

    var isInteractive: Bool {
        if case .action(_, _, _, _, _, _, let isDisabled, _) = self {
            return !isDisabled
        }
        return false
    }
}

// MARK: - FogDropdownMenu

/// Fog Stack 自绘磨砂下拉菜单：使用无边框透明子窗口承载 `FogSurface`，
/// 彻底替代 macOS 原生 `NSMenu` / `NSPopover`，不裁剪、不带系统蓝、支持键鼠操作与自动翻边。
struct FogDropdownMenu<Label: View>: View {
    private let itemsProvider: () -> [FogMenuItem]
    private let header: String?
    private let alignment: HorizontalAlignment
    private let minWidth: CGFloat
    private let maxWidth: CGFloat
    private let maxHeight: CGFloat
    private let isDisabled: Bool
    private let accessibilityLabelText: String?
    private let labelBuilder: (Bool) -> Label

    @StateObject private var coordinator = FogDropdownCoordinator()

    init(
        header: String? = nil,
        alignment: HorizontalAlignment = .leading,
        minWidth: CGFloat = 152,
        maxWidth: CGFloat = 300,
        maxHeight: CGFloat = 320,
        isDisabled: Bool = false,
        accessibilityLabel: String? = nil,
        items: @escaping () -> [FogMenuItem],
        @ViewBuilder label: @escaping (Bool) -> Label
    ) {
        self.header = header
        self.alignment = alignment
        self.minWidth = minWidth
        self.maxWidth = maxWidth
        self.maxHeight = maxHeight
        self.isDisabled = isDisabled
        self.accessibilityLabelText = accessibilityLabel
        self.itemsProvider = items
        self.labelBuilder = label
    }

    init(
        header: String? = nil,
        alignment: HorizontalAlignment = .leading,
        minWidth: CGFloat = 152,
        maxWidth: CGFloat = 300,
        maxHeight: CGFloat = 320,
        isDisabled: Bool = false,
        accessibilityLabel: String? = nil,
        items: @escaping () -> [FogMenuItem],
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.init(
            header: header,
            alignment: alignment,
            minWidth: minWidth,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            isDisabled: isDisabled,
            accessibilityLabel: accessibilityLabel,
            items: items,
            label: { _ in label() }
        )
    }

    var body: some View {
        Button {
            guard !isDisabled else { return }
            coordinator.toggle(
                header: header,
                items: itemsProvider(),
                alignment: alignment,
                minWidth: minWidth,
                maxWidth: maxWidth,
                maxHeight: maxHeight
            )
        } label: {
            labelBuilder(coordinator.isPresented)
                .background(
                    FogDropdownAnchorView { view in
                        coordinator.anchorView = view
                    }
                )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .modifier(OptionalAccessibilityLabelModifier(label: accessibilityLabelText))
        .onDisappear {
            coordinator.dismiss()
        }
    }
}

private struct OptionalAccessibilityLabelModifier: ViewModifier {
    let label: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let label, !label.isEmpty {
            content.accessibilityLabel(label)
        } else {
            content
        }
    }
}

// MARK: - FogSelectField（替代 .pickerStyle(.menu)）

struct FogSelectOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    let subtitle: String?

    var id: Value { value }

    init(_ value: Value, title: String, subtitle: String? = nil) {
        self.value = value
        self.title = title
        self.subtitle = subtitle
    }
}

/// Fog Stack 统一表单下拉选择器：替代 macOS 原生 `Picker(.menu)`。
struct FogSelectField<Value: Hashable>: View {
    let options: [FogSelectOption<Value>]
    @Binding var selection: Value
    var placeholder: String = "请选择"
    var header: String? = nil
    var alignment: HorizontalAlignment = .trailing
    var minMenuWidth: CGFloat = 168
    var maxMenuHeight: CGFloat = 300
    var compact: Bool = false
    var isDisabled: Bool = false
    var accessibilityLabel: String? = nil

    private var selectedTitle: String {
        options.first(where: { $0.value == selection })?.title ?? placeholder
    }

    var body: some View {
        FogDropdownMenu(
            header: header,
            alignment: alignment,
            minWidth: minMenuWidth,
            maxHeight: maxMenuHeight,
            isDisabled: isDisabled,
            accessibilityLabel: accessibilityLabel ?? selectedTitle,
            items: {
                options.map { option in
                    .action(
                        id: String(describing: option.value),
                        title: option.title,
                        subtitle: option.subtitle,
                        isSelected: option.value == selection
                    ) {
                        selection = option.value
                    }
                }
            }
        ) { isOpen in
            HStack(spacing: 6) {
                Text(selectedTitle)
                    .font(compact ? Theme.capsuleFont : Theme.settingSubtitleFont.weight(.medium))
                    .foregroundStyle(isDisabled ? Theme.tertiary : Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: compact ? 9 : 9.5, weight: .medium))
                    .foregroundStyle(isOpen ? Theme.ink : Theme.tertiary)
            }
            .padding(.horizontal, compact ? 9 : 10)
            .frame(height: compact ? 26 : 28)
            .background(
                isOpen ? Theme.rowSelected : Theme.controlFill,
                in: RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous)
                    .strokeBorder(isOpen ? Theme.ink.opacity(0.28) : Theme.hairline, lineWidth: 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous))
        }
    }
}

// MARK: - Anchor NSView

private final class FogDropdownAnchorNSView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct FogDropdownAnchorView: NSViewRepresentable {
    let onResolve: (NSView) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = FogDropdownAnchorNSView(frame: .zero)
        DispatchQueue.main.async {
            onResolve(view)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            onResolve(nsView)
        }
    }
}

// MARK: - Floating Panel & Coordinator

private final class FogDropdownPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class FogDropdownHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class FogDropdownMenuState: ObservableObject {
    @Published var highlightedID: String?
}

@MainActor
final class FogDropdownCoordinator: ObservableObject {
    @Published private(set) var isPresented = false
    weak var anchorView: NSView?

    private static weak var activeCoordinator: FogDropdownCoordinator?
    private static let shadowPadding: CGFloat = 24

    private var panel: FogDropdownPanel?
    private weak var parentWindow: NSWindow?
    private var localMouseMonitor: Any?
    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var resignObserver: NSObjectProtocol?
    private var parentResignKeyObserver: NSObjectProtocol?
    private var closeObserver: NSObjectProtocol?
    private var currentItems: [FogMenuItem] = []
    private let menuState = FogDropdownMenuState()
    private var lastDismissDate: Date = .distantPast

    static func dismissActive() {
        activeCoordinator?.dismiss()
    }

    func toggle(
        header: String?,
        items: [FogMenuItem],
        alignment: HorizontalAlignment,
        minWidth: CGFloat,
        maxWidth: CGFloat,
        maxHeight: CGFloat
    ) {
        if isPresented {
            dismiss()
            return
        }
        // 避免点击同一按钮关闭瞬间又被 Button action 重新打开
        if Date().timeIntervalSince(lastDismissDate) < 0.16 {
            return
        }
        present(
            header: header,
            items: items,
            alignment: alignment,
            minWidth: minWidth,
            maxWidth: maxWidth,
            maxHeight: maxHeight
        )
    }

    func present(
        header: String?,
        items: [FogMenuItem],
        alignment: HorizontalAlignment,
        minWidth: CGFloat,
        maxWidth: CGFloat,
        maxHeight: CGFloat
    ) {
        guard !items.isEmpty,
              let anchorView,
              let parentWindow = anchorView.window else { return }

        if let active = Self.activeCoordinator, active !== self {
            active.dismiss()
        }
        dismiss()

        currentItems = items
        menuState.highlightedID = nil

        let contentView = FogDropdownContentView(
            header: header,
            items: items,
            minWidth: minWidth,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            state: menuState,
            onSelect: { [weak self] action in
                self?.dismiss()
                action()
            }
        )

        let paddedRoot = contentView
            .padding(Self.shadowPadding)

        let hosting = FogDropdownHostingView(rootView: paddedRoot)
        // 必须先启用 intrinsicContentSize 测量真实内容高度，再关闭 sizingOptions 避免后续约束反推窗口抖动。
        hosting.sizingOptions = [.intrinsicContentSize]
        let fitting = hosting.fittingSize
        hosting.sizingOptions = []

        let fallbackWidth = contentView.resolvedCardWidth + Self.shadowPadding * 2
        let fallbackHeight = min(maxHeight, contentView.estimatedContentHeight) + Self.shadowPadding * 2
        let measuredWidth = fitting.width > Self.shadowPadding * 2 ? ceil(fitting.width) : fallbackWidth
        let measuredHeight = fitting.height > Self.shadowPadding * 2 ? ceil(fitting.height) : fallbackHeight
        let panelWidth = max(minWidth + Self.shadowPadding * 2, measuredWidth)
        let panelHeight = min(maxHeight + Self.shadowPadding * 2, max(40 + Self.shadowPadding * 2, measuredHeight))
        hosting.frame = NSRect(origin: .zero, size: NSSize(width: panelWidth, height: panelHeight))

        let anchorRectInWindow = anchorView.convert(anchorView.bounds, to: nil)
        let anchorRectInScreen = parentWindow.convertToScreen(anchorRectInWindow)
        let visibleFrame = parentWindow.screen?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let cardWidth = panelWidth - Self.shadowPadding * 2
        let cardHeight = panelHeight - Self.shadowPadding * 2
        let gap: CGFloat = 6

        var cardX: CGFloat = switch alignment {
        case .trailing:
            anchorRectInScreen.maxX - cardWidth
        case .center:
            anchorRectInScreen.midX - cardWidth / 2
        default:
            anchorRectInScreen.minX
        }
        cardX = min(max(visibleFrame.minX + 8, cardX), visibleFrame.maxX - cardWidth - 8)

        let belowY = anchorRectInScreen.minY - gap - cardHeight
        let aboveY = anchorRectInScreen.maxY + gap
        let flippedAbove: Bool
        let cardY: CGFloat
        if belowY >= visibleFrame.minY + 8 {
            cardY = belowY
            flippedAbove = false
        } else if aboveY + cardHeight <= visibleFrame.maxY - 8 {
            cardY = aboveY
            flippedAbove = true
        } else {
            cardY = max(visibleFrame.minY + 8, min(belowY, visibleFrame.maxY - cardHeight - 8))
            flippedAbove = false
        }

        let targetFrame = NSRect(
            x: cardX - Self.shadowPadding,
            y: cardY - Self.shadowPadding,
            width: panelWidth,
            height: panelHeight
        )

        let panel = FogDropdownPanel(
            contentRect: targetFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.worksWhenModal = true
        panel.appearance = parentWindow.effectiveAppearance
        panel.level = NSWindow.Level(rawValue: max(parentWindow.level.rawValue + 1, NSWindow.Level.popUpMenu.rawValue))
        var behavior: NSWindow.CollectionBehavior = [.fullScreenAuxiliary, .transient]
        if parentWindow.collectionBehavior.contains(.canJoinAllSpaces) {
            behavior.insert(.canJoinAllSpaces)
        } else {
            behavior.insert(.moveToActiveSpace)
        }
        panel.collectionBehavior = behavior
        panel.contentView = hosting

        self.panel = panel
        self.parentWindow = parentWindow
        Self.activeCoordinator = self
        isPresented = true

        if Motion.reduceMotion {
            panel.alphaValue = 1
            parentWindow.addChildWindow(panel, ordered: .above)
            panel.orderFront(nil)
        } else {
            let startShift: CGFloat = flippedAbove ? -4 : 4
            var startFrame = targetFrame
            startFrame.origin.y += startShift
            panel.setFrame(startFrame, display: false)
            panel.alphaValue = 0
            parentWindow.addChildWindow(panel, ordered: .above)
            panel.orderFront(nil)
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = Motion.duration(130)
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
                panel.animator().alphaValue = 1
                panel.animator().setFrame(targetFrame, display: true)
            }, completionHandler: { [weak panel] in
                Task { @MainActor in
                    panel?.alphaValue = 1
                }
            })
        }

        installMonitors(for: panel, parentWindow: parentWindow)
    }

    func dismiss() {
        let wasPresented = isPresented || panel != nil
        removeMonitors()
        if let panel {
            parentWindow?.removeChildWindow(panel)
            panel.orderOut(nil)
            panel.contentView = nil
        }
        panel = nil
        parentWindow = nil
        currentItems = []
        menuState.highlightedID = nil
        if Self.activeCoordinator === self {
            Self.activeCoordinator = nil
        }
        if wasPresented {
            lastDismissDate = Date()
        }
        isPresented = false
    }

    private func installMonitors(for panel: NSPanel, parentWindow: NSWindow) {
        let clickMask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: clickMask) { [weak self, weak panel, weak parentWindow] event in
            guard let self, let panel else { return event }
            guard event.window !== panel else { return event }
            if event.type == .scrollWheel {
                self.dismiss()
                return event
            }
            let clickedAnchor: Bool = {
                guard event.window === parentWindow, let anchorView = self.anchorView else { return false }
                let point = anchorView.convert(event.locationInWindow, from: nil)
                return anchorView.bounds.contains(point)
            }()
            self.dismiss()
            // 点击触发按钮本身时直接吞掉此次 mouseDown，避免按住松开后再次触发 toggle 重开菜单。
            return clickedAnchor ? nil : event
        }
        let globalClickMask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: globalClickMask) { [weak self] _ in
            Task { @MainActor in
                self?.dismiss()
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isPresented else { return event }
            switch event.keyCode {
            case 53: // Esc
                self.dismiss()
                return nil
            case 126: // Up
                self.moveHighlight(by: -1)
                return nil
            case 125: // Down
                self.moveHighlight(by: 1)
                return nil
            case 36, 76: // Return / Enter
                if !self.executeHighlighted() {
                    self.dismiss()
                }
                return nil
            default:
                return event
            }
        }
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.dismiss()
            }
        }
        parentResignKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: parentWindow,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.dismiss()
            }
        }
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: parentWindow,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.dismiss()
            }
        }
    }

    private func removeMonitors() {
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localKeyMonitor { NSEvent.removeMonitor(localKeyMonitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        if let parentResignKeyObserver { NotificationCenter.default.removeObserver(parentResignKeyObserver) }
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        localMouseMonitor = nil
        globalMouseMonitor = nil
        localKeyMonitor = nil
        resignObserver = nil
        parentResignKeyObserver = nil
        closeObserver = nil
    }

    private func moveHighlight(by delta: Int) {
        let interactive = currentItems.filter(\.isInteractive)
        guard !interactive.isEmpty else { return }
        if let currentID = menuState.highlightedID,
           let idx = interactive.firstIndex(where: { $0.id == currentID }) {
            let next = (idx + delta + interactive.count) % interactive.count
            menuState.highlightedID = interactive[next].id
        } else {
            menuState.highlightedID = delta > 0 ? interactive.first?.id : interactive.last?.id
        }
    }

    private func executeHighlighted() -> Bool {
        guard let id = menuState.highlightedID,
              let item = currentItems.first(where: { $0.id == id }),
              case .action(_, _, _, _, _, _, let isDisabled, let action) = item,
              !isDisabled else {
            return false
        }
        dismiss()
        action()
        return true
    }

    isolated deinit {
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localKeyMonitor { NSEvent.removeMonitor(localKeyMonitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        if let parentResignKeyObserver { NotificationCenter.default.removeObserver(parentResignKeyObserver) }
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
    }
}

// MARK: - FogDropdownContentView（纯 Fog Stack 菜单表面，亦可供预览/测试直接渲染）

struct FogDropdownContentView: View {
    let header: String?
    let items: [FogMenuItem]
    var minWidth: CGFloat = 152
    var maxWidth: CGFloat = 300
    var maxHeight: CGFloat = 320
    @ObservedObject var state: FogDropdownMenuState
    let onSelect: (@escaping () -> Void) -> Void

    var estimatedContentHeight: CGFloat {
        var total: CGFloat = 10
        if header != nil { total += 28 }
        for item in items {
            switch item {
            case .action(_, _, let subtitle, _, _, _, _, _):
                total += (subtitle == nil ? 30 : 42)
            case .section:
                total += 22
            case .divider:
                total += 7
            }
        }
        return total
    }

    var resolvedCardWidth: CGFloat {
        let titleFont = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        let subtitleFont = NSFont.systemFont(ofSize: 10.5, weight: .regular)
        let headerFont = NSFont.systemFont(ofSize: 11, weight: .medium)

        var widest: CGFloat = minWidth
        if let header, !header.isEmpty {
            let headerWidth = ceil((header as NSString).size(withAttributes: [.font: headerFont]).width) + 24
            widest = max(widest, headerWidth)
        }
        for item in items {
            switch item {
            case .divider:
                break
            case .section(_, let title):
                let w = ceil((title as NSString).size(withAttributes: [.font: headerFont]).width) + 28
                widest = max(widest, w)
            case .action(_, let title, let subtitle, let systemImage, let isSelected, _, _, _):
                let titleW = ceil((title as NSString).size(withAttributes: [.font: titleFont]).width)
                let subW = subtitle.map { ceil(($0 as NSString).size(withAttributes: [.font: subtitleFont]).width) } ?? 0
                let iconW: CGFloat = systemImage == nil ? 0 : 22
                let checkW: CGFloat = isSelected ? 22 : 12
                let rowW = max(titleW, subW) + iconW + checkW + 28
                widest = max(widest, rowW)
            }
        }
        return min(maxWidth, max(minWidth, widest))
    }

    private var needsScroll: Bool {
        estimatedContentHeight > maxHeight
    }

    var body: some View {
        FogSurface(
            cornerRadius: Metrics.paneCornerRadius,
            elevated: true,
            showsShadow: true,
            shadowRadius: 20,
            shadowY: 8
        ) {
            VStack(alignment: .leading, spacing: 0) {
                if let header, !header.isEmpty {
                    Text(header)
                        .font(Theme.groupCaptionFont)
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.top, 7)
                        .padding(.bottom, 5)
                    Theme.hairline.frame(height: 0.5)
                }

                if needsScroll {
                    ScrollView(.vertical) {
                        menuRows
                    }
                    .scrollIndicators(.automatic)
                    .frame(height: max(60, maxHeight - (header == nil ? 0 : 28)))
                } else {
                    menuRows
                }
            }
            .frame(width: resolvedCardWidth, alignment: .leading)
        }
    }

    private var menuRows: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(items) { item in
                switch item {
                case .divider:
                    Theme.hairline
                        .frame(height: 0.5)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)

                case .section(_, let title):
                    Text(title)
                        .font(Theme.groupCaptionFont)
                        .foregroundStyle(Theme.tertiary)
                        .padding(.horizontal, 8)
                        .padding(.top, 5)
                        .padding(.bottom, 2)

                case .action(let id, let title, let subtitle, let systemImage, let isSelected, let isDestructive, let isDisabled, let action):
                    FogDropdownRow(
                        title: title,
                        subtitle: subtitle,
                        systemImage: systemImage,
                        isSelected: isSelected,
                        isHighlighted: state.highlightedID == id,
                        isDestructive: isDestructive,
                        isDisabled: isDisabled,
                        onHoverChanged: { hovering in
                            if hovering && !isDisabled {
                                state.highlightedID = id
                            } else if !hovering && state.highlightedID == id {
                                state.highlightedID = nil
                            }
                        },
                        onTap: {
                            guard !isDisabled else { return }
                            onSelect(action)
                        }
                    )
                }
            }
        }
        .padding(5)
    }
}

private struct FogDropdownRow: View {
    let title: String
    let subtitle: String?
    let systemImage: String?
    let isSelected: Bool
    let isHighlighted: Bool
    let isDestructive: Bool
    let isDisabled: Bool
    let onHoverChanged: (Bool) -> Void
    let onTap: () -> Void

    private var isInverted: Bool {
        isHighlighted && !isDestructive && !isDisabled
    }

    private var rowBackground: Color {
        if isDisabled { return .clear }
        if isHighlighted {
            return isDestructive ? Theme.statusError.opacity(0.14) : Theme.ink
        }
        if isSelected {
            return Theme.rowSelected
        }
        return .clear
    }

    private var titleColor: Color {
        if isDisabled { return Theme.tertiary }
        if isDestructive { return Theme.statusError }
        return isInverted ? Theme.onInk : Theme.ink
    }

    private var subtitleColor: Color {
        if isDisabled { return Theme.quaternary }
        return isInverted ? Theme.onInk.opacity(0.74) : Theme.secondary
    }

    private var iconColor: Color {
        if isDisabled { return Theme.tertiary }
        if isDestructive { return Theme.statusError }
        return isInverted ? Theme.onInk : Theme.secondary
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(iconColor)
                        .frame(width: 14, alignment: .center)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12.5, weight: isSelected || isHighlighted ? .medium : .regular))
                        .foregroundStyle(titleColor)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 10.5))
                            .foregroundStyle(subtitleColor)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(isInverted ? Theme.onInk : Theme.ink)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, subtitle == nil ? 6 : 5)
            .frame(minHeight: 28)
            .background(
                rowBackground,
                in: RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: Metrics.controlCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover(perform: onHoverChanged)
        .animation(Motion.hoverEasing, value: isHighlighted)
    }
}
