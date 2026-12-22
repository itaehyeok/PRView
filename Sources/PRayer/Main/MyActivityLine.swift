import SwiftUI
import PRayerCore

/// 끝난 PR 행 아래의 "내가 한 일" 한 줄(MyActivitySummary, 2026-12-22 사용자 결정). 한 일이 없으면 그리지 않는다.
///
/// 색은 종 아이콘 탭과 같다 — 코멘트 파랑, Approved 초록, 변경 요청 주황.
struct MyActivityLine: View {
    let summary: MyActivitySummary

    var body: some View {
        HStack(spacing: 8) {
            if summary.comments > 0 {
                item(.commented, text: "\(summary.comments)")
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

    /// 아이콘만 색을 칠하고 글자는 회색이다. 작은 색 칩으로도 만들어 앱에서 바꿔 봤는데 아이콘 쪽이 나았다(같은 날 사용자 결정).
    private func item(_ kind: PRActivity.Kind, text: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: kind.symbolName)
                .foregroundStyle(Self.tint(kind))
            Text(text)
                .foregroundStyle(.secondary)
        }
        .font(.caption2)
        .fixedSize()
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
