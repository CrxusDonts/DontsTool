import Foundation

/// Describes deliberately supplied content with a bounded preview without retaining unbounded source text.
public struct ContentDescriptor: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case json
        case url
        case timestamp
        case image
        case text
    }

    private static let compactPreviewLimit = 180

    public let kind: Kind
    public let displayTitle: String
    public let summary: String
    public let preview: String
    public let lineCount: Int
    public let characterCount: Int
    public let isTruncatedForCompactPreview: Bool
    public let timestampHint: String?
    public let base64DecodedPreview: String?

    public var inlineHint: String? {
        timestampHint ?? base64DecodedPreview
    }

    public init?(text: String, timeZone: TimeZone = .current) {
        guard text.utf8.count <= ToolOperations.textByteLimit else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let countLines = max(1, lines.count)
        lineCount = countLines
        characterCount = text.count

        if (trimmed.first == "{" || trimmed.first == "["),
           (try? JSONDocument.parse(trimmed)) != nil {
            kind = .json
            displayTitle = "JSON 内容"
            timestampHint = nil
            base64DecodedPreview = nil
        } else if Self.webURL(in: trimmed) != nil {
            kind = .url
            displayTitle = "网页链接"
            timestampHint = nil
            base64DecodedPreview = nil
        } else if let detected = ToolOperations.detectTimestamp(in: trimmed, timeZone: timeZone) {
            kind = .timestamp
            displayTitle = detected.kind.displayName
            if detected.kind.isUnixTimestamp {
                timestampHint = detected.result.compactLocalDateTime
            } else {
                timestampHint = "\(detected.result.seconds) 秒"
            }
            base64DecodedPreview = nil
        } else {
            kind = .text
            displayTitle = "文本内容"
            timestampHint = nil
            if let decoded = TextTransformers.decodeReadableBase64(trimmed) {
                base64DecodedPreview = Self.makeCompactPreview(from: decoded.trimmingCharacters(in: .whitespacesAndNewlines)).text
            } else {
                base64DecodedPreview = nil
            }
        }

        if countLines > 1 {
            summary = "\(countLines) 行 · \(text.count) 个字符"
        } else {
            summary = "\(text.count) 个字符"
        }

        let compact = Self.makeCompactPreview(from: trimmed)
        preview = compact.text
        isTruncatedForCompactPreview = compact.truncated || countLines > 1
    }

    public init?(image: AIImageAttachment) {
        guard !image.data.isEmpty, image.data.count <= AIImageAttachment.maxByteLimit else { return nil }
        kind = .image
        displayTitle = "截图图片"
        summary = image.sizeSummary
        preview = "点击或按 Tab 展开大图预览"
        lineCount = 1
        characterCount = 0
        isTruncatedForCompactPreview = true
        timestampHint = nil
        base64DecodedPreview = nil
    }

    private static func makeCompactPreview(from trimmed: String) -> (text: String, truncated: Bool) {
        var result = ""
        result.reserveCapacity(min(trimmed.count, compactPreviewLimit + 1))
        var pendingSpace = false
        var truncated = false

        for scalar in trimmed.unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                pendingSpace = !result.isEmpty
                continue
            }
            if pendingSpace {
                if result.count + 1 >= compactPreviewLimit {
                    truncated = true
                    break
                }
                result.append(" ")
                pendingSpace = false
            }
            if result.count >= compactPreviewLimit {
                truncated = true
                break
            }
            result.unicodeScalars.append(scalar)
        }
        if truncated {
            result.append("…")
        }
        return (result, truncated)
    }

    static func webURL(in text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: \.isWhitespace),
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              let host = url.host, !host.isEmpty else { return nil }
        return url
    }
}
