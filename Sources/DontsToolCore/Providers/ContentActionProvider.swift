import Foundation

/// Recommends actions for content explicitly supplied by the user.
@MainActor
public final class ContentActionProvider {
    private let settings: SettingsStore
    private let toolOpener: ToolOpening
    private let urlOpener: URLOpening
    private let feedback: FeedbackProviding
    private let clipboard: (any ClipboardProviding)?
    private let noteOpener: (any LocalNoteOpening)?
    private let openAI: (@MainActor (QuickAIRequest) -> Void)?
    private let openOCR: (@MainActor (OCRRequest) -> Void)?
    private let revealFile: (@MainActor (URL) -> Void)?
    private let desktopDirectory: @Sendable () -> URL
    private var cachedQRDetection: (imageID: UUID, payloads: [String])?

    public init(
        settings: SettingsStore,
        toolOpener: ToolOpening,
        urlOpener: URLOpening,
        feedback: FeedbackProviding,
        noteOpener: (any LocalNoteOpening)? = nil,
        openAI: (@MainActor (QuickAIRequest) -> Void)? = nil,
        clipboard: (any ClipboardProviding)? = nil,
        openOCR: (@MainActor (OCRRequest) -> Void)? = nil,
        revealFile: (@MainActor (URL) -> Void)? = nil,
        desktopDirectory: @escaping @Sendable () -> URL = {
            FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
        }
    ) {
        self.settings = settings
        self.toolOpener = toolOpener
        self.urlOpener = urlOpener
        self.feedback = feedback
        self.noteOpener = noteOpener
        self.openAI = openAI
        self.clipboard = clipboard
        self.openOCR = openOCR
        self.revealFile = revealFile
        self.desktopDirectory = desktopDirectory
    }

    public func items(for text: String, matching query: String = "") -> [SearchItem] {
        guard let descriptor = ContentDescriptor(text: text) else { return [] }
        var candidates: [(SearchItem, [String])] = []
        switch descriptor.kind {
        case .json:
            appendJSONActions(for: text, into: &candidates)
        case .url:
            if settings.isProviderEnabled(ProviderID.web.rawValue), let url = ContentDescriptor.webURL(in: text) {
                let key = "content:url.open"
                let item = SearchItem(
                    id: key, providerID: "content", group: .tool, title: "在默认浏览器打开",
                    subtitle: "打开这条网页链接", icon: .symbol(name: "globe", tint: .blue),
                    score: 1000, canonicalKey: key,
                    actions: [ItemAction(id: key, title: "打开链接") { [settings, urlOpener, feedback] in
                        guard settings.isProviderEnabled(ProviderID.web.rawValue) else {
                            feedback.show("网页搜索已停用，请先在设置中启用")
                            return
                        }
                        try urlOpener.open(url)
                    }]
                )
                candidates.append((item, ["browser", "open", "浏览器", "链接"]))
            }
            appendTool(.url, mode: "encode", title: "打开 URL 编码", keyword: "url", input: text, into: &candidates)
            appendTool(.url, mode: "decode", title: "打开 URL 解码", keyword: "urld", input: text, into: &candidates)
        case .timestamp:
            if let detected = ToolOperations.detectTimestamp(in: text), let clipboard {
                let primaryValue = detected.kind.isUnixTimestamp ? detected.result.compactLocalDateTime : detected.result.seconds
                let copyTitle = detected.kind.isUnixTimestamp ? "复制转换日期" : "复制秒级时间戳"
                let key = "content:timestamp.copy"
                let copyItem = SearchItem(
                    id: key,
                    providerID: "content",
                    group: .tool,
                    title: primaryValue,
                    subtitle: "\(copyTitle) · 毫秒 \(detected.result.milliseconds)",
                    icon: .symbol(name: "clock.arrow.circlepath", tint: .indigo),
                    score: 1000,
                    canonicalKey: key,
                    actions: [
                        ItemAction(id: "content:timestamp.copy.primary", title: copyTitle, symbol: "doc.on.doc") { [feedback] in
                            clipboard.writeString(primaryValue)
                            feedback.show("已复制 \(primaryValue)")
                        },
                        ItemAction(id: "content:timestamp.copy.ms", title: "复制毫秒时间戳", symbol: "doc.on.doc") { [feedback] in
                            clipboard.writeString(detected.result.milliseconds)
                            feedback.show("已复制 \(detected.result.milliseconds)")
                        },
                        ItemAction(id: "content:timestamp.copy.iso", title: "复制 ISO 8601 (UTC)", symbol: "globe") { [feedback] in
                            clipboard.writeString(detected.result.iso8601UTC)
                            feedback.show("已复制 \(detected.result.iso8601UTC)")
                        }
                    ],
                    keyword: "ts"
                )
                candidates.append((copyItem, ["ts", "timestamp", "time", "时间", "时间戳", "日期", "复制"]))
            }
            appendTool(.timestamp, mode: "format", title: "打开时间戳转换", keyword: "ts", input: text, into: &candidates)
        case .image:
            break
        case .text:
            appendReadableBase64Action(for: text, into: &candidates)
            appendTool(.base64, mode: "encode", title: "打开 Base64 编码", keyword: "b64", input: text, into: &candidates)
            appendTool(.base64, mode: "decode", title: "打开 Base64 解码", keyword: "b64d", input: text, into: &candidates)
            appendTool(.translation, mode: "translation", title: "打开翻译", keyword: "tr", input: text, into: &candidates)
        }
        appendNoteActions(for: text, into: &candidates)
        appendAIAction(for: text, into: &candidates)
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return candidates.filter { item, aliases in
            normalized.isEmpty || ([item.title, item.keyword ?? ""] + aliases).contains {
                $0.lowercased().contains(normalized)
            }
        }.map(\.0)
    }

    public func items(for image: AIImageAttachment, matching query: String = "") -> [SearchItem] {
        var candidates: [(SearchItem, [String])] = []

        appendQRCodeActions(for: image, into: &candidates)

        if let openOCR {
            let aiTextKey = "content:ocr.ai.text"
            candidates.append((
                SearchItem(
                    id: aiTextKey,
                    providerID: "content",
                    group: .tool,
                    title: "AI 识图提取文字",
                    subtitle: "使用绑定视觉模型精准识别，完成后自动复制",
                    icon: .symbol(name: "sparkles", tint: .blue),
                    score: 1000,
                    canonicalKey: aiTextKey,
                    actions: [
                        ItemAction(id: aiTextKey, title: "开始识别", presentation: .openWindow, symbol: "sparkles") {
                            openOCR(OCRRequest(source: .image(image), engine: .ai, mode: .text, autoCopy: true))
                        }
                    ],
                    keyword: "ocr"
                ),
                ["ocr", "ai", "text", "识图", "文字", "提取", "识别"]
            ))

            let localKey = "content:ocr.local"
            candidates.append((
                SearchItem(
                    id: localKey,
                    providerID: "content",
                    group: .tool,
                    title: "本地快速识字（离线）",
                    subtitle: "Apple Vision · ~150ms 秒出并自动复制，图片不出本机",
                    icon: .symbol(name: "bolt.fill", tint: .amber),
                    score: 990,
                    canonicalKey: localKey,
                    actions: [
                        ItemAction(id: localKey, title: "立即识字", presentation: .dismissThenRun, symbol: "bolt.fill") {
                            openOCR(OCRRequest(source: .image(image), engine: .local, mode: .text, autoCopy: true, immediateCopyOnly: true))
                        },
                        ItemAction(id: "\(localKey).window", title: "在 OCR 窗口打开", presentation: .openWindow, symbol: "macwindow") {
                            openOCR(OCRRequest(source: .image(image), engine: .local, mode: .text, autoCopy: true, immediateCopyOnly: false))
                        }
                    ],
                    keyword: "ocr"
                ),
                ["ocr", "local", "vision", "offline", "本地", "离线", "快速", "识字"]
            ))

            let markdownKey = "content:ocr.ai.markdown"
            candidates.append((
                SearchItem(
                    id: markdownKey,
                    providerID: "content",
                    group: .tool,
                    title: "AI 还原 Markdown",
                    subtitle: "还原表格、LaTeX 数学公式与代码块缩进",
                    icon: .symbol(name: "doc.richtext", tint: .purple),
                    score: 980,
                    canonicalKey: markdownKey,
                    actions: [
                        ItemAction(id: markdownKey, title: "还原 Markdown", presentation: .openWindow, symbol: "doc.richtext") {
                            openOCR(OCRRequest(source: .image(image), engine: .ai, mode: .markdown, autoCopy: true))
                        }
                    ],
                    keyword: "md"
                ),
                ["ocr", "md", "markdown", "table", "latex", "表格", "公式", "代码"]
            ))

            let translateKey = "content:ocr.ai.translate"
            let targetName = Locale(identifier: "zh_CN").localizedString(forIdentifier: settings.translationTarget) ?? settings.translationTarget
            candidates.append((
                SearchItem(
                    id: translateKey,
                    providerID: "content",
                    group: .tool,
                    title: "AI 识图并翻译",
                    subtitle: "提取图片文字并翻译为\(targetName)",
                    icon: .symbol(name: "character.bubble", tint: .teal),
                    score: 970,
                    canonicalKey: translateKey,
                    actions: [
                        ItemAction(id: translateKey, title: "识图翻译", presentation: .openWindow, symbol: "character.bubble") {
                            openOCR(OCRRequest(source: .image(image), engine: .ai, mode: .translate, autoCopy: true))
                        }
                    ],
                    keyword: "tr"
                ),
                ["ocr", "tr", "translate", "翻译", "识图翻译"]
            ))
        }

        if let openAI {
            let askKey = "content:ai.ask.image"
            candidates.append((
                SearchItem(
                    id: askKey,
                    providerID: "content",
                    group: .tool,
                    title: "带图问 AI",
                    subtitle: "预填图片到 AI 快问窗口，输入问题后再发送",
                    icon: .symbol(name: "bubble.left.and.text.bubble.right", tint: .blue),
                    score: 960,
                    canonicalKey: askKey,
                    actions: [
                        ItemAction(id: askKey, title: "带图提问", presentation: .openWindow, symbol: "sparkles") {
                            openAI(QuickAIRequest(title: "带图问 AI", prompt: "", systemPrompt: nil, autoSend: false, consumerID: nil, images: [image]))
                        }
                    ],
                    keyword: "ai"
                ),
                ["ai", "ask", "chat", "问", "提问", "图片", "大模型"]
            ))
        }

        appendNoteActions(for: image, into: &candidates)
        appendImageUtilityActions(for: image, into: &candidates)

        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return candidates.filter { item, aliases in
            normalized.isEmpty || ([item.title, item.keyword ?? ""] + aliases).contains {
                $0.lowercased().contains(normalized)
            }
        }.map(\.0)
    }

    private func appendNoteActions(for text: String, into candidates: inout [(SearchItem, [String])]) {
        guard let noteOpener, settings.isProviderEnabled(ProviderID.notes.rawValue) else { return }
        let dailyTitle = LocalNoteStore.dailyNoteTitle()
        let captureKey = "content:notes.capture"
        let captureItem = SearchItem(
            id: captureKey,
            providerID: "content",
            group: .tool,
            title: "追加到今日速记",
            subtitle: "直接写入「\(dailyTitle)」，不打断当前窗口",
            icon: .symbol(name: "text.append", tint: .amber),
            score: 990 - Double(candidates.count),
            canonicalKey: captureKey,
            actions: [ItemAction(id: captureKey, title: "追加速记", symbol: "text.append") { [settings, noteOpener, feedback] in
                guard settings.isProviderEnabled(ProviderID.notes.rawValue) else {
                    feedback.show("便笺已停用，请先在设置中启用")
                    return
                }
                let record = try noteOpener.quickCapture(text)
                feedback.show("已记入「\(record.title)」")
            }],
            keyword: "note"
        )
        candidates.append((captureItem, ["note", "notes", "便笺", "笔记", "速记", "capture"]))

        let createKey = "content:notes.create"
        let createItem = SearchItem(
            id: createKey,
            providerID: "content",
            group: .tool,
            title: "存为新便笺",
            subtitle: "带入原文并打开便笺窗口",
            icon: .symbol(name: "note.text.badge.plus", tint: .amber),
            score: 990 - Double(candidates.count),
            canonicalKey: createKey,
            actions: [ItemAction(id: createKey, title: "存为便笺", presentation: .openWindow, symbol: "note.text.badge.plus") { [settings, noteOpener, feedback] in
                guard settings.isProviderEnabled(ProviderID.notes.rawValue) else {
                    feedback.show("便笺已停用，请先在设置中启用")
                    return
                }
                noteOpener.createNote(with: text)
            }],
            keyword: "note"
        )
        candidates.append((createItem, ["note", "notes", "便笺", "笔记", "新建"]))
    }

    private func appendNoteActions(for image: AIImageAttachment, into candidates: inout [(SearchItem, [String])]) {
        guard let noteOpener, settings.isProviderEnabled(ProviderID.notes.rawValue) else { return }
        let dailyTitle = LocalNoteStore.dailyNoteTitle()
        let captureKey = "content:notes.capture.image"
        let captureItem = SearchItem(
            id: captureKey,
            providerID: "content",
            group: .tool,
            title: "追加截图到今日速记",
            subtitle: "将截图写入「\(dailyTitle)」，不打断当前窗口",
            icon: .symbol(name: "photo.badge.plus", tint: .amber),
            score: 955,
            canonicalKey: captureKey,
            actions: [ItemAction(id: captureKey, title: "追加截图", symbol: "photo.badge.plus") { [settings, noteOpener, feedback] in
                guard settings.isProviderEnabled(ProviderID.notes.rawValue) else {
                    feedback.show("便笺已停用，请先在设置中启用")
                    return
                }
                let record = try noteOpener.quickCapture(imageData: image.data, caption: nil)
                feedback.show("已将截图记入「\(record.title)」")
            }],
            keyword: "note"
        )
        candidates.append((captureItem, ["note", "notes", "便笺", "笔记", "速记", "capture", "保存", "截图", "图片"]))

        let createKey = "content:notes.create.image"
        let createItem = SearchItem(
            id: createKey,
            providerID: "content",
            group: .tool,
            title: "存为新便笺",
            subtitle: "带入这张截图并打开便笺窗口",
            icon: .symbol(name: "note.text.badge.plus", tint: .amber),
            score: 950,
            canonicalKey: createKey,
            actions: [ItemAction(id: createKey, title: "存为便笺", presentation: .openWindow, symbol: "note.text.badge.plus") { [settings, noteOpener, feedback] in
                guard settings.isProviderEnabled(ProviderID.notes.rawValue) else {
                    feedback.show("便笺已停用，请先在设置中启用")
                    return
                }
                noteOpener.createNote(withImageData: image.data, caption: nil)
            }],
            keyword: "note"
        )
        candidates.append((createItem, ["note", "notes", "便笺", "笔记", "新建", "保存", "截图", "图片"]))
    }

    private func detectQRCodesCached(for image: AIImageAttachment) -> [String] {
        if let cached = cachedQRDetection, cached.imageID == image.id {
            return cached.payloads
        }
        let detected = ImageQRCodeDetector.detect(in: image.data)
        cachedQRDetection = (image.id, detected)
        return detected
    }

    private func appendQRCodeActions(for image: AIImageAttachment, into candidates: inout [(SearchItem, [String])]) {
        let payloads = detectQRCodesCached(for: image)
        for (index, payload) in payloads.prefix(2).enumerated() {
            let preview = payload.count > 72 ? String(payload.prefix(72)) + "…" : payload
            let qrKey = "content:image.qr.\(index)"
            var actions: [ItemAction] = []
            let title: String
            if let url = ContentDescriptor.webURL(in: payload) {
                title = "打开二维码链接"
                actions.append(ItemAction(id: "\(qrKey).open", title: "在浏览器打开", symbol: "safari") { [urlOpener] in
                    try urlOpener.open(url)
                })
                if let clipboard {
                    actions.append(ItemAction(id: "\(qrKey).copy", title: "复制二维码链接", symbol: "doc.on.doc") { [feedback] in
                        clipboard.writeString(payload)
                        feedback.show("已复制二维码链接")
                    })
                }
            } else {
                title = "复制二维码内容"
                if let clipboard {
                    actions.append(ItemAction(id: "\(qrKey).copy", title: "复制二维码内容", symbol: "doc.on.doc") { [feedback] in
                        clipboard.writeString(payload)
                        feedback.show("已复制二维码内容")
                    })
                }
            }
            if let noteOpener, settings.isProviderEnabled(ProviderID.notes.rawValue) {
                actions.append(ItemAction(id: "\(qrKey).note", title: "追加二维码内容到今日速记", symbol: "text.append") { [feedback] in
                    let record = try noteOpener.quickCapture(payload)
                    feedback.show("已记入「\(record.title)」")
                })
            }
            guard !actions.isEmpty else { continue }
            let item = SearchItem(
                id: qrKey,
                providerID: "content",
                group: .tool,
                title: title,
                subtitle: preview,
                icon: .symbol(name: "qrcode.viewfinder", tint: .green),
                score: 1020 - Double(index),
                canonicalKey: qrKey,
                actions: actions,
                keyword: "qr"
            )
            candidates.append((item, ["qr", "qrcode", "二维码", "扫码", "扫描", "链接", payload]))
        }
    }

    private func appendImageUtilityActions(for image: AIImageAttachment, into candidates: inout [(SearchItem, [String])]) {
        if settings.isProviderEnabled(ProviderID.text.rawValue), let clipboard {
            let b64Key = "content:image.base64"
            let b64Item = SearchItem(
                id: b64Key,
                providerID: "content",
                group: .tool,
                title: "复制图片 Base64 (Data URL)",
                subtitle: "生成 data:\(image.mimeType);base64,…，可直接用于 HTML / CSS / API",
                icon: .symbol(name: "chevron.left.forwardslash.chevron.right", tint: .indigo),
                score: 945,
                canonicalKey: b64Key,
                actions: [
                    ItemAction(id: "\(b64Key).dataurl", title: "复制 Data URL", symbol: "doc.on.doc") { [feedback] in
                        clipboard.writeString(image.dataURL)
                        feedback.show("已复制图片 Base64 Data URL")
                    },
                    ItemAction(id: "\(b64Key).raw", title: "复制纯 Base64 字符串", symbol: "doc.on.doc") { [feedback] in
                        clipboard.writeString(image.data.base64EncodedString())
                        feedback.show("已复制图片 Base64")
                    },
                    ItemAction(id: "\(b64Key).tool", title: "在 Base64 工具中查看", presentation: .openWindow, symbol: "macwindow") { [toolOpener] in
                        toolOpener.openTool(ToolOpenRequest(kind: .base64, mode: "decode", input: image.data.base64EncodedString()))
                    }
                ],
                keyword: "b64"
            )
            candidates.append((b64Item, ["b64", "base64", "dataurl", "编码", "图片转base64"]))
        }

        let ext = Self.fileExtension(for: image.mimeType)
        let saveKey = "content:image.save.desktop"
        var saveActions: [ItemAction] = [
            ItemAction(id: "\(saveKey).write", title: "保存到桌面", symbol: "square.and.arrow.down") { [desktopDirectory, feedback] in
                let savedURL = try Self.writeScreenshot(image.data, extension: ext, to: desktopDirectory())
                feedback.show("已保存到桌面：\(savedURL.lastPathComponent)")
            }
        ]
        if let revealFile {
            saveActions.append(
                ItemAction(id: "\(saveKey).reveal", title: "保存到桌面并在访达显示", symbol: "folder") { [desktopDirectory, feedback] in
                    let savedURL = try Self.writeScreenshot(image.data, extension: ext, to: desktopDirectory())
                    revealFile(savedURL)
                    feedback.show("已保存并定位：\(savedURL.lastPathComponent)")
                }
            )
        }
        let saveItem = SearchItem(
            id: saveKey,
            providerID: "content",
            group: .tool,
            title: "保存截图到桌面",
            subtitle: revealFile != nil ? "保存为 ~/Desktop/截图-时间戳.\(ext)，⌘↵ 保存并在访达显示" : "保存为 ~/Desktop/截图-时间戳.\(ext)",
            icon: .symbol(name: "square.and.arrow.down", tint: .teal),
            score: 940,
            canonicalKey: saveKey,
            actions: saveActions,
            keyword: "save"
        )
        candidates.append((saveItem, ["save", "desktop", "file", "保存", "桌面", "导出", "下载", "截图"]))
    }

    private static func fileExtension(for mimeType: String) -> String {
        switch mimeType.lowercased() {
        case "image/jpeg", "image/jpg": "jpg"
        case "image/webp": "webp"
        case "image/gif": "gif"
        default: "png"
        }
    }

    private static func writeScreenshot(_ data: Data, extension ext: String, to directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date())
        let stamp = String(
            format: "%04d%02d%02d-%02d%02d%02d",
            components.year ?? 1970,
            components.month ?? 1,
            components.day ?? 1,
            components.hour ?? 0,
            components.minute ?? 0,
            components.second ?? 0
        )
        let baseName = "截图-\(stamp)"
        var candidate = directory.appendingPathComponent("\(baseName).\(ext)")
        var suffix = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(baseName)-\(suffix).\(ext)")
            suffix += 1
        }
        try data.write(to: candidate, options: .atomic)
        return candidate
    }

    private func appendAIAction(for text: String, into candidates: inout [(SearchItem, [String])]) {
        guard let openAI else { return }
        let key = "content:ai.ask"
        let item = SearchItem(
            id: key,
            providerID: "content",
            group: .tool,
            title: "问 AI（预填到 AI 窗口）",
            subtitle: "带入原文到 AI 窗口，由你确认后再发送",
            icon: .symbol(name: "sparkles", tint: .blue),
            score: 990 - Double(candidates.count),
            canonicalKey: key,
            actions: [
                ItemAction(id: key, title: "在 AI 窗口中提问", presentation: .openWindow, symbol: "sparkles") {
                    openAI(QuickAIRequest(title: "AI 对话", prompt: text, systemPrompt: nil, autoSend: false, consumerID: nil))
                }
            ],
            keyword: "ai"
        )
        candidates.append((item, ["ai", "ask", "chat", "问", "提问", "大模型"]))
    }

    private func appendJSONActions(for text: String, into candidates: inout [(SearchItem, [String])]) {
        guard settings.isProviderEnabled(ProviderID.text.rawValue) else { return }
        let key = "content:json"
        var actions: [ItemAction] = [
            ItemAction(id: key, title: "打开 JSON 工具", presentation: .openWindow, symbol: "curlybraces") { [settings, toolOpener, feedback] in
                guard settings.isProviderEnabled(ProviderID.text.rawValue) else {
                    feedback.show("文本工具已停用，请先在设置中启用")
                    return
                }
                toolOpener.openTool(ToolOpenRequest(kind: .json, mode: "format", input: text))
            }
        ]
        if let clipboard {
            actions.append(
                ItemAction(id: "content:json.formatCopy", title: "格式化并复制", presentation: .dismissThenRun, symbol: "doc.on.doc") { [settings, clipboard, feedback] in
                    guard settings.isProviderEnabled(ProviderID.text.rawValue) else {
                        feedback.show("文本工具已停用，请先在设置中启用")
                        return
                    }
                    let formatted = try TextTransformers.formatJSON(text, pretty: true)
                    clipboard.writeString(formatted)
                    feedback.show("已格式化并复制 JSON")
                }
            )
        }
        let subtitle = clipboard != nil ? "在 JSON 工作台打开 · ⌘↵ 格式化并复制" : "带入原文，在独立窗口中编辑和处理"
        let item = SearchItem(
            id: key,
            providerID: "content",
            group: .tool,
            title: "打开 JSON 工具",
            subtitle: subtitle,
            icon: ToolKind.json.icon,
            score: 1000,
            canonicalKey: key,
            actions: actions,
            keyword: "json"
        )
        candidates.append((item, ["json", "format", "pretty", "格式化", "复制"]))
    }

    private func appendReadableBase64Action(for text: String, into candidates: inout [(SearchItem, [String])]) {
        guard settings.isProviderEnabled(ProviderID.text.rawValue),
              let clipboard,
              let decoded = TextTransformers.decodeReadableBase64(text) else {
            return
        }
        let compactDecoded = decoded
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let preview = compactDecoded.count > 64 ? String(compactDecoded.prefix(64)) + "…" : compactDecoded
        let key = "content:base64.decode.copy"
        let item = SearchItem(
            id: key,
            providerID: "content",
            group: .tool,
            title: "复制 Base64 解码结果",
            subtitle: "解码预览：\(preview) · ⌘↵ 打开解码工作台",
            icon: .glyph(text: "64", tint: .sage),
            score: 1010,
            canonicalKey: key,
            actions: [
                ItemAction(id: key, title: "复制解码结果", presentation: .dismissThenRun, symbol: "doc.on.doc") { [settings, clipboard, feedback] in
                    guard settings.isProviderEnabled(ProviderID.text.rawValue) else {
                        feedback.show("文本工具已停用，请先在设置中启用")
                        return
                    }
                    clipboard.writeString(decoded)
                    feedback.show("已复制 Base64 解码结果")
                },
                ItemAction(id: "content:base64.decode.open", title: "在 Base64 工具中打开", presentation: .openWindow, symbol: "macwindow") { [settings, toolOpener, feedback] in
                    guard settings.isProviderEnabled(ProviderID.text.rawValue) else {
                        feedback.show("文本工具已停用，请先在设置中启用")
                        return
                    }
                    toolOpener.openTool(ToolOpenRequest(kind: .base64, mode: "decode", input: text))
                }
            ],
            keyword: "b64d"
        )
        candidates.append((item, ["b64", "b64d", "base64", "decode", "解码", "复制", preview]))
    }

    private func appendTool(
        _ kind: ToolKind, mode: String, title: String, keyword: String, input: String,
        into candidates: inout [(SearchItem, [String])]
    ) {
        let providerID = kind == .translation ? ProviderID.translation.rawValue : ProviderID.text.rawValue
        guard settings.isProviderEnabled(providerID) else { return }
        let suffix = kind == .json || kind == .translation ? kind.rawValue : "\(kind.rawValue).\(mode)"
        let key = "content:\(suffix)"
        let item = SearchItem(
            id: key, providerID: "content", group: .tool, title: title,
            subtitle: kind == .translation ? "带入原文，在独立窗口中发起翻译" : "带入原文，在独立窗口中编辑和处理",
            icon: kind.icon, score: 990 - Double(candidates.count), canonicalKey: key,
            actions: [ItemAction(id: key, title: "打开工具窗口", presentation: .openWindow) { [settings, toolOpener, feedback] in
                guard settings.isProviderEnabled(providerID) else {
                    feedback.show("\(kind == .translation ? "翻译" : "文本工具")已停用，请先在设置中启用")
                    return
                }
                toolOpener.openTool(ToolOpenRequest(kind: kind, mode: mode, input: input))
            }], keyword: keyword
        )
        let aliases: [String] = switch kind {
        case .translation: ["translate", "translation"]
        case .timestamp: ["ts", "timestamp", "time", "时间", "时间戳"]
        default: [kind.rawValue, mode]
        }
        candidates.append((item, aliases))
    }
}
