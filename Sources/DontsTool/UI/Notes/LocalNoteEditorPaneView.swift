import AppKit
import DontsToolCore
import SwiftUI
@preconcurrency import WebKit

/// 便笺右侧编辑面板：包含标题栏、编辑器画布、废纸篓预览、错误重试条与底栏。
struct LocalNoteEditorPaneView: View {
    @ObservedObject var state: LocalNoteWindowState
    @ObservedObject var session: LocalNoteSession
    @ObservedObject var store: LocalNoteStore
    let onCreateInWorkspace: () -> Void
    let onNewWindow: () -> Void
    let onToggleSidebar: () -> Void
    let onExport: () -> Void
    let onTrash: (UUID) -> Void
    let onRestore: (UUID) -> Void
    let onDeletePermanently: (UUID) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var titleDraft = ""
    @FocusState private var titleFocused: Bool

    private var previewedTrashedNote: LocalNoteRecord? {
        guard state.showingTrash, let id = state.previewingTrashedID else { return nil }
        return store.trashedNotes.first { $0.id == id }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Theme.hairline.frame(height: 0.5)

            if let trashed = previewedTrashedNote {
                trashedPreviewView(trashed)
            } else {
                ZStack {
                    LocalNoteEditorView(bridge: session.bridge, appearance: colorScheme == .dark ? "dark" : "light")
                        .id(session.record.id)
                    if session.isTrashed {
                        VStack(spacing: 12) {
                            FogOrganicSwatchCard(swatch: .blush, symbol: "trash", symbolSize: 22)
                                .frame(width: 52, height: 52)
                            Text("便笺已移入最近删除")
                                .font(Theme.cardTitleFont)
                                .foregroundStyle(Theme.ink)
                            Text("正文和图片仍保存在本机，可以恢复。")
                                .font(Theme.rowSubtitleFont)
                                .foregroundStyle(Theme.secondary)
                            Button("恢复便笺") { session.restore() }
                                .buttonStyle(FogInkButtonStyle())
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.canvas)
                    }
                    LocalNoteEditorStateView(bridge: session.bridge, isTrashed: session.isTrashed)
                }

                if let error = session.errorMessage {
                    HStack(spacing: 8) {
                        FogStatusDot(tone: .warning, size: 6.5)
                        Text(error).font(Theme.rowSubtitleFont).textSelection(.enabled)
                        Spacer()
                        Button("重试") { Task { await session.retry() } }
                            .buttonStyle(FogSecondaryButtonStyle(compact: true))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Theme.OrganicSwatch.oat.softFill)
                }
            }

            Theme.hairline.frame(height: 0.5)
            footerBar
        }
        .background(Theme.canvas)
        .onAppear { titleDraft = session.record.title }
        .onChange(of: session.record.id) { _, _ in
            titleFocused = false
            titleDraft = session.record.title
        }
        .onChange(of: session.record.title) { _, newTitle in
            if !titleFocused {
                titleDraft = newTitle
            }
        }
        .onChange(of: titleFocused) { _, focused in
            if !focused {
                commitTitle()
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            if !state.isSidebarVisible {
                Color.clear.frame(width: 68, height: 1)
                Button(action: onToggleSidebar) {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13))
                        .foregroundStyle(ToolTheme.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("展开列表 ⌘\\")
                .accessibilityLabel("展开列表")
            }

            if let trashed = previewedTrashedNote {
                Text(trashed.title)
                    .font(Theme.windowTitleFont)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
            } else {
                TextField("未命名便笺", text: $titleDraft)
                    .textFieldStyle(.plain)
                    .font(Theme.windowTitleFont)
                    .foregroundStyle(Theme.ink)
                    .focused($titleFocused)
                    .disabled(session.isTrashed)
                    .onSubmit {
                        commitTitle()
                        titleFocused = false
                    }
                    .accessibilityLabel("便笺标题")
                Spacer(minLength: 8)
            }

            if !state.isSidebarVisible {
                Button(action: onCreateInWorkspace) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("新建便笺")
            }

            Button { state.isWindowFloating.toggle() } label: {
                Image(systemName: state.isWindowFloating ? "pin.fill" : "pin")
                    .font(.system(size: 12, weight: state.isWindowFloating ? .medium : .regular))
                    .foregroundStyle(state.isWindowFloating ? Theme.onInk : Theme.secondary)
                    .frame(width: 24, height: 24)
                    .background(state.isWindowFloating ? Theme.ink : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(FogPressStyle())
            .help(state.isWindowFloating ? "取消窗口悬浮置顶" : "窗口悬浮置顶（保持在其他窗口前面）")
            .accessibilityLabel(state.isWindowFloating ? "取消窗口悬浮置顶" : "窗口悬浮置顶")

            FogDropdownMenu(
                alignment: .trailing,
                minWidth: 196,
                accessibilityLabel: "更多操作",
                items: {
                    [
                        .action(
                            id: "pin",
                            title: session.record.isPinned ? "取消列表置顶" : "列表置顶",
                            systemImage: session.record.isPinned ? "pin.slash" : "pin",
                            isDisabled: session.isTrashed
                        ) {
                            session.togglePin()
                        },
                        .action(
                            id: "new-window",
                            title: "在新窗口新建便笺 ⌘N",
                            systemImage: "macwindow.badge.plus",
                            action: onNewWindow
                        ),
                        .divider(id: "sep-1"),
                        .action(
                            id: "export",
                            title: "导出 Markdown 与图片…",
                            systemImage: "square.and.arrow.up",
                            isDisabled: session.isTrashed,
                            action: onExport
                        ),
                        .divider(id: "sep-2"),
                        .action(
                            id: "trash",
                            title: "移入最近删除",
                            systemImage: "trash",
                            isDestructive: true,
                            isDisabled: session.isTrashed
                        ) {
                            onTrash(session.record.id)
                        }
                    ]
                }
            ) { isOpen in
                Image(systemName: "ellipsis")
                    .font(.system(size: 13))
                    .foregroundStyle(isOpen ? Theme.ink : Theme.secondary)
                    .frame(width: 24, height: 24)
                    .background(
                        isOpen ? Theme.rowSelected : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .contentShape(Rectangle())
            }
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .frame(height: Metrics.toolTopBarHeight)
        .background(Theme.canvas)
    }

    private func trashedPreviewView(_ trashed: LocalNoteRecord) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                FogStatusDot(tone: .warning, size: 6)
                Text("位于最近删除，可恢复到便笺列表或彻底删除。")
                    .font(Theme.rowSubtitleFont)
                    .foregroundStyle(Theme.secondary)
                Spacer()
                Button("彻底删除", role: .destructive) { onDeletePermanently(trashed.id) }
                    .buttonStyle(FogSecondaryButtonStyle(compact: true))
                Button("恢复便笺") { onRestore(trashed.id) }
                    .buttonStyle(FogInkButtonStyle(compact: true))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Theme.canvas)

            Theme.hairline.frame(height: 0.5)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(trashed.title)
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(Theme.ink)
                    Text(trashed.content.plainText.isEmpty ? "空白便笺" : trashed.content.plainText)
                        .font(Theme.bodyFont)
                        .foregroundStyle(Theme.text)
                        .lineSpacing(5)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(24)
                .frame(maxWidth: 768, alignment: .leading)
                .fogSurface(cornerRadius: Metrics.paneCornerRadius, showsShadow: false)
                .padding(16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas)
        }
    }

    private var footerBar: some View {
        HStack(spacing: 6) {
            Text("本地便笺")
                .font(Theme.footerFont.weight(.medium))
                .foregroundStyle(Theme.tertiary)
            Text("·")
                .font(Theme.footerFont)
                .foregroundStyle(Theme.tertiary)
            if let trashed = previewedTrashedNote {
                Text("最近删除预览")
                Spacer()
                Text("\(trashed.content.plainText.count) 字符")
                    .monospacedDigit()
            } else {
                FogStatusDot(tone: session.errorMessage == nil ? .ready : .warning, size: 5.5)
                Text(session.status)
                Spacer()
                Text("\(session.draft.plainText.count) 字符")
                    .monospacedDigit()
            }
            Text("·").foregroundStyle(Theme.tertiary)
            Button(action: onToggleSidebar) {
                HStack(spacing: 4) {
                    FogKeyCap("⌘\\")
                    Text(state.isSidebarVisible ? "悬浮模式" : "展开列表")
                }
            }
            .buttonStyle(.plain)
            .keyboardShortcut("\\", modifiers: .command)
        }
        .font(Theme.monoCaptionFont)
        .foregroundStyle(Theme.secondary)
        .padding(.horizontal, 14)
        .frame(height: 26)
        .background(Theme.canvas)
    }

    private func commitTitle() {
        let trimmed = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if session.record.titleIsAutomatic && trimmed == session.record.title { return }
        session.rename(titleDraft)
        if !titleFocused {
            titleDraft = session.record.title
        }
    }
}

/// 编辑器加载状态遮罩：展示加载进度与失败重载入口。
private struct LocalNoteEditorStateView: View {
    @ObservedObject var bridge: LocalNoteEditorBridge
    let isTrashed: Bool

    var body: some View {
        if !isTrashed {
            switch bridge.state {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.canvas)
            case .failed(let message):
                VStack(spacing: 12) {
                    Text(message).font(Theme.bodyFont).foregroundStyle(Theme.secondary)
                    Button("重新加载编辑器") { bridge.reload() }
                        .buttonStyle(FogSecondaryButtonStyle())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.canvas)
            case .ready:
                EmptyView()
            }
        }
    }
}

/// 包装 WKWebView 的 SwiftUI 视图并同步外观主题。
private struct LocalNoteEditorView: NSViewRepresentable {
    let bridge: LocalNoteEditorBridge
    let appearance: String
    func makeNSView(context: Context) -> WKWebView { bridge.webView }
    func updateNSView(_ view: WKWebView, context: Context) { bridge.setAppearance(appearance) }
}
