import DontsToolCore
import SwiftUI

struct ToolQuietButton: View {
    let title: String
    var systemImage: String? = nil
    var active = false
    var disabled = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .medium))
                }
                if !title.isEmpty {
                    Text(title)
                        .font(.system(size: 11.5, weight: .medium))
                }
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, title.isEmpty ? 7 : 10)
            .frame(height: 26)
            .background(backgroundColor, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(borderColor, lineWidth: 0.75)
            )
        }
        .buttonStyle(FogPressStyle())
        .disabled(disabled)
        .onHover { hovering = $0 }
    }

    private var foregroundColor: Color {
        if disabled { return Theme.quaternary }
        if active { return Theme.onInk }
        return hovering ? Theme.ink : Theme.secondary
    }

    private var backgroundColor: Color {
        if active { return Theme.ink }
        if hovering && !disabled { return Theme.rowHover }
        return Theme.pillIdleFill.opacity(0.65)
    }

    private var borderColor: Color {
        if active { return .clear }
        if hovering && !disabled { return Theme.controlBorder }
        return Theme.cardBorder
    }
}

struct ToolToolbarDivider: View {
    var body: some View {
        Theme.hairline
            .frame(width: 1, height: 14)
            .padding(.horizontal, 2)
    }
}

struct JSONStatusPill: View {
    enum Tone {
        case neutral
        case valid
        case warning
        case error
    }

    let text: String
    let tone: Tone
    var clickable = false
    var action: (() -> Void)? = nil

    var body: some View {
        let badgeStyle: FogPillBadge.Style = switch tone {
        case .neutral: .fog
        case .valid: .statusReady
        case .warning: .statusWarning
        case .error: .statusError
        }
        let pill = FogPillBadge(text, style: badgeStyle, compact: true, showsStatusDot: true)
        Group {
            if let action, clickable {
                Button(action: action) { pill }
                    .buttonStyle(FogPressStyle())
            } else {
                pill
            }
        }
    }
}

struct JSONBreadcrumbBar: View {
    let segments: [JSONBreadcrumbSegment]
    let fullPath: String
    let onSelectSegment: (JSONBreadcrumbSegment) -> Void
    let onCopyPath: (String) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    if segments.isEmpty {
                        Text("$")
                            .font(Theme.monoCaptionFont)
                            .foregroundStyle(Theme.tertiary)
                            .padding(.horizontal, 6)
                    } else {
                        ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                            if index > 0 {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8.5, weight: .medium))
                                    .foregroundStyle(Theme.tertiary)
                            }
                            let isLast = index == segments.count - 1
                            Button {
                                onSelectSegment(segment)
                            } label: {
                                Text(segment.label)
                                    .font(.system(size: 11, weight: isLast ? .medium : .regular, design: .monospaced))
                                    .foregroundStyle(isLast ? Theme.ink : Theme.secondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(
                                        isLast ? Theme.fogDeep : Color.clear,
                                        in: Capsule()
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(isLast ? Theme.cardBorder : Color.clear, lineWidth: 0.5)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.vertical, 2)
            }

            Spacer(minLength: 4)

            if !segments.isEmpty {
                Button {
                    onCopyPath(fullPath)
                } label: {
                    Label("复制路径", systemImage: "doc.on.doc")
                        .font(Theme.monoCaptionFont)
                        .foregroundStyle(Theme.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.controlFill, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 0.5))
                }
                .buttonStyle(FogPressStyle())
                .help("复制当前 JSONPath：\(fullPath)")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(ToolTheme.gutter)
    }
}
