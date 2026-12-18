import AppKit
import Combine
import DontsToolCore
import SwiftUI

@MainActor
protocol NativeQuickAICreating: AnyObject {
    func createQuickAIWindow()
}

@MainActor
final class QuickAIWindowManager {
    static let usageCanonicalKey = "plugin.com.donts.quick-ai.home"

    let historyStore: QuickAIHistoryStore
    private let serviceResolver: @MainActor (String?) -> any AIChatServicing
    private let usage: UsageStore?
    private var controllers: [UUID: QuickAIWindowController] = [:]
    private var cascadePoint = NSPoint.zero

    var onOpenSettings: (() -> Void)?

    var openWindowCount: Int { controllers.count }
    var openSessions: [QuickAISession] { controllers.values.map(\.session) }

    convenience init(
        aiService: any AIChatServicing,
        usage: UsageStore? = nil,
        historyStore: QuickAIHistoryStore? = nil
    ) {
        self.init(
            serviceResolver: { consumerID in
                if let consumerID, let remote = aiService as? RemoteAIChatService {
                    return remote.scoped(toConsumerID: consumerID)
                }
                return aiService
            },
            usage: usage,
            historyStore: historyStore
        )
    }

    init(
        serviceResolver: @escaping @MainActor (String?) -> any AIChatServicing,
        usage: UsageStore? = nil,
        historyStore: QuickAIHistoryStore? = nil
    ) {
        self.serviceResolver = serviceResolver
        self.usage = usage
        self.historyStore = historyStore ?? QuickAIHistoryStore(storageURL: nil)
    }

    @discardableResult
    func open(_ request: QuickAIRequest) -> QuickAISession {
        let initialTitle = request.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = (initialTitle?.isEmpty == false) ? initialTitle! : "AI 快问"
        let resolvedService = serviceResolver(request.consumerID)
        let session = QuickAISession(
            title: resolvedTitle,
            systemPrompt: request.systemPrompt,
            consumerID: request.consumerID,
            service: resolvedService
        )
        session.onSnapshotChange = { [weak historyStore] record in
            historyStore?.save(record)
        }
        let controller = QuickAIWindowController(session: session, history: historyStore, manager: self)

        if cascadePoint == .zero {
            controller.window?.center()
        } else {
            _ = controller.window?.cascadeTopLeft(from: cascadePoint)
        }
        if let frame = controller.window?.frame {
            cascadePoint = NSPoint(x: frame.minX + 24, y: frame.maxY - 24)
        }

        controllers[session.id] = controller
        session.applyInitialRequest(request)

        if let window = controller.window {
            NSApp.activate(ignoringOtherApps: true)
            window.deminiaturize(nil)
            controller.showWindow(nil)
            window.makeKeyAndOrderFront(nil)
        }

        usage?.recordUse(of: Self.usageCanonicalKey)
        return session
    }

    @discardableResult
    func newWindow(consumerID: String? = nil) -> QuickAISession {
        open(QuickAIRequest(prompt: "", autoSend: false, consumerID: consumerID))
    }

    func window(for sessionID: UUID) -> NSWindow? {
        controllers[sessionID]?.window
    }

    func closeWindow(_ sessionID: UUID) {
        controllers[sessionID]?.close()
    }

    func openSettings() {
        onOpenSettings?()
    }

    func didClose(_ sessionID: UUID) {
        if let removed = controllers.removeValue(forKey: sessionID) {
            removed.session.stopStreaming()
        }
        if controllers.isEmpty {
            cascadePoint = .zero
        }
    }

    func shutdown() {
        let current = Array(controllers.values)
        controllers.removeAll()
        cascadePoint = .zero
        for controller in current {
            controller.session.stopStreaming()
            controller.window?.delegate = nil
            controller.close()
        }
    }
}

@MainActor
final class QuickAIWindowController: NSWindowController, NSWindowDelegate, NativeQuickAICreating {
    let session: QuickAISession
    let windowState: QuickAIWindowState
    private weak var manager: QuickAIWindowManager?
    private var titleObservation: AnyCancellable?
    private var pinObservation: AnyCancellable?

    private static let expandedMinSize = NSSize(width: 660, height: 420)
    private static let collapsedMinSize = NSSize(width: 480, height: 400)
    private static let sidebarWidth: CGFloat = Metrics.workspaceSidebarWidth

    init(session: QuickAISession, history: QuickAIHistoryStore, manager: QuickAIWindowManager) {
        self.session = session
        self.windowState = QuickAIWindowState(isSidebarVisible: true)
        self.manager = manager

        let window = EscDismissibleWindow(
            contentRect: NSRect(x: 0, y: 0, width: 880, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.setContentSize(NSSize(width: 880, height: 600))
        window.contentMinSize = Self.expandedMinSize
        window.backgroundColor = ToolTheme.shellNS
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed

        window.shouldAllowEscapeClose = { [weak session] in
            guard let session else { return true }
            if session.isStreaming {
                session.stopStreaming()
                return false
            }
            return true
        }

        super.init(window: window)
        window.delegate = self

        let consumerID = session.consumerID
        let rootView = QuickAIWindowView(
            session: session,
            history: history,
            windowState: windowState,
            onOpenSettings: { [weak manager] in manager?.openSettings() },
            onNewWindow: { [weak manager] in _ = manager?.newWindow(consumerID: consumerID) },
            onToggleSidebar: { [weak self] in self?.toggleSidebar() },
            onCloseWindow: { [weak window] in window?.performClose(nil) }
        )
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = []
        window.contentView = hostingView

        titleObservation = session.$title.sink { [weak window] title in
            window?.title = title.isEmpty ? "AI 快问" : title
        }
        pinObservation = session.$isPinned.sink { [weak window] pinned in
            window?.level = pinned ? .floating : .normal
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func toggleSidebar() {
        let nextVisible = !windowState.isSidebarVisible
        windowState.isSidebarVisible = nextVisible
        guard let window else { return }
        window.contentMinSize = nextVisible ? Self.expandedMinSize : Self.collapsedMinSize
        var frame = window.frame
        if nextVisible {
            let targetWidth = max(760, frame.width + Self.sidebarWidth)
            let maxAvailable = window.screen?.visibleFrame.width ?? targetWidth
            frame.size.width = min(targetWidth, maxAvailable)
            if let visible = window.screen?.visibleFrame, frame.maxX > visible.maxX {
                frame.origin.x = max(visible.minX, visible.maxX - frame.width)
            }
        } else if frame.width >= 660 {
            frame.size.width = max(500, frame.width - Self.sidebarWidth)
        }
        window.setFrame(frame, display: true, animate: !Motion.reduceMotion)
    }

    func createQuickAIWindow() {
        _ = manager?.newWindow(consumerID: session.consumerID)
    }

    func windowWillClose(_ notification: Notification) {
        session.stopStreaming()
        manager?.didClose(session.id)
    }
}
