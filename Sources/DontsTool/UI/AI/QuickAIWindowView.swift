import AppKit
import DontsToolCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class QuickAIWindowState: ObservableObject {
    @Published var isSidebarVisible: Bool

    init(isSidebarVisible: Bool = true) {
        self.isSidebarVisible = isSidebarVisible
    }
}

struct QuickAIWindowView: View {
    @ObservedObject var session: QuickAISession
    @ObservedObject var history: QuickAIHistoryStore
    @ObservedObject var windowState: QuickAIWindowState
    let onOpenSettings: () -> Void
    let onNewWindow: () -> Void
    let onToggleSidebar: () -> Void
    let onCloseWindow: () -> Void

    @State private var copiedMessageID: UUID?

    private static let bottomAnchorID = "quick-ai-bottom-anchor"

    var body: some View {
        HStack(spacing: 0) {
            if windowState.isSidebarVisible {
                QuickAISidebarView(
                    history: history,
                    activeConversationID: session.conversationID,
                    onSelect: { record in
                        session.loadConversation(record)
                    },
                    onNewChat: {
                        session.startNewConversation()
                    },
                    onToggleSidebar: onToggleSidebar,
                    onDelete: { id in
                        history.delete(id: id)
                        if session.conversationID == id {
                            session.startNewConversation()
                        }
                    },
                    onRename: { id, newTitle in
                        history.rename(id: id, title: newTitle)
                        if session.conversationID == id {
                            session.renameTitle(newTitle)
                        }
                    }
                )
                .frame(width: Metrics.workspaceSidebarWidth)
                .transition(.move(edge: .leading).combined(with: .opacity))

                Theme.hairline.frame(width: 0.5)
                    .transition(.opacity)
            }

            VStack(spacing: 0) {
                headerBar
                Theme.hairline.frame(height: 0.5)
                conversationBody
                Theme.hairline.frame(height: 0.5)
                composerBar
            }
            .background(Theme.canvas)
        }
        .clipped()
        .animation(Motion.switchEasing, value: windowState.isSidebarVisible)
        .ignoresSafeArea(.container, edges: .top)
        .background(Theme.canvas)
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
    }

    // MARK: - Unified 40pt Traffic-Light-Aligned Header

    private var headerBar: some View {
        HStack(spacing: 8) {
            if !windowState.isSidebarVisible {
                Color.clear.frame(width: 68, height: 1)
                headerIconButton(
                    symbol: "sidebar.left",
                    help: "展开历史侧栏（⌘\\）",
                    isActive: false,
                    action: onToggleSidebar
                )
                headerIconButton(
                    symbol: "plus",
                    help: "开始新对话",
                    isActive: false
                ) {
                    session.startNewConversation()
                }
            }

            HStack(spacing: 8) {
                Text(session.title.isEmpty ? "AI 快问" : session.title)
                    .font(Theme.windowTitleFont)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if session.isConfigured {
                    HStack(spacing: 5) {
                        FogStatusDot(tone: .ready, size: 5.5)
                        Text(session.activeModelDisplay)
                            .font(Theme.monoCaptionFont)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .background(Theme.pillIdleFill, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 0.75))
                    .help(session.activeModelDisplay)
                } else {
                    Button(action: onOpenSettings) {
                        FogPillBadge("未配置模型", style: .statusWarning, compact: true, showsStatusDot: true)
                    }
                    .buttonStyle(FogPressStyle())
                    .help("打开「设置 → AI 与翻译」配置大模型")
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                headerIconButton(
                    symbol: session.isPinned ? "pin.fill" : "pin",
                    help: session.isPinned ? "取消窗口置顶" : "置顶窗口",
                    isActive: session.isPinned
                ) {
                    session.isPinned.toggle()
                }

                headerIconButton(
                    symbol: "square.and.pencil",
                    help: "新建独立 AI 窗口（⌘N）",
                    isActive: false,
                    action: onNewWindow
                )

                headerIconButton(
                    symbol: "gearshape",
                    help: "打开模型服务设置",
                    isActive: false,
                    action: onOpenSettings
                )
            }
        }
        .padding(.leading, windowState.isSidebarVisible ? 14 : 0)
        .padding(.trailing, 12)
        .frame(height: Metrics.toolTopBarHeight)
        .background(Theme.canvas)
    }

    private func headerIconButton(
        symbol: String,
        help: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12.5, weight: isActive ? .medium : .regular))
                .foregroundStyle(isActive ? Theme.onInk : Theme.secondary)
                .frame(width: 26, height: 26)
                .background(
                    isActive ? Theme.ink : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(FogPressStyle())
        .help(help)
    }

    // MARK: - Conversation Body

    @ViewBuilder
    private var conversationBody: some View {
        if !session.isConfigured && session.messages.isEmpty {
            unconfiguredPlaceholder
        } else if session.messages.isEmpty {
            emptyConversationView
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !session.isConfigured {
                            unconfiguredInlineBanner
                        }

                        if let systemPrompt = session.systemPrompt, !systemPrompt.isEmpty {
                            systemPromptBanner(systemPrompt)
                        }

                        ForEach(session.messages) { message in
                            if message.role == .user {
                                userMessageCard(message)
                            } else {
                                assistantMessageCard(
                                    message,
                                    isLastAssistant: message.id == lastAssistantMessageID
                                )
                            }
                        }

                        Color.clear
                            .frame(height: 1)
                            .id(Self.bottomAnchorID)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: session.messages.count) { _, _ in
                    scrollToBottom(proxy)
                }
                .onChange(of: session.messages.last?.content.count ?? 0) { _, _ in
                    if session.isStreaming {
                        scrollToBottom(proxy)
                    }
                }
            }
        }
    }

    private var lastAssistantMessageID: UUID? {
        session.messages.last(where: { $0.role == .assistant })?.id
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.14)) {
            proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
        }
    }

    private var unconfiguredPlaceholder: some View {
        VStack(spacing: 14) {
            Spacer()
            FogCardStack(cornerRadius: Metrics.paneCornerRadius, backLabels: [""], showsShadow: true) {
                VStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: Metrics.organicInsetRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Theme.OrganicSwatch.sage.gradientStart, Theme.OrganicSwatch.mist.gradientEnd],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: Metrics.organicInsetRadius, style: .continuous)
                                    .strokeBorder(Theme.cardBorder, lineWidth: 0.75)
                            )
                        Image(systemName: "sparkles")
                            .font(.system(size: 26, weight: .regular))
                            .foregroundStyle(Theme.OrganicSwatch.sage.symbolForeground)
                    }
                    .frame(height: 64)

                    Text("尚未配置模型服务")
                        .font(Theme.cardTitleFont)
                        .foregroundStyle(Theme.ink)

                    Text("请在「设置 → AI 与翻译」添加模型配置并填写 API 密钥。\n支持 OpenAI Responses、Gemini 原生与 OpenAI Chat Completions 三种接口格式，并可按功能或插件分别绑定模型。")
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)

                    Button("前往模型服务设置", action: onOpenSettings)
                        .buttonStyle(FogInkButtonStyle())
                        .padding(.top, 2)
                }
                .padding(20)
                .frame(maxWidth: 420)
            }
            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyConversationView: some View {
        VStack(spacing: 10) {
            Spacer()
            if let systemPrompt = session.systemPrompt, !systemPrompt.isEmpty {
                systemPromptBanner(systemPrompt)
                    .frame(maxWidth: 480)
            }
            FogOrganicSwatchCard(swatch: .sage, symbol: "sparkles", symbolSize: 22)
                .frame(width: 48, height: 48)
            Text("输入问题后按 ↵ 发送，⇧↵ 换行，⌘V 可直接粘贴截图")
                .font(Theme.bodyFont)
                .foregroundStyle(Theme.secondary)
            HStack(spacing: 6) {
                Text(session.activeModelDisplay)
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.tertiary)
                Text("·")
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.tertiary)
                Text("对话历史仅保存在本机")
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.tertiary)
            }
            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var unconfiguredInlineBanner: some View {
        HStack(spacing: 10) {
            FogStatusDot(tone: .warning, size: 6.5)
            Text("尚未完成模型服务配置，请先在「设置 → AI 与翻译」填写接口地址、模型和 API 密钥。")
                .font(Theme.rowSubtitleFont)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("前往设置", action: onOpenSettings)
                .buttonStyle(FogSecondaryButtonStyle(compact: true))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Theme.OrganicSwatch.oat.softFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Theme.cardBorder, lineWidth: 0.75)
        )
    }

    private func systemPromptBanner(_ prompt: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiary)
                .padding(.top, 2)
            Text("系统提示词：\(prompt)")
                .font(Theme.rowSubtitleFont)
                .foregroundStyle(Theme.secondary)
                .lineLimit(2)
                .help(prompt)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.fogDeep.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 0.75)
        )
    }

    private func userMessageCard(_ message: QuickAIMessage) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("你")
                    .font(Theme.groupCaptionFont)
                    .foregroundStyle(Theme.secondary)
                Spacer()
                copyButton(for: message, label: "复制")
            }
            if !message.images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(message.images) { image in
                            if let nsImage = NSImage(data: image.data) {
                                Image(nsImage: nsImage)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 112, height: 76)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.cardBorder, lineWidth: 0.75))
                                    .help(image.sizeSummary)
                            }
                        }
                    }
                }
            }
            if !message.content.isEmpty {
                Text(message.content)
                    .font(Theme.bodyFont)
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(3.5)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Theme.OrganicSwatch.mist.softFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.cardBorder, lineWidth: 1)
        )
    }

    private func assistantMessageCard(_ message: QuickAIMessage, isLastAssistant: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                FogStatusDot(tone: message.isStreaming ? .ready : .neutral, size: 5.5)
                Text("AI")
                    .font(Theme.groupCaptionFont)
                    .foregroundStyle(Theme.secondary)
                if message.isStreaming {
                    ProgressView()
                        .controlSize(.mini)
                    Text("生成中…")
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.tertiary)
                }
                Spacer()
                if !message.content.isEmpty && !message.isStreaming {
                    copyButton(for: message, label: "复制回答")
                }
                if isLastAssistant && session.canRegenerate {
                    Button {
                        session.regenerateLast()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10.5))
                            Text("重试")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(Theme.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.controlFill, in: Capsule())
                    }
                    .buttonStyle(FogPressStyle())
                    .help("重新生成这条回答")
                }
            }

            if !message.content.isEmpty {
                QuickAIMarkdownView(text: message.content)
            } else if message.isStreaming {
                Text("正在等待模型响应…")
                    .font(Theme.bodyFont)
                    .foregroundStyle(Theme.tertiary)
            }

            if let errorMessage = message.errorMessage, !errorMessage.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    FogStatusDot(tone: .warning, size: 6)
                        .padding(.top, 5)
                    Text(errorMessage)
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.statusWarning)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Theme.statusWarning.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .fogSurface(cornerRadius: 12, showsShadow: false)
    }

    private func copyButton(for message: QuickAIMessage, label: String) -> some View {
        let isCopied = copiedMessageID == message.id
        return Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(message.content, forType: .string)
            copiedMessageID = message.id
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.4))
                if copiedMessageID == message.id {
                    copiedMessageID = nil
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10.5))
                Text(isCopied ? "已复制" : label)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(isCopied ? Theme.statusReady : Theme.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(isCopied ? Theme.statusReady.opacity(0.12) : Theme.controlFill, in: Capsule())
        }
        .buttonStyle(FogPressStyle())
    }

    // MARK: - Composer Bar

    private var composerBar: some View {
        VStack(spacing: 8) {
            if !session.draftImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(session.draftImages) { image in
                            ZStack(alignment: .topTrailing) {
                                if let nsImage = NSImage(data: image.data) {
                                    Image(nsImage: nsImage)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 68, height: 48)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.cardBorder, lineWidth: 0.75))
                                }
                                Button {
                                    session.removeDraftImage(id: image.id)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 13))
                                        .foregroundStyle(Theme.ink, Theme.canvas)
                                }
                                .buttonStyle(.plain)
                                .offset(x: 5, y: -5)
                                .help("移除图片")
                            }
                            .padding(.top, 5)
                            .padding(.trailing, 5)
                        }
                    }
                }
            }

            HStack(alignment: .bottom, spacing: 8) {
                ZStack(alignment: .topLeading) {
                    if session.draftPrompt.isEmpty {
                        Text(session.messages.isEmpty ? "输入你的问题…（Enter 发送，Shift+Enter 换行）" : "继续追问…（Enter 发送，Shift+Enter 换行）")
                            .font(Theme.bodyFont)
                            .foregroundStyle(Theme.tertiary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }

                    QuickAIComposerView(
                        text: $session.draftPrompt,
                        placeholder: "输入你的问题…",
                        isDisabled: false,
                        onSubmit: {
                            guard !session.isStreaming else { return }
                            session.sendDraft()
                        },
                        onEscape: {
                            if session.isStreaming {
                                session.stopStreaming()
                            } else {
                                onCloseWindow()
                            }
                        },
                        onNewWindow: onNewWindow,
                        onPasteImage: { pasteboard in
                            guard let image = ClipboardImageReader.readImage(from: pasteboard) else { return false }
                            session.attachDraftImage(image)
                            return true
                        }
                    )
                    .frame(minHeight: 36, maxHeight: 110)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .fogSurface(cornerRadius: 12, showsShadow: false)

                FogDropdownMenu(
                    alignment: .trailing,
                    minWidth: 196,
                    accessibilityLabel: "添加图片",
                    items: {
                        [
                            .action(id: "paste-clipboard", title: "粘贴剪贴板截图 (⌘V)", systemImage: "doc.on.clipboard") {
                                if let image = ClipboardImageReader.readImage(from: .general) {
                                    session.attachDraftImage(image)
                                }
                            },
                            .action(id: "choose-file", title: "从文件选择图片…", systemImage: "photo.on.rectangle") {
                                chooseImageFileForComposer()
                            }
                        ]
                    }
                ) { isOpen in
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 13.5, weight: .regular))
                        .foregroundStyle(isOpen ? Theme.ink : Theme.secondary)
                        .frame(width: 34, height: 34)
                        .background(isOpen ? Theme.rowSelected : Theme.pillIdleFill, in: Circle())
                        .overlay(Circle().strokeBorder(isOpen ? Theme.ink.opacity(0.24) : Theme.cardBorder, lineWidth: 0.75))
                        .contentShape(Circle())
                }
                .fixedSize()
                .help("添加图片（粘贴剪贴板截图或从文件选择）")

                if session.isStreaming {
                    Button {
                        session.stopStreaming()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 10))
                            Text("停止生成")
                            FogKeyCap("esc")
                        }
                    }
                    .buttonStyle(FogSecondaryButtonStyle(compact: true))
                    .frame(height: 34)
                    .help("停止流式生成（Esc）")
                } else {
                    let canSend = !session.draftPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !session.draftImages.isEmpty
                    Button {
                        session.sendDraft()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.onInk)
                            .frame(width: 34, height: 34)
                            .background(
                                canSend ? Theme.ink : Theme.ink.opacity(0.32),
                                in: Circle()
                            )
                    }
                    .buttonStyle(FogPressStyle())
                    .disabled(!canSend)
                    .help("发送提问（↵）")
                }
            }

            HStack(spacing: 6) {
                Text("AI 快问")
                    .font(Theme.footerFont.weight(.medium))
                    .foregroundStyle(Theme.tertiary)
                Spacer()
                composerHint(key: "↵", label: "发送")
                Text("·").font(Theme.monoCaptionFont).foregroundStyle(Theme.tertiary)
                composerHint(key: "⌘V", label: "贴图")
                Text("·").font(Theme.monoCaptionFont).foregroundStyle(Theme.tertiary)
                composerHint(key: "⇧↵", label: "换行")
                Text("·").font(Theme.monoCaptionFont).foregroundStyle(Theme.tertiary)
                composerHint(key: "esc", label: session.isStreaming ? "停止" : "关闭")
                Text("·").font(Theme.monoCaptionFont).foregroundStyle(Theme.tertiary)
                composerHint(key: "⌘N", label: "新窗口")
                Text("·").font(Theme.monoCaptionFont).foregroundStyle(Theme.tertiary)
                Button(action: onToggleSidebar) {
                    composerHint(key: "⌘\\", label: "历史")
                }
                .buttonStyle(.plain)
                .keyboardShortcut("\\", modifiers: .command)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Theme.canvas)
    }

    private func chooseImageFileForComposer() {
        let panel = NSOpenPanel()
        panel.title = "选择图片添加到对话"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let attachment = ClipboardImageReader.readImage(fromFileURL: url) {
                session.attachDraftImage(attachment)
            }
        }
    }

    private func composerHint(key: String, label: String) -> some View {
        HStack(spacing: 4) {
            FogKeyCap(key)
            Text(label)
                .font(Theme.monoCaptionFont)
                .foregroundStyle(Theme.tertiary)
        }
    }
}
