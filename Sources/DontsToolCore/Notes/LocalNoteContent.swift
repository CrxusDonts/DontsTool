import Foundation

public struct LocalNoteContent: Codable, Equatable, Sendable {
    public var json: String
    public var markdown: String
    public var plainText: String

    public init(json: String, markdown: String, plainText: String) {
        self.json = json
        self.markdown = markdown
        self.plainText = plainText
    }

    public static let empty = LocalNoteContent(
        json: "{\"type\":\"doc\",\"content\":[{\"type\":\"paragraph\"}]}",
        markdown: "",
        plainText: ""
    )

    /// 从纯文本生成可无损载入 ProseMirror/Tiptap 的文档内容。
    public static func plainText(_ text: String) -> LocalNoteContent {
        let normalized = normalizeLineEndings(text)
        guard !normalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .empty }
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let blocks = lines.map(paragraphBlock(for:))
        guard let encoded = encodeDocument(blocks: blocks) else { return .empty }
        return LocalNoteContent(
            json: encoded,
            markdown: lines.joined(separator: "\n\n"),
            plainText: normalized
        )
    }

    /// 在现有便笺末尾追加一条带可选时间戳的记录，保留已有富文本节点与图片。
    public func appending(entry text: String, timestamp: String? = nil) -> LocalNoteContent {
        let normalized = Self.normalizeLineEndings(text)
        let trimmed = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return self }

        let existingRoot = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
        var blocks = (existingRoot?["content"] as? [[String: Any]]) ?? []
        let hasMeaningfulText = !plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasMedia = json.contains("\"image\"")
        let hasExistingContent = hasMeaningfulText || hasMedia
        if !hasExistingContent {
            blocks = []
        }

        let lines = trimmed.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let entryPlain: String
        let entryMarkdown: String
        if lines.count == 1 {
            let line = timestamp.map { "[\($0)] \(lines[0])" } ?? lines[0]
            blocks.append(Self.paragraphBlock(for: line))
            entryPlain = line
            entryMarkdown = line
        } else {
            if let timestamp {
                blocks.append(Self.paragraphBlock(for: "[\(timestamp)]"))
            }
            blocks.append(contentsOf: lines.map(Self.paragraphBlock(for:)))
            entryPlain = timestamp.map { "[\($0)]\n\(trimmed)" } ?? trimmed
            entryMarkdown = (timestamp.map { "[\($0)]\n\n" } ?? "") + lines.joined(separator: "\n\n")
        }

        guard let encoded = Self.encodeDocument(blocks: blocks) else { return self }
        let nextPlain = hasMeaningfulText ? "\(plainText)\n\n\(entryPlain)" : entryPlain
        let existingMarkdownTrimmed = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextMarkdown = existingMarkdownTrimmed.isEmpty ? entryMarkdown : "\(markdown)\n\n\(entryMarkdown)"
        return LocalNoteContent(json: encoded, markdown: nextMarkdown, plainText: nextPlain)
    }

    /// 在现有便笺末尾追加图片附件（可选时间戳与附带文字），保留已有富文本节点与图片。
    public func appending(
        imageRelativePath: String,
        alt: String = "截图",
        timestamp: String? = nil,
        caption: String? = nil,
        appendTrailingParagraph: Bool = true
    ) -> LocalNoteContent {
        let trimmedCaption = caption.map { Self.normalizeLineEndings($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        let safeAlt = alt.replacingOccurrences(of: "]", with: " ")

        let existingRoot = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
        var blocks = (existingRoot?["content"] as? [[String: Any]]) ?? []
        let hasMeaningfulText = !plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasMedia = json.contains("\"image\"")
        if !hasMeaningfulText && !hasMedia {
            blocks = []
        }

        var markdownParts: [String] = []
        var plainParts: [String] = []

        if let timestamp {
            let stamp = "[\(timestamp)]"
            blocks.append(Self.paragraphBlock(for: stamp))
            markdownParts.append(stamp)
            plainParts.append(stamp)
        }

        blocks.append([
            "type": "image",
            "attrs": [
                "src": imageRelativePath,
                "alt": safeAlt
            ]
        ])
        markdownParts.append("![\(safeAlt)](\(imageRelativePath))")

        if !trimmedCaption.isEmpty {
            let lines = trimmedCaption.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            blocks.append(contentsOf: lines.map(Self.paragraphBlock(for:)))
            markdownParts.append(lines.joined(separator: "\n\n"))
            plainParts.append(trimmedCaption)
        }

        if appendTrailingParagraph {
            blocks.append(["type": "paragraph"])
        }

        guard let encoded = Self.encodeDocument(blocks: blocks) else { return self }
        let entryMarkdown = markdownParts.joined(separator: "\n\n")
        let existingMarkdownTrimmed = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextMarkdown = existingMarkdownTrimmed.isEmpty ? entryMarkdown : "\(markdown)\n\n\(entryMarkdown)"

        let entryPlain = plainParts.joined(separator: "\n")
        let nextPlain: String
        if entryPlain.isEmpty {
            nextPlain = plainText
        } else {
            nextPlain = hasMeaningfulText ? "\(plainText)\n\n\(entryPlain)" : entryPlain
        }
        return LocalNoteContent(json: encoded, markdown: nextMarkdown, plainText: nextPlain)
    }

    private static func normalizeLineEndings(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private static func paragraphBlock(for line: String) -> [String: Any] {
        if line.isEmpty {
            return ["type": "paragraph"]
        }
        return ["type": "paragraph", "content": [["type": "text", "text": line]]]
    }

    private static func encodeDocument(blocks: [[String: Any]]) -> String? {
        let doc: [String: Any] = ["type": "doc", "content": blocks.isEmpty ? [["type": "paragraph"]] : blocks]
        guard let data = try? JSONSerialization.data(withJSONObject: doc, options: [.sortedKeys, .withoutEscapingSlashes]) else {
            return nil
        }
        return String(decoding: data, as: UTF8.self)
    }
}
