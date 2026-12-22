import Foundation

/// Claude Code 로그인을 두고 사용자에게 먼저 말해 줄 것(2026-12-22 사용자 요청).
///
/// 예전에는 리뷰를 눌러 실패해야 로그인이 끊긴 것을 알았다. 자주 확인하기만 해서는 모자란다 — `auth status` 는 리뷰가
/// 인증으로 실패하기 12초 전에도 "로그인됨" 이라고 답했다(실측). 그래서 같이 알려 주는 만료 시각(`loginExpiresAt`)도 본다.
public enum LoginNotice: Equatable, Sendable {
    /// 로그인이 끊겼거나 만료 시각이 지났다.
    case loggedOut
    /// 곧 끝난다. 끊기기 전에 다시 로그인하면 리뷰가 실패하지 않는다. 시각은 **늦어도** 이때라는 뜻이다.
    case expiring(by: Date)

    /// 끝나기 이만큼 전부터 알린다. `loginExpiresAt` 은 가장 늦은 때라 실제로는 며칠 먼저 끊길 수 있다 —
    /// Claude Code 문서의 예("between 2026-11-20 and 2026-11-23")가 사흘 차이라, 거기에 하루를 더했다.
    public static let leadTime: TimeInterval = 4 * 24 * 60 * 60

    /// - Returns: 말해 줄 것이 없거나 확인하지 못했으면 nil — 명령이 한 번 삐끗했다고 로그인하라고 하지 않는다.
    public static func current(status: EngineStatus, now: Date) -> LoginNotice? {
        guard status.isInstalled, status.loginKnown else { return nil }
        guard status.loggedIn else { return .loggedOut }
        guard let expiresAt = status.loginExpiresAt else { return nil }
        if expiresAt <= now { return .loggedOut }
        return expiresAt.timeIntervalSince(now) <= leadTime ? .expiring(by: expiresAt) : nil
    }

    /// `auth status --json` 의 `loginExpiresAt`. ISO 8601 글자와 1970년부터 센 숫자(초·밀리초)를 다 받는다.
    /// 모르는 꼴이면 nil — 만료 시각을 못 읽는다고 로그인 확인까지 실패하면 안 된다.
    struct ExpiryDate: Decodable {
        let date: Date?

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let number = try? container.decode(Double.self) {
                date = Date(timeIntervalSince1970: number > 100_000_000_000 ? number / 1000 : number)
            } else if let text = try? container.decode(String.self) {
                date = (try? Date(text, strategy: .iso8601))
                    ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            } else {
                date = nil
            }
        }
    }
}
