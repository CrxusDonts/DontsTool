import AppKit
import DontsToolCore
import SwiftUI
import UniformTypeIdentifiers

/// 双栏融合顶栏 OCR 识图工作台（严格对齐 Stitch ocr-stitch-2-studio.png 与便笺风格）。
struct OCRWindowView: View {
    @ObservedObject var session: OCRSession
    let onPasteFromClipboard: () -> Void
    let onCaptureRegion: () -> Void
    let onDropImageFile: (URL) -> Void
    let onOpenQuickAI: () -> Void
    let onOpenSettings: () -> Void
    var onSaveToNote: ((_ includeText: Bool, _ createNew: Bool) -> Void)? = nil

    @State private var actualSizeZoom = false
    @State private var showRawMarkdown = false
    @State private var copiedFeedback = false
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            unifiedHeaderBar
            ToolTheme.border.frame(height: 0.5)

            HSplitView {
                sourceImagePane
                resultPane
            }
            .padding(6)
            .background(ToolTheme.workspace)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            ToolTheme.border.frame(height: 0.5)
            statusBar
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(ToolTheme.workspace)
        .foregroundStyle(ToolTheme.ink)
        .tint(ToolTheme.accent)
        .onChange(of: session.engine) { _, _ in
            if session.image != nil {
                session.recognize()
            }
        }
        .onChange(of: session.mode) { _, _ in
            if session.engine == .ai, session.image != nil {
                session.recognize()
            }
        }
    }

    // MARK: - Unified 40pt Traffic-Light-Aligned Header

    private var unifiedHeaderBar: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 68, height: 1)

            HStack(spacing: 10) {
                Text("OCR 识图")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ToolTheme.ink)
                    .lineLimit(1)

                Picker("识别引擎", selection: $session.engine) {
                    ForEach(OCREngine.allCases) { engine in
                        Text(engine.displayName).tag(engine)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 146)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Picker("识别模式", selection: $session.mode) {
                ForEach(OCRMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 196)
            .disabled(session.engine == .local)
            .opacity(session.engine == .local ? 0.45 : 1)
            .help(session.engine == .local ? "本地离线模式仅提取纯文本；切换为「AI 视觉」可使用 Markdown 还原与翻译" : "切换识别输出模式")

            HStack(spacing: 6) {
                modelBadgePill

                Button {
                    session.isPinned.toggle()
                } label: {
                    Image(systemName: session.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 12.5))
                        .foregroundStyle(session.isPinned ? ToolTheme.accent : ToolTheme.secondary)
                        .frame(width: 26, height: 26)
                        .background(session.isPinned ? Theme.accentFill : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(session.isPinned ? "取消置顶" : "置顶窗口")

                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12.5))
                        .foregroundStyle(ToolTheme.secondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("模型服务设置（可为 OCR 单独绑定视觉模型）")
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.trailing, 12)
        .frame(height: 40)
        .background(ToolTheme.shell)
    }

    @ViewBuilder
    private var modelBadgePill: some View {
        if session.engine == .local {
            HStack(spacing: 5) {
                Circle()
                    .fill(Theme.success)
                    .frame(width: 5.5, height: 5.5)
                Text("Apple Vision")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ToolTheme.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(Theme.controlFill, in: Capsule())
            .overlay(Capsule().strokeBorder(ToolTheme.border, lineWidth: 0.5))
        } else if session.isAIConfigured {
            Button(action: onOpenSettings) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(ToolTheme.accent)
                        .frame(width: 5.5, height: 5.5)
                    Text(session.activeModelDisplay)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(ToolTheme.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.horizontal, 8)
                .frame(height: 24)
                .frame(maxWidth: 180)
                .background(Theme.controlFill, in: Capsule())
                .overlay(Capsule().strokeBorder(ToolTheme.border, lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .help("当前视觉模型：\(session.activeModelDisplay)（点击修改模型绑定）")
        } else {
            Button(action: onOpenSettings) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(Theme.warning)
                        .frame(width: 5.5, height: 5.5)
                    Text("未配置模型")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.warning)
                }
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(Theme.warning.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
            .help("前往「设置 → 模型服务」配置视觉模型")
        }
    }

    // MARK: - Left Card: 原图输入

    private var sourceImagePane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("原图输入")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(ToolTheme.ink)
                if let image = session.image {
                    Text(image.sizeSummary)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                ToolQuietButton(title: "⌘V 粘贴", systemImage: "doc.on.clipboard", action: onPasteFromClipboard)
                    .keyboardShortcut("v", modifiers: .command)
                ToolQuietButton(title: "框选截屏", systemImage: "crop", action: onCaptureRegion)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(ToolTheme.toolbar)

            ToolTheme.border.frame(height: 0.5)

            ZStack(alignment: .bottomTrailing) {
                if let image = session.image, let nsImage = NSImage(data: image.data) {
                    VStack(spacing: 0) {
                        if actualSizeZoom {
                            ScrollView([.horizontal, .vertical]) {
                                Image(nsImage: nsImage)
                                    .padding(14)
                            }
                        } else {
                            Image(nsImage: nsImage)
                                .resizable()
                                .scaledToFit()
                                .padding(14)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }

                        Text("支持 ⌘V 直接粘贴新截图或拖入图片")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.tertiary)
                            .padding(.bottom, 10)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    HStack(spacing: 2) {
                        zoomChip("适应", active: !actualSizeZoom) { actualSizeZoom = false }
                        zoomChip("100%", active: actualSizeZoom) { actualSizeZoom = true }
                    }
                    .padding(3)
                    .background(ToolTheme.shell.opacity(0.92), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ToolTheme.border, lineWidth: 0.5))
                    .padding(.trailing, 14)
                    .padding(.bottom, 30)
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "photo.badge.plus")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(Theme.tertiary)
                        Text("粘贴截图（⌘V）、框选截屏或拖入图片")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(ToolTheme.ink)
                        Text("支持 PNG / JPEG / WebP / HEIC，贴图即刻开始识别")
                            .font(.system(size: 11.5))
                            .foregroundStyle(ToolTheme.secondary)
                        HStack(spacing: 8) {
                            Button("粘贴剪贴板截图", action: onPasteFromClipboard)
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            Button("框选截屏", action: onCaptureRegion)
                                .controlSize(.small)
                        }
                        .padding(.top, 4)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(ToolTheme.workspace.opacity(0.45))
        }
        .frame(minWidth: 280, idealWidth: 390, maxWidth: .infinity, maxHeight: .infinity)
        .background(ToolTheme.editor)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isDropTargeted ? ToolTheme.accent : ToolTheme.border, lineWidth: isDropTargeted ? 1.5 : 0.5)
        )
        .padding(4)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private func zoomChip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? ToolTheme.ink : ToolTheme.secondary)
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(active ? Theme.selection : Color.clear, in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Right Card: 识别结果

    private var resultPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("识别结果")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(ToolTheme.ink)
                    .fixedSize()

                if session.isRunning {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text("识别中…")
                            .font(.system(size: 11))
                            .foregroundStyle(ToolTheme.secondary)
                    }
                    .fixedSize()
                } else if session.didAutoCopy, let duration = session.lastDurationSeconds {
                    HStack(spacing: 3.5) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                        Text(String(format: "已复制 · %.1fs", duration))
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(ToolTheme.accent)
                    .padding(.horizontal, 7)
                    .frame(height: 20)
                    .background(Theme.accentFill, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.accentBorder, lineWidth: 0.5))
                    .fixedSize()
                } else if let duration = session.lastDurationSeconds, session.hasOutput {
                    Text(String(format: "%.1fs", duration))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Theme.tertiary)
                        .fixedSize()
                }

                Spacer(minLength: 4)

                if session.mode == .markdown && session.engine == .ai && session.hasOutput {
                    ToolQuietButton(title: showRawMarkdown ? "渲染" : "源码", active: showRawMarkdown) {
                        showRawMarkdown.toggle()
                    }
                    .fixedSize()
                }

                if session.isRunning {
                    ToolQuietButton(title: "停止", systemImage: "stop.fill") {
                        session.cancel()
                    }
                    .fixedSize()
                } else {
                    Button {
                        session.recognize()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(session.image == nil ? Theme.tertiary : ToolTheme.secondary)
                            .frame(width: 24, height: 22)
                            .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ToolTheme.border, lineWidth: 0.5))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(session.image == nil)
                    .keyboardShortcut("r", modifiers: .command)
                    .help("重新识别 (⌘R)")
                    .fixedSize()
                }

                if let onSaveToNote {
                    Menu {
                        Button("追加截图到今日速记") { onSaveToNote(false, false) }
                        if session.hasOutput {
                            Button("追加截图与识别结果到今日速记") { onSaveToNote(true, false) }
                        }
                        Divider()
                        Button("截图存为新便笺") { onSaveToNote(false, true) }
                        if session.hasOutput {
                            Button("截图与识别结果存为新便笺") { onSaveToNote(true, true) }
                        }
                    } label: {
                        Image(systemName: "note.text.badge.plus")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(session.image == nil ? Theme.tertiary : ToolTheme.secondary)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .tint(ToolTheme.secondary)
                    .frame(width: 24, height: 22)
                    .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ToolTheme.border, lineWidth: 0.5))
                    .disabled(session.image == nil)
                    .help("保存截图或识别结果到便笺")
                    .fixedSize()
                }

                ToolQuietButton(
                    title: "问 AI",
                    systemImage: "sparkles",
                    disabled: session.image == nil
                ) {
                    onOpenQuickAI()
                }
                .help("带图发送到 AI 快问窗口继续追问")
                .fixedSize()

                ToolQuietButton(
                    title: copiedFeedback ? "已复制" : "复制",
                    systemImage: copiedFeedback ? "checkmark" : "doc.on.doc",
                    active: session.hasOutput,
                    disabled: !session.hasOutput
                ) {
                    session.copyOutput()
                    copiedFeedback = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.2))
                        copiedFeedback = false
                    }
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .help("复制识别结果 (⇧⌘C)")
                .fixedSize()
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(ToolTheme.toolbar)

            ToolTheme.border.frame(height: 0.5)

            Group {
                if let error = session.errorMessage {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Theme.warning)
                            Text(error)
                                .font(.system(size: 12.5))
                                .foregroundStyle(ToolTheme.ink)
                                .textSelection(.enabled)
                        }
                        HStack(spacing: 8) {
                            if session.image != nil {
                                Button("重试") { session.recognize() }.controlSize(.small)
                            }
                            if session.engine == .ai {
                                Button("切到本地离线识字") {
                                    session.engine = .local
                                }
                                .controlSize(.small)
                                Button("模型服务设置", action: onOpenSettings)
                                    .controlSize(.small)
                            }
                        }
                        Spacer()
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else if session.hasOutput {
                    ScrollView(.vertical) {
                        Group {
                            if session.mode == .markdown && session.engine == .ai && !showRawMarkdown {
                                QuickAIMarkdownView(text: session.output)
                            } else {
                                Text(session.output)
                                    .font(.system(size: 13.5, design: session.mode == .markdown ? .monospaced : .default))
                                    .foregroundStyle(ToolTheme.ink)
                                    .lineSpacing(4)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(16)
                    }
                } else if session.isRunning {
                    VStack(spacing: 10) {
                        ProgressView().controlSize(.regular)
                        Text(session.engine == .ai ? "正在调用视觉模型识别图片…" : "正在使用 Apple Vision 离线识别…")
                            .font(.system(size: 12.5))
                            .foregroundStyle(ToolTheme.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "text.viewfinder")
                            .font(.system(size: 24, weight: .light))
                            .foregroundStyle(Theme.tertiary)
                        Text("粘贴或截屏后将在此实时展示识别结果")
                            .font(.system(size: 12.5))
                            .foregroundStyle(ToolTheme.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 360, idealWidth: 490, maxWidth: .infinity, maxHeight: .infinity)
        .background(ToolTheme.editor)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ToolTheme.border, lineWidth: 0.5))
        .padding(4)
    }

    // MARK: - Bottom Status Bar

    private var statusBar: some View {
        HStack(spacing: 10) {
            Text(session.didAutoCopy
                 ? "已自动复制到剪贴板 · ⌘V 粘贴新图即可连续识别"
                 : "⌘V 粘贴新图即可连续识别 · 支持表格 / 公式 / 代码还原")
                .foregroundStyle(ToolTheme.secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 8)

            Toggle("识别后自动复制", isOn: $session.autoCopy)
                .toggleStyle(.checkbox)

            Text("\(session.output.count) 字符")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.tertiary)

            Text("Esc 关闭")
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.tertiary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(ToolTheme.border, lineWidth: 0.5))
        }
        .font(.system(size: 11))
        .padding(.horizontal, 14)
        .frame(height: 26)
        .background(ToolTheme.shell)
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else if let direct = item as? URL {
                url = direct
            } else {
                url = nil
            }
            guard let url else { return }
            Task { @MainActor in
                onDropImageFile(url)
            }
        }
        return true
    }
}
