import XCTest
@testable import PRayerCore

/// 나를 부른 글의 기록(MentionLog) — 목록 탭 "@me" 와 멘션 알림이 본다.
final class MentionLogTests: XCTestCase {
    private let me = "sam-lee"
    /// PR 작성자(Fixtures 기본값).
    private let author = "riley-park-acme"
    private let other = "jamie-acme"
    private let base = Date(timeIntervalSince1970: 1_780_000_000)

    private func at(_ minute: Int) -> Date { base.addingTimeInterval(Double(minute) * 60) }

    private func threadComment(_ who: String, _ body: String, minute: Int) -> ReviewThreadComment {
        ReviewThreadComment(author: who, body: body, createdAt: at(minute).ISO8601Format())
    }

    private func pr(number: Int = 42, body: String = "리뷰 포인트: 오류 처리", state: String = "OPEN",
                    comments: [PRIssueComment] = [], reviews: [PRReviewEvent] = [],
                    threads: [[ReviewThreadComment]] = []) -> PullRequestInfo {
        var pr = Fixtures.pr(number: number, state: state)
        pr.bodyText = body
        pr.issueComments = comments
        pr.reviewEvents = reviews
        pr.threads = threads.enumerated().map { index, comments in
            PRReviewThread(id: "T\(number)-\(index)", path: "Sources/App/Feature.swift", line: 10 + index,
                           isResolved: false, isOutdated: false, comments: comments)
        }
        return pr
    }

    // MARK: 찾기

    /// 본문·리뷰 본문·대화 코멘트·코드 코멘트 네 곳 모두. 내가 쓴 글은 세지 않는다.
    func testFindsEveryPlaceButMyOwnPosts() {
        let found = MentionLog.mentions(in: pr(
            body: "@sam-lee 님 간격 값 봐 주세요",
            comments: [PRIssueComment(author: other, body: "@sam-lee 스크린샷도요", createdAt: at(3)),
                       PRIssueComment(author: me, body: "@sam-lee 메모", createdAt: at(4))],
            reviews: [PRReviewEvent(author: other, state: "COMMENTED", submittedAt: at(5), body: "@SAM-LEE 확인 부탁")],
            threads: [[threadComment(other, "여기 봐 주세요", minute: 6), threadComment(author, "@sam-lee 님 의견은요?", minute: 7)]]
        ), viewer: me)

        XCTAssertEqual(Set(found.map(\.place)), [.body, .comment, .review, .codeComment])
        XCTAssertEqual(found.count, 4)
        XCTAssertFalse(found.contains { $0.author == me })

        let body = try? XCTUnwrap(found.first { $0.place == .body })
        XCTAssertEqual(body?.entryID, PRActivity.bodyEntryID)
        XCTAssertEqual(body?.at, Fixtures.pr().createdAt, "본문은 PR 을 올린 시각으로 넣는다")

        let code = try? XCTUnwrap(found.first { $0.place == .codeComment })
        XCTAssertEqual(code?.path, "Sources/App/Feature.swift")
        XCTAssertEqual(code?.line, 10)
        XCTAssertEqual(code?.entryID, "thread:T42-0", "답글이 불러도 스레드 줄로 간다")
        XCTAssertEqual(code?.at, at(7), "시각은 그 답글이 달린 시각이다")
        XCTAssertEqual(code?.replyID, "T42-0|\(author)|\(at(7).ISO8601Format())")
    }

    /// 목록의 @me(PRActivityBuilder)와 같은 대화 줄로 간다 — 팝오버 줄과 활동 줄이 같은 곳을 가리켜야 한다.
    func testEntryIDsMatchListActivity() {
        let mentioning = pr(comments: [PRIssueComment(author: other, body: "@sam-lee 봐 주세요", createdAt: at(3))])
        let activityEntry = PRActivityBuilder.build(from: mentioning, limit: nil, viewer: me).compactMap(\.mentionEntryID)
        XCTAssertEqual(MentionLog.mentions(in: mentioning, viewer: me).map(\.entryID), activityEntry)
    }

    /// 미리보기는 멘션 자리부터 — 글 첫머리면 왜 불렀는지 안 보인다.
    func testExcerptStartsNearTheMention() {
        let long = String(repeating: "앞에 긴 설명이 이어집니다. ", count: 10) + "마지막으로 @sam-lee 님 확인 부탁드려요"
        let found = MentionLog.mentions(in: pr(comments: [PRIssueComment(author: other, body: long, createdAt: at(1))]),
                                        viewer: me)
        XCTAssertTrue(found.first?.excerpt.hasPrefix("… ") == true)
        XCTAssertTrue(found.first?.excerpt.contains("@sam-lee") == true)
    }

    // MARK: 기록

    func testAbsorbAddsOnceAndReturnsOnlyNewUnread() {
        var log = MentionLog(since: .distantPast)
        let first = pr(comments: [PRIssueComment(author: other, body: "@sam-lee 봐 주세요", createdAt: at(1))])
        XCTAssertEqual(log.absorb([first], viewer: me, now: at(10)).count, 1)
        XCTAssertTrue(log.absorb([first], viewer: me, now: at(11)).isEmpty, "이미 있는 것은 다시 새것이 아니다")
        XCTAssertEqual(log.records.count, 1)
        XCTAssertEqual(log.unreadCount, 1)

        var second = first
        second.issueComments.append(PRIssueComment(author: author, body: "@sam-lee 하나 더", createdAt: at(12)))
        let added = log.absorb([second], viewer: me, now: at(13))
        XCTAssertEqual(added.map(\.author), [author])
        XCTAssertEqual(log.records.map(\.author), [author, other], "새것이 앞이다")
    }

    /// 이 기능을 켜기 전에 달린 멘션은 확인한 것으로 들어온다 — 업데이트하자마자 지난 멘션이 다 안 읽은 것으로 쌓이면 안 된다.
    func testMentionsBeforeSinceAreAlreadyRead() {
        var log = MentionLog(since: at(5))
        let added = log.absorb([pr(comments: [PRIssueComment(author: other, body: "@sam-lee 예전", createdAt: at(1)),
                                              PRIssueComment(author: other, body: "@sam-lee 새것", createdAt: at(8))])],
                               viewer: me, now: at(10))
        XCTAssertEqual(added.map(\.excerpt), ["@sam-lee 새것"])
        XCTAssertEqual(log.records.count, 2, "예전 것도 기록에는 남는다")
        XCTAssertEqual(log.unreadCount, 1)
    }

    /// 확인 여부는 다시 받아도 그대로고, PR 제목·상태는 새로 적는다. 목록에서 빠진 PR 의 기록도 남는다.
    func testReabsorbKeepsReadStateAndUpdatesPR() {
        var log = MentionLog(since: .distantPast)
        let open = pr(comments: [PRIssueComment(author: other, body: "@sam-lee 봐 주세요", createdAt: at(1))])
        log.absorb([open], viewer: me, now: at(2))
        XCTAssertTrue(log.markAllRead())

        var merged = open
        merged.state = "MERGED"
        merged.title = "제목을 고쳤습니다"
        XCTAssertTrue(log.absorb([merged], viewer: me, now: at(3)).isEmpty)
        XCTAssertEqual(log.records.first?.prState, "MERGED")
        XCTAssertEqual(log.records.first?.prTitle, "제목을 고쳤습니다")
        XCTAssertEqual(log.unreadCount, 0)

        log.absorb([], viewer: me, now: at(4))
        XCTAssertEqual(log.records.count, 1, "PR 이 목록에서 빠져도 기록은 남는다")
    }

    func testNoViewerAddsNothing() {
        var log = MentionLog(since: .distantPast)
        XCTAssertTrue(log.absorb([pr(body: "@sam-lee")], viewer: nil).isEmpty)
        XCTAssertTrue(log.records.isEmpty)
    }

    // MARK: 내 코멘트 답글

    /// @ 없이 온 답글은 Reply 로, 나를 부른 답글은 Mention 한 줄로만 들어온다 — 같은 글이 두 줄이면 안 된다.
    func testRepliesJoinWithoutDuplicatingMentions() {
        var log = MentionLog(since: .distantPast)
        log.absorb([pr(threads: [
            [threadComment(me, "왜 이렇게 했나요?", minute: 1), threadComment(author, "캐시 때문입니다", minute: 2)],
            [threadComment(me, "이름이 헷갈려요", minute: 3), threadComment(author, "@sam-lee 고쳤습니다", minute: 4)]
        ])], viewer: me, now: at(10))

        XCTAssertEqual(log.records.count, 2)
        XCTAssertEqual(log.records.map(\.isReply), [false, true], "새것이 앞이다")
        XCTAssertEqual(log.unreadCount, 2)
        let reply = log.records.last
        XCTAssertEqual(reply?.entryID, "thread:T42-0")
        XCTAssertEqual(reply?.replyID, "T42-0|\(author)|\(at(2).ISO8601Format())")
        XCTAssertEqual(reply?.excerpt, "캐시 때문입니다")
    }

    /// 글을 고쳐 @ 를 넣으면 줄이 늘지 않고 그 줄이 멘션이 된다.
    func testReplyEditedIntoMentionStaysOneRecord() {
        var log = MentionLog(since: .distantPast)
        log.absorb([pr(threads: [[threadComment(me, "질문", minute: 1), threadComment(author, "답", minute: 2)]])],
                   viewer: me, now: at(5))
        XCTAssertEqual(log.records.map(\.isReply), [true])
        log.absorb([pr(threads: [[threadComment(me, "질문", minute: 1), threadComment(author, "@sam-lee 답", minute: 2)]])],
                   viewer: me, now: at(6))
        XCTAssertEqual(log.records.map(\.isReply), [false])
    }

    /// 그 PR 을 열어 이미 본 답글은 확인한 것으로 들어온다 — 업데이트하자마자 본 답글이 안 읽은 것으로 쌓이면 안 된다.
    func testRepliesSeenByOpeningThePRComeInRead() {
        let seen = pr(threads: [[threadComment(me, "질문", minute: 1), threadComment(author, "답", minute: 2)]])
        var state = MyReplyReadState(since: .distantPast)
        state.markRead(seen, viewer: me)
        var later = seen
        later.threads[0].comments.append(threadComment(author, "덧붙임", minute: 7))

        var log = MentionLog(since: .distantPast)
        log.absorb([later], viewer: me, replyRead: state, now: at(10))
        XCTAssertEqual(log.records.map(\.excerpt), ["덧붙임", "답"])
        XCTAssertEqual(log.records.map(\.isRead), [false, true])
    }

    /// PR 을 열면 답글만 확인한 것이 된다. 멘션은 그 글로 찾아가야 확인한 것이다.
    func testOpeningThePRReadsRepliesButNotMentions() {
        var log = MentionLog(since: .distantPast)
        let mixed = pr(comments: [PRIssueComment(author: other, body: "@sam-lee 봐 주세요", createdAt: at(3))],
                       threads: [[threadComment(me, "질문", minute: 1), threadComment(author, "답", minute: 2)]])
        log.absorb([mixed], viewer: me, now: at(5))
        XCTAssertTrue(log.markRepliesRead(prKey: mixed.id))
        XCTAssertEqual(log.records.filter { !$0.isRead }.map(\.isReply), [false])
        XCTAssertFalse(log.markRepliesRead(prKey: mixed.id))
    }

    /// 웹에서 다시 답했어도 그 앞의 답글은 본 것이다.
    func testAnsweringAgainReadsTheReply() {
        var log = MentionLog(since: .distantPast)
        var thread = pr(threads: [[threadComment(me, "질문", minute: 1), threadComment(author, "답", minute: 2)]])
        log.absorb([thread], viewer: me, now: at(5))
        XCTAssertEqual(log.unreadCount, 1)
        thread.threads[0].comments.append(threadComment(me, "알겠습니다", minute: 6))
        log.absorb([thread], viewer: me, now: at(7))
        XCTAssertEqual(log.unreadCount, 0)
        XCTAssertEqual(log.records.count, 1, "기록에는 남는다")
    }

    /// 알림을 보내지 않는 받기는 멘션을 넣지 않는다 — 먼저 넣으면 뒤이은 목록 받기가 새 멘션으로 보지 않아 알림이 빠진다.
    func testRepliesOnlyLeavesMentionsForTheListFetch() {
        var log = MentionLog(since: .distantPast)
        let mixed = pr(comments: [PRIssueComment(author: other, body: "@sam-lee 봐 주세요", createdAt: at(3))],
                       threads: [[threadComment(me, "질문", minute: 1), threadComment(author, "답", minute: 2)]])
        log.absorb([mixed], viewer: me, repliesOnly: true, now: at(5))
        XCTAssertEqual(log.records.map(\.isReply), [true])
        XCTAssertEqual(log.absorb([mixed], viewer: me, now: at(6)).map(\.isReply), [false])
    }

    /// 답글을 같이 쌓기 전 파일(종류 키가 없다)도 읽히고, 멘션으로 본다.
    func testRecordsWithoutKindReadAsMentions() throws {
        var log = MentionLog(since: .distantPast)
        log.absorb([pr(comments: [PRIssueComment(author: other, body: "@sam-lee 봐 주세요", createdAt: at(1))])],
                   viewer: me, now: at(2))
        let data = try JSONEncoder().encode(log)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("\"kind\""))
        XCTAssertEqual(try JSONDecoder().decode(MentionLog.self, from: data).records.map(\.isReply), [false])
    }

    // MARK: 확인

    /// 활동 줄의 @me 로 스레드를 찾아가면 그 스레드에서 나를 부른 답글이 다 확인된다.
    func testMarkReadByEntryCoversTheWholeThread() {
        var log = MentionLog(since: .distantPast)
        let mentioning = pr(
            comments: [PRIssueComment(author: other, body: "@sam-lee 따로", createdAt: at(1))],
            threads: [[threadComment(other, "@sam-lee 하나", minute: 2), threadComment(author, "@sam-lee 둘", minute: 3)]])
        log.absorb([mentioning], viewer: me, now: at(4))
        XCTAssertEqual(log.unreadCount, 3)

        XCTAssertTrue(log.markRead(prKey: mentioning.id, entryID: "thread:T42-0"))
        XCTAssertEqual(log.records.filter { !$0.isRead }.map(\.place), [.comment])
        XCTAssertFalse(log.markRead(prKey: mentioning.id, entryID: "thread:T42-0"), "바뀐 것이 없으면 저장하지 않는다")
    }

    func testMarkUnreadPutsItBack() {
        var log = MentionLog(since: .distantPast)
        log.absorb([pr(body: "@sam-lee 봐 주세요")], viewer: me, now: at(1))
        let id = try? XCTUnwrap(log.records.first?.id)
        XCTAssertTrue(log.markRead([id ?? ""]))
        XCTAssertEqual(log.unreadCount, 0)
        XCTAssertTrue(log.markUnread(id ?? ""))
        XCTAssertEqual(log.unreadCount, 1)
        XCTAssertFalse(log.markUnread(id ?? ""))
    }

    // MARK: 정리

    /// 오래된 것은 버리고, 버린 것이 다시 받혀도 새로 들어오지 않는다.
    func testOldRecordsAreDroppedAndNotReadded() {
        var log = MentionLog(since: .distantPast)
        let mentioning = pr(comments: [PRIssueComment(author: other, body: "@sam-lee 봐 주세요", createdAt: at(0))])
        log.absorb([mentioning], viewer: me, now: at(1))
        let later = at(0).addingTimeInterval(MentionLog.memory + 60)
        XCTAssertTrue(log.prune(now: later))
        XCTAssertTrue(log.records.isEmpty)
        XCTAssertTrue(log.absorb([mentioning], viewer: me, now: later).isEmpty)
        XCTAssertTrue(log.records.isEmpty)
    }

    /// 상한을 넘으면 오래된 것부터 버리고, 버린 것보다 오래된 것은 다시 들어오지 않는다.
    func testCapsRecordCount() {
        var log = MentionLog(since: .distantPast)
        let many = (0..<(MentionLog.maxRecords + 5)).map { minute in
            PRIssueComment(author: other, body: "@sam-lee \(minute)", createdAt: at(minute))
        }
        log.absorb([pr(comments: many)], viewer: me, now: at(MentionLog.maxRecords + 10))
        XCTAssertEqual(log.records.count, MentionLog.maxRecords)
        XCTAssertEqual(log.records.last?.at, at(5), "가장 오래된 다섯이 빠졌다")

        XCTAssertTrue(log.absorb([pr(comments: many)], viewer: me, now: at(MentionLog.maxRecords + 11)).isEmpty)
        XCTAssertEqual(log.records.count, MentionLog.maxRecords)
    }

    /// 켤 때 따라잡기는 등록한 레포의 닫힌 PR 만, 마지막으로 본 뒤에 움직인 것만 묻는다.
    func testCatchUpQuery() {
        let query = MentionLog.catchUpQuery(repos: [Fixtures.repo, RepoID(owner: "acme", name: "sample-sdk")],
                                            viewer: me, since: base)
        XCTAssertEqual(query, "repo:acme/sample-ios repo:acme/sample-sdk is:pr is:closed mentions:sam-lee "
                       + "updated:>=\(base.ISO8601Format()) sort:updated-desc")
    }

    func testCodableRoundTrip() throws {
        var log = MentionLog(since: at(0))
        log.absorb([pr(body: "@sam-lee 봐 주세요", threads: [[threadComment(other, "@sam-lee 여기", minute: 3)]])],
                   viewer: me, now: at(5))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(MentionLog.self, from: encoder.encode(log)), log)
    }

    // MARK: - 지난 멘션 채우기

    func testBackfillQuerySearchesOpenAndClosedWithinWindow() {
        let now = base
        let query = MentionLog.backfillQuery(repos: [RepoID(owner: "acme", name: "app")], viewer: me, now: now)
        XCTAssertTrue(query.contains("repo:acme/app"))
        XCTAssertTrue(query.contains("mentions:\(me)"))
        // 열림·닫힘 모두 — 닫힘만 보는 따라잡기와 다르다.
        XCTAssertFalse(query.contains("is:closed"))
        XCTAssertFalse(query.contains("is:open"))
        // 기간 없이 긁으면 502 — 30일로 건다.
        XCTAssertTrue(query.contains("updated:>=\(now.addingTimeInterval(-MentionLog.backfillWindow).ISO8601Format())"))
    }

    func testOldFileWithoutBackfillDecodesAsNotBackfilled() throws {
        let old = #"{"since": 700000000, "records": []}"#
        let log = try JSONDecoder().decode(MentionLog.self, from: Data(old.utf8))
        XCTAssertNil(log.backfilledAt)
    }

    func testBackfilledMentionsBeforeSinceAreRead() {
        var log = MentionLog(since: at(100))
        let old = pr(comments: [PRIssueComment(author: other, body: "@\(me) 확인 부탁", createdAt: at(10))])
        let added = log.absorb([old], viewer: me, now: at(200))
        XCTAssertTrue(added.isEmpty)
        XCTAssertEqual(log.records.count, 1)
        XCTAssertEqual(log.records.first?.isRead, true)
    }
}
