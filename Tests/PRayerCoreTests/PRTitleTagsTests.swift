import XCTest
@testable import PRayerCore

/// 제목 앞 대괄호 태그 떼기 — My 탭 줄이 제목을 짧게 보일 때 쓴다.
final class PRTitleTagsTests: XCTestCase {
    func testStripsLeadingTags() {
        XCTAssertEqual(PRTitleTags.stripped("[APP-1024][IOS][Share] 공유 시트 이미지 저장"), "공유 시트 이미지 저장")
        XCTAssertEqual(PRTitleTags.stripped("[IOS] [Home]  첫 화면 간격"), "첫 화면 간격")
    }

    func testKeepsTitleWithoutLeadingTags() {
        XCTAssertEqual(PRTitleTags.stripped("docs(readme): 설치 방법"), "docs(readme): 설치 방법")
        XCTAssertEqual(PRTitleTags.stripped("공유 [곡] 시트"), "공유 [곡] 시트")
    }

    /// 태그뿐이거나 대괄호가 안 닫혔으면 그대로 — 빈 줄을 보이지 않는다.
    func testKeepsTitleWhenNothingLeftOrUnclosed() {
        XCTAssertEqual(PRTitleTags.stripped("[WIP]"), "[WIP]")
        XCTAssertEqual(PRTitleTags.stripped("[APP-1 제목"), "[APP-1 제목")
    }
}
