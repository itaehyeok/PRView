import Foundation

/// 이 PR 에서 **내가 한 일** 요약 — 코멘트 몇 건, 승인·변경 요청을 냈나. 끝난 PR 의 목록 행 아래에 한 줄로 보인다
/// (2026-12-22 사용자 결정). 열린 PR 은 누가 했든 최근 활동을 보이지만(PRActivityBuilder), 끝난 PR 은 "내가 여기서 무엇을 했나" 만
/// 궁금하다. 받아 둔 PR 데이터만 훑는다.
public struct MyActivitySummary: Sendable, Equatable {
    /// 내가 쓴 글 수 — 대화 코멘트, 코드 코멘트와 답글, 글이 있는 코멘트 리뷰.
    /// 코드 코멘트를 담기만 한 빈 리뷰는 세지 않는다 — 그 안의 코드 코멘트를 이미 셌다.
    public var comments: Int
    /// 내가 낸 리뷰 상태(승인·변경 요청·무효) — 종류마다 하나, 최근 것부터.
    public var decisions: [PRActivity.Kind]
    /// 마지막으로 한 일의 시각.
    public var lastAt: Date

    /// 내가 한 일이 없거나 내 로그인을 모르면 nil.
    public init?(pr: PullRequestInfo, viewer: String?) {
        guard let me = viewer?.lowercased(), !me.isEmpty else { return nil }
        var times: [Date] = []
        var comments = 0
        var decided: [(kind: PRActivity.Kind, at: Date)] = []

        for event in pr.reviewEvents where event.author.lowercased() == me {
            guard let kind = PRActivity.Kind(reviewState: event.state) else { continue }
            if kind == .commented {
                guard !event.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                comments += 1
            } else {
                decided.append((kind, event.submittedAt))
            }
            times.append(event.submittedAt)
        }
        for comment in pr.issueComments where comment.author.lowercased() == me {
            comments += 1
            times.append(comment.createdAt)
        }
        for comment in pr.threads.flatMap(\.comments) where comment.author.lowercased() == me {
            guard let at = PRActivityBuilder.isoDate(comment.createdAt) else { continue }
            comments += 1
            times.append(at)
        }

        guard let lastAt = times.max() else { return nil }
        self.comments = comments
        self.lastAt = lastAt
        self.decisions = decided.sorted { $0.at > $1.at }.reduce(into: []) { kinds, item in
            if !kinds.contains(item.kind) { kinds.append(item.kind) }
        }
    }
}
