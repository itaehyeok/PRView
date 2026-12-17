import XCTest
@testable import PRayerCore

/// 개요 탭에서 다는 답글의 본문 — 스레드는 그대로, 리뷰 글·코멘트는 인용 + 멘션.
final class ConversationReplyTests: XCTestCase {
    private let review = ConversationReply.Target.quote(entryID: "review:sam:1", author: "sam",
                                                        body: "에러 처리가 빠진 곳이 두 군데 있어요.\n실패하면 알려 주세요.")

    func testThreadReplyIsSentAsWritten() {
        let body = ConversationReply.body(text: "  weak 로 바꿨습니다.\n", for: .thread(id: "PRRT_1"), viewer: "alex")
        XCTAssertEqual(body, "weak 로 바꿨습니다.")
    }

    func testQuoteReplyQuotesAndMentions() {
        let body = ConversationReply.body(text: "두 곳 다 고쳤어요.", for: review, viewer: "alex")
        XCTAssertEqual(body, "> 에러 처리가 빠진 곳이 두 군데 있어요.\n> 실패하면 알려 주세요.\n\n@sam 두 곳 다 고쳤어요.")
    }

    /// 쓴 글에서 이미 불렀으면 멘션을 또 붙이지 않는다. 이름이 앞부분만 같은 사람은 부른 것이 아니다.
    func testMentionIsNotDoubled() {
        XCTAssertTrue(ConversationReply.body(text: "@Sam 고쳤어요", for: review, viewer: "alex").hasSuffix("\n\n@Sam 고쳤어요"))
        XCTAssertTrue(ConversationReply.body(text: "@samantha 도 봐 주세요", for: review, viewer: "alex")
            .hasSuffix("\n\n@sam @samantha 도 봐 주세요"))
    }

    /// 내 글에 다는 인용 답글은 나를 부르지 않는다.
    func testNoMentionOfMyself() {
        XCTAssertNil(ConversationReply.mention(author: "Alex", viewer: "alex"))
        XCTAssertEqual(ConversationReply.mention(author: "sam", viewer: "alex"), "@sam")
    }

    /// 긴 글은 앞 세 줄까지, 봇이 숨겨 둔 HTML 주석과 빈 줄은 빼고 인용한다.
    func testExcerptKeepsFirstVisibleLines() {
        let body = "<!-- bot:marker -->\n첫 줄\n\n둘째 줄\n셋째 줄\n넷째 줄"
        XCTAssertEqual(ConversationReply.excerpt(of: body), "첫 줄\n둘째 줄\n셋째 줄 …")
    }

    func testExcerptCutsLongLine() {
        let long = String(repeating: "가", count: 400)
        let excerpt = ConversationReply.excerpt(of: long)
        XCTAssertEqual(excerpt, String(repeating: "가", count: ConversationReply.quoteMaxCharacters) + " …")
    }

    func testShortBodyIsQuotedWhole() {
        XCTAssertEqual(ConversationReply.excerpt(of: "한 줄"), "한 줄")
    }

    /// 응답이 늦었거나 5xx 면 이미 올라갔을 수 있다 — 그대로 다시 보내라고 하면 두 번 달린다.
    func testTimeoutWarnsItMayHavePosted() {
        let timeout = GitHubError.cli("GitHub 조회가 제한 시간(60초)을 넘겼습니다.")
        XCTAssertTrue(ConversationReply.failureMessage(for: timeout).contains("이미 올라갔을 수"))
        XCTAssertTrue(ConversationReply.failureMessage(for: GitHubError.cli("gh: HTTP 502")).contains("이미 올라갔을 수"))
        XCTAssertTrue(ConversationReply.failureMessage(for: GitHubError.cli("error connecting to api.github.com"))
            .hasPrefix("인터넷에 연결할 수 없습니다"))
    }

    func testTargetKeys() {
        XCTAssertEqual(ConversationReply.Target.thread(id: "PRRT_1").key, "thread:PRRT_1")
        XCTAssertEqual(review.key, "review:sam:1")
        XCTAssertTrue(ConversationReply.Target.thread(id: "PRRT_1").isThread)
        XCTAssertFalse(review.isThread)
    }
}
