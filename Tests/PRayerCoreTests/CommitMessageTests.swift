import XCTest
@testable import PRayerCore

/// 대화 탭 커밋 줄을 펼쳤을 때 보일 제목·본문. 여기서 줄이 빠지면 펼쳐도 메시지 일부를 못 본다.
final class CommitMessageTests: XCTestCase {
    func testTitleOnly() {
        XCTAssertEqual(CommitMessage.split("Fix login button"),
                       CommitMessage.Parts(title: "Fix login button", body: ""))
    }

    func testTitleAndBodyDropsBlankSeparator() {
        let message = "Fix login button\n\nWhat:\n- move it above the keyboard\n\nWhy:\n- it was hidden\n"
        XCTAssertEqual(CommitMessage.split(message),
                       CommitMessage.Parts(title: "Fix login button",
                                           body: "What:\n- move it above the keyboard\n\nWhy:\n- it was hidden"))
    }

    /// 첫 문단이 여러 줄이어도 둘째 줄을 버리지 않는다 — 본문 맨 앞에 남는다.
    func testMultiLineFirstParagraphKeepsSecondLine() {
        let message = "Fix login button\nand its label\n\nMore detail"
        XCTAssertEqual(CommitMessage.split(message),
                       CommitMessage.Parts(title: "Fix login button", body: "and its label\n\nMore detail"))
    }

    func testCRLFAndLeadingBlankLines() {
        let message = "\r\n\r\nFix login button\r\n\r\nBody line\r\n"
        XCTAssertEqual(CommitMessage.split(message),
                       CommitMessage.Parts(title: "Fix login button", body: "Body line"))
    }

    func testEmptyMessage() {
        XCTAssertEqual(CommitMessage.split(""), CommitMessage.Parts(title: "", body: ""))
        XCTAssertEqual(CommitMessage.split("\n\n"), CommitMessage.Parts(title: "", body: ""))
    }

    /// 본문 안의 들여쓰기와 빈 줄은 그대로 둔다 — 목록·코드 조각이 커밋 메시지에 자주 들어간다.
    func testBodyKeepsIndentationAndInnerBlankLines() {
        let message = "Title\n\n  indented\n\n\n- item"
        XCTAssertEqual(CommitMessage.split(message).body, "indented\n\n\n- item")
    }

    func testDecodesMessagesByOid() throws {
        let json = """
        {"repository":{"pullRequest":{"commits":{"nodes":[
          {"commit":{"oid":"aaa111","message":"First\\n\\nBody"}},
          {"commit":{"oid":"bbb222","message":"Second"}},
          {"commit":{"oid":null,"message":"orphan"}},
          {"commit":null}
        ]}}}}
        """
        let data = try JSONDecoder().decode(CommitMessagesData.self, from: Data(json.utf8))
        XCTAssertEqual(data.messages, ["aaa111": "First\n\nBody", "bbb222": "Second"])
    }

    func testDecodesMissingPullRequestAsEmpty() throws {
        let data = try JSONDecoder().decode(CommitMessagesData.self, from: Data(#"{"repository":null}"#.utf8))
        XCTAssertEqual(data.messages, [:])
    }
}
