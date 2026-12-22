import XCTest
@testable import PRayerCore

/// 끝난 PR 행 아래의 "내가 한 일" 요약(MyActivitySummary).
final class MyActivitySummaryTests: XCTestCase {
    private let me = "sam-lee"
    private let other = "jamie-acme"
    private let base = Date(timeIntervalSince1970: 1_780_000_000)

    private func at(_ minute: Int) -> Date { base.addingTimeInterval(Double(minute) * 60) }

    private func review(_ who: String, _ state: String, _ body: String = "", minute: Int) -> PRReviewEvent {
        PRReviewEvent(author: who, state: state, submittedAt: at(minute), body: body)
    }

    private func thread(_ comments: [(String, Int)]) -> PRReviewThread {
        PRReviewThread(id: "t\(comments.first?.1 ?? 0)", path: "A.swift", line: 1, isResolved: false, isOutdated: false,
                       comments: comments.map { ReviewThreadComment(author: $0.0, body: "글", createdAt: at($0.1).ISO8601Format()) })
    }

    private func pr(reviews: [PRReviewEvent] = [], comments: [PRIssueComment] = [],
                    threads: [PRReviewThread] = []) -> PullRequestInfo {
        PullRequestInfo(repo: RepoID(owner: "acme", name: "sample-ios"),
                        number: 1, nodeID: "n", title: "t", bodyText: "", author: other,
                        isDraft: false, state: "MERGED", createdAt: base, updatedAt: at(100),
                        headRefOid: "abc", headRefName: "f", baseRefName: "develop",
                        additions: 1, deletions: 0, changedFiles: 1, mergeable: .mergeable,
                        mergeStateStatus: nil, reviewDecision: nil, approvals: [], labels: [],
                        viewerDidAuthor: false, viewerHasReviewRequest: false,
                        viewerLatestReviewState: nil, viewerLatestReviewCommit: nil,
                        checkState: nil, threads: threads, commits: [],
                        reviewEvents: reviews, issueComments: comments,
                        mergedAt: at(100), closedAt: at(100))
    }

    func testCountsEveryCommentIWroteAndKeepsApproval() throws {
        let info = pr(reviews: [review(me, "COMMENTED", minute: 5), review(me, "APPROVED", minute: 30),
                                review(other, "APPROVED", minute: 40)],
                      comments: [PRIssueComment(author: me, body: "확인했습니다", createdAt: at(10)),
                                 PRIssueComment(author: other, body: "네", createdAt: at(50))],
                      threads: [thread([(me, 5), (other, 6), (me, 7)])])
        let summary = try XCTUnwrap(MyActivitySummary(pr: info, viewer: "Sam-Lee"))
        XCTAssertEqual(summary.comments, 3, "코드 코멘트를 담은 빈 리뷰는 따로 세지 않는다")
        XCTAssertEqual(summary.decisions, [.approved])
        XCTAssertEqual(summary.lastAt, at(30))
    }

    func testCommentReviewWithBodyCounts() throws {
        let info = pr(reviews: [review(me, "COMMENTED", "전체적으로 좋아요", minute: 5)])
        XCTAssertEqual(try XCTUnwrap(MyActivitySummary(pr: info, viewer: me)).comments, 1)
    }

    func testRepeatedDecisionsShowOnceNewestFirst() throws {
        let info = pr(reviews: [review(me, "CHANGES_REQUESTED", minute: 5), review(me, "APPROVED", minute: 20),
                                review(me, "APPROVED", minute: 21)])
        XCTAssertEqual(try XCTUnwrap(MyActivitySummary(pr: info, viewer: me)).decisions, [.approved, .changesRequested])
    }

    func testNilWhenIDidNothingOrLoginIsUnknown() {
        let info = pr(reviews: [review(other, "APPROVED", minute: 5)], threads: [thread([(other, 6)])])
        XCTAssertNil(MyActivitySummary(pr: info, viewer: me))
        XCTAssertNil(MyActivitySummary(pr: info, viewer: nil))
    }
}
