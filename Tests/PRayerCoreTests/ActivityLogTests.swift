import XCTest
@testable import PRayerCore

/// 내가 한 일의 기록(ActivityLog) — My 탭 한 줄기(MyTimeline)가 본다.
final class ActivityLogTests: XCTestCase {
    private let me = "sam-lee"
    /// PR 작성자(Fixtures 기본값).
    private let author = "riley-park-acme"
    private let other = "jamie-acme"
    private let base = Date(timeIntervalSince1970: 1_780_000_000)

    private func at(_ minute: Int) -> Date { base.addingTimeInterval(Double(minute) * 60) }

    private func threadComment(_ who: String, _ body: String, minute: Int) -> ReviewThreadComment {
        ReviewThreadComment(author: who, body: body, createdAt: at(minute).ISO8601Format())
    }

    private func pr(number: Int = 42, state: String = "OPEN", viewerDidAuthor: Bool = false,
                    comments: [PRIssueComment] = [], reviews: [PRReviewEvent] = [],
                    threads: [[ReviewThreadComment]] = []) -> PullRequestInfo {
        var pr = Fixtures.pr(number: number, state: state, viewerDidAuthor: viewerDidAuthor)
        pr.issueComments = comments
        pr.reviewEvents = reviews
        pr.threads = threads.enumerated().map { index, comments in
            PRReviewThread(id: "T\(number)-\(index)", path: "Sources/App/Feature.swift", line: 10 + index,
                           isResolved: false, isOutdated: false, comments: comments)
        }
        return pr
    }

    // MARK: 찾기

    /// 같은 PR 에서 두 번 한 일은 두 줄이다 — 코멘트 리뷰 뒤 Approve, 그리고 개요 코멘트. 남이 한 것은 넣지 않는다.
    func testEachActionIsItsOwnRecord() {
        let found = ActivityLog.actions(in: pr(
            comments: [PRIssueComment(author: me, body: "반영 확인했습니다", createdAt: at(30)),
                       PRIssueComment(author: other, body: "저도 봤어요", createdAt: at(31))],
            reviews: [PRReviewEvent(author: me, state: "COMMENTED", submittedAt: at(10), body: "여기 확인 부탁드려요"),
                      PRReviewEvent(author: me, state: "APPROVED", submittedAt: at(20), body: ""),
                      PRReviewEvent(author: other, state: "APPROVED", submittedAt: at(21), body: "")]),
            viewer: me)
        XCTAssertEqual(found.map(\.action), [.commented, .approved, .comment])
        XCTAssertEqual(found.map(\.excerpt), ["여기 확인 부탁드려요", "", "반영 확인했습니다"])
        XCTAssertEqual(Set(found.map(\.id)).count, 3)
    }

    /// 내가 올린 PR 에 단 코멘트는 리뷰어에게 답한 것이라 넣지 않는다.
    func testSkipsMyOwnPullRequests() {
        let found = ActivityLog.actions(in: pr(
            viewerDidAuthor: true,
            comments: [PRIssueComment(author: me, body: "고쳤습니다", createdAt: at(1))]), viewer: me)
        XCTAssertTrue(found.isEmpty)
    }

    /// 보류 중 리뷰에 쓴 코드 코멘트는 게시보다 먼저 찍힌다 — 그 뒤 처음 게시된 리뷰에 든다.
    /// Approve 하고 곧 단 코드 답글은 Approve 가 아니라 제 리뷰(본문 없는 COMMENTED)에 든다.
    func testPairsCodeCommentsWithTheReviewThatPostedThem() {
        let found = ActivityLog.actions(in: pr(
            reviews: [PRReviewEvent(author: me, state: "APPROVED", submittedAt: at(10), body: "LGTM"),
                      PRReviewEvent(author: me, state: "COMMENTED", submittedAt: at(11), body: "")],
            threads: [[threadComment(me, "여기 nil 체크", minute: 6), threadComment(other, "넵", minute: 7)],
                      [threadComment(me, "이름 바꾸면 좋겠어요", minute: 8)],
                      [threadComment(other, "이거 맞나요?", minute: 2), threadComment(me, "맞아요", minute: 11)]]),
            viewer: me)
        XCTAssertEqual(found.count, 2)
        XCTAssertEqual(found[0].action, .approved)
        XCTAssertEqual(found[0].codeComments, 2)
        XCTAssertFalse(found[0].isReply)
        XCTAssertEqual(found[0].excerpt, "LGTM")
        XCTAssertEqual(found[1].action, .commented)
        XCTAssertEqual(found[1].codeComments, 1)
        XCTAssertTrue(found[1].isReply)
        XCTAssertEqual(found[1].excerpt, "맞아요")
        XCTAssertEqual(found[1].line, 12)
        // 본문 없는 코멘트 리뷰는 개요에 줄이 없다 — 그 스레드 줄로 간다.
        XCTAssertTrue(found[1].entryID.hasPrefix("thread:"))
        XCTAssertTrue(found[0].entryID.hasPrefix("review:"))
    }

    /// 본문도 짝지을 코드 코멘트도 없는 코멘트 리뷰는 받는 개수 밖으로 밀린 껍데기라 줄로 세우지 않는다.
    func testDropsEmptyCommentShells() {
        let found = ActivityLog.actions(in: pr(
            reviews: [PRReviewEvent(author: me, state: "COMMENTED", submittedAt: at(10), body: "")]), viewer: me)
        XCTAssertTrue(found.isEmpty)
    }

    // MARK: 쌓기

    /// 같은 리뷰는 한 번만 들어가고, 나중에 무효가 되거나 PR 이 머지되면 그 줄을 고친다. 새것이 앞이다.
    func testAbsorbUpdatesExistingRecords() {
        var log = ActivityLog()
        let approved = PRReviewEvent(author: me, state: "APPROVED", submittedAt: at(10), body: "")
        XCTAssertTrue(log.absorb([pr(reviews: [approved])], viewer: me, now: at(60)))
        XCTAssertFalse(log.absorb([pr(reviews: [approved])], viewer: me, now: at(60)))

        var dismissed = approved
        dismissed.state = "DISMISSED"
        let comment = PRIssueComment(author: me, body: "다시 볼게요", createdAt: at(40))
        XCTAssertTrue(log.absorb([pr(state: "MERGED", comments: [comment], reviews: [dismissed])], viewer: me, now: at(60)))
        XCTAssertEqual(log.records.map(\.action), [.comment, .dismissed])
        XCTAssertEqual(log.records.map(\.prState), ["MERGED", "MERGED"])
    }

    /// 받는 개수 밖으로 밀려 코드 코멘트를 덜 센 PR 이 다시 와도 앞서 센 수를 지킨다.
    func testKeepsEarlierCodeCommentCountWhenThreadsScrollAway() {
        var log = ActivityLog()
        let review = PRReviewEvent(author: me, state: "COMMENTED", submittedAt: at(10), body: "몇 군데 봤어요")
        log.absorb([pr(reviews: [review], threads: [[threadComment(me, "하나", minute: 5)],
                                                    [threadComment(me, "둘", minute: 6)]])], viewer: me, now: at(60))
        log.absorb([pr(reviews: [review])], viewer: me, now: at(60))
        XCTAssertEqual(log.records.first?.codeComments, 2)
        XCTAssertEqual(log.records.first?.path, "Sources/App/Feature.swift")
    }

    /// 오래된 것은 넣지 않는다 — 넣었다가 정리에서 바로 빠진다.
    func testIgnoresRecordsOlderThanMemory() {
        var log = ActivityLog()
        let old = PRIssueComment(author: me, body: "옛날 코멘트", createdAt: at(0))
        log.absorb([pr(comments: [old])], viewer: me, now: at(0).addingTimeInterval(ActivityLog.memory + 60))
        XCTAssertTrue(log.records.isEmpty)
    }

    /// 검색은 둘 — 리뷰한 PR · 개요에 코멘트한 PR. 둘 다 내가 올린 PR 은 뺀다.
    func testQueriesSplitReviewedAndCommented() {
        let queries = ActivityLog.queries(repos: [RepoID(owner: "acme", name: "app")], viewer: me, since: at(0))
        XCTAssertEqual(queries.count, 2)
        XCTAssertTrue(queries[0].contains("reviewed-by:\(me)"))
        XCTAssertTrue(queries[1].contains("commenter:\(me)"))
        XCTAssertTrue(queries.allSatisfy { $0.contains("-author:\(me)") && $0.contains("repo:acme/app") })
    }
}
