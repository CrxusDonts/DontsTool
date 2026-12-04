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
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(ToolTheme.ink)
                    if codecLiveError == nil && !session.input.isEmpty {
                        Text("\(codecLiveOutput.utf8.count) B")
                            .font(.system(size: 10.5, design: .monospaced))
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
                    ToolQuietButton(
                        title: "复制结果",
                        systemImage: "doc.on.doc",
                        active: codecLiveError == nil && !codecLiveOutput.isEmpty,
                        disabled: codecLiveError != nil || codecLiveOutput.isEmpty
                    ) {
                        copy(codecLiveOutput)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(ToolTheme.toolbar)

                ToolTheme.border.frame(height: 0.5)

                if let error = codecLiveError {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Theme.warning)
                            Text(error)
                                .font(.system(size: 12.5))
                                .foregroundStyle(ToolTheme.ink)
                                .textSelection(.enabled)
                        }
                        Text(session.mode == "decode" ? "请确认左侧内容是否为合法编码文本，或切换上方编码选项。" : "输入超出长度限制，请缩减内容后重试。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(ToolTheme.secondary)
                        Spacer()
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
            .background(ToolTheme.editor)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ToolTheme.border, lineWidth: 0.5))
            .padding(4)
        }
    }

    // MARK: - Hash 多算法实时摘要工作台（Stitch codec-hash.png 下半部）

    var hashStudioBody: some View {
        VStack(spacing: 8) {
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
                    Image(systemName: "number.square")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ToolTheme.accent)
                    Text("摘要哈希")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ToolTheme.ink)
                    Text("按 UTF-8 原文同步计算")
                        .font(.system(size: 11))
                        .foregroundStyle(ToolTheme.secondary)
                    Spacer(minLength: 8)
                    ToolQuietButton(title: "复制全部", systemImage: "doc.on.doc", disabled: hashDigests.isEmpty) {
                        let summary = HashAlgorithm.allCases.compactMap { algo in
                            hashDigests[algo].map { "\(algo.formattedLabel): \($0)" }
                        }.joined(separator: "\n")
                        copy(summary)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(ToolTheme.toolbar)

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
            .background(ToolTheme.editor)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ToolTheme.border, lineWidth: 0.5))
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
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(Theme.warning)
                        Text("尚未配置大模型翻译").font(.system(size: 12)).foregroundStyle(ToolTheme.secondary)
                        Button("打开模型服务设置", action: onOpenSettings).controlSize(.small)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Theme.warning.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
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
                    ToolQuietButton(
                        title: "复制译文",
                        systemImage: "doc.on.doc",
                        active: session.canCopy && !session.output.isEmpty,
                        disabled: !session.canCopy || session.output.isEmpty
                    ) {
                        copy(session.output)
                    }
                }
            }
            .frame(minWidth: 280)
        }
    }

    // MARK: - UUID 列表工作台

    var uuidBody: some View {
        let rows = session.output.split(separator: "\n").map(String.init)
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("UUID v4 · 共 \(rows.count) 条")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ToolTheme.ink)
                if session.hasStaleResult {
                    Text("参数已更新，按 ⌘↩ 重新生成")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.warning)
                }
                Spacer()
                HStack(spacing: 4) {
                    ForEach(["1", "5", "10", "20"], id: \.self) { count in
                        let active = session.uuidCount == count
                        Button(count) {
                            session.uuidCount = count
                            draftEditor.run()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: active ? .semibold : .medium, design: .monospaced))
                        .foregroundStyle(active ? ToolTheme.accent : ToolTheme.secondary)
                        .frame(minWidth: 24, minHeight: 22)
                        .padding(.horizontal, 4)
                        .background(active ? Theme.accentFill : Theme.controlFill, in: RoundedRectangle(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(active ? Theme.accentBorder : ToolTheme.border, lineWidth: 0.5))
                    }
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(ToolTheme.toolbar)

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
        .background(ToolTheme.editor)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ToolTheme.border, lineWidth: 0.5))
        .padding(4)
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
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(ToolTheme.secondary)
                .frame(width: 62, height: 22)
                .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(ToolTheme.border, lineWidth: 0.5))

            Text(isEmpty ? "输入文本后实时计算摘要…" : value)
                .font(.system(size: 12.5, design: .monospaced))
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
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(copied ? Theme.success : (hovered ? ToolTheme.ink : ToolTheme.secondary))
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(hovered || copied ? Theme.controlFill : Color.clear, in: RoundedRectangle(cornerRadius: 5))
            }
            .buttonStyle(.plain)
            .disabled(value.isEmpty)
            .accessibilityLabel("复制 \(label)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(hovered ? Theme.rowHover : Color.clear)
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
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(Theme.tertiary)
                .frame(width: 28, alignment: .leading)

            Text(value)
                .font(.system(size: 13.5, design: .monospaced))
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
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(copied ? Theme.success : (hovered ? ToolTheme.ink : ToolTheme.secondary))
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(hovered || copied ? Theme.controlFill : Color.clear, in: RoundedRectangle(cornerRadius: 5))
            }
            .buttonStyle(.plain)
            .disabled(!canCopy)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(hovered ? Theme.rowHover : Color.clear)
        .onHover { hovered = $0 }
    }
}
