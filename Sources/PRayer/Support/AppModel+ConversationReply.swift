import Foundation
import PRayerCore

/// 개요·대화 탭의 답글(`ConversationReply`, 시안 A 2026-12-17).
///
/// **사용자가 "답글 보내기"(⌘↩)를 눌렀을 때만** GitHub 에 올린다 — 자동 게시 경로를 만들지 않는다. 쓰는 동안 글은
/// 이 앱 안(`replyDrafts`)에만 있다.
extension AppModel {
    /// PR 안의 답글 칸 하나를 가르는 키.
    func replyKey(_ target: ConversationReply.Target, in pr: PullRequestInfo) -> String {
        "\(pr.id)|\(target.key)"
    }

    func openReply(_ target: ConversationReply.Target, in pr: PullRequestInfo) {
        let key = replyKey(target, in: pr)
        replyErrors[key] = nil
        openReplyKey = key
    }

    /// 칸을 닫는다. 쓴 글은 남긴다 — 다시 열면 그대로 나온다. 빈 글이면 지운다.
    func closeReply(_ target: ConversationReply.Target, in pr: PullRequestInfo) {
        let key = replyKey(target, in: pr)
        if replyDrafts[key]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
            replyDrafts[key] = nil
        }
        replyErrors[key] = nil
        if openReplyKey == key { openReplyKey = nil }
    }

    func sendReply(_ target: ConversationReply.Target, in pr: PullRequestInfo) async {
        let key = replyKey(target, in: pr)
        let text = replyDrafts[key] ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !sendingReplies.contains(key) else { return }
        sendingReplies.insert(key)
        replyErrors[key] = nil
        defer { sendingReplies.remove(key) }

        let viewer = githubAccount?.login
        let body = ConversationReply.body(text: text, for: target, viewer: viewer)
        do {
            switch target {
            case .thread(let threadID):
                let posted = try await github.replyToThread(threadID: threadID, body: body)
                var comment = posted ?? ReviewThreadComment(author: viewer ?? "", body: body,
                                                            createdAt: ISO8601DateFormatter().string(from: Date()))
                if comment.author.isEmpty { comment.author = viewer ?? "" }
                showPosted(in: pr) { fresh in
                    guard let index = fresh.threads.firstIndex(where: { $0.id == threadID }) else { return }
                    fresh.threads[index].comments.append(comment)
                }
            case .quote:
                let posted = try await github.addComment(subjectID: pr.nodeID, body: body)
                var comment = posted ?? PRIssueComment(author: viewer ?? "", body: body, createdAt: Date())
                if comment.author.isEmpty { comment.author = viewer ?? "" }
                showPosted(in: pr) { fresh in
                    fresh.issueComments.append(comment)
                }
            }
            recordUsage(target.isThread ? .overviewReply : .overviewQuoteReply)
            Log.info("답글 보냄: \(pr.repo.full)#\(pr.number) \(target.isThread ? "스레드" : "인용 코멘트")", "github")
            replyDrafts[key] = nil
            if openReplyKey == key { openReplyKey = nil }
        } catch is CancellationError {
            return
        } catch {
            replyErrors[key] = (ConversationReply.failureMessage(for: error), error.localizedDescription)
            Log.error("답글 보내기 실패: \(pr.repo.full)#\(pr.number) — \(error.localizedDescription)", "github")
        }
    }

    /// 방금 단 글을 화면에 바로 넣는다. 다시 받아 오지 않는 까닭: 쓴 직후에는 GitHub 이 아직 예전 대화를 돌려주는 때가 있어
    /// (게시 직후 읽기 지연, `dismissedPRs` 주석) 방금 단 글이 사라져 보인다. 다음 갱신이 GitHub 의 실제 대화로 바꿔 놓는다.
    private func showPosted(in pr: PullRequestInfo, _ change: (inout PullRequestInfo) -> Void) {
        var fresh = prs.first(where: { $0.id == pr.id }) ?? knownPRs[pr.id] ?? pr
        change(&fresh)
        replace(with: fresh)
        // 검색 아래 구역에서 고른 PR 은 목록에 없어 `replace` 가 바꾸지 않는다 — 보고 있는 그 PR 도 바꾼다.
        if searchPickedPR?.id == fresh.id { searchPickedPR = fresh }
    }
}
