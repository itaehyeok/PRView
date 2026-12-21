import XCTest
@testable import PRayerCore

/// My 탭 한 줄기 — 나를 부른 글과 내가 한 일을 시간순으로 섞고, 칩으로 거르고, 날마다 자른다.
final class MyTimelineTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func mention(_ id: String, minutes: Double) -> MentionRecord {
        MentionRecord(id: id, prKey: "acme/app#1", prNumber: 1, prTitle: "제목", prState: "OPEN", author: "jun",
                      place: .comment, excerpt: "@me 봐 주세요", at: base.addingTimeInterval(minutes * 60),
                      entryID: "comment:jun:\(id)")
    }

    private func activity(_ id: String, minutes: Double) -> ActivityRecord {
        ActivityRecord(id: id, prKey: "acme/app#2", prNumber: 2, prTitle: "다른 제목", prAuthor: "kim", prState: "OPEN",
                       action: .approved, excerpt: "", at: base.addingTimeInterval(minutes * 60), entryID: "review:me:\(id)")
    }

    func testAllMixesBothNewestFirst() {
        let items = MyTimeline.items(mentions: [mention("m1", minutes: 10), mention("m2", minutes: 30)],
                                     activity: [activity("a1", minutes: 20), activity("a2", minutes: 40)],
                                     filter: .all)
        XCTAssertEqual(items.map(\.id), ["activity|a2", "mention|m2", "activity|a1", "mention|m1"])
    }

    func testFiltersKeepOneSide() {
        let mentions = [mention("m1", minutes: 10)]
        let activity = [activity("a1", minutes: 20)]
        XCTAssertEqual(MyTimeline.items(mentions: mentions, activity: activity, filter: .mentions).map(\.id), ["mention|m1"])
        XCTAssertEqual(MyTimeline.items(mentions: mentions, activity: activity, filter: .mine).map(\.id), ["activity|a1"])
    }

    /// 같은 시각이면 멘션이 앞 — 남이 부른 글이 먼저 눈에 들어오게.
    func testSameTimePutsMentionFirst() {
        let items = MyTimeline.items(mentions: [mention("m1", minutes: 5)], activity: [activity("a1", minutes: 5)],
                                     filter: .all)
        XCTAssertEqual(items.map(\.id), ["mention|m1", "activity|a1"])
    }

    /// 두 기록의 id 가 같아도 줄 id 는 겹치지 않는다.
    func testIDsDoNotCollideAcrossKinds() {
        let items = MyTimeline.items(mentions: [mention("same", minutes: 1)], activity: [activity("same", minutes: 2)],
                                     filter: .all)
        XCTAssertEqual(Set(items.map(\.id)).count, 2)
    }

    func testDaysSplitInOrder() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let items = MyTimeline.items(mentions: [mention("m1", minutes: 0)],
                                     activity: [activity("a1", minutes: 60 * 24), activity("a2", minutes: 60 * 24 + 5)],
                                     filter: .all)
        let days = MyTimeline.days(items, calendar: calendar)
        XCTAssertEqual(days.count, 2)
        XCTAssertEqual(days[0].items.map(\.id), ["activity|a2", "activity|a1"])
        XCTAssertEqual(days[1].items.map(\.id), ["mention|m1"])
    }
}
