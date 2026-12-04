import AppKit
import DontsToolCore
import SwiftUI

enum JSONViewMode: Hashable {
    case code
    case tree
    case compare
}

struct ToolWorkspaceView: View {
    @ObservedObject var document: ToolDocument
    @ObservedObject var documents: ToolDocumentStore
    @ObservedObject var draftEditor: ToolDraftEditor
    @ObservedObject var session: ToolSession
    var onOpenSettings: () -> Void

    init(document: ToolDocument, documents: ToolDocumentStore, draftEditor: ToolDraftEditor, onOpenSettings: @escaping () -> Void) {
        self.document = document
        self.documents = documents
        let session = document.session
        self.session = session
        self.draftEditor = draftEditor
        self.onOpenSettings = onOpenSettings

        // 中小文本在首帧直接同步计算，避免从启动器预填打开时出现一帧空白闪烁。
        if session.kind == .json, session.input.utf8.count <= 8_192 {
            _jsonAnalysis = State(initialValue: JSONInspector.analyze(session.input))
        } else if (session.kind == .base64 || session.kind == .url), !session.input.isEmpty, session.input.utf8.count <= 8_192 {
            do {
                let output = session.kind == .base64
                    ? try ToolOperations.base64(session.input, decode: session.mode == "decode", urlSafe: session.urlSafe)
                    : try ToolOperations.url(session.input, decode: session.mode == "decode", form: session.form)
                _codecLiveOutput = State(initialValue: output)
            } catch {
                _codecLiveError = State(initialValue: error.localizedDescription)
            }
        } else if session.kind == .hash, !session.input.isEmpty, session.input.utf8.count <= 8_192 {
            var map: [HashAlgorithm: String] = [:]
            for algorithm in HashAlgorithm.allCases {
                let digest = TextTransformers.hash(session.input, algorithm: algorithm)
                map[algorithm] = session.uppercase ? digest.uppercased() : digest
            }
            _hashDigests = State(initialValue: map)
        }
    }

    @State private var renaming = false
    @State var selectedDifference: Int?
    @State var wrap = true
    @State private var feedback: String?
    @State private var feedbackVersion = UUID()
    @State var inputSelection: EditorSelection?
    @State var leftSelection: EditorSelection?
    @State var rightSelection: EditorSelection?

    @State var jsonViewMode: JSONViewMode = .code
    @State var showJSONOutline = true
    @State var jsonAnalysis: JSONAnalysis = .empty
    @State var leftAnalysis: JSONAnalysis = .empty
    @State var rightAnalysis: JSONAnalysis = .empty
    @State var cursorPosition = EditorCursorPosition(line: 1, column: 1, utf16Offset: 0)
    @State var codeFoldCommand: EditorFoldCommand?
    @State var compareFoldCommand: EditorFoldCommand?
    @State var diffFilter: JSONDifference.Kind? = nil
    @State var codeEditorFocused = false

    // Base64 / URL / Hash 实时计算状态
    @State var codecLiveOutput = ""
    @State var codecLiveError: String?
    @State var hashDigests: [HashAlgorithm: String] = [:]

    var filteredDifferences: [JSONDifference] {
        guard let comparison = session.comparison else { return [] }
        guard let diffFilter else { return comparison.differences }
        return comparison.differences.filter { $0.kind == diffFilter }
    }

    private var codecLiveTrigger: String {
        "\(session.mode)|\(session.urlSafe)|\(session.form)|\(session.input.utf8.count)|\(session.input.hashValue)"
    }

    private var hashLiveTrigger: String {
        "\(session.uppercase)|\(session.input.utf8.count)|\(session.input.hashValue)"
    }

    var body: some View {
        VStack(spacing: 0) {
            unifiedHeaderBar
            ToolTheme.border.frame(height: 0.5)

            if session.kind == .json {
                jsonOptionsBar
                ToolTheme.border.frame(height: 0.5)
            }

            if session.pendingRequest != nil {
                HStack(spacing: 10) {
                    Text("启动器带来了新内容，是否替换当前输入？").font(.system(size: 12))
                    Spacer()
                    Button("保留当前内容") { session.resolvePending(useNew: false) }
                    Button("使用新内容") { session.resolvePending(useNew: true) }.buttonStyle(.borderedProminent)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(ToolTheme.selection)
                ToolTheme.border.frame(height: 0.5)
            }

            if let error = session.errorMessage, session.kind != .timestamp {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                    Text(error).font(.system(size: 12)).textSelection(.enabled)
                    Spacer(minLength: 4)
                    if session.errorRange != nil { Button("定位错误") { locateError() }.controlSize(.small) }
                    if session.kind == .translation { Button("打开设置", action: onOpenSettings).controlSize(.small) }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Theme.warning.opacity(0.08))
                ToolTheme.border.frame(height: 0.5)
            }

            Group {
                switch session.kind {
                case .json:
                    jsonBody
                case .timestamp:
                    ToolTimestampStudioView(session: session, draftEditor: draftEditor) { value, label in
                        copy(value, label: label)
                    }
                case .base64, .url:
                    codecStudioBody
                case .hash:
                    hashStudioBody
                case .uuid:
                    uuidBody
                case .translation:
                    translationBody
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(session.kind == .timestamp ? 0 : 6)
            .background(ToolTheme.workspace)

            ToolTheme.border.frame(height: 0.5)
            statusBar
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(ToolTheme.workspace)
        .foregroundStyle(ToolTheme.ink)
        .tint(ToolTheme.accent)
        .animation(Motion.reduceMotion ? nil : .easeOut(duration: 0.14), value: session.errorMessage != nil)
        .animation(Motion.reduceMotion ? nil : .easeOut(duration: 0.14), value: feedback != nil)
        .onAppear {
            if session.kind == .json {
                jsonViewMode = session.comparing ? .compare : .code
            }
        }
        .onChange(of: jsonViewMode) { _, newValue in
            guard session.kind == .json else { return }
            let nextComparing = (newValue == .compare)
            if session.comparing != nextComparing {
                session.comparing = nextComparing
            }
        }
        .onChange(of: session.comparing) { _, newValue in
            guard session.kind == .json else { return }
            if newValue && jsonViewMode != .compare {
                jsonViewMode = .compare
            } else if !newValue && jsonViewMode == .compare {
                jsonViewMode = .code
            }
        }
        .onChange(of: session.comparison?.total) { _, _ in
            selectedDifference = nil
            diffFilter = nil
        }
        .task(id: session.input) {
            guard session.kind == .json else { return }
            let source = session.input
            if source.utf8.count > 8_192 {
                try? await Task.sleep(for: .milliseconds(60))
            }
            guard !Task.isCancelled else { return }
            let result = await Task.detached(priority: .userInitiated) { JSONInspector.analyze(source) }.value
            guard !Task.isCancelled else { return }
            jsonAnalysis = result
        }
        .task(id: session.compareLeft) {
            guard session.kind == .json else { return }
            let source = session.compareLeft
            if source.utf8.count > 8_192 {
                try? await Task.sleep(for: .milliseconds(60))
            }
            guard !Task.isCancelled else { return }
            let result = await Task.detached(priority: .userInitiated) { JSONInspector.analyze(source) }.value
            guard !Task.isCancelled else { return }
            leftAnalysis = result
        }
        .task(id: session.compareRight) {
            guard session.kind == .json else { return }
            let source = session.compareRight
            if source.utf8.count > 8_192 {
                try? await Task.sleep(for: .milliseconds(60))
            }
            guard !Task.isCancelled else { return }
            let result = await Task.detached(priority: .userInitiated) { JSONInspector.analyze(source) }.value
            guard !Task.isCancelled else { return }
            rightAnalysis = result
        }
        .task(id: codecLiveTrigger) {
            guard session.kind == .base64 || session.kind == .url else { return }
            let input = session.input
            let kind = session.kind
            let decode = session.mode == "decode"
            let urlSafe = session.urlSafe
            let form = session.form
            if input.isEmpty {
                codecLiveOutput = ""
                codecLiveError = nil
                return
            }
            if input.utf8.count > 8_192 {
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard !Task.isCancelled else { return }
            let computed: Result<String, Error> = await Task.detached(priority: .userInitiated) {
                Result {
                    if kind == .base64 {
                        return try ToolOperations.base64(input, decode: decode, urlSafe: urlSafe)
                    } else {
                        return try ToolOperations.url(input, decode: decode, form: form)
                    }
                }
            }.value
            guard !Task.isCancelled else { return }
            switch computed {
            case .success(let output):
                codecLiveOutput = output
                codecLiveError = nil
            case .failure(let error):
                codecLiveOutput = ""
                codecLiveError = error.localizedDescription
            }
        }
        .task(id: hashLiveTrigger) {
            guard session.kind == .hash else { return }
            let input = session.input
            let upper = session.uppercase
            if input.utf8.count > 8_192 {
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard !Task.isCancelled else { return }
            let computed = await Task.detached(priority: .userInitiated) { () -> [HashAlgorithm: String] in
                guard !input.isEmpty else { return [:] }
                var map: [HashAlgorithm: String] = [:]
                for algorithm in HashAlgorithm.allCases {
                    let digest = TextTransformers.hash(input, algorithm: algorithm)
                    map[algorithm] = upper ? digest.uppercased() : digest
                }
                return map
            }.value
            guard !Task.isCancelled else { return }
            hashDigests = computed
        }
    }

    // MARK: - Unified 40pt Traffic-Light-Aligned Header Bar (便笺同款融合顶栏)

    private var unifiedHeaderBar: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 68, height: 1)

            switch session.kind {
            case .json:
                jsonUnifiedHeaderContent
            case .timestamp:
                timestampUnifiedHeaderContent
            case .base64, .url:
                codecUnifiedHeaderContent
            case .hash:
                hashUnifiedHeaderContent
            case .uuid:
                uuidUnifiedHeaderContent
            case .translation:
                translationUnifiedHeaderContent
            }
        }
        .padding(.trailing, 12)
        .frame(height: 40)
        .background(ToolTheme.shell)
    }

    @ViewBuilder
    private var jsonUnifiedHeaderContent: some View {
        HStack(spacing: 8) {
            Text(document.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ToolTheme.ink)
                .lineLimit(1)
            jsonTopStatusPill
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        Picker("工作模式", selection: $jsonViewMode) {
            Text("代码").tag(JSONViewMode.code)
            Text("树形").tag(JSONViewMode.tree)
            Text("对比").tag(JSONViewMode.compare)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
        .frame(width: 184)

        HStack(spacing: 4) {
            if jsonViewMode == .code {
                ToolQuietButton(
                    title: "大纲",
                    systemImage: "sidebar.right",
                    active: showJSONOutline
                ) {
                    showJSONOutline.toggle()
                }
                .help("显示或隐藏右侧结构树大纲")
            }
            topBarWindowIcons
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder
    private var timestampUnifiedHeaderContent: some View {
        Text(document.title == "未命名 时间戳转换" || document.title.hasPrefix("未命名") ? "时间戳转换" : document.title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(ToolTheme.ink)
            .lineLimit(1)

        Picker("输入单位", selection: $session.unit) {
            ForEach(TimestampUnit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
        .frame(width: 186)

        Spacer(minLength: 8)

        Menu {
            Button {
                session.utc = false
                session.timeZoneIdentifier = ""
            } label: {
                timezoneMenuLabel("当前本地时区 (\(TimeZone.current.identifier))", selected: !session.utc && session.timeZoneIdentifier.isEmpty)
            }
            Button {
                session.utc = true
                session.timeZoneIdentifier = "UTC"
            } label: {
                timezoneMenuLabel("UTC (GMT+0)", selected: session.utc || session.timeZoneIdentifier == "UTC")
            }
            Divider()
            ForEach(Self.commonTimeZones, id: \.identifier) { preset in
                Button {
                    session.utc = false
                    session.timeZoneIdentifier = preset.identifier
                } label: {
                    timezoneMenuLabel(preset.label, selected: !session.utc && session.timeZoneIdentifier == preset.identifier)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(ToolTimestampStudioView.timeZoneTitle(for: session.resolvedTimeZone))
                    .font(.system(size: 11.5, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(ToolTheme.secondary)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ToolTheme.border, lineWidth: 0.5))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .tint(ToolTheme.secondary)
        .fixedSize()
        .help("切换目标展示与解析时区")

        topBarWindowIcons
    }

    @ViewBuilder
    private var codecUnifiedHeaderContent: some View {
        Text(session.kind.title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(ToolTheme.ink)
            .lineLimit(1)

        Spacer(minLength: 8)

        HStack(spacing: 8) {
            Picker("方向", selection: $session.mode) {
                Text("编码").tag("encode")
                Text("解码").tag("decode")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 112)

            if session.kind == .base64 {
                headerTogglePill("URL-Safe", isOn: $session.urlSafe)
            } else {
                headerTogglePill("表单模式 (+)", isOn: $session.form)
            }
        }

        Spacer(minLength: 8)

        HStack(spacing: 4) {
            HStack(spacing: 4) {
                Circle()
                    .fill(codecLiveError == nil ? Theme.success : Theme.warning)
                    .frame(width: 5.5, height: 5.5)
                Text("实时转换")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ToolTheme.secondary)
            }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(Theme.controlFill, in: Capsule())

            ToolQuietButton(
                title: "互换",
                systemImage: "arrow.left.arrow.right",
                disabled: codecLiveError != nil || codecLiveOutput.isEmpty
            ) {
                let nextMode = session.mode == "decode" ? "encode" : "decode"
                draftEditor.replaceInput(codecLiveOutput, mode: nextMode, actionName: "互换输入输出")
            }
            .help("将输出结果送回左侧并切换编码/解码方向")

            topBarWindowIcons
        }
    }

    @ViewBuilder
    private var hashUnifiedHeaderContent: some View {
        Text(session.kind.title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(ToolTheme.ink)
            .lineLimit(1)

        Text("MD5 · SHA-1 · SHA-256 · SHA-512")
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Theme.tertiary)
            .lineLimit(1)

        Spacer(minLength: 8)

        headerTogglePill("大写", isOn: $session.uppercase)
        topBarWindowIcons
    }

    @ViewBuilder
    private var uuidUnifiedHeaderContent: some View {
        Text(session.kind.title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(ToolTheme.ink)
            .lineLimit(1)

        Spacer(minLength: 8)

        HStack(spacing: 6) {
            Text("数量")
                .font(.system(size: 11.5))
                .foregroundStyle(ToolTheme.secondary)
            TextField("1–1000", text: $session.uuidCount)
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: .monospaced))
                .multilineTextAlignment(.center)
                .frame(width: 44, height: 24)
                .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(ToolTheme.border, lineWidth: 0.5))
                .onSubmit { draftEditor.run() }
                .accessibilityLabel("UUID 数量")

            headerTogglePill("大写", isOn: Binding(
                get: { session.uppercase },
                set: { session.uppercase = $0; draftEditor.run() }
            ))
            headerTogglePill("连字符", isOn: Binding(
                get: { session.hyphens },
                set: { session.hyphens = $0; draftEditor.run() }
            ))
        }

        Spacer(minLength: 8)

        ToolQuietButton(title: "复制全部", systemImage: "doc.on.doc", disabled: !session.canCopy) {
            copy(session.output)
        }
        Button("重新生成") { draftEditor.run() }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .keyboardShortcut(.return, modifiers: .command)

        topBarWindowIcons
    }

    @ViewBuilder
    private var translationUnifiedHeaderContent: some View {
        Text(session.kind.title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(ToolTheme.ink)
            .lineLimit(1)

        Picker("译为", selection: $session.target) {
            Text("简体中文").tag("zh-Hans")
            Text("繁體中文").tag("zh-Hant")
            Text("English").tag("en")
            Text("日本語").tag("ja")
            Text("한국어").tag("ko")
            Text("Français").tag("fr")
            Text("Deutsch").tag("de")
            if !["zh-Hans", "zh-Hant", "en", "ja", "ko", "fr", "de"].contains(session.target) {
                Text(session.target).tag(session.target)
            }
        }
        .labelsHidden()
        .controlSize(.small)
        .frame(width: 112)

        Spacer(minLength: 8)

        ToolQuietButton(title: "模型服务", systemImage: "slider.horizontal.3", action: onOpenSettings)
        ToolQuietButton(title: "网页翻译", systemImage: "globe") { openWebTranslation() }

        if session.isRunning {
            ProgressView().controlSize(.small)
            Button("取消") { session.cancel() }.controlSize(.small)
        } else {
            Button("翻译") { draftEditor.run() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .keyboardShortcut(.return, modifiers: .command)
        }

        topBarWindowIcons
    }

    private func headerTogglePill(_ title: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(isOn.wrappedValue ? ToolTheme.accent : Theme.tertiary.opacity(0.6))
                    .frame(width: 5.5, height: 5.5)
                Text(title)
                    .font(.system(size: 11.5, weight: isOn.wrappedValue ? .semibold : .medium))
            }
            .foregroundStyle(isOn.wrappedValue ? ToolTheme.accent : ToolTheme.secondary)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(isOn.wrappedValue ? Theme.accentFill : Theme.controlFill, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(isOn.wrappedValue ? Theme.accentBorder : ToolTheme.border, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func timezoneMenuLabel(_ title: String, selected: Bool) -> some View {
        if selected {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }

    private static let commonTimeZones: [(identifier: String, label: String)] = [
        ("Asia/Shanghai", "北京 / 上海 (Asia/Shanghai)"),
        ("Asia/Tokyo", "东京 (Asia/Tokyo)"),
        ("Asia/Singapore", "新加坡 (Asia/Singapore)"),
        ("Europe/London", "伦敦 (Europe/London)"),
        ("America/New_York", "纽约 (America/New_York)"),
        ("America/Los_Angeles", "洛杉矶 (America/Los_Angeles)")
    ]

    /// 与便笺右上角完全一致的轻量图标按钮组（置顶 + 重命名）。
    @ViewBuilder
    private var topBarWindowIcons: some View {
        Button {
            document.isPinned.toggle()
        } label: {
            Image(systemName: document.isPinned ? "pin.fill" : "pin")
                .font(.system(size: 12.5, weight: .regular))
                .foregroundStyle(document.isPinned ? ToolTheme.accent : ToolTheme.secondary)
                .frame(width: 26, height: 26)
                .background(document.isPinned ? Theme.accentFill : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(document.isPinned ? "取消窗口置顶" : "置顶窗口")
        .accessibilityLabel(document.isPinned ? "取消置顶" : "置顶窗口")
        .accessibilityValue(document.isPinned ? "已开启" : "已关闭")

        Button {
            renaming = true
        } label: {
            Image(systemName: "pencil")
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(ToolTheme.secondary)
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("重命名当前窗口")
        .accessibilityLabel("重命名窗口")
        .popover(isPresented: $renaming) {
            ToolNameEditor(label: "窗口名称", current: document.title, onCancel: { renaming = false }) { title in
                documents.rename(document.id, to: title)
                renaming = false
            }
        }
    }

    // MARK: - JSON Secondary Action Bar

    @ViewBuilder
    private var jsonTopStatusPill: some View {
        if jsonViewMode == .compare {
            if let comparison = session.comparison, session.isFresh {
                JSONStatusPill(
                    text: comparison.total == 0 ? "结构完全一致" : "发现 \(comparison.total) 处差异",
                    tone: comparison.total == 0 ? .valid : .warning
                )
            } else if case .invalid(_, let line, let col, let range) = leftAnalysis.validation {
                JSONStatusPill(text: "左侧第 \(line):\(col) 行语法错误", tone: .error, clickable: true) {
                    leftSelection = EditorSelection(range: range)
                }
            } else if case .invalid(_, let line, let col, let range) = rightAnalysis.validation {
                JSONStatusPill(text: "右侧第 \(line):\(col) 行语法错误", tone: .error, clickable: true) {
                    rightSelection = EditorSelection(range: range)
                }
            } else {
                JSONStatusPill(text: "结构对比模式", tone: .neutral)
            }
        } else {
            switch jsonAnalysis.validation {
            case .empty:
                JSONStatusPill(text: jsonAnalysis.validation.badgeText, tone: .neutral)
            case .valid:
                JSONStatusPill(text: jsonAnalysis.validation.badgeText, tone: .valid)
            case .invalid(_, _, _, let range):
                JSONStatusPill(text: jsonAnalysis.validation.badgeText, tone: .error, clickable: true) {
                    jsonViewMode = .code
                    inputSelection = EditorSelection(range: range)
                }
                .help("点击定位语法错误位置")
            }
        }
    }

    private var jsonOptionsBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) { jsonOptions }.padding(.vertical, 5)
            }

            jsonTrailingToolbarActions

            if session.isRunning {
                ProgressView().controlSize(.small)
                Button("取消") { session.cancel() }
            } else if session.comparing {
                Button(session.primaryTitle) { draftEditor.run() }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(ToolTheme.onAccent)
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .controlSize(.small)
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(ToolTheme.toolbar)
    }

    @ViewBuilder
    private var jsonOptions: some View {
        if jsonViewMode == .compare {
            ToolQuietButton(title: "交换左右", systemImage: "arrow.left.arrow.right") {
                draftEditor.swapComparison()
            }
            ToolQuietButton(title: "格式化两侧", systemImage: "text.alignleft") {
                _ = try? draftEditor.formatComparisonBoth()
            }
            ToolToolbarDivider()
            ToolQuietButton(title: "全部折叠", systemImage: "chevron.right") {
                compareFoldCommand = EditorFoldCommand(action: .collapseAll)
            }
            ToolQuietButton(title: "全部展开", systemImage: "chevron.down") {
                compareFoldCommand = EditorFoldCommand(action: .expandAll)
            }
        } else {
            transformationButton("格式化", mode: "format")
            transformationButton("压缩", mode: "minify")
            transformationButton("转义", mode: "escape")
            transformationButton("去转义", mode: "unescape")
            if session.mode == "unescape" {
                Toggle("无外层引号", isOn: $session.bare).toggleStyle(.checkbox)
            }
            if jsonViewMode == .code {
                ToolToolbarDivider()
                ToolQuietButton(title: "全部折叠", systemImage: "chevron.right") {
                    codeFoldCommand = EditorFoldCommand(action: .collapseAll)
                }
                ToolQuietButton(title: "全部展开", systemImage: "chevron.down") {
                    codeFoldCommand = EditorFoldCommand(action: .expandAll)
                }
                Menu {
                    Button("展开到第 1 层（仅顶层键）") {
                        codeFoldCommand = EditorFoldCommand(action: .collapseToDepth(1))
                    }
                    Button("展开到第 2 层") {
                        codeFoldCommand = EditorFoldCommand(action: .collapseToDepth(2))
                    }
                    Button("展开到第 3 层") {
                        codeFoldCommand = EditorFoldCommand(action: .collapseToDepth(3))
                    }
                    Divider()
                    Button("全部展开") {
                        codeFoldCommand = EditorFoldCommand(action: .expandAll)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.stack.3d.up")
                            .font(.system(size: 10.5))
                        Text("按层级")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(ToolTheme.secondary)
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ToolTheme.border, lineWidth: 0.5))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .tint(ToolTheme.secondary)
                .fixedSize()
            }
        }
    }

    @ViewBuilder
    private var jsonTrailingToolbarActions: some View {
        if jsonViewMode == .compare {
            let diffs = filteredDifferences
            if !diffs.isEmpty && session.isFresh {
                diffStepNavigator(diffs: diffs)
            }
        } else {
            ToolQuietButton(title: "粘贴", systemImage: "doc.on.clipboard") {
                pasteFormattedJSON()
            }
            ToolQuietButton(title: "复制", systemImage: "doc.on.doc", disabled: session.input.isEmpty) {
                copy(session.input)
            }
            ToolQuietButton(title: "清空", systemImage: "trash", disabled: session.input.isEmpty) {
                draftEditor.replaceInput("")
            }
            Menu {
                Button("送到对比左侧") { draftEditor.replaceComparisonSide(session.input, right: false) }
                Button("送到对比右侧") { draftEditor.replaceComparisonSide(session.input, right: true) }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10.5, weight: .medium))
                    Text("送入对比")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .foregroundStyle(ToolTheme.secondary)
                .padding(.horizontal, 9)
                .frame(height: 26)
                .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ToolTheme.border, lineWidth: 0.5))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .tint(ToolTheme.secondary)
            .fixedSize()
        }
    }

    private func diffStepNavigator(diffs: [JSONDifference]) -> some View {
        let currentIndex = diffs.firstIndex { $0.id == selectedDifference }
        let labelText = currentIndex.map { "\($0 + 1) / \(diffs.count)" } ?? "0 / \(diffs.count)"
        return HStack(spacing: 4) {
            ToolQuietButton(title: "", systemImage: "chevron.up") {
                stepDifference(in: diffs, delta: -1)
            }
            .help("上一处差异")

            Text(labelText)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(ToolTheme.secondary)
                .frame(minWidth: 44)

            ToolQuietButton(title: "", systemImage: "chevron.down") {
                stepDifference(in: diffs, delta: 1)
            }
            .help("下一处差异")
        }
        .padding(.horizontal, 4)
        .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ToolTheme.border, lineWidth: 0.5))
    }

    private func stepDifference(in diffs: [JSONDifference], delta: Int) {
        guard !diffs.isEmpty else { return }
        if let currentIndex = diffs.firstIndex(where: { $0.id == selectedDifference }) {
            let nextIndex = ((currentIndex + delta) % diffs.count + diffs.count) % diffs.count
            selectDifference(diffs[nextIndex])
        } else {
            selectDifference(delta >= 0 ? diffs[0] : diffs[diffs.count - 1])
        }
    }

    // MARK: - Bottom Status Bar

    private var statusBar: some View {
        HStack(spacing: 8) {
            if feedback != nil {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.success)
            }
            Text(feedback ?? defaultStatusText)
                .foregroundStyle(ToolTheme.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)

            if session.kind == .timestamp {
                Text(session.resolvedTimeZone.identifier)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.tertiary)
            } else if session.kind != .uuid {
                if session.kind == .json && jsonViewMode == .code {
                    Text("行 \(cursorPosition.line), 列 \(cursorPosition.column)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(ToolTheme.secondary)
                    Text("·").foregroundStyle(Theme.tertiary)
                }
                Text(session.kind == .json && session.comparing
                     ? "UTF-8 · 左 \(session.compareLeft.utf8.count) / 右 \(session.compareRight.utf8.count) 字节"
                     : "UTF-8 · \(session.input.utf8.count) 字节")
                    .foregroundStyle(Theme.tertiary)
                Toggle("自动换行", isOn: $wrap).toggleStyle(.checkbox)
            }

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

    private var defaultStatusText: String {
        switch session.kind {
        case .timestamp: "实时转换 · 点击任意卡片即可复制"
        case .base64, .url: codecLiveError == nil ? "实时转换 · ⌘↩ 原地替换" : "输入格式有误"
        case .hash: "实时摘要 · 保留空白与换行"
        default: session.status
        }
    }

    private func transformationButton(_ title: String, mode: String) -> some View {
        let active = session.mode == mode
        return Button {
            session.mode = mode
            draftEditor.run()
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? ToolTheme.accent : ToolTheme.secondary)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(active ? Theme.accentFill : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(active ? Theme.accentBorder : Color.clear, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .keyboardShortcut(active ? KeyboardShortcut(.return, modifiers: .command) : nil)
        .disabled(session.isRunning)
    }

    private func locateError() {
        guard let range = session.errorRange else { return }
        if session.comparing {
            if session.errorSide == "右侧" { rightSelection = EditorSelection(range: range) }
            else { leftSelection = EditorSelection(range: range) }
        } else {
            if session.kind == .json { jsonViewMode = .code }
            inputSelection = EditorSelection(range: range)
        }
    }

    func paste(into text: inout String) { if let value = NSPasteboard.general.string(forType: .string) { text = value } }

    func copy(_ text: String) {
        copy(text, label: nil)
    }

    func copy(_ text: String, label: String?) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        feedback = label.map { "已复制\($0)" } ?? "已复制"
        let version = UUID()
        feedbackVersion = version
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.4))
            if feedbackVersion == version { feedback = nil }
        }
    }

    private func openWebTranslation() {
        var components = URLComponents(string: "https://translate.google.com/")!
        components.queryItems = [
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: session.target == "zh-Hans" ? "zh-CN" : session.target == "zh-Hant" ? "zh-TW" : session.target),
            URLQueryItem(name: "text", value: session.input),
            URLQueryItem(name: "op", value: "translate")
        ]
        if let url = components.url { NSWorkspace.shared.open(url) }
    }
}
