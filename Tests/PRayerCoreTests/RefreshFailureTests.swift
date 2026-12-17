import XCTest
@testable import PRayerCore

/// 목록을 받지 못한 까닭을 원인별로 가른다 — 원인마다 사람이 할 일이 다르다.
final class RefreshFailureTests: XCTestCase {
    /// 와이파이가 끊긴 동안 실제로 나온 두 꼴. 둘째가 대부분이었다.
    func testOfflineShapesAreNetwork() {
        let shapes = [
            GitHubError.cli(#"Post "https://api.github.com/graphql": dial tcp 192.0.2.10:443: connect: network is unreachable"#),
            GitHubError.cli("error connecting to api.github.com\ncheck your internet connection or https://githubstatus.com"),
        ]
        for error in shapes {
            XCTAssertEqual(RefreshFailure.classify(error), .network, error.localizedDescription)
        }
    }

    func testServerErrorKeepsStatus() {
        XCTAssertEqual(RefreshFailure.classify(GitHubError.cli("gh: HTTP 504")), .server(status: 504))
        XCTAssertEqual(RefreshFailure.classify(GitHubError.cli("HTTP 502: Bad Gateway (https://api.github.com/graphql)")),
                       .server(status: 502))
    }

    /// "Gateway Timeout" 에 timeout 이 들었다고 시간 초과로 가르면 안 된다 — 서버 쪽 문제다.
    func testGatewayTimeoutIsServerNotTimeout() {
        XCTAssertEqual(RefreshFailure.classify(GitHubError.cli("504 Gateway Timeout")), .server(status: nil))
    }

    func testAppTimeoutKeepsSeconds() {
        XCTAssertEqual(RefreshFailure.classify(GitHubError.cli("GitHub 조회가 제한 시간(60초)을 넘겼습니다.")),
                       .timeout(seconds: 60))
        XCTAssertEqual(RefreshFailure.classify(ProcessRunError.timedOut(45)), .timeout(seconds: 45))
    }

    func testRateLimit() {
        XCTAssertEqual(RefreshFailure.classify(GitHubError.graphQL(["API rate limit exceeded for user ID 1."])), .rateLimited)
        XCTAssertEqual(RefreshFailure.classify(GitHubError.cli("HTTP 429: Too Many Requests")), .rateLimited)
    }

    /// 한도가 아닌 403(권한·SSO)은 기다려도 안 풀린다. "한도가 풀리면" 이라고 말하면 안 된다.
    func testPlainForbiddenIsNotRateLimit() {
        XCTAssertEqual(RefreshFailure.classify(GitHubError.cli("HTTP 403: Resource protected by organization SAML enforcement")),
                       .other)
    }

    func testLoggedOut() {
        XCTAssertEqual(RefreshFailure.classify(GitHubError.notLoggedIn("To get started with GitHub CLI, please run: gh auth login")),
                       .loggedOut)
        XCTAssertEqual(RefreshFailure.classify(GitHubError.cli("HTTP 401: Bad credentials (https://api.github.com/graphql)")),
                       .loggedOut)
    }

    func testUnknownIsOther() {
        XCTAssertEqual(RefreshFailure.classify(GitHubError.decode("<html>")), .other)
    }

    /// 배너 문장: 원인 → 언제부터 → 할 일.
    func testMessageReadsCauseSinceAdvice() {
        XCTAssertEqual(RefreshFailure.network.message(since: "9:17 AM"),
                       "인터넷에 연결할 수 없어 9:17 AM부터 PR 목록을 받지 못했습니다. 와이파이나 VPN 연결을 확인하세요. 연결되면 저절로 다시 받습니다.")
        XCTAssertEqual(RefreshFailure.server(status: 504).message(since: "9:17 AM"),
                       "GitHub 서버가 응답하지 않아(HTTP 504) 9:17 AM부터 PR 목록을 받지 못했습니다. 보통 몇 분 안에 풀립니다. 오래가면 githubstatus.com 을 확인하세요.")
    }

    /// 원인을 모르면 지어내지 않는다 — 원인 구절 없이 로그로 보낸다.
    func testOtherMessageHasNoGuessedCause() {
        XCTAssertEqual(RefreshFailure.other.message(since: "9:17 AM"),
                       "9:17 AM부터 PR 목록을 받지 못했습니다. 자세한 내용은 로그를 확인하세요.")
    }

    /// 어제부터 끊겨 있었으면 날짜가 붙는다 — 시각만으로는 오늘 일로 읽힌다.
    func testSinceTextAddsDateWhenNotToday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let earlierToday = now.addingTimeInterval(-60 * 10)
        let yesterday = now.addingTimeInterval(-60 * 60 * 30)
        XCTAssertEqual(RefreshFailure.sinceText(earlierToday, now: now, calendar: calendar),
                       earlierToday.formatted(date: .omitted, time: .shortened))
        XCTAssertEqual(RefreshFailure.sinceText(yesterday, now: now, calendar: calendar),
                       yesterday.formatted(date: .abbreviated, time: .shortened))
    }
}
