import Foundation

// MARK: - 대화에 답글 (사용자가 개요 탭에서 "답글 보내기" 를 눌렀을 때만 호출된다)

extension GitHubClient {
    /// 코드 코멘트 스레드에 답글 하나를 단다. GitHub 웹에서 스레드 아래 "Reply" 로 단 것과 같다.
    ///
    /// `threadID` 는 GraphQL 스레드 ID(`PRReviewThread.id`)라 목록을 받을 때 이미 들고 있다 — REST 의
    /// `comments/{id}/replies` 는 코멘트 숫자 ID 가 있어야 해서 쓰지 않는다.
    /// 올라간 글을 돌려준다. 올라갔는데 응답에 글이 없으면 nil(부르는 쪽이 쓴 글로 채운다).
    public func replyToThread(threadID: String, body: String) async throws -> ReviewThreadComment? {
        let query = """
        mutation ReplyToThread($thread: ID!, $body: String!) {
          addPullRequestReviewThreadReply(input: {pullRequestReviewThreadId: $thread, body: $body}) {
            comment { createdAt body author { login } }
          }
        }
        """
        struct Payload: Decodable {
            struct Result: Decodable { let comment: PostedNode? }
            let addPullRequestReviewThreadReply: Result?
        }
        let payload = try await graphQL(query, variables: ["thread": .string(threadID), "body": .string(body)],
                                        as: Payload.self)
        guard let node = payload.addPullRequestReviewThreadReply?.comment else { return nil }
        return ReviewThreadComment(author: node.author?.login ?? "",
                                   body: node.body ?? body,
                                   createdAt: node.createdAt ?? ISO8601DateFormatter().string(from: Date()))
    }

    /// PR 대화 맨 끝에 코멘트 하나를 단다. 리뷰 글·일반 코멘트에는 GitHub 에 답글 자리가 없어서, 인용 답글은 이것으로 단다
    /// (`ConversationReply.body`). `subjectID` 는 PR 의 GraphQL ID(`PullRequestInfo.nodeID`).
    public func addComment(subjectID: String, body: String) async throws -> PRIssueComment? {
        let query = """
        mutation AddComment($subject: ID!, $body: String!) {
          addComment(input: {subjectId: $subject, body: $body}) {
            commentEdge { node { createdAt body author { login } } }
          }
        }
        """
        struct Payload: Decodable {
            struct Edge: Decodable { let node: PostedNode? }
            struct Result: Decodable { let commentEdge: Edge? }
            let addComment: Result?
        }
        let payload = try await graphQL(query, variables: ["subject": .string(subjectID), "body": .string(body)],
                                        as: Payload.self)
        guard let node = payload.addComment?.commentEdge?.node else { return nil }
        let date = node.createdAt.flatMap { ISO8601DateFormatter().date(from: $0) } ?? Date()
        return PRIssueComment(author: node.author?.login ?? "", body: node.body ?? body, createdAt: date)
    }
}

/// 방금 단 글 — 두 mutation 이 같은 꼴로 돌려준다.
private struct PostedNode: Decodable {
    struct Login: Decodable { let login: String? }
    let createdAt: String?
    let body: String?
    let author: Login?
}
