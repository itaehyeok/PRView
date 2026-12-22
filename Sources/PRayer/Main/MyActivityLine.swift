import SwiftUI
import PRayerCore

/// 끝난 PR 행 아래의 "내가 한 일" 한 줄(MyActivitySummary, 2026-12-22 사용자 결정). 한 일이 없으면 그리지 않는다.
///
/// 색은 종 아이콘 탭과 같다 — 코멘트 파랑, Approved 초록, 변경 요청 주황.
struct MyActivityLine: View {
    let summary: MyActivitySummary
    @AppStorage(MyActivityStyle.defaultsKey) private var style = MyActivityStyle.icons

    var body: some View {
        HStack(spacing: style == .icons ? 8 : 5) {
            if summary.comments > 0 {
                item(.commented, text: style == .icons ? "\(summary.comments)"
                                                       : summary.comments == 1 ? "Comment" : "Comment \(summary.comments)")
            }
            ForEach(summary.decisions, id: \.self) { kind in
                item(kind, text: kind.label)
            }
            Spacer(minLength: 4)
            RelativeTimeText(date: summary.lastAt, style: .ago)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)
        }
        .lineLimit(1)
        .padding(.top, 1)
        .help(help)
    }

    @ViewBuilder
    private func item(_ kind: PRActivity.Kind, text: String) -> some View {
        let tint = Self.tint(kind)
        switch style {
        case .icons:
            HStack(spacing: 3) {
                Image(systemName: kind.symbolName)
                    .foregroundStyle(tint)
                Text(text)
                    .foregroundStyle(.secondary)
            }
            .font(.caption2)
            .fixedSize()
        case .chips:
            Text(text)
                .font(.caption2.weight(.medium))
                .foregroundStyle(tint)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 4))
                .fixedSize()
        }
    }

    private static func tint(_ kind: PRActivity.Kind) -> Color {
        switch kind {
        case .approved: return .green
        case .changesRequested: return .orange
        case .commented: return .blue
        default: return .secondary
        }
    }

    private var help: String {
        let parts = (summary.comments > 0 ? ["코멘트 \(summary.comments)건"] : []) + summary.decisions.map(\.label)
        return "내가 한 일 — " + parts.joined(separator: " · ")
    }
}

/// "내가 한 일" 줄의 모양. **임시다** — 두 모양을 앱에서 바꿔 보고 고르면 남는 하나만 두고 이 타입과 단추를 지운다.
enum MyActivityStyle: String, CaseIterable, Identifiable {
    /// 시안 4 — 아이콘과 수, 아이콘과 Approved.
    case icons
    /// 시안 5 — 작은 칩.
    case chips

    static let defaultsKey = "closedMyActivityStyle"

    var id: String { rawValue }
    var label: String { self == .icons ? "아이콘" : "작은 칩" }
}

/// Closed 목록 위의 임시 단추 — 두 모양을 바꿔 본다(MyActivityStyle).
struct MyActivityStylePicker: View {
    @AppStorage(MyActivityStyle.defaultsKey) private var style = MyActivityStyle.icons

    var body: some View {
        HStack(spacing: 8) {
            Text("내가 한 일 모양 (임시)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Picker("내가 한 일 모양", selection: $style) {
                ForEach(MyActivityStyle.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
    }
}
