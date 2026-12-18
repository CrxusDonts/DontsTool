import Foundation

public enum TimestampUnit: String, CaseIterable, Sendable {
    case automatic = "自动"
    case seconds = "秒"
    case milliseconds = "毫秒"
    case microseconds = "微秒"
}

public enum DetectedTimestampKind: Equatable, Sendable {
    case unixSeconds
    case unixMilliseconds
    case unixMicroseconds
    case dateTime

    public var displayName: String {
        switch self {
        case .unixSeconds: "秒级时间戳"
        case .unixMilliseconds: "毫秒时间戳"
        case .unixMicroseconds: "微秒时间戳"
        case .dateTime: "日期时间"
        }
    }

    public var isUnixTimestamp: Bool {
        switch self {
        case .unixSeconds, .unixMilliseconds, .unixMicroseconds: true
        case .dateTime: false
        }
    }
}

public struct TimestampResult: Equatable, Sendable {
    public let seconds: String
    public let milliseconds: String
    public let microseconds: String
    public let date: String
    public let localDateTime: String
    public let iso8601UTC: String
    public let rfc2822: String
    public let weekday: String
    public let epochSeconds: TimeInterval

    public var text: String { "秒：\(seconds)\n毫秒：\(milliseconds)\n日期：\(date)" }

    public var compactLocalDateTime: String {
        let remainder = milliseconds.suffix(3)
        if remainder != "000" && milliseconds.count >= 4 {
            return "\(localDateTime).\(remainder)"
        }
        return localDateTime
    }
}

public struct DetectedTimestamp: Equatable, Sendable {
    public let kind: DetectedTimestampKind
    public let result: TimestampResult
    public let date: Date
}

public enum ToolOperations {
    public static let textByteLimit = 2 * 1024 * 1024
    public static func checkSize(_ input: String) throws {
        guard input.utf8.count <= textByteLimit else { throw ActionError.invalidInput("文本超过 2 MiB 限制") }
        try Task.checkCancellation()
    }
    public static func base64(_ input: String, decode: Bool, urlSafe: Bool = false) throws -> String {
        try checkSize(input)
        if !decode {
            let output = Data(input.utf8).base64EncodedString()
            return urlSafe ? output.replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_") : output
        }
        var text = input.filter { !$0.isWhitespace }
        if urlSafe { text = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/") }
        guard text.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 43 || $0 == 47 || $0 == 61 }) else {
            throw ActionError.invalidInput("Base64 包含非法字符，请检查编码模式")
        }
        let content = text.prefix(while: { $0 != "=" })
        let padding = text.count - content.count
        guard padding <= 2, text.suffix(padding).allSatisfy({ $0 == "=" }), content.count % 4 != 1,
              padding == 0 || (text.count % 4 == 0 && padding == (4 - content.count % 4) % 4) else {
            throw ActionError.invalidInput("Base64 的长度或末尾填充不正确")
        }
        if padding == 0 { text += String(repeating: "=", count: (4 - text.count % 4) % 4) }
        guard let data = Data(base64Encoded: text) else { throw ActionError.invalidInput("不是有效的 Base64") }
        guard let result = String(data: data, encoding: .utf8) else { throw ActionError.invalidInput("解码结果不是 UTF-8 文本；此工具处理文本内容") }
        return result
    }
    public static func url(_ input: String, decode: Bool, form: Bool = false) throws -> String {
        try checkSize(input)
        if decode { return try TextTransformers.urlDecode(form ? input.replacingOccurrences(of: "+", with: " ") : input) }
        let result = try TextTransformers.urlEncode(input)
        return form ? result.replacingOccurrences(of: "%20", with: "+") : result
    }
    public static let uuidCountRange = 1...1000
    public static let uuidCountPresets = [1, 5, 10, 20]

    public static func validatedUUIDCount(from rawValue: String) throws -> Int {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let count = Int(trimmed), uuidCountRange.contains(count) else {
            throw ActionError.invalidInput("数量应为 1–1000 的整数")
        }
        return count
    }

    public static func uuids(count: Int, uppercase: Bool, hyphens: Bool) throws -> [String] {
        guard uuidCountRange.contains(count) else { throw ActionError.invalidInput("数量应为 1–1000 的整数") }
        return try (0..<count).map { _ in
            try Task.checkCancellation()
            var value = UUID().uuidString
            if !uppercase { value = value.lowercased() }
            if !hyphens { value = value.replacingOccurrences(of: "-", with: "") }
            return value
        }
    }

    /// 严格识别用户直接输入或粘贴的时间戳 / 日期文本，避免把普通短数字误判为时间戳。
    public static func detectTimestamp(
        in input: String,
        timeZone: TimeZone = .current,
        now: Date = Date()
    ) -> DetectedTimestamp? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= 64 else { return nil }

        // 1) 纯整数 10/13/16 位 Unix 时间戳（允许正负号，避免 1e... / 小数 / 普通短数字）
        let digits = text.first == "-" || text.first == "+" ? text.dropFirst() : text[...]
        if !digits.isEmpty, digits.utf8.allSatisfy({ (48...57).contains($0) }) {
            let count = digits.utf8.count
            let kind: DetectedTimestampKind
            let unit: TimestampUnit
            switch count {
            case 10:
                kind = .unixSeconds
                unit = .seconds
            case 13:
                kind = .unixMilliseconds
                unit = .milliseconds
            case 16:
                kind = .unixMicroseconds
                unit = .microseconds
            default:
                return nil
            }
            guard let result = try? timestamps(text, unit: unit, timeZone: timeZone, now: now) else { return nil }
            return DetectedTimestamp(kind: kind, result: result, date: Date(timeIntervalSince1970: result.epochSeconds))
        }

        // 2) 严格日期时间格式（ISO 8601、yyyy-MM-dd HH:mm:ss(.SSS)、yyyy-MM-dd、yyyy/MM/dd...）
        guard let parsed = parseStrictDate(text, timeZone: timeZone) else { return nil }
        let result = buildTimestampResult(for: parsed, timeZone: timeZone)
        return DetectedTimestamp(kind: .dateTime, result: result, date: parsed)
    }

    public static func timestamps(
        _ input: String,
        unit: TimestampUnit = .automatic,
        timeZone: TimeZone = .current,
        now: Date = Date()
    ) throws -> TimestampResult {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let date: Date
        if text.isEmpty {
            date = now
        } else if let numeric = Double(text), numeric.isFinite {
            let selected: TimestampUnit
            if unit == .automatic {
                let digits = text.first == "-" || text.first == "+" ? text.dropFirst() : text[...]
                let count = digits.utf8.count
                guard digits.utf8.allSatisfy({ (48...57).contains($0) }),
                      count == 10 || count == 13 || count == 16 else {
                    throw ActionError.invalidInput("请明确选择单位；自动识别仅支持 10 位秒、13 位毫秒或 16 位微秒时间戳")
                }
                selected = count == 10 ? .seconds : (count == 13 ? .milliseconds : .microseconds)
            } else {
                selected = unit
            }
            let seconds: Double
            switch selected {
            case .milliseconds: seconds = numeric / 1_000
            case .microseconds: seconds = numeric / 1_000_000
            case .seconds, .automatic: seconds = numeric
            }
            guard abs(seconds) <= 253402300799 else { throw ActionError.invalidInput("时间超出支持范围") }
            date = Date(timeIntervalSince1970: seconds)
        } else {
            guard let parsed = parseStrictDate(text, timeZone: timeZone) else {
                throw ActionError.invalidInput("日期无效；支持 yyyy-MM-dd HH:mm:ss、yyyy-MM-dd 或带时区的 ISO 8601")
            }
            date = parsed
        }
        guard date.timeIntervalSince1970.isFinite, abs(date.timeIntervalSince1970) <= 253402300799 else {
            throw ActionError.invalidInput("时间超出支持范围")
        }
        return buildTimestampResult(for: date, timeZone: timeZone)
    }

    public static func relativeDescription(from date: Date, relativeTo now: Date = Date()) -> String {
        let delta = date.timeIntervalSince(now)
        let absDelta = abs(delta)
        if absDelta < 10 { return "刚刚" }
        let suffix = delta < 0 ? "前" : "后"
        if absDelta < 60 { return "\(Int(absDelta)) 秒\(suffix)" }
        let minutes = Int(absDelta / 60)
        if minutes < 60 { return "\(minutes) 分钟\(suffix)" }
        let hours = Int(absDelta / 3600)
        if hours < 24 { return "\(hours) 小时\(suffix)" }
        let days = Int(absDelta / 86_400)
        if days < 30 { return "\(days) 天\(suffix)" }
        let months = Int(absDelta / (86_400 * 30))
        if months < 12 { return "\(months) 个月\(suffix)" }
        let years = Int(absDelta / (86_400 * 365))
        return "\(years) 年\(suffix)"
    }

    private static func buildTimestampResult(for date: Date, timeZone: TimeZone) -> TimestampResult {
        let epoch = date.timeIntervalSince1970
        let secondsValue = Int64(floor(epoch))
        let millisecondsValue = Int64((epoch * 1_000).rounded())
        let microsecondsValue = Int64((epoch * 1_000_000).rounded())

        let fullDisplay = DateFormatter()
        fullDisplay.locale = Locale(identifier: "en_US_POSIX")
        fullDisplay.timeZone = timeZone
        fullDisplay.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS ZZZZZ"

        let localFormatter = DateFormatter()
        localFormatter.locale = Locale(identifier: "en_US_POSIX")
        localFormatter.timeZone = timeZone
        localFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"

        let isoFormatter = DateFormatter()
        isoFormatter.locale = Locale(identifier: "en_US_POSIX")
        isoFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        let msPart = abs(millisecondsValue % 1000)
        isoFormatter.dateFormat = msPart == 0 ? "yyyy-MM-dd'T'HH:mm:ss'Z'" : "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"

        let rfcFormatter = DateFormatter()
        rfcFormatter.locale = Locale(identifier: "en_US_POSIX")
        rfcFormatter.timeZone = timeZone
        rfcFormatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let weekdayIndex = calendar.component(.weekday, from: date)
        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let weekday = (1...7).contains(weekdayIndex) ? weekdays[weekdayIndex - 1] : ""

        return TimestampResult(
            seconds: String(secondsValue),
            milliseconds: String(millisecondsValue),
            microseconds: String(microsecondsValue),
            date: fullDisplay.string(from: date),
            localDateTime: localFormatter.string(from: date),
            iso8601UTC: isoFormatter.string(from: date),
            rfc2822: rfcFormatter.string(from: date),
            weekday: weekday,
            epochSeconds: epoch
        )
    }

    private static func parseStrictDate(_ text: String, timeZone: TimeZone) -> Date? {
        if let iso = strictISODate(text) { return iso }
        let formats = [
            "yyyy-MM-dd HH:mm:ss.SSS",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd",
            "yyyy/MM/dd HH:mm:ss.SSS",
            "yyyy/MM/dd HH:mm:ss",
            "yyyy/MM/dd HH:mm",
            "yyyy/MM/dd"
        ]
        for format in formats {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = timeZone
            formatter.dateFormat = format
            formatter.isLenient = false
            if let candidate = formatter.date(from: text), formatter.string(from: candidate) == text {
                return candidate
            }
        }
        return nil
    }

    private static func strictISODate(_ text: String) -> Date? {
        // ISO8601DateFormatter normalizes impossible dates and accepts trailing text.
        // Validate the complete calendar representation before asking it to apply the offset.
        let pattern = #"\A([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})(?:\.[0-9]+)?(?:Z|[+-]([0-9]{2}):?([0-9]{2}))\z"#
        let expression = try! NSRegularExpression(pattern: pattern)
        let source = text as NSString
        guard let match = expression.firstMatch(in: text, range: NSRange(location: 0, length: source.length)) else { return nil }
        let values = (1...6).map { Int(source.substring(with: match.range(at: $0)))! }
        let year = values[0], month = values[1], day = values[2]
        guard year > 0, (1...12).contains(month), values[3] < 24, values[4] < 60, values[5] < 60 else { return nil }
        let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        let days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        guard (1...days[month - 1]).contains(day) else { return nil }
        if match.range(at: 7).location != NSNotFound {
            guard Int(source.substring(with: match.range(at: 7)))! < 24,
                  Int(source.substring(with: match.range(at: 8)))! < 60 else { return nil }
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = text.contains(".") ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
        return iso.date(from: text)
    }
}
