import XCTest
@testable import PRayerCore

/// 2026-12-18 탭 개편 — Open(To review · Approved) · Closed · Saved · My. (이름·Approved 칸은 2026-12-21)
final class TabRestructureTests: XCTestCase {
    private let open = PRListScope.open
    private let merged = PRListScope.recentAll(.week)

    private func reviewed(_ state: String, at commit: String? = nil, reRequested: Bool = false) -> PullRequestInfo {
        var pr = Fixtures.pr(viewerHasReviewRequest: reRequested, viewerLatestReviewState: state)
        pr.viewerLatestReviewCommit = commit ?? pr.headRefOid
        return pr
    }

    // MARK: To review

    func testNeverReviewedIsWaiting() {
        XCTAssertTrue(PRVisibility.waitsForViewer(Fixtures.pr(viewerHasReviewRequest: true)))
        // 요청 없이 레포에 열린 PR 도 내가 안 봤으면 기다린다 — 지금 Open 이 레포의 열린 PR 을 다 보이는 것과 같다.
        XCTAssertTrue(PRVisibility.waitsForViewer(Fixtures.pr(viewerHasReviewRequest: false)))
    }

    func testApprovedMovesFromWaitingToApproved() {
        let pr = reviewed("APPROVED")
        XCTAssertFalse(PRVisibility.waitsForViewer(pr))
        XCTAssertFalse(PRVisibility.scopeIncludes(pr: pr, scope: open, approvedInWindow: true, part: .waiting))
        XCTAssertTrue(PRVisibility.scopeIncludes(pr: pr, scope: open, approvedInWindow: true, part: .approved))
    }

    // MARK: Approved

    /// Approved 칸은 내 승인이 살아 있는 열린 PR 만 — 안 본 것·코멘트만 남긴 것·승인이 지워진 것은 없다.
    func testApprovedPartHoldsOnlyLiveApprovals() {
        func inApproved(_ pr: PullRequestInfo) -> Bool {
            PRVisibility.scopeIncludes(pr: pr, scope: open, approvedInWindow: false, part: .approved)
        }
        XCTAssertFalse(inApproved(Fixtures.pr(viewerHasReviewRequest: true)))
        XCTAssertFalse(inApproved(reviewed("COMMENTED")))
        XCTAssertFalse(inApproved(reviewed("DISMISSED")))
        XCTAssertFalse(inApproved(Fixtures.pr(state: "MERGED", viewerLatestReviewState: "APPROVED")))
        // 승인 뒤 다시 봐 달라고 했으면 To review 칸에도 뜨지만, 승인은 살아 있어 여기에도 남는다.
        XCTAssertTrue(inApproved(reviewed("APPROVED", reRequested: true)))
        // 승인 뒤 스레드에 답만 달아 마지막 리뷰가 COMMENTED 여도 승인은 살아 있다.
        var commentedAfter = reviewed("COMMENTED")
        commentedAfter.viewerOpinion = ViewerOpinion(state: "APPROVED", commitOid: commentedAfter.headRefOid)
        XCTAssertTrue(inApproved(commentedAfter))
        // 승인 뒤 초안으로 돌아가도 내가 Approve 한 PR 이다.
        var draft = reviewed("APPROVED")
        draft.isDraft = true
        XCTAssertTrue(inApproved(draft))
        XCTAssertFalse(PRVisibility.scopeIncludes(pr: draft, scope: open, approvedInWindow: false, part: .waiting))
    }

    func testReRequestedComesBackEvenAfterApproval() {
        XCTAssertTrue(PRVisibility.waitsForViewer(reviewed("APPROVED", reRequested: true)))
    }

    func testDismissedApprovalComesBack() {
        XCTAssertTrue(PRVisibility.waitsForViewer(reviewed("DISMISSED")))
    }

    func testCommentOnlyWaitsAgainAfterNewCommit() {
        XCTAssertFalse(PRVisibility.waitsForViewer(reviewed("COMMENTED")))
        XCTAssertFalse(PRVisibility.waitsForViewer(reviewed("CHANGES_REQUESTED")))
        XCTAssertTrue(PRVisibility.waitsForViewer(reviewed("CHANGES_REQUESTED", at: "bbbbbbbbbbbb2222")))
    }

    /// 승인하지 않은 초안과 끝난 PR 은 Open 의 어느 칸에도 없다.
    func testDraftAndClosedAreInNeitherPart() {
        for part in ToReviewPart.allCases {
            XCTAssertFalse(PRVisibility.scopeIncludes(pr: Fixtures.pr(isDraft: true), scope: open,
                                                      approvedInWindow: false, part: part))
            XCTAssertFalse(PRVisibility.scopeIncludes(pr: Fixtures.pr(state: "MERGED"), scope: open,
                                                      approvedInWindow: false, part: part))
        }
    }

    // MARK: Closed

    func testClosedTabShowsOnlyFinishedPRs() {
        XCTAssertFalse(PRVisibility.scopeIncludes(pr: Fixtures.pr(state: "OPEN"), scope: merged, approvedInWindow: false))
        XCTAssertTrue(PRVisibility.scopeIncludes(pr: Fixtures.pr(state: "MERGED"), scope: merged, approvedInWindow: false))
        XCTAssertTrue(PRVisibility.scopeIncludes(pr: Fixtures.pr(state: "CLOSED"), scope: merged, approvedInWindow: false))
        XCTAssertEqual(PRListScopeKind.open.shortLabel, "Open")
        XCTAssertEqual(ToReviewPart.allCases.map(\.label), ["To review", "Approved"])
        XCTAssertEqual(PRListScopeKind.recentAll.shortLabel, "Closed")
        XCTAssertEqual(PRListScopeKind.tabKinds, [.open, .recentAll])
    }

    /// Closed 의 My PRs 칸 — 끝난 PR 가운데 내가 올린 것만. 열린 내 PR 은 어느 칸에도 없다(Open 맨 위 묶음이 맡는다).
    func testClosedMyPRsPartHoldsOnlyMyFinishedPRs() {
        func inMine(_ pr: PullRequestInfo) -> Bool {
            PRVisibility.scopeIncludes(pr: pr, scope: merged, approvedInWindow: false, closedPart: .mine)
        }
        var mine = Fixtures.pr(state: "MERGED")
        mine.viewerDidAuthor = true
        XCTAssertTrue(inMine(mine))
        XCTAssertFalse(inMine(Fixtures.pr(state: "MERGED")))
        var myOpen = Fixtures.pr(state: "OPEN")
        myOpen.viewerDidAuthor = true
        XCTAssertFalse(inMine(myOpen))
        XCTAssertTrue(PRVisibility.scopeIncludes(pr: Fixtures.pr(state: "CLOSED"), scope: merged, approvedInWindow: false,
                                                 closedPart: .all))
        XCTAssertEqual(ClosedPart.allCases.map(\.label), ["All", "My PRs"])
        XCTAssertEqual(merged.emptyDescription(receivedAny: true, closedPart: .mine),
                       "최근 7일 안에 머지되거나 닫힌 내 PR 이 없습니다. 기간을 늘려 보세요.")
    }

    // MARK: Saved

    func testSavedToggleKeepsNewestFirst() {
        var list = SavedPRList()
        let t0 = Date(timeIntervalSince1970: 1_790_000_000)
        XCTAssertTrue(list.toggle(key: "acme/sample-ios#128", title: "로그인 화면 정리", now: t0))
        XCTAssertTrue(list.toggle(key: "acme/sample-ios#131", title: "다크 모드 색", now: t0.addingTimeInterval(60)))
        XCTAssertEqual(list.items.map(\.key), ["acme/sample-ios#131", "acme/sample-ios#128"])
        XCTAssertFalse(list.toggle(key: "acme/sample-ios#131", title: "다크 모드 색"))
        XCTAssertFalse(list.contains("acme/sample-ios#131"))
        XCTAssertTrue(list.contains("acme/sample-ios#128"))
    }

    func testSavedRefreshTitleAndLocation() {
        var list = SavedPRList()
        list.toggle(key: "acme/sample-ios#128", title: "옛 제목")
        XCTAssertTrue(list.refreshTitle(key: "acme/sample-ios#128", title: "새 제목"))
        XCTAssertFalse(list.refreshTitle(key: "acme/sample-ios#128", title: "새 제목"))
        XCTAssertEqual(list.items.first?.title, "새 제목")
        let location = list.items.first?.location
        XCTAssertEqual(location?.repo, RepoID(owner: "acme", name: "sample-ios"))
        XCTAssertEqual(location?.number, 128)
        XCTAssertNil(SavedPR(key: "broken", title: "", savedAt: Date()).location)
    }

    func testSavedListRoundTripsThroughJSON() throws {
        var list = SavedPRList()
        list.toggle(key: "acme/sample-ios#128", title: "로그인 화면 정리", now: Date(timeIntervalSince1970: 1_790_000_000))
        let data = try JSONEncoder().encode(list)
        XCTAssertEqual(try JSONDecoder().decode(SavedPRList.self, from: data), list)
    }
}
