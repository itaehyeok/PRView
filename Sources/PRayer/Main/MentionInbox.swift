import SwiftUI
import AppKit
import PRayerCore

/// 나를 부른 글 한 줄 — My 탭 한 줄기(MyTimelinePane)에 내가 한 일과 섞여 놓인다.
/// 누가·어디서·언제, 어느 PR, 멘션 자리부터의 미리보기. 누르면 그 글로 가고 확인한 것이 된다.
///
/// 내가 한 일 줄과는 앞자리(아바타 · 내 줄은 한 일 아이콘)와 시각 옆 @me 칩으로 가른다(2026-12-21 사용자 결정, 시안 H — 이름이
/// 먼저, 표시는 오른쪽 끝). 바탕은 칠하지 않는다 — 처음엔 줄 전체 남색 바탕·왼쪽 막대였는데(시안 A) 사용자가 "배경색이 이상하다"고 했다.
/// 확인 안 함은 왼쪽 파란 점이다.
///
/// 12-01~12-21 의 Mentions 칸에서는 끝난 PR 줄을 상태색(머지 보라·닫힘 빨강)으로 칠했다(시안 1-B). 한 줄기에서는 내가 한 일 줄과
/// 같게 바탕 없이 제목 옆 칩으로만 알린다.
struct MentionRow: View {
    @Environment(AppModel.self) private var model
    let record: MentionRecord
    /// 오른쪽 상세가 지금 이 글을 보여 주는가.
    var isOpened = false
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: MyTimelineRowLayout.spacing) {
                Circle()
                    .fill(record.isRead ? Color.clear : Color.accentColor)
                    .frame(width: MyTimelineRowLayout.dotSlot, height: 6)
                    .padding(.top, 8)
                    .accessibilityLabel(record.isRead ? "" : "확인 안 함")
                Avatar(login: record.author, name: model.settings.displayName(record.author), size: 22)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(model.settings.displayName(record.author))
                            .font(model.fonts.ui(delta: -1, weight: .semibold))
                            .lineLimit(1)
                        Text(placeLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 6)
                        MentionTag()
                        Text(record.at.formatted(date: .omitted, time: .shortened))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 5) {
                        Text(verbatim: "#\(record.prNumber)")
                            .foregroundStyle(.secondary)
                        Text(record.prTitle)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if let state = DoneState(prState: record.prState) {
                            state.chip
                        }
                    }
                    .font(model.fonts.ui(delta: -1))
                    Text(MentionStyle.highlighted(record.excerpt, viewer: model.githubAccount?.login))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.leading, MyTimelineRowLayout.leading)
            .padding(.trailing, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(isHovering ? Color.primary.opacity(0.05) : .clear)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isOpened ? Color.accentColor.opacity(0.35) : .clear, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("이 글로 가기")
        .contextMenu {
            if record.isRead {
                Button("확인 안 함으로 표시") { model.markMentionUnread(record.id) }
            } else {
                Button("확인함으로 표시") { model.markMentionsRead(prKey: record.prKey, entryID: record.entryID) }
            }
            Divider()
            Button {
                if let url = MyTimelinePane.githubURL(prKey: record.prKey, host: model.settings.githubHost) {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Label { Text(GitHubLink.title) } icon: { Image("GitHubMark") }
            }
        }
    }

    private var placeLabel: String {
        switch record.place {
        case .body: return "PR 본문"
        case .comment: return "코멘트"
        case .review: return "리뷰"
        case .codeComment:
            guard let path = record.path else { return "코드 코멘트" }
            let file = (path as NSString).lastPathComponent
            return record.line.map { "코드 코멘트 · \(file):\($0)" } ?? "코드 코멘트 · \(file)"
        }
    }

    /// 끝난 PR 의 칩 — 머지 보라·닫힘 빨강, 목록 행의 Merged·Closed 태그(PRRow.statusTags)와 같은 색.
    /// 열린 PR 은 칩이 없다 — 대부분이 열린 PR 이라 줄마다 붙이면 같은 말이 선다. 내가 한 일 줄(MyActivityRow)도 쓴다.
    enum DoneState {
        case merged, closed

        init?(prState: String) {
            switch prState {
            case "MERGED": self = .merged
            case "CLOSED": self = .closed
            default: return nil
            }
        }

        var label: String { self == .merged ? "머지됨" : "닫힘" }
        var color: Color { self == .merged ? .purple : .red }
        var symbol: String { self == .merged ? "arrow.triangle.merge" : "xmark.circle" }

        var chip: some View {
            HStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .semibold))
                Text(label)
                    .font(.caption2)
                    .lineLimit(1)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .foregroundStyle(color)
            .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
            .fixedSize()
        }
    }
}
