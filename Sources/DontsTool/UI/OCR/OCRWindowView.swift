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
            .background(Theme.canvas)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Theme.hairline.frame(height: 0.5)
            statusBar
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(Theme.canvas)
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .animation(Motion.switchEasing, value: session.engine)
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

            Theme.hairline.frame(width: 0.5, height: 16)

            Text("OCR 识图")
                .font(Theme.windowTitleFont)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)

            FogSegmentedControl(
                options: OCREngine.allCases,
                selection: $session.engine
            ) { engine, _ in
                Text(engine.displayName)
            }

            if session.engine == .ai {
                FogSegmentedControl(
                    options: OCRMode.allCases,
                    selection: $session.mode
                ) { mode, _ in
                    Text(mode.displayName)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .help("切换识别输出模式")
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                modelBadgePill

                Button {
                    session.isPinned.toggle()
                } label: {
                    Image(systemName: session.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 12, weight: session.isPinned ? .medium : .regular))
                        .foregroundStyle(session.isPinned ? Theme.onInk : Theme.secondary)
                        .frame(width: 26, height: 26)
                        .background(session.isPinned ? Theme.ink : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(FogPressStyle())
                .help(session.isPinned ? "取消置顶" : "置顶窗口")
                .accessibilityLabel(session.isPinned ? "取消置顶" : "置顶窗口")

                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(FogPressStyle())
                .help("模型服务设置（可为 OCR 单独绑定视觉模型）")
                .accessibilityLabel("模型服务设置")
            }
        }
        .padding(.trailing, 12)
        .frame(height: Metrics.toolTopBarHeight)
        .background(Theme.canvas)
    }

    @ViewBuilder
    private var modelBadgePill: some View {
        if session.engine == .local {
            HStack(spacing: 5) {
                FogStatusDot(tone: .ready, size: 5.5)
                Text("Apple Vision")
                    .font(Theme.monoCaptionFont)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(Theme.pillIdleFill, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 0.75))
        } else if session.isAIConfigured {
            Button(action: onOpenSettings) {
                HStack(spacing: 5) {
                    FogStatusDot(tone: .ready, size: 5.5)
                    Text(session.activeModelDisplay)
                        .font(Theme.monoCaptionFont)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.horizontal, 9)
                .frame(height: 24)
                .frame(maxWidth: 180)
                .background(Theme.pillIdleFill, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 0.75))
            }
            .buttonStyle(FogPressStyle())
            .help("当前视觉模型：\(session.activeModelDisplay)（点击修改模型绑定）")
        } else {
            Button(action: onOpenSettings) {
                FogPillBadge("未配置模型", style: .statusWarning, compact: true, showsStatusDot: true)
            }
            .buttonStyle(FogPressStyle())
            .help("前往「设置 → AI 与翻译」配置视觉模型")
        }
    }

    // MARK: - Left Card: 原图输入

    private var sourceImagePane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("原图输入")
                    .font(Theme.pillLabelFont)
                    .foregroundStyle(Theme.ink)
                if let image = session.image {
                    Text(image.sizeSummary)
                        .font(Theme.monoCaptionFont)
                        .monospacedDigit()
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button(action: onPasteFromClipboard) {
                    HStack(spacing: 4) {
                        FogKeyCap("⌘V")
                        Text("粘贴")
                            .font(Theme.capsuleFont)
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(Theme.pillIdleFill.opacity(0.75), in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 0.75))
                }
                .buttonStyle(FogPressStyle())
                .keyboardShortcut("v", modifiers: .command)

                ToolQuietButton(title: "框选截屏", systemImage: "crop", action: onCaptureRegion)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(Theme.cardFrost)

            Theme.hairline.frame(height: 0.5)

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
                            .font(Theme.monoCaptionFont)
                            .foregroundStyle(Theme.tertiary)
                            .padding(.bottom, 10)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    HStack(spacing: 2) {
                        zoomChip("适应", active: !actualSizeZoom) { actualSizeZoom = false }
                        Text("/").font(Theme.monoCaptionFont).foregroundStyle(Theme.tertiary)
                        zoomChip("100%", active: actualSizeZoom) { actualSizeZoom = true }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Theme.cardElevated, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 0.75))
                    .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 3)
                    .padding(.trailing, 14)
                    .padding(.bottom, 30)
                } else {
                    VStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: Metrics.organicInsetRadius, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [Theme.OrganicSwatch.mist.gradientStart, Theme.OrganicSwatch.sage.gradientEnd],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: Metrics.organicInsetRadius, style: .continuous)
                                        .strokeBorder(Theme.cardBorder, lineWidth: 0.75)
                                )
                            Image(systemName: "photo.badge.plus")
                                .font(.system(size: 24, weight: .regular))
                                .foregroundStyle(Theme.OrganicSwatch.mist.symbolForeground)
                        }
                        .frame(width: 72, height: 58)

                        Text("粘贴截图（⌘V）、框选截屏或拖入图片")
                            .font(Theme.rowTitleFont)
                            .foregroundStyle(Theme.ink)
                        Text("支持 PNG / JPEG / WebP / HEIC，贴图即刻开始识别")
                            .font(Theme.rowSubtitleFont)
                            .foregroundStyle(Theme.secondary)
                        HStack(spacing: 8) {
                            Button(action: onPasteFromClipboard) {
                                HStack(spacing: 5) {
                                    Text("粘贴剪贴板截图")
                                    FogKeyCap("⌘V", inverted: true)
                                }
                            }
                            .buttonStyle(FogInkButtonStyle(compact: true))

                            Button("框选截屏", action: onCaptureRegion)
                                .buttonStyle(FogSecondaryButtonStyle(compact: true))
                        }
                        .padding(.top, 4)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Theme.OrganicSwatch.mist.softFill.opacity(0.45))
        }
        .frame(minWidth: 280, idealWidth: 390, maxWidth: .infinity, maxHeight: .infinity)
        .fogSurface(cornerRadius: Metrics.paneCornerRadius, showsShadow: false)
        .overlay(
            RoundedRectangle(cornerRadius: Metrics.paneCornerRadius, style: .continuous)
                .strokeBorder(isDropTargeted ? Theme.controlBorder : .clear, lineWidth: isDropTargeted ? 1.5 : 0)
        )
        .padding(4)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private func zoomChip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.monoCaptionFont)
                .foregroundStyle(active ? Theme.ink : Theme.secondary)
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(active ? Theme.fogDeep : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Right Card: 识别结果

    private var resultPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("识别结果")
                    .font(Theme.pillLabelFont)
                    .foregroundStyle(Theme.ink)
                    .fixedSize()

                if session.isRunning {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text("识别中…")
                            .font(Theme.monoCaptionFont)
                            .foregroundStyle(Theme.secondary)
                    }
                    .fixedSize()
                } else if session.didAutoCopy, let duration = session.lastDurationSeconds {
                    FogPillBadge(
                        String(format: "已复制 · %.1fs", duration),
                        style: .statusReady,
                        compact: true,
                        showsStatusDot: true
                    )
                    .fixedSize()
                } else if let duration = session.lastDurationSeconds, session.hasOutput {
                    FogPillBadge(
                        String(format: "%.1fs", duration),
                        style: .fog,
                        compact: true
                    )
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
                            .foregroundStyle(session.image == nil ? Theme.quaternary : Theme.secondary)
                            .frame(width: 26, height: 24)
                            .background(Theme.pillIdleFill.opacity(0.65), in: Circle())
                            .overlay(Circle().strokeBorder(Theme.cardBorder, lineWidth: 0.75))
                            .contentShape(Circle())
                    }
                    .buttonStyle(FogPressStyle())
                    .disabled(session.image == nil)
                    .keyboardShortcut("r", modifiers: .command)
                    .help("重新识别 (⌘R)")
                    .accessibilityLabel("重新识别")
                    .fixedSize()
                }

                if let onSaveToNote {
                    FogDropdownMenu(
                        alignment: .trailing,
                        minWidth: 224,
                        isDisabled: session.image == nil,
                        accessibilityLabel: "保存至便笺",
                        items: {
                            var list: [FogMenuItem] = [
                                .action(id: "today-image", title: "追加截图到今日速记", systemImage: "photo") {
                                    onSaveToNote(false, false)
                                }
                            ]
                            if session.hasOutput {
                                list.append(
                                    .action(id: "today-both", title: "追加截图与识别结果到今日速记", systemImage: "doc.text.image") {
                                        onSaveToNote(true, false)
                                    }
                                )
                            }
                            list.append(.divider(id: "sep"))
                            list.append(
                                .action(id: "new-image", title: "截图存为新便笺", systemImage: "square.and.pencil") {
                                    onSaveToNote(false, true)
                                }
                            )
                            if session.hasOutput {
                                list.append(
                                    .action(id: "new-both", title: "截图与识别结果存为新便笺", systemImage: "note.text.badge.plus") {
                                        onSaveToNote(true, true)
                                    }
                                )
                            }
                            return list
                        }
                    ) { isOpen in
                        Image(systemName: "note.text.badge.plus")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(session.image == nil ? Theme.quaternary : (isOpen ? Theme.ink : Theme.secondary))
                            .frame(width: 26, height: 24)
                            .background(isOpen ? Theme.rowSelected : Theme.pillIdleFill.opacity(0.65), in: Circle())
                            .overlay(Circle().strokeBorder(isOpen ? Theme.ink.opacity(0.24) : Theme.cardBorder, lineWidth: 0.75))
                            .contentShape(Circle())
                    }
                    .help("保存截图或识别结果到便笺")
                    .fixedSize()
                }

                Button(action: onOpenQuickAI) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(session.image == nil ? Theme.quaternary : Theme.secondary)
                        .frame(width: 26, height: 24)
                        .background(Theme.pillIdleFill.opacity(0.65), in: Circle())
                        .overlay(Circle().strokeBorder(Theme.cardBorder, lineWidth: 0.75))
                        .contentShape(Circle())
                }
                .buttonStyle(FogPressStyle())
                .disabled(session.image == nil)
                .help("带图发送到 AI 快问窗口继续追问")
                .accessibilityLabel("带图问 AI")
                .fixedSize()

                Button {
                    session.copyOutput()
                    copiedFeedback = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.2))
                        copiedFeedback = false
                    }
                } label: {
                    HStack(spacing: 5) {
                        if copiedFeedback {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        Text(copiedFeedback ? "已复制" : "复制")
                            .font(Theme.capsuleFont)
                        if !copiedFeedback {
                            FogKeyCap("⇧⌘C", inverted: true)
                        }
                    }
                    .foregroundStyle(copiedFeedback ? .white : Theme.onInk)
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .background(
                        copiedFeedback
                            ? Theme.statusReady
                            : (session.hasOutput ? Theme.ink : Theme.ink.opacity(0.32)),
                        in: Capsule()
                    )
                }
                .buttonStyle(FogPressStyle())
                .disabled(!session.hasOutput)
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .help("复制识别结果 (⇧⌘C)")
                .fixedSize()
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(Theme.cardFrost)

            Theme.hairline.frame(height: 0.5)

            Group {
                if let error = session.errorMessage {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top, spacing: 8) {
                            FogStatusDot(tone: .warning, size: 6.5)
                                .padding(.top, 4)
                            Text(error)
                                .font(Theme.bodyFont)
                                .foregroundStyle(Theme.ink)
                                .textSelection(.enabled)
                        }
                        HStack(spacing: 8) {
                            if session.image != nil {
                                Button("重试") { session.recognize() }
                                    .buttonStyle(FogSecondaryButtonStyle(compact: true))
                            }
                            if session.engine == .ai {
                                Button("切到本地离线识字") {
                                    session.engine = .local
                                }
                                .buttonStyle(FogSecondaryButtonStyle(compact: true))
                                Button("模型服务设置", action: onOpenSettings)
                                    .buttonStyle(FogSecondaryButtonStyle(compact: true))
                            }
                        }
                        Spacer()
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Theme.OrganicSwatch.blush.softFill.opacity(0.35))
                } else if session.hasOutput {
                    ScrollView(.vertical) {
                        Group {
                            if session.mode == .markdown && session.engine == .ai && !showRawMarkdown {
                                QuickAIMarkdownView(text: session.output)
                            } else {
                                Text(session.output)
                                    .font(.system(size: 13.5, design: session.mode == .markdown ? .monospaced : .default))
                                    .foregroundStyle(Theme.text)
                                    .lineSpacing(4.5)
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
                            .font(Theme.rowSubtitleFont)
                            .foregroundStyle(Theme.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 10) {
                        FogOrganicSwatchCard(swatch: .sage, symbol: "text.viewfinder", symbolSize: 22)
                            .frame(width: 50, height: 50)
                        Text("粘贴或截屏后将在此实时展示识别结果")
                            .font(Theme.rowSubtitleFont)
                            .foregroundStyle(Theme.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 360, idealWidth: 490, maxWidth: .infinity, maxHeight: .infinity)
        .fogSurface(cornerRadius: Metrics.paneCornerRadius, showsShadow: false)
        .padding(4)
    }

    // MARK: - Bottom Status Bar

    private var statusBar: some View {
        HStack(spacing: 8) {
            Text("OCR 识图")
                .font(Theme.footerFont.weight(.medium))
                .foregroundStyle(Theme.tertiary)

            Text("·")
                .font(Theme.footerFont)
                .foregroundStyle(Theme.tertiary)

            Text(session.didAutoCopy
                 ? "已自动复制到剪贴板 · ⌘V 粘贴新图即可连续识别"
                 : (session.autoCopy ? "自动复制已开启" : "⌘V 粘贴新图即可连续识别"))
                .font(Theme.footerFont)
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 8)

            Toggle("识别后自动复制", isOn: $session.autoCopy)
                .toggleStyle(FogCheckToggleStyle())

            Text("·").font(Theme.monoCaptionFont).foregroundStyle(Theme.tertiary)

            Text("\(session.output.count) 字符")
                .font(Theme.monoCaptionFont)
                .monospacedDigit()
                .foregroundStyle(Theme.tertiary)

            Text("·").font(Theme.monoCaptionFont).foregroundStyle(Theme.tertiary)

            HStack(spacing: 4) {
                FogKeyCap("esc")
                Text("关闭")
                    .font(Theme.monoCaptionFont)
                    .foregroundStyle(Theme.tertiary)
            }
        }
        .font(Theme.monoCaptionFont)
        .padding(.horizontal, 14)
        .frame(height: 26)
        .background(Theme.canvas)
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
