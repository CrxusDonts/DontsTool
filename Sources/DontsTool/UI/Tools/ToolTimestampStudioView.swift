import AppKit
import DontsToolCore
import SwiftUI

/// 时间戳转换工作台：实时时钟条 + 智能输入与快捷偏移 + 2×3 实时结构化结果网格。
struct ToolTimestampStudioView: View {
    @ObservedObject var session: ToolSession
    @ObservedObject var draftEditor: ToolDraftEditor
    let onCopy: (String, String?) -> Void

    @State private var clockPaused = false
    @State private var pausedDate = Date()
    @State private var copiedCardID: String?
    @State private var copiedResetToken = UUID()
    @FocusState private var inputFocused: Bool

    private var timeZone: TimeZone { session.resolvedTimeZone }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = clockPaused ? pausedDate : context.date
            let liveNow = try? ToolOperations.timestamps("", unit: .automatic, timeZone: timeZone, now: now)
            let evaluation = evaluate(now: now)

            ScrollView(.vertical) {
                VStack(spacing: 12) {
                    if let liveNow {
                        liveClockStrip(liveNow: liveNow)
                    }
                    inputCard(evaluation: evaluation, now: now)
                    resultGrid(evaluation: evaluation, now: now)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.automatic)
        }
    }

    // MARK: - Live Clock Hero Strip

    private func liveClockStrip(liveNow: TimestampResult) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Circle()
                    .fill(clockPaused ? Theme.warning : Theme.success)
                    .frame(width: 6.5, height: 6.5)
                Text("当前时间")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(ToolTheme.secondary)
            }

            ToolToolbarDivider()

            Text(liveNow.seconds)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(ToolTheme.ink)
                .textSelection(.enabled)

            Text(liveNow.localDateTime)
                .font(.system(size: 12.5, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(ToolTheme.secondary)
                .lineLimit(1)

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                liveCopyButton(title: "复制秒", id: "live-sec", value: liveNow.seconds)
                liveCopyButton(title: "复制毫秒", id: "live-ms", value: liveNow.milliseconds)
                Button {
                    if clockPaused {
                        clockPaused = false
                    } else {
                        pausedDate = Date()
                        clockPaused = true
                    }
                } label: {
                    Image(systemName: clockPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(clockPaused ? ToolTheme.accent : ToolTheme.secondary)
                        .frame(width: 26, height: 26)
                        .background(clockPaused ? Theme.accentFill : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(clockPaused ? Theme.accentBorder : Color.clear, lineWidth: 0.5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(clockPaused ? "恢复实时刷新" : "暂停实时时钟")
                .accessibilityLabel(clockPaused ? "恢复实时时钟" : "暂停实时时钟")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(ToolTheme.editor, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ToolTheme.border, lineWidth: 0.5))
    }

    private func liveCopyButton(title: String, id: String, value: String) -> some View {
        let isCopied = copiedCardID == id
        return Button {
            triggerCopy(value, cardID: id, label: title)
        } label: {
            Text(isCopied ? "已复制" : title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isCopied ? Theme.success : ToolTheme.secondary)
                .padding(.horizontal, 9)
                .frame(height: 26)
                .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ToolTheme.border, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Smart Instant Input Card

    private func inputCard(evaluation: TimestampEvaluation, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                TextField("输入时间戳（10/13/16 位）或日期时间…", text: $session.input)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16, weight: .medium, design: .monospaced))
                    .foregroundStyle(ToolTheme.ink)
                    .focused($inputFocused)
                    .accessibilityLabel("时间戳或日期输入")

                if let badge = evaluation.detectedLabel {
                    Text(badge)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(evaluation.error == nil ? ToolTheme.accent : ToolTheme.diffRemoved)
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(
                            (evaluation.error == nil ? Theme.accentFill : ToolTheme.diffRemoved.opacity(0.14)),
                            in: RoundedRectangle(cornerRadius: 5)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .strokeBorder(evaluation.error == nil ? Theme.accentBorder : ToolTheme.diffRemoved.opacity(0.35), lineWidth: 0.5)
                        )
                }

                Button {
                    if let text = NSPasteboard.general.string(forType: .string) {
                        draftEditor.replaceInput(text.trimmingCharacters(in: .whitespacesAndNewlines), actionName: "粘贴")
                    }
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 12.5))
                        .foregroundStyle(ToolTheme.secondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("从剪贴板粘贴")
                .accessibilityLabel("粘贴")

                if !session.input.isEmpty {
                    Button {
                        draftEditor.replaceInput("", actionName: "清空")
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(ToolTheme.secondary)
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("清空输入")
                    .accessibilityLabel("清空")
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(ToolTheme.workspace.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(inputFocused ? ToolTheme.accent.opacity(0.65) : ToolTheme.border, lineWidth: inputFocused ? 1 : 0.5)
            )
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 10)

            if let error = evaluation.error {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.warning)
                    Text(error)
                        .font(.system(size: 11.5))
                        .foregroundStyle(ToolTheme.secondary)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }

            HStack(spacing: 6) {
                presetChip("现在") { setDate(Date()) }
                presetChip("今日 00:00") { setDate(startOfDay(offsetDays: 0)) }
                presetChip("昨日 00:00") { setDate(startOfDay(offsetDays: -1)) }
                presetChip("-1 小时") { shiftCurrent(by: -3600, base: evaluation.date ?? now) }
                presetChip("+1 小时") { shiftCurrent(by: 3600, base: evaluation.date ?? now) }
                presetChip("+1 天") { shiftCurrent(by: 86_400, base: evaluation.date ?? now) }

                Spacer(minLength: 8)

                if let result = evaluation.result, let date = evaluation.date {
                    let relative = ToolOperations.relativeDescription(from: date, relativeTo: now)
                    Text(result.weekday.isEmpty ? relative : "\(relative) · \(result.weekday)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(ToolTheme.secondary)
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background(Theme.controlFill, in: Capsule())
                        .overlay(Capsule().strokeBorder(ToolTheme.border, lineWidth: 0.5))
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .background(ToolTheme.editor, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ToolTheme.border, lineWidth: 0.5))
    }

    private func presetChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ToolTheme.secondary)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ToolTheme.border, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 2×3 Structured Result Grid

    private func resultGrid(evaluation: TimestampEvaluation, now: Date) -> some View {
        let result = evaluation.result
        let tzLabel = Self.timeZoneTitle(for: timeZone)
        let relativeText: String = {
            guard let date = evaluation.date, let result else { return "—" }
            let relative = ToolOperations.relativeDescription(from: date, relativeTo: now)
            return result.weekday.isEmpty ? relative : "\(relative)（\(result.weekday)）"
        }()

        let columns = [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10)
        ]

        return LazyVGrid(columns: columns, spacing: 10) {
            resultCard(
                id: "sec",
                label: "Unix 秒 (10位)",
                value: result?.seconds ?? "—",
                copyable: result != nil
            )
            resultCard(
                id: "ms",
                label: "Unix 毫秒 (13位)",
                value: result?.milliseconds ?? "—",
                copyable: result != nil
            )
            resultCard(
                id: "local",
                label: "目标时区时间 (\(tzLabel))",
                value: result?.compactLocalDateTime ?? "—",
                copyable: result != nil
            )
            resultCard(
                id: "iso",
                label: "ISO 8601 (UTC)",
                value: result?.iso8601UTC ?? "—",
                copyable: result != nil
            )
            resultCard(
                id: "rfc",
                label: "RFC 2822",
                value: result?.rfc2822 ?? "—",
                copyable: result != nil
            )
            resultCard(
                id: "rel",
                label: session.unit == .microseconds ? "Unix 微秒 (16位)" : "相对时间",
                value: session.unit == .microseconds ? (result?.microseconds ?? "—") : relativeText,
                copyable: result != nil
            )
        }
    }

    private func resultCard(id: String, label: String, value: String, copyable: Bool) -> some View {
        let isCopied = copiedCardID == id
        return TimestampResultCard(
            label: label,
            value: value,
            isCopied: isCopied,
            copyable: copyable
        ) {
            guard copyable else { return }
            triggerCopy(value, cardID: id, label: label)
        }
    }

    // MARK: - Helpers

    private struct TimestampEvaluation {
        let result: TimestampResult?
        let date: Date?
        let detectedLabel: String?
        let error: String?
    }

    private func evaluate(now: Date) -> TimestampEvaluation {
        let trimmed = session.input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            let current = try? ToolOperations.timestamps("", unit: .automatic, timeZone: timeZone, now: now)
            return TimestampEvaluation(result: current, date: now, detectedLabel: "实时当前时间", error: nil)
        }
        do {
            let result = try ToolOperations.timestamps(trimmed, unit: session.unit, timeZone: timeZone, now: now)
            let date = Date(timeIntervalSince1970: result.epochSeconds)
            let detected = ToolOperations.detectTimestamp(in: trimmed, timeZone: timeZone, now: now)
            let label: String
            if let detected, session.unit == .automatic {
                label = detected.kind.displayName
            } else {
                switch session.unit {
                case .automatic: label = "日期时间"
                case .seconds: label = "按秒解析"
                case .milliseconds: label = "按毫秒解析"
                case .microseconds: label = "按微秒解析"
                }
            }
            return TimestampEvaluation(result: result, date: date, detectedLabel: label, error: nil)
        } catch {
            return TimestampEvaluation(result: nil, date: nil, detectedLabel: "格式待修正", error: error.localizedDescription)
        }
    }

    private func setDate(_ date: Date) {
        let seconds = String(Int64(floor(date.timeIntervalSince1970)))
        draftEditor.replaceInput(seconds, actionName: "设置时间")
    }

    private func shiftCurrent(by deltaSeconds: TimeInterval, base: Date) {
        let next = base.addingTimeInterval(deltaSeconds)
        let trimmed = session.input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count == 13, trimmed.allSatisfy(\.isNumber) {
            draftEditor.replaceInput(String(Int64((next.timeIntervalSince1970 * 1_000).rounded())), actionName: "偏移时间")
        } else {
            setDate(next)
        }
    }

    private func startOfDay(offsetDays: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: Date())
        return calendar.date(byAdding: .day, value: offsetDays, to: today) ?? today
    }

    private func triggerCopy(_ value: String, cardID: String, label: String) {
        onCopy(value, label)
        copiedCardID = cardID
        let token = UUID()
        copiedResetToken = token
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            if copiedResetToken == token {
                copiedCardID = nil
            }
        }
    }

    static func timeZoneTitle(for timeZone: TimeZone) -> String {
        if timeZone.secondsFromGMT() == 0, timeZone.identifier == "GMT" || timeZone.identifier == "UTC" {
            return "UTC"
        }
        let hours = timeZone.secondsFromGMT() / 3600
        let sign = hours >= 0 ? "+" : ""
        if timeZone == .current {
            return "UTC\(sign)\(hours) 本地"
        }
        return "\(timeZone.identifier.split(separator: "/").last.map(String.init) ?? timeZone.identifier) (UTC\(sign)\(hours))"
    }
}

private struct TimestampResultCard: View {
    let label: String
    let value: String
    let isCopied: Bool
    let copyable: Bool
    let onCopy: () -> Void

    @State private var hovered = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ToolTheme.secondary)
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 13.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(copyable ? ToolTheme.ink : Theme.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onCopy) {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isCopied ? Theme.success : (hovered ? ToolTheme.ink : ToolTheme.secondary))
                    .frame(width: 28, height: 28)
                    .background(
                        isCopied ? Theme.success.opacity(0.14) : (hovered ? Theme.controlFill : Color.clear),
                        in: RoundedRectangle(cornerRadius: 6)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!copyable)
            .help("复制 \(label)")
            .accessibilityLabel("复制\(label)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(ToolTheme.editor, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(hovered && copyable ? ToolTheme.accent.opacity(0.45) : ToolTheme.border, lineWidth: 0.5)
        )
        .onHover { hovered = $0 }
    }
}
