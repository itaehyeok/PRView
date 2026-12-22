import Foundation
import PRayerCore

/// 목록 활동 줄의 @me 가 가리키는 곳 — 어느 PR 의 어느 대화 줄(`PRTimelineEntry.id`).
struct MentionJump: Equatable {
    let prID: String
    let entryID: String
    /// 스레드 안의 어느 글이 나를 불렀나(`MentionRecord.replyID`). 모르면 nil — 그 스레드에서 나를 부른 첫 글로 간다.
    var replyID: String? = nil
    /// 나를 부른 글로 가나. 그러면 그 문단으로 스크롤해 문단만 깜빡인다. 내가 한 일(My 탭의 Approved · Commented)로
    /// 가면 false — @ 가 없으니 글 상자째 깜빡인다(PRDetailView.focusMention).
    var isMention = true
}

/// 알림을 누르면 갈 대화의 글 — 대화 줄(`PRTimelineEntry.id`)과, 스레드면 그 안의 글(`MyCommentReply.id`).
struct ConversationTarget: Equatable, Sendable {
    let entryID: String
    var replyID: String?
}

/// 나를 부른 글(MyMentions)로 옮겨 가기.
extension AppModel {
    /// 목록 활동 줄의 @me 를 눌렀다 — 행을 누른 것처럼 고르고(`select`), 그 PR 로 옮겨 갔으면 개요 탭을 열어 그 글로 간다
    /// (답글 칩의 `openReplies` 와 같은 순서). 다른 탭을 보고 있었어도 개요 탭으로 바꾼다 — 글은 개요 탭에만 있다.
    /// ⌘ 클릭처럼 그 PR 로 안 옮겨 갔으면 아무 데도 가지 않는다(남겨 두면 나중에 그 PR 을 열 때 뜬금없이 스크롤한다).
    func openMention(of pr: PullRequestInfo, entryID: String, select: () -> Void) {
        select()
        guard selectedPRID == pr.id else { return }
        detailTab = .overview
        mentionJump = MentionJump(prID: pr.id, entryID: entryID)
        // 그 글로 찾아갔다 — "@me" 기록에서도 확인한 것으로 적는다(AppModel+MentionLog).
        markMentionsRead(prKey: pr.id, entryID: entryID)
        recordUsage(.mentionJump)
    }
}
