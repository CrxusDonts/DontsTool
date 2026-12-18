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
                    FogStatusDot(tone: .warning, size: 6.5)
                    Text("启动器带来了新内容，是否替换当前输入？")
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Button("保留当前内容") { session.resolvePending(useNew: false) }
                        .buttonStyle(FogSecondaryButtonStyle(compact: true))
                    Button("使用新内容") { session.resolvePending(useNew: true) }
                        .buttonStyle(FogInkButtonStyle(compact: true))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Theme.OrganicSwatch.oat.softFill)
                ToolTheme.border.frame(height: 0.5)
            }

            if let error = session.errorMessage, session.kind != .timestamp {
                HStack(alignment: .center, spacing: 8) {
                    FogStatusDot(tone: .warning, size: 6.5)
                    Text(error)
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.ink)
                        .textSelection(.enabled)
                    Spacer(minLength: 4)
                    if session.errorRange != nil {
                        Button("定位错误") { locateError() }
                            .buttonStyle(FogSecondaryButtonStyle(compact: true))
                    }
                    if session.kind == .translation {
                        Button("打开设置", action: onOpenSettings)
                            .buttonStyle(FogSecondaryButtonStyle(compact: true))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Theme.statusWarning.opacity(0.09))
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
        .frame(height: Metrics.toolTopBarHeight)
        .background(ToolTheme.shell)
    }

    @ViewBuilder
    private var jsonUnifiedHeaderContent: some View {
        HStack(spacing: 8) {
            Text(document.title)
                .font(Theme.windowTitleFont)
                .foregroundStyle(ToolTheme.ink)
                .lineLimit(1)
            jsonTopStatusPill
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        FogSegmentedControl(
            options: [JSONViewMode.code, .tree, .compare],
            selection: $jsonViewMode
        ) { mode, _ in
            let label: String = switch mode {
            case .code: "代码"
            case .tree: "树形"
            case .compare: "对比"
            }
            Text(label)
        }

        HStack(spacing: 6) {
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
            .font(Theme.windowTitleFont)
            .foregroundStyle(ToolTheme.ink)
            .lineLimit(1)

        FogSegmentedControl(
            options: TimestampUnit.allCases,
            selection: $session.unit
        ) { unit, _ in
            Text(unit.rawValue)
        }

        Spacer(minLength: 8)

        FogDropdownMenu(
            alignment: .trailing,
            minWidth: 236,
            maxHeight: 300,
            accessibilityLabel: "切换目标展示与解析时区",
            items: {
                var items: [FogMenuItem] = [
                    .action(
                        id: "local",
                        title: "当前本地时区",
                        subtitle: TimeZone.current.identifier,
                        isSelected: !session.utc && session.timeZoneIdentifier.isEmpty
                    ) {
                        session.utc = false
                        session.timeZoneIdentifier = ""
                    },
                    .action(
                        id: "utc",
                        title: "UTC (GMT+0)",
                        isSelected: session.utc || session.timeZoneIdentifier == "UTC"
                    ) {
                        session.utc = true
                        session.timeZoneIdentifier = "UTC"
                    },
                    .divider(id: "tz-sep")
                ]
                for preset in Self.commonTimeZones {
                    items.append(
                        .action(
                            id: preset.identifier,
                            title: preset.label,
                            isSelected: !session.utc && session.timeZoneIdentifier == preset.identifier
                        ) {
                            session.utc = false
                            session.timeZoneIdentifier = preset.identifier
                        }
                    )
                }
                return items
            }
        ) { isOpen in
            HStack(spacing: 5) {
                Text(ToolTimestampStudioView.timeZoneTitle(for: session.resolvedTimeZone))
                    .font(Theme.capsuleFont)
                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(ToolTheme.ink)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(isOpen ? Theme.rowSelected : Theme.pillIdleFill, in: Capsule())
            .overlay(Capsule().strokeBorder(isOpen ? Theme.ink.opacity(0.24) : Theme.cardBorder, lineWidth: 0.75))
        }
        .fixedSize()
        .help("切换目标展示与解析时区")

        topBarWindowIcons
    }

    @ViewBuilder
    private var codecUnifiedHeaderContent: some View {
        Text(session.kind.title)
            .font(Theme.windowTitleFont)
            .foregroundStyle(ToolTheme.ink)
            .lineLimit(1)

        Spacer(minLength: 8)

        HStack(spacing: 8) {
            FogSegmentedControl(
                options: ["encode", "decode"],
                selection: $session.mode
            ) { mode, _ in
                Text(mode == "decode" ? "解码" : "编码")
            }

            if session.kind == .base64 {
                headerTogglePill("URL-Safe", isOn: $session.urlSafe)
            } else {
                headerTogglePill("表单模式 (+)", isOn: $session.form)
            }
        }

        Spacer(minLength: 8)

        HStack(spacing: 6) {
            if codecLiveError != nil {
                FogPillBadge("格式有误", style: .statusWarning, compact: true, showsStatusDot: true)
            }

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
            .font(Theme.windowTitleFont)
            .foregroundStyle(ToolTheme.ink)
            .lineLimit(1)

        Text("MD5 · SHA1 · SHA256 · SHA512")
            .font(Theme.monoCaptionFont)
            .foregroundStyle(Theme.tertiary)
            .lineLimit(1)

        Spacer(minLength: 8)

        headerTogglePill("大写", isOn: $session.uppercase)
        topBarWindowIcons
    }

    @ViewBuilder
    private var uuidUnifiedHeaderContent: some View {
        Text(session.kind.title)
            .font(Theme.windowTitleFont)
            .foregroundStyle(ToolTheme.ink)
            .lineLimit(1)

        Text("UUID v4")
            .font(Theme.monoCaptionFont)
            .foregroundStyle(Theme.tertiary)

        Spacer(minLength: 8)

        Button {
            copy(session.output)
        } label: {
            Label("复制全部", systemImage: "doc.on.doc")
        }
        .buttonStyle(FogSecondaryButtonStyle(compact: true))
        .disabled(!session.canCopy)

        topBarWindowIcons
    }

    @ViewBuilder
    private var translationUnifiedHeaderContent: some View {
        Text(session.kind.title)
            .font(Theme.windowTitleFont)
            .foregroundStyle(ToolTheme.ink)
            .lineLimit(1)

        let baseTargets: [FogSelectOption<String>] = [
            FogSelectOption("zh-Hans", title: "简体中文"),
            FogSelectOption("zh-Hant", title: "繁體中文"),
            FogSelectOption("en", title: "English"),
            FogSelectOption("ja", title: "日本語"),
            FogSelectOption("ko", title: "한국어"),
            FogSelectOption("fr", title: "Français"),
            FogSelectOption("de", title: "Deutsch")
        ]
        let allTargets = baseTargets.contains(where: { $0.value == session.target })
            ? baseTargets
            : baseTargets + [FogSelectOption(session.target, title: session.target)]
        FogSelectField(
            options: allTargets,
            selection: $session.target,
            alignment: .leading,
            minMenuWidth: 140,
            compact: true,
            accessibilityLabel: "目标语言"
        )
        .frame(width: 112)

        Spacer(minLength: 8)

        ToolQuietButton(title: "模型服务", systemImage: "slider.horizontal.3", action: onOpenSettings)
        ToolQuietButton(title: "", systemImage: "globe") { openWebTranslation() }
            .help("在浏览器中打开网页翻译")
            .accessibilityLabel("网页翻译")

        if session.isRunning {
            ProgressView().controlSize(.small)
            Button("取消") { session.cancel() }
                .buttonStyle(FogSecondaryButtonStyle(compact: true))
        } else {
            Button {
                draftEditor.run()
            } label: {
                HStack(spacing: 5) {
                    Text("翻译")
                    FogKeyCap("⌘↩", inverted: true)
                }
            }
            .buttonStyle(FogInkButtonStyle(compact: true))
            .keyboardShortcut(.return, modifiers: .command)
        }

        topBarWindowIcons
    }

    private func headerTogglePill(_ title: String, isOn: Binding<Bool>) -> some View {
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
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(active ? Theme.fogDeep : Theme.pillIdleFill, in: Capsule())
            .overlay(Capsule().strokeBorder(active ? Theme.controlBorder : Theme.cardBorder, lineWidth: 0.75))
        }
        .buttonStyle(FogPressStyle())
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
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(document.isPinned ? Theme.onInk : ToolTheme.secondary)
                .frame(width: 26, height: 26)
                .background(document.isPinned ? Theme.ink : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(FogPressStyle())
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
                    .buttonStyle(FogSecondaryButtonStyle(compact: true))
            } else if session.comparing {
                Button {
                    draftEditor.run()
                } label: {
                    HStack(spacing: 5) {
                        Text(session.primaryTitle)
                        FogKeyCap("⌘↩", inverted: true)
                    }
                }
                .buttonStyle(FogInkButtonStyle(compact: true))
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .controlSize(.small)
        .padding(.horizontal, 14)
        .frame(height: Metrics.toolSubBarHeight)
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
                Toggle("无外层引号", isOn: $session.bare)
                    .toggleStyle(FogCheckToggleStyle())
            }
            if jsonViewMode == .code {
                ToolToolbarDivider()
                ToolQuietButton(title: "全部折叠", systemImage: "chevron.right") {
                    codeFoldCommand = EditorFoldCommand(action: .collapseAll)
                }
                ToolQuietButton(title: "全部展开", systemImage: "chevron.down") {
                    codeFoldCommand = EditorFoldCommand(action: .expandAll)
                }
                FogDropdownMenu(
                    alignment: .leading,
                    minWidth: 196,
                    accessibilityLabel: "按层级展开或折叠",
                    items: {
                        [
                            .action(id: "depth-1", title: "展开到第 1 层", subtitle: "仅顶层键", systemImage: "1.circle") {
                                codeFoldCommand = EditorFoldCommand(action: .collapseToDepth(1))
                            },
                            .action(id: "depth-2", title: "展开到第 2 层", systemImage: "2.circle") {
                                codeFoldCommand = EditorFoldCommand(action: .collapseToDepth(2))
                            },
                            .action(id: "depth-3", title: "展开到第 3 层", systemImage: "3.circle") {
                                codeFoldCommand = EditorFoldCommand(action: .collapseToDepth(3))
                            },
                            .divider(id: "fold-sep"),
                            .action(id: "expand-all", title: "全部展开", systemImage: "chevron.down") {
                                codeFoldCommand = EditorFoldCommand(action: .expandAll)
                            }
                        ]
                    }
                ) { isOpen in
                    HStack(spacing: 4) {
                        Image(systemName: "square.stack.3d.up")
                            .font(.system(size: 10.5))
                        Text("按层级")
                            .font(Theme.capsuleFont)
                    }
                    .foregroundStyle(ToolTheme.ink)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(isOpen ? Theme.rowSelected : Theme.pillIdleFill.opacity(0.65), in: Capsule())
                    .overlay(Capsule().strokeBorder(isOpen ? Theme.ink.opacity(0.24) : Theme.cardBorder, lineWidth: 0.75))
                }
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
            FogDropdownMenu(
                alignment: .trailing,
                minWidth: 156,
                accessibilityLabel: "送入对比",
                items: {
                    [
                        .action(id: "diff-left", title: "送到对比左侧", systemImage: "rectangle.lefthalf.filled") {
                            draftEditor.replaceComparisonSide(session.input, right: false)
                        },
                        .action(id: "diff-right", title: "送到对比右侧", systemImage: "rectangle.righthalf.filled") {
                            draftEditor.replaceComparisonSide(session.input, right: true)
                        }
                    ]
                }
            ) { isOpen in
                HStack(spacing: 4) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10.5, weight: .medium))
                    Text("送入对比")
                        .font(Theme.capsuleFont)
                }
                .foregroundStyle(ToolTheme.ink)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(isOpen ? Theme.rowSelected : Theme.pillIdleFill.opacity(0.65), in: Capsule())
                .overlay(Capsule().strokeBorder(isOpen ? Theme.ink.opacity(0.24) : Theme.cardBorder, lineWidth: 0.75))
            }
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
        .padding(.horizontal, 6)
        .background(Theme.pillIdleFill.opacity(0.65), in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 0.75))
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
            Text(session.kind.title)
                .font(Theme.footerFont.weight(.medium))
                .foregroundStyle(Theme.tertiary)

            Text("·")
                .font(Theme.footerFont)
                .foregroundStyle(Theme.tertiary)

            if feedback != nil {
                FogStatusDot(tone: .ready, size: 5.5)
            }
            Text(feedback ?? defaultStatusText)
                .font(Theme.footerFont)
                .foregroundStyle(feedback != nil ? Theme.statusReady : ToolTheme.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)

            if session.kind != .timestamp && session.kind != .uuid {
                if session.kind == .json && jsonViewMode == .code {
                    Text("第 \(cursorPosition.line) 行，第 \(cursorPosition.column) 列")
                        .font(Theme.footerFont)
                        .monospacedDigit()
                        .foregroundStyle(ToolTheme.secondary)
                    Text("·").font(Theme.footerFont).foregroundStyle(Theme.tertiary)
                }
                Text(session.kind == .json && session.comparing
                     ? "UTF-8 · \(session.compareLeft.utf8.count) / \(session.compareRight.utf8.count) B"
                     : "UTF-8 · \(session.input.utf8.count) B")
                    .font(Theme.footerFont)
                    .monospacedDigit()
                    .foregroundStyle(Theme.tertiary)
                Toggle("自动换行", isOn: $wrap)
                    .toggleStyle(FogCheckToggleStyle())
            }

            HStack(spacing: 4) {
                FogKeyCap("esc")
                Text("关闭")
                    .font(Theme.monoCaptionFont)
                    .foregroundStyle(Theme.tertiary)
            }
        }
        .font(Theme.footerFont)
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
                .font(Theme.capsuleFont)
                .foregroundStyle(active ? Theme.onInk : ToolTheme.secondary)
                .padding(.horizontal, 11)
                .frame(height: 26)
                .background(active ? Theme.ink : Color.clear, in: Capsule())
        }
        .buttonStyle(FogPressStyle())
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
