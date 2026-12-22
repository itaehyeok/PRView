import SwiftUI
import AppKit
import PRayerCore

/// 남이 나에게 쓴 글 한 줄(나를 부른 글 · 내 코멘트 답글) — My 탭 한 줄기(MyTimelinePane)에 내가 한 일과 섞여 놓인다. 모양은 내가 한 일 줄과 같은 두 줄
/// (MyTimelineRowBody): 첫 줄 PR 제목 · #번호 · 시각, 둘째 줄 남색 "Mention". 누르면 그 글로 가고 확인한 것이 된다.
///
/// 앞자리는 진한 남색 원 안의 흰 @ 다(2026-12-21 사용자 결정, 아이콘 2번). 내 줄의 옅은 원(초록 ✓·파랑 말풍선)보다 짙어
/// 남이 나를 부른 줄이 먼저 눈에 든다. 그 전엔 보낸 사람 아바타였고, 둘째 줄도 "○○ mentioned you" 를 거쳐 한 단어가 됐다.
/// 내 코멘트에 @ 없이 온 답글은 같은 남색에 아이콘(↩)과 글자("Reply")만 다르다(2026-12-22 사용자 결정, 시안 1번) — 진한 남색은
/// "남이 나에게 쓴 글" 이다. 답글이면서 나를 부른 글은 Mention 한 줄로만 나온다(MentionLog).
/// 보낸 사람과 글 첫머리는 마우스를 올리면 뜬다(help). 확인 안 함은 왼쪽 파란 점이다. 바탕은 칠하지 않는다.
struct MentionRow: View {
    @Environment(AppModel.self) private var model
    let record: MentionRecord
    /// 오른쪽 상세가 지금 이 글을 보여 주는가.
    var isOpened = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MyTimelineRowBody(title: record.prTitle, number: record.prNumber, at: record.at) {
                Circle()
                    .fill(record.isRead ? Color.clear : Color.accentColor)
                    .frame(width: MyTimelineRowLayout.dotSlot, height: 6)
                    .padding(.top, 8)
                    .accessibilityLabel(record.isRead ? "" : "확인 안 함")
                Image(systemName: record.isReply ? "arrowshape.turn.up.left.fill" : "at")
                    .font(.system(size: record.isReply ? 10 : 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(MentionStyle.badge))
            } detail: {
                Text(record.isReply ? "Reply" : "Mention")
                    .fontWeight(.medium)
                    .foregroundStyle(MentionStyle.look.tint)
            }
            .padding(.leading, MyTimelineRowLayout.leading)
            .padding(.trailing, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(MyTimelineHoverBackground())
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isOpened ? Color.accentColor.opacity(0.35) : .clear, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText)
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

    /// 마우스를 올리면 — 누가 · 어디서, 그리고 글 첫머리. 줄에서 뺀 것을 여기서 본다.
    private var helpText: String {
        let who = model.settings.displayName(record.author)
        let head = record.isReply ? "\(who) · 내 코멘트에 답글 · \(placeLabel)" : "\(who) · \(placeLabel)"
        return record.excerpt.isEmpty ? head : "\(head)\n\(record.excerpt)"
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
}
