import AppKit
import DontsToolCore
import SwiftUI

extension ToolWorkspaceView {
    // MARK: - Base64 / URL 实时双栏工作台（Stitch codec-hash.png）

    var codecStudioBody: some View {
        HSplitView {
            ToolEditorPane(
                title: "输入文本",
                text: $session.input,
                wrap: wrap,
                showLineNumbers: false,
                selection: inputSelection,
                subtitle: "\(session.input.count) 字符 · \(session.input.utf8.count) B",
                editRevision: draftEditor.revision,
                undoManager: draftEditor.undoManager
            ) {
                ToolQuietButton(title: "粘贴", systemImage: "doc.on.clipboard") {
                    paste(into: &session.input)
                }
                ToolQuietButton(title: "清空", systemImage: "trash", disabled: session.input.isEmpty) {
                    draftEditor.replaceInput("")
                }
            }

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text("输出结果")
                        .font(Theme.pillLabelFont)
                        .foregroundStyle(ToolTheme.ink)
                    if codecLiveError == nil && !session.input.isEmpty {
                        Text("\(codecLiveOutput.utf8.count) B")
                            .font(Theme.monoCaptionFont)
                            .monospacedDigit()
                            .foregroundStyle(Theme.tertiary)
                    }
                    Spacer(minLength: 4)
                    ToolQuietButton(
                        title: "送回左侧",
                        systemImage: "arrow.uturn.left",
                        disabled: codecLiveError != nil || codecLiveOutput.isEmpty
                    ) {
                        draftEditor.replaceInput(codecLiveOutput, actionName: "送回左侧")
                    }
                    .help("仅将输出内容替换到左侧输入（不反转编解码方向）")
                    Button {
                        copy(codecLiveOutput)
                    } label: {
                        Label("复制结果", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(FogInkButtonStyle(compact: true, isEnabled: codecLiveError == nil && !codecLiveOutput.isEmpty))
                    .disabled(codecLiveError != nil || codecLiveOutput.isEmpty)
                }
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(ToolTheme.cardFrost)

                ToolTheme.border.frame(height: 0.5)

                if let error = codecLiveError {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            FogStatusDot(tone: .error, size: 7)
                            Text(error)
                                .font(Theme.rowTitleFont)
                                .foregroundStyle(Theme.statusError)
                                .textSelection(.enabled)
                        }
                        Text(session.mode == "decode" ? "请确认左侧内容是否为合法编码文本，或切换上方编码选项。" : "输入超出长度限制，请缩减内容后重试。")
                            .font(Theme.rowSubtitleFont)
                            .foregroundStyle(ToolTheme.secondary)
                        Spacer()
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Theme.OrganicSwatch.blush.softFill.opacity(0.45))
                } else {
                    ToolTextEditor(
                        text: .constant(codecLiveOutput),
                        readOnly: true,
                        wrap: wrap,
                        showLineNumbers: false,
                        editRevision: draftEditor.revision,
                        label: "输出结果"
                    )
                }
            }
            .frame(minWidth: 240, minHeight: 120)
            .fogSurface(cornerRadius: Metrics.paneCornerRadius, showsShadow: false)
            .padding(4)
        }
    }

    // MARK: - Hash 多算法实时摘要工作台

    var hashStudioBody: some View {
        VStack(spacing: Metrics.toolCardSpacing) {
            ToolEditorPane(
                title: "输入文本",
                text: $session.input,
                wrap: wrap,
                showLineNumbers: false,
                selection: inputSelection,
                subtitle: "\(session.input.count) 字符 · \(session.input.utf8.count) B",
                editRevision: draftEditor.revision,
                undoManager: draftEditor.undoManager
            ) {
                ToolQuietButton(title: "粘贴", systemImage: "doc.on.clipboard") {
                    paste(into: &session.input)
                }
                ToolQuietButton(title: "清空", systemImage: "trash", disabled: session.input.isEmpty) {
                    draftEditor.replaceInput("")
                }
            }
            .frame(minHeight: 150)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text("// hash")
                        .font(Theme.monoCaptionFont)
                        .foregroundStyle(Theme.tertiary)
                    Text("摘要哈希")
                        .font(Theme.pillLabelFont)
                        .foregroundStyle(ToolTheme.ink)
                    Text("utf-8 同步计算")
                        .font(Theme.monoCaptionFont)
                        .foregroundStyle(Theme.tertiary)
                    Spacer(minLength: 8)
                    Button {
                        let summary = HashAlgorithm.allCases.compactMap { algo in
                            hashDigests[algo].map { "\(algo.formattedLabel): \($0)" }
                        }.joined(separator: "\n")
                        copy(summary)
                    } label: {
                        Label("复制全部", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(FogSecondaryButtonStyle(compact: true))
                    .disabled(hashDigests.isEmpty)
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(ToolTheme.cardFrost)

                ToolTheme.border.frame(height: 0.5)

                ForEach(Array(HashAlgorithm.allCases.enumerated()), id: \.element.rawValue) { index, algorithm in
                    if index > 0 {
                        ToolTheme.border.frame(height: 0.5)
                    }
                    let digest = hashDigests[algorithm] ?? ""
                    HashDigestRow(
                        label: algorithm.formattedLabel,
                        value: digest,
                        isEmpty: session.input.isEmpty && digest.isEmpty,
                        onCopy: { copy(digest) }
                    )
                }
            }
            .fogSurface(cornerRadius: Metrics.paneCornerRadius, showsShadow: false)
            .padding(.horizontal, 4)
            .padding(.bottom, 4)
        }
    }

    // MARK: - 翻译双栏工作台

    var translationBody: some View {
        HSplitView {
            ToolEditorPane(
                title: "原文",
                text: $session.input,
                wrap: wrap,
                showLineNumbers: false,
                selection: inputSelection,
                subtitle: "\(session.input.count) 字符",
                editRevision: draftEditor.revision,
                undoManager: draftEditor.undoManager
            ) {
                ToolQuietButton(title: "粘贴", systemImage: "doc.on.clipboard") {
                    paste(into: &session.input)
                }
                ToolQuietButton(title: "清空", systemImage: "trash", disabled: session.input.isEmpty) {
                    draftEditor.replaceInput("")
                }
            }
            VStack(spacing: 0) {
                if !session.translationConfigured {
                    HStack(spacing: 8) {
                        FogStatusDot(tone: .warning, size: 6.5)
                        Text("尚未配置大模型翻译")
                            .font(Theme.rowSubtitleFont)
                            .foregroundStyle(ToolTheme.ink)
                        Spacer()
                        Button("打开模型服务设置", action: onOpenSettings)
                            .buttonStyle(FogSecondaryButtonStyle(compact: true))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Theme.OrganicSwatch.oat.softFill, in: RoundedRectangle(cornerRadius: Metrics.organicInsetRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: Metrics.organicInsetRadius, style: .continuous)
                            .strokeBorder(Theme.cardBorder, lineWidth: 0.75)
                    )
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
                }
                ToolEditorPane(
                    title: "译文",
                    text: .constant(session.output),
                    readOnly: true,
                    wrap: wrap,
                    showLineNumbers: false,
                    stale: session.hasStaleResult,
                    editRevision: draftEditor.revision,
                    undoManager: draftEditor.undoManager
                ) {
                    Button {
                        copy(session.output)
                    } label: {
                        Label("复制译文", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(FogInkButtonStyle(compact: true, isEnabled: session.canCopy && !session.output.isEmpty))
                    .disabled(!session.canCopy || session.output.isEmpty)
                }
            }
            .frame(minWidth: 280)
        }
    }

    // MARK: - UUID 列表工作台（统一内容顶条：1/5/10/20 预设 + 自定义数量 + 开关 + Ink 主动作）

    var uuidBody: some View {
        let rows = session.output.split(separator: "\n").map(String.init)
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("UUID v4")
                    .font(Theme.pillLabelFont)
                    .foregroundStyle(ToolTheme.ink)

                FogPillBadge("\(rows.count) 条", style: .fog, compact: true)

                if session.hasStaleResult {
                    FogPillBadge("按 ⌘↩ 更新", style: .statusWarning, compact: true, showsStatusDot: true)
                }

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    ForEach(ToolSession.uuidCountPresets, id: \.self) { preset in
                        let active = session.parsedUUIDCount == preset
                        Button("\(preset)") {
                            session.selectUUIDPreset(preset)
                            draftEditor.run()
                        }
                        .buttonStyle(FogPressStyle())
                        .font(Theme.monoCaptionFont)
                        .monospacedDigit()
                        .foregroundStyle(active ? Theme.onInk : ToolTheme.secondary)
                        .frame(minWidth: 26, minHeight: 24)
                        .padding(.horizontal, 4)
                        .background(active ? Theme.ink : Theme.pillIdleFill, in: Capsule())
                        .overlay(Capsule().strokeBorder(active ? .clear : Theme.cardBorder, lineWidth: 0.75))
                    }

                    TextField("1–1000", text: $session.uuidCount)
                        .textFieldStyle(.plain)
                        .font(Theme.monoCaptionFont)
                        .monospacedDigit()
                        .multilineTextAlignment(.center)
                        .frame(width: 46, height: 24)
                        .background(Theme.fogDeep, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 0.75))
                        .onSubmit {
                            if let parsed = Int(session.uuidCount.trimmingCharacters(in: .whitespacesAndNewlines)) {
                                session.setUUIDCount(parsed)
                            }
                            draftEditor.run()
                        }
                        .help("输入自定义数量（1–1000）后回车生成")
                        .accessibilityLabel("自定义 UUID 数量")
                }

                ToolToolbarDivider()

                uuidOptionToggle("大写", isOn: Binding(
                    get: { session.uppercase },
                    set: { session.uppercase = $0; draftEditor.run() }
                ))
                uuidOptionToggle("连字符", isOn: Binding(
                    get: { session.hyphens },
                    set: { session.hyphens = $0; draftEditor.run() }
                ))

                Button {
                    if let parsed = Int(session.uuidCount.trimmingCharacters(in: .whitespacesAndNewlines)) {
                        session.setUUIDCount(parsed)
                    }
                    draftEditor.run()
                } label: {
                    HStack(spacing: 5) {
                        Text("重新生成")
                        FogKeyCap("⌘↩", inverted: true)
                    }
                }
                .buttonStyle(FogInkButtonStyle(compact: true))
                .keyboardShortcut(.return, modifiers: .command)
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(ToolTheme.cardFrost)

            ToolTheme.border.frame(height: 0.5)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, value in
                        UUIDResultRow(index: index + 1, value: value, canCopy: session.canCopy) {
                            copy(value)
                        }
                        ToolTheme.border.frame(height: 0.5)
                    }
                }
            }
        }
        .fogSurface(cornerRadius: Metrics.paneCornerRadius, showsShadow: false)
        .padding(4)
    }

    private func uuidOptionToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        let active = isOn.wrappedValue
        return Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(active ? Theme.statusReady : Theme.tertiary.opacity(0.6))
                    .frame(width: 5.5, height: 5.5)
                Text(title)
                    .font(Theme.capsuleFont)
            }
            .foregroundStyle(active ? ToolTheme.ink : ToolTheme.secondary)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(active ? Theme.fogDeep : Theme.pillIdleFill, in: Capsule())
            .overlay(Capsule().strokeBorder(active ? Theme.controlBorder : Theme.cardBorder, lineWidth: 0.75))
        }
        .buttonStyle(FogPressStyle())
    }
}

private struct HashDigestRow: View {
    let label: String
    let value: String
    let isEmpty: Bool
    let onCopy: () -> Void
    @State private var hovered = false
    @State private var copied = false

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .font(Theme.monoCaptionFont)
                .foregroundStyle(ToolTheme.ink)
                .frame(width: 66, height: 24)
                .background(Theme.fogDeep, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 0.5))

            Text(isEmpty ? "输入文本后实时计算摘要…" : value)
                .font(Theme.monoFigureFont(size: 12.5))
                .foregroundStyle(isEmpty ? Theme.tertiary : ToolTheme.ink)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                guard !value.isEmpty else { return }
                onCopy()
                copied = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.2))
                    copied = false
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                    Text(copied ? "已复制" : "复制")
                        .font(Theme.monoCaptionFont)
                }
                .foregroundStyle(copied ? Theme.statusReady : (hovered ? ToolTheme.ink : ToolTheme.secondary))
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(
                    copied ? Theme.statusReady.opacity(0.12) : (hovered ? Theme.controlFill : Color.clear),
                    in: Capsule()
                )
            }
            .buttonStyle(FogPressStyle())
            .disabled(value.isEmpty)
            .accessibilityLabel("复制 \(label)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(hovered ? Theme.rowHover : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !value.isEmpty else { return }
            onCopy()
            copied = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.2))
                copied = false
            }
        }
        .onHover { hovered = $0 }
    }
}

private struct UUIDResultRow: View {
    let index: Int
    let value: String
    let canCopy: Bool
    let onCopy: () -> Void
    @State private var hovered = false
    @State private var copied = false

    var body: some View {
        HStack(spacing: 14) {
            Text(String(format: "%02d", index))
                .font(Theme.monoCaptionFont)
                .monospacedDigit()
                .foregroundStyle(Theme.tertiary)
                .frame(width: 28, alignment: .leading)

            Text(value)
                .font(Theme.monoFigureFont(size: 13.5))
                .foregroundStyle(ToolTheme.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                onCopy()
                copied = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.2))
                    copied = false
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11))
                    Text(copied ? "已复制" : "复制")
                        .font(Theme.monoCaptionFont)
                }
                .foregroundStyle(copied ? Theme.statusReady : (hovered ? ToolTheme.ink : ToolTheme.secondary))
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(
                    copied ? Theme.statusReady.opacity(0.12) : (hovered ? Theme.controlFill : Color.clear),
                    in: Capsule()
                )
            }
            .buttonStyle(FogPressStyle())
            .disabled(!canCopy)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(hovered ? Theme.rowHover : Color.clear)
        .onHover { hovered = $0 }
    }
}
