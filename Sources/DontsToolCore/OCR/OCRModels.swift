import Foundation

public enum OCREngine: String, CaseIterable, Codable, Identifiable, Sendable {
    case ai
    case local

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ai: "AI 视觉"
        case .local: "本地离线"
        }
    }
}

public enum OCRMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case text
    case markdown
    case translate

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .text: "纯文本"
        case .markdown: "Markdown"
        case .translate: "翻译"
        }
    }

    public var systemPrompt: String {
        switch self {
        case .text:
            return """
            你是精准的 OCR 识图引擎。请完整提取图片中的所有可见文字，忠实保留原有段落与换行结构。
            只输出提取后的文字本身，不要补充任何寒暄、解释或额外的 Markdown 代码围栏。
            """
        case .markdown:
            return """
            你是精准的文档结构化 OCR 引擎。请将图片内容还原为干净标准的 Markdown：
            - 标题、列表、加粗与段落保持原貌；
            - 表格还原为标准 Markdown 表格；
            - 数学公式使用 LaTeX（行内 `$...$`，独立公式 `$$...$$`）；
            - 代码片段使用带语言标注的代码块并保持准确缩进。
            只输出还原后的 Markdown 内容本身，不要添加任何寒暄或说明。
            """
        case .translate:
            return """
            你是精准的识图翻译引擎。请提取图片中的全部文字并自然准确地翻译为目标语言，保留原有分段与列表排版。
            只输出译文内容本身，不要附加原文、寒暄或多余说明。
            """
        }
    }

    public func userPrompt(targetLanguage: String = "zh-Hans") -> String {
        switch self {
        case .text:
            return "请提取这张图片中的全部文字。"
        case .markdown:
            return "请将这张图片中的内容精准还原为 Markdown（保留表格、公式与代码块）。"
        case .translate:
            let targetName = Locale(identifier: "zh_CN").localizedString(forIdentifier: targetLanguage) ?? targetLanguage
            return "请提取图片中的文字并翻译为\(targetName)。"
        }
    }
}

public enum OCRImageSource: Equatable, Sendable {
    case image(AIImageAttachment)
    case clipboard
    case capture
    case file(URL)
    case empty
}

public struct OCRRequest: Equatable, Sendable {
    public let source: OCRImageSource
    public let engine: OCREngine
    public let mode: OCRMode
    public let autoCopy: Bool
    public let consumerID: String?
    public let immediateCopyOnly: Bool

    public init(
        source: OCRImageSource = .empty,
        engine: OCREngine = .ai,
        mode: OCRMode = .text,
        autoCopy: Bool = true,
        consumerID: String? = AIConsumerID.ocrPlugin,
        immediateCopyOnly: Bool = false
    ) {
        self.source = source
        self.engine = engine
        self.mode = mode
        self.autoCopy = autoCopy
        self.consumerID = consumerID
        self.immediateCopyOnly = immediateCopyOnly
    }
}
