import XCTest
@testable import PRayerCore

final class LoginNoticeTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func status(loggedIn: Bool = true, known: Bool = true, version: String? = "2.1.339",
                        expiresIn: TimeInterval? = nil) -> EngineStatus {
        EngineStatus(path: "/c", version: version, loggedIn: loggedIn, loginKnown: known,
                     loginExpiresAt: expiresIn.map { now.addingTimeInterval($0) })
    }

    func testLoggedOut() {
        XCTAssertEqual(LoginNotice.current(status: status(loggedIn: false), now: now), .loggedOut)
    }

    /// 확인을 못 한 것과 안 깔린 것은 로그아웃이 아니다.
    func testUnknownIsNotLoggedOut() {
        XCTAssertNil(LoginNotice.current(status: status(loggedIn: false, known: false), now: now))
        XCTAssertNil(LoginNotice.current(status: status(loggedIn: false, version: nil), now: now))
    }

    func testExpiringOnlyWithinLeadTime() {
        XCTAssertNil(LoginNotice.current(status: status(), now: now))
        XCTAssertNil(LoginNotice.current(status: status(expiresIn: LoginNotice.leadTime + 60), now: now))
        XCTAssertEqual(LoginNotice.current(status: status(expiresIn: 3600), now: now),
                       .expiring(by: now.addingTimeInterval(3600)))
    }

    /// 만료 시각이 지났으면 CLI 가 아직 로그인됐다고 해도 다음 리뷰는 실패한다.
    func testPastExpiryIsLoggedOut() {
        XCTAssertEqual(LoginNotice.current(status: status(expiresIn: -1), now: now), .loggedOut)
    }

    func testExpiryFormats() throws {
        func date(_ json: String) throws -> Date? {
            try JSONDecoder().decode([LoginNotice.ExpiryDate].self, from: Data("[\(json)]".utf8))[0].date
        }
        XCTAssertEqual(try date(#""2027-01-15T08:00:00Z""#), now)
        XCTAssertEqual(try date(#""2027-01-15T08:00:00.000Z""#), now)
        XCTAssertEqual(try date("1800000000"), now)
        XCTAssertEqual(try date("1800000000000"), now)
        XCTAssertNil(try date(#""soon""#))
        XCTAssertNil(try date("{}"))
    }
}
