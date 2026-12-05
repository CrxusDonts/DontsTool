import AppKit
import Combine
import DontsToolCore
import SwiftUI

/// 原生 OCR 识图窗口管理器：支持直接贴图、剪贴板读取、系统框选截屏与本地离线极速复制。
@MainActor
final class OCRWindowManager {
    static let usageCanonicalKey = "plugin.com.donts.ocr.home"

    private let serviceResolver: @MainActor (String?) -> any AIChatServicing
    private let localOCR: any LocalOCRServicing
    private let clipboard: any ClipboardProviding
    private let feedback: any FeedbackProviding
    private let usage: UsageStore?
    private let settings: SettingsStore
    private var activeController: OCRWindowController?

    var onOpenSettings: (() -> Void)?
    var onOpenQuickAI: ((QuickAIRequest) -> Void)?
    var noteOpener: (any LocalNoteOpening)?

    convenience init(
        aiService: any AIChatServicing,
        settings: SettingsStore,
        clipboard: any ClipboardProviding,
        feedback: any FeedbackProviding,
        usage: UsageStore? = nil,
        localOCR: any LocalOCRServicing = AppleVisionOCRService()
    ) {
        self.init(
            serviceResolver: { consumerID in
                if let consumerID, let remote = aiService as? RemoteAIChatService {
                    return remote.scoped(toConsumerID: consumerID)
                }
                return aiService
            },
            settings: settings,
            clipboard: clipboard,
            feedback: feedback,
            usage: usage,
            localOCR: localOCR
        )
    }

    init(
        serviceResolver: @escaping @MainActor (String?) -> any AIChatServicing,
        settings: SettingsStore,
        clipboard: any ClipboardProviding,
        feedback: any FeedbackProviding,
        usage: UsageStore? = nil,
        localOCR: any LocalOCRServicing = AppleVisionOCRService()
    ) {
        self.serviceResolver = serviceResolver
        self.settings = settings
        self.clipboard = clipboard
        self.feedback = feedback
        self.usage = usage
        self.localOCR = localOCR
    }

    func open(_ request: OCRRequest) {
        usage?.recordUse(of: Self.usageCanonicalKey)
        Task { @MainActor [weak self] in
            await self?.handle(request)
        }
    }

    func shutdown() {
        activeController?.session.cancel()
        activeController?.window?.delegate = nil
        activeController?.close()
        activeController = nil
    }

    // MARK: - Private

    private func handle(_ request: OCRRequest) async {
        let resolvedImage: AIImageAttachment?
        switch request.source {
        case .image(let attachment):
            resolvedImage = attachment
        case .clipboard:
            resolvedImage = ClipboardImageReader.readImage(from: .general)
            if resolvedImage == nil && request.immediateCopyOnly {
                feedback.show("剪贴板中没有图片，请先截屏或复制图片")
                return
            }
        case .capture:
            resolvedImage = await ClipboardImageReader.captureRegionInteractively()
            guard resolvedImage != nil else { return }
        case .file(let url):
            resolvedImage = ClipboardImageReader.readImage(fromFileURL: url)
            if resolvedImage == nil {
                feedback.show("无法读取图片文件：\(url.lastPathComponent)")
                return
            }
        case .empty:
            resolvedImage = nil
        }

        // 本地离线极速模式：直接识别写入剪贴板并弹 Toast，不打断当前工作窗口。
        if request.immediateCopyOnly, request.engine == .local, let image = resolvedImage {
            do {
                let text = try await localOCR.recognizeText(from: image.data)
                clipboard.writeString(text)
                feedback.show("已离线识别并复制（\(text.count) 字）")
            } catch {
                feedback.show(error.localizedDescription)
            }
            return
        }

        let controller = ensureController(consumerID: request.consumerID ?? AIConsumerID.ocrPlugin)
        controller.session.autoCopy = request.autoCopy
        controller.session.targetLanguage = settings.translationTarget
        controller.session.engine = request.engine
        controller.session.mode = request.mode

        if let image = resolvedImage {
            controller.session.applyImage(image, engine: request.engine, mode: request.mode, autoRecognize: true)
        } else if case .clipboard = request.source {
            feedback.show("剪贴板暂无图片，可在窗口中按 ⌘V 粘贴或点框选截屏")
        }

        if let window = controller.window {
            NSApp.activate(ignoringOtherApps: true)
            window.deminiaturize(nil)
            controller.showWindow(nil)
            window.makeKeyAndOrderFront(nil)
        }
    }

    private func ensureController(consumerID: String) -> OCRWindowController {
        if let existing = activeController, existing.window != nil {
            return existing
        }
        let session = OCRSession(
            engine: .ai,
            mode: .text,
            targetLanguage: settings.translationTarget,
            consumerID: consumerID,
            aiService: serviceResolver(consumerID),
            localOCR: localOCR,
            clipboard: clipboard
        )
        let controller = OCRWindowController(session: session, manager: self)
        controller.window?.center()
        activeController = controller
        return controller
    }

    fileprivate func pasteFromClipboard(into session: OCRSession) {
        guard let image = ClipboardImageReader.readImage(from: .general) else {
            feedback.show("剪贴板中未检测到图片")
            return
        }
        session.applyImage(image, autoRecognize: true)
    }

    fileprivate func captureRegion(into session: OCRSession) {
        let currentWindow = activeController?.window
        currentWindow?.orderOut(nil)
        Task { @MainActor [weak self, weak session, weak currentWindow] in
            let captured = await ClipboardImageReader.captureRegionInteractively()
            guard let self else { return }
            NSApp.activate(ignoringOtherApps: true)
            currentWindow?.makeKeyAndOrderFront(nil)
            if let captured, let session {
                session.applyImage(captured, autoRecognize: true)
            }
        }
    }

    fileprivate func loadDroppedFile(_ url: URL, into session: OCRSession) {
        guard let image = ClipboardImageReader.readImage(fromFileURL: url) else {
            feedback.show("不支持该文件格式，请拖入 PNG / JPEG / WebP 等图片")
            return
        }
        session.applyImage(image, autoRecognize: true)
    }

    fileprivate func openQuickAI(from session: OCRSession) {
        onOpenQuickAI?(session.buildQuickAIRequest())
    }

    fileprivate func openSettings() {
        onOpenSettings?()
    }

    fileprivate func saveToNote(from session: OCRSession, includeText: Bool, createNew: Bool) {
        guard let image = session.image else {
            feedback.show("当前没有可保存的截图")
            return
        }
        guard let noteOpener, settings.isProviderEnabled(ProviderID.notes.rawValue) else {
            feedback.show("便笺已停用，请先在设置中启用")
            return
        }
        let caption = includeText && session.hasOutput ? session.output : nil
        if createNew {
            noteOpener.createNote(withImageData: image.data, caption: caption)
        } else {
            do {
                let record = try noteOpener.quickCapture(imageData: image.data, caption: caption)
                feedback.show(caption == nil ? "已将截图记入「\(record.title)」" : "已将截图与识别结果记入「\(record.title)」")
            } catch {
                feedback.show(error.localizedDescription)
            }
        }
    }

    fileprivate func didClose(_ controller: OCRWindowController) {
        controller.session.cancel()
        if activeController === controller {
            activeController = nil
        }
    }
}

@MainActor
final class OCRWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let session: OCRSession
    private weak var manager: OCRWindowManager?
    private var pinObservation: AnyCancellable?

    init(session: OCRSession, manager: OCRWindowManager) {
        self.session = session
        self.manager = manager

        let window = EscDismissibleWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 580),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "OCR 识图"
        window.setContentSize(NSSize(width: 900, height: 580))
        window.contentMinSize = NSSize(width: 680, height: 440)
        window.backgroundColor = ToolTheme.shellNS
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed

        window.shouldAllowEscapeClose = { [weak session] in
            guard let session else { return true }
            if session.isRunning {
                session.cancel()
                return false
            }
            return true
        }

        super.init(window: window)
        window.delegate = self

        let rootView = OCRWindowView(
            session: session,
            onPasteFromClipboard: { [weak manager, weak session] in
                guard let session else { return }
                manager?.pasteFromClipboard(into: session)
            },
            onCaptureRegion: { [weak manager, weak session] in
                guard let session else { return }
                manager?.captureRegion(into: session)
            },
            onDropImageFile: { [weak manager, weak session] url in
                guard let session else { return }
                manager?.loadDroppedFile(url, into: session)
            },
            onOpenQuickAI: { [weak manager, weak session] in
                guard let session else { return }
                manager?.openQuickAI(from: session)
            },
            onOpenSettings: { [weak manager] in
                manager?.openSettings()
            },
            onSaveToNote: { [weak manager, weak session] includeText, createNew in
                guard let session else { return }
                manager?.saveToNote(from: session, includeText: includeText, createNew: createNew)
            }
        )
        let hosting = NSHostingView(rootView: rootView)
        hosting.sizingOptions = []
        window.contentView = hosting

        pinObservation = session.$isPinned.sink { [weak window] pinned in
            window?.level = pinned ? .floating : .normal
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc func paste(_ sender: Any?) {
        manager?.pasteFromClipboard(into: session)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(NSText.paste(_:)) {
            return true
        }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        manager?.didClose(self)
    }
}
