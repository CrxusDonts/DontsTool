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
                VStack(spacing: Metrics.toolCardSpacing) {
                    if let liveNow {
                        liveClockStrip(liveNow: liveNow)
                    }
                    inputCard(evaluation: evaluation, now: now)
                    resultGrid(evaluation: evaluation, now: now)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .scrollIndicators(.automatic)
        }
    }

    // MARK: - Live Clock Hero Strip

    private func liveClockStrip(liveNow: TimestampResult) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                FogStatusDot(tone: clockPaused ? .warning : .ready, size: 6.5)
                Text(clockPaused ? "已暂停" : "实时")
                    .font(Theme.groupCaptionFont)
                    .foregroundStyle(Theme.secondary)
            }

            ToolToolbarDivider()

            Text(liveNow.seconds)
                .font(Theme.monoFigureFont(size: 15))
                .foregroundStyle(ToolTheme.ink)
                .textSelection(.enabled)

            Text(liveNow.localDateTime)
                .font(.system(size: 12.5, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(ToolTheme.secondary)
                .lineLimit(1)

            Spacer(minLength: 8)

            HStack(spacing: 6) {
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
                        .foregroundStyle(clockPaused ? Theme.onInk : ToolTheme.secondary)
                        .frame(width: 26, height: 26)
                        .background(clockPaused ? Theme.ink : Theme.controlFill, in: Circle())
                        .overlay(Circle().strokeBorder(clockPaused ? .clear : Theme.cardBorder, lineWidth: 0.75))
                        .contentShape(Circle())
                }
                .buttonStyle(FogPressStyle())
                .help(clockPaused ? "恢复实时刷新" : "暂停实时时钟")
                .accessibilityLabel(clockPaused ? "恢复实时时钟" : "暂停实时时钟")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .fogSurface(cornerRadius: Metrics.paneCornerRadius, showsShadow: false)
    }

    private func liveCopyButton(title: String, id: String, value: String) -> some View {
        let isCopied = copiedCardID == id
        return Button {
            triggerCopy(value, cardID: id, label: title)
        } label: {
            HStack(spacing: 4) {
                if isCopied {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .medium))
                }
                Text(isCopied ? "已复制" : title)
                    .font(Theme.capsuleFont)
            }
            .foregroundStyle(isCopied ? Theme.statusReady : ToolTheme.ink)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(
                isCopied ? Theme.statusReady.opacity(0.12) : Theme.pillIdleFill,
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .strokeBorder(isCopied ? Theme.statusReady.opacity(0.32) : Theme.cardBorder, lineWidth: 0.75)
            )
        }
        .buttonStyle(FogPressStyle())
    }

    // MARK: - Smart Instant Input Card

    private func inputCard(evaluation: TimestampEvaluation, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                TextField("输入时间戳（10/13/16 位）或日期时间…", text: $session.input)
                    .textFieldStyle(.plain)
                    .font(Theme.monoFigureFont(size: 16))
                    .foregroundStyle(ToolTheme.ink)
                    .focused($inputFocused)
                    .accessibilityLabel("时间戳或日期输入")

                if let badge = evaluation.detectedLabel {
                    FogPillBadge(
                        badge,
                        style: evaluation.error == nil ? .organic(.oat) : .statusError,
                        compact: true,
                        showsStatusDot: evaluation.error != nil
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
                        .background(Theme.controlFill, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(FogPressStyle())
                .help("从剪贴板粘贴")
                .accessibilityLabel("粘贴")

                if !session.input.isEmpty {
                    Button {
                        draftEditor.replaceInput("", actionName: "清空")
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(ToolTheme.secondary)
                            .frame(width: 26, height: 26)
                            .background(Theme.controlFill, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(FogPressStyle())
                    .help("清空输入")
                    .accessibilityLabel("清空")
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(Theme.fogDeep.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(inputFocused ? Theme.controlBorder : Theme.hairline, lineWidth: inputFocused ? 1.2 : 0.75)
            )
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 10)

            if let error = evaluation.error {
                HStack(spacing: 6) {
                    FogStatusDot(tone: .warning, size: 6)
                    Text(error)
                        .font(Theme.rowSubtitleFont)
                        .foregroundStyle(Theme.statusWarning)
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
                presetChip("-1h") { shiftCurrent(by: -3600, base: evaluation.date ?? now) }
                presetChip("+1h") { shiftCurrent(by: 3600, base: evaluation.date ?? now) }
                presetChip("+1d") { shiftCurrent(by: 86_400, base: evaluation.date ?? now) }

                Spacer(minLength: 8)

                if let result = evaluation.result, let date = evaluation.date {
                    let relative = ToolOperations.relativeDescription(from: date, relativeTo: now)
                    FogPillBadge(
                        result.weekday.isEmpty ? relative : "\(relative) · \(result.weekday)",
                        style: .fog,
                        compact: true
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .fogSurface(cornerRadius: Metrics.paneCornerRadius, showsShadow: false)
    }

    private func presetChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.monoCaptionFont)
                .foregroundStyle(ToolTheme.ink)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Theme.pillIdleFill, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.pillIdleBorder, lineWidth: 0.75))
        }
        .buttonStyle(FogPressStyle())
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
            GridItem(.flexible(), spacing: Metrics.toolCardSpacing),
            GridItem(.flexible(), spacing: Metrics.toolCardSpacing)
        ]

        return LazyVGrid(columns: columns, spacing: Metrics.toolCardSpacing) {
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
        Button(action: onCopy) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(label)
                        .font(Theme.monoCaptionFont)
                        .foregroundStyle(ToolTheme.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isCopied ? Theme.statusReady : (hovered ? ToolTheme.ink : Theme.tertiary))
                        .frame(width: 22, height: 22)
                        .background(
                            isCopied ? Theme.statusReady.opacity(0.14) : (hovered ? Theme.controlFill : Color.clear),
                            in: Circle()
                        )
                }

                Text(value)
                    .font(Theme.monoFigureFont(size: 14))
                    .foregroundStyle(copyable ? ToolTheme.ink : Theme.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(RoundedRectangle(cornerRadius: Metrics.paneCornerRadius, style: .continuous))
        }
        .buttonStyle(FogPressStyle())
        .disabled(!copyable)
        .fogSurface(cornerRadius: Metrics.paneCornerRadius, showsShadow: false)
        .overlay(
            RoundedRectangle(cornerRadius: Metrics.paneCornerRadius, style: .continuous)
                .strokeBorder(
                    isCopied
                        ? Theme.statusReady.opacity(0.45)
                        : (hovered && copyable ? Theme.controlBorder : .clear),
                    lineWidth: isCopied || (hovered && copyable) ? 1 : 0
                )
        )
        .onHover { hovered = $0 }
        .help("点击复制 \(label)")
        .accessibilityLabel("复制\(label)：\(value)")
        .contextMenu {
            if copyable {
                Button("复制", action: onCopy)
            }
        }
    }
}
