import Foundation

/// PR 목록을 받지 못한 까닭을 사람이 할 일로 옮긴다.
///
/// gh 원문(`error connecting to api.github.com …`, `gh: HTTP 504`)을 그대로 띄우면 무엇을 해야 할지 읽히지 않는다 —
/// 와이파이가 17분 끊긴 동안 원문 배너만 보고는 PRView 나 GitHub 탓인지 이 맥 탓인지 가를 수 없었다(실측).
/// 배너에는 원인과 할 일만 적고, 원문은 툴바 상태 팝오버와 로그에 남긴다.
public enum RefreshFailure: Equatable, Sendable {
    /// 이 맥이 인터넷에 닿지 않는다.
    case network
    /// 요청은 나갔는데 답이 제한 시간 안에 오지 않았다.
    case timeout(seconds: Int?)
    /// GitHub 이 5xx 로 답했다. 보통 몇 분 안에 풀린다.
    case server(status: Int?)
    case rateLimited
    /// gh 로그인이 풀렸다(401·`gh auth login` 안내).
    case loggedOut
    case other

    public static func classify(_ error: Error) -> RefreshFailure {
        if case GitHubError.notLoggedIn = error { return .loggedOut }
        if case ProcessRunError.timedOut(let seconds) = error { return .timeout(seconds: Int(seconds)) }
        return classify(message: "\(error) \(error.localizedDescription)")
    }

    /// 순서가 판정이다. "504 Gateway Timeout" 은 시간 초과가 아니라 서버 오류고,
    /// 403 은 사용 한도일 때만 한도다(나머지 403 은 권한·SSO 라 기다려도 안 풀린다 — 그 밖으로 둔다).
    static func classify(message: String) -> RefreshFailure {
        let text = message.lowercased()
        if text.contains("http 401") || text.contains("bad credentials") || text.contains("gh auth login") {
            return .loggedOut
        }
        if text.contains("rate limit") || text.contains("abuse") || text.contains("http 429") {
            return .rateLimited
        }
        if let range = text.range(of: #"http 5\d\d"#, options: .regularExpression) {
            return .server(status: Int(text[range].suffix(3)))
        }
        if text.contains("bad gateway") || text.contains("service unavailable") || text.contains("gateway timeout") {
            return .server(status: nil)
        }
        if let range = text.range(of: #"제한 시간\(\d+초\)"#, options: .regularExpression) {
            let digits = text[range].filter(\.isNumber)
            return .timeout(seconds: Int(String(digits)))
        }
        if TransientFailure.isNetwork(text) { return .network }
        return .other
    }

    /// 배너·빈 목록에 쓰는 문장. `since` 는 실패하기 시작한 시각을 읽을 꼴로 바꾼 것(`RefreshFailure.sinceText`).
    public func message(since: String) -> String {
        let fact = "\(since)부터 PR 목록을 받지 못했습니다."
        guard let reason else { return "\(fact) \(advice)" }
        return "\(reason) \(fact) \(advice)"
    }

    /// 원인만 한 문장으로 — 툴바 상태 팝오버처럼 원문을 같이 보이는 자리에 쓴다.
    public var headline: String {
        switch self {
        case .network: return "인터넷에 연결할 수 없습니다."
        case .timeout(let seconds): return seconds.map { "GitHub 응답이 \($0)초 넘게 없습니다." } ?? "GitHub 응답이 너무 늦습니다."
        case .server(let status): return "GitHub 서버가 잠시 응답하지 않습니다\(status.map { "(HTTP \($0))" } ?? "")."
        case .rateLimited: return "GitHub 사용 한도에 걸렸습니다."
        case .loggedOut: return "GitHub 로그인이 풀렸습니다."
        case .other: return "PR 목록을 받지 못했습니다."
        }
    }

    /// "~해서" 꼴의 원인. 그 밖(`other`)은 원인을 모르니 붙이지 않는다.
    private var reason: String? {
        switch self {
        case .network: return "인터넷에 연결할 수 없어"
        case .timeout(let seconds): return seconds.map { "GitHub 응답이 \($0)초 넘게 없어" } ?? "GitHub 응답이 너무 늦어"
        case .server(let status): return "GitHub 서버가 응답하지 않아\(status.map { "(HTTP \($0))" } ?? "")"
        case .rateLimited: return "GitHub 사용 한도에 걸려"
        case .loggedOut: return "GitHub 로그인이 풀려"
        case .other: return nil
        }
    }

    /// 사람이 할 일. 할 것이 없으면 앱이 무엇을 할지 적는다 — 기다리면 된다는 것도 할 일이다.
    public var advice: String {
        switch self {
        case .network: return "와이파이나 VPN 연결을 확인하세요. 연결되면 저절로 다시 받습니다."
        case .timeout: return "인터넷이 느리거나 GitHub 이 바쁠 수 있습니다. 잠시 뒤 다시 시도합니다."
        case .server: return "보통 몇 분 안에 풀립니다. 오래가면 githubstatus.com 을 확인하세요."
        case .rateLimited: return "한도가 풀리면 저절로 다시 받습니다."
        case .loggedOut: return "터미널에서 `gh auth login` 을 다시 실행하세요."
        case .other: return "자세한 내용은 로그를 확인하세요."
        }
    }

    /// 실패하기 시작한 시각. 목록 머리의 "4:15 PM 갱신" 과 같은 꼴로 쓰고, 오늘이 아니면 날짜를 붙인다 —
    /// 밤새 끊겨 있었으면 시각만으로는 어제인지 오늘인지 모른다.
    public static func sinceText(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
