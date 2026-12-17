import Foundation

/// 개요·대화 탭에서 남의 글에 다는 답글(시안 A, 2026-12-17 사용자 결정).
///
/// GitHub 은 글 종류마다 답글 자리가 다르다.
/// - 코드 코멘트 스레드: 스레드에 그대로 답글로 붙는다(`GitHubClient.replyToThread`).
/// - 리뷰 글(변경 요청·승인 본문)·일반 대화 코멘트: 답글 자리가 없다. GitHub 웹의 "Quote reply" 처럼 원문 앞부분을 `>` 로
///   인용한 **새 코멘트**를 대화 맨 끝에 단다(`GitHubClient.addComment`). 인용만으로는 쓴 사람에게 알림이 가지 않아서
///   @멘션을 붙인다 — 스레드는 참여자에게 알림이 가니 붙이지 않는다.
public enum ConversationReply {
    /// 답글을 다는 자리.
    public enum Target: Hashable, Sendable {
        /// 코드 코멘트 스레드 — GraphQL 스레드 ID.
        case thread(id: String)
        /// 리뷰 글·일반 코멘트 — 대화 줄 ID(`PRTimelineEntry.id`)와 쓴 사람·원문.
        case quote(entryID: String, author: String, body: String)

        /// 쓰다 만 글·열린 칸을 가르는 키(PR 안에서). 대화 줄 ID 와 같은 꼴이다.
        public var key: String {
            switch self {
            case .thread(let id): return "thread:\(id)"
            case .quote(let entryID, _, _): return entryID
            }
        }

        public var isThread: Bool {
            if case .thread = self { return true }
            return false
        }
    }

    /// 인용할 원문은 앞 세 줄·280자까지 — 긴 리뷰 글을 통째로 인용하면 답글이 원문에 묻힌다.
    public static let quoteMaxLines = 3
    public static let quoteMaxCharacters = 280

    /// 인용할 원문 앞부분. 봇이 숨겨 둔 HTML 주석과 빈 줄은 빼고, 넘치면 자르고 "…" 를 붙인다.
    public static func excerpt(of body: String) -> String {
        let visible = body.replacingOccurrences(of: #"<!--[\s\S]*?-->"#, with: "", options: .regularExpression)
        let lines = visible.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var picked: [String] = []
        var used = 0
        var cut = false
        for line in lines {
            if picked.count == quoteMaxLines {
                cut = true
                break
            }
            let room = quoteMaxCharacters - used
            if line.count > room {
                picked.append(String(line.prefix(room)).trimmingCharacters(in: .whitespaces))
                cut = true
                break
            }
            picked.append(line)
            used += line.count
        }
        if cut, let last = picked.popLast() {
            picked.append(last + " …")
        }
        return picked.joined(separator: "\n")
    }

    /// 보낼 때 앞에 붙일 멘션. 내 글이면 붙이지 않는다(나를 부를 일이 없다).
    public static func mention(author: String, viewer: String?) -> String? {
        let login = author.trimmingCharacters(in: .whitespaces)
        guard !login.isEmpty else { return nil }
        if let viewer, login.caseInsensitiveCompare(viewer) == .orderedSame { return nil }
        return "@\(login)"
    }

    /// 쓴 글에 이미 그 사람을 불렀나. `@alex` 는 `@alexander` 를 부른 것이 아니다.
    static func mentions(_ text: String, login: String) -> Bool {
        let pattern = #"(?i)(^|[^A-Za-z0-9_-])@"# + NSRegularExpression.escapedPattern(for: login) + #"(?![A-Za-z0-9_-])"#
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    /// GitHub 에 올라갈 본문. 스레드 답글은 쓴 글 그대로, 인용 답글은 인용 + 빈 줄 + 멘션 + 쓴 글.
    /// 쓴 글에서 이미 그 사람을 불렀으면 멘션을 또 붙이지 않는다.
    public static func body(text: String, for target: Target, viewer: String?) -> String {
        let reply = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard case .quote(_, let author, let original) = target else { return reply }
        var lead = ""
        if let mention = mention(author: author, viewer: viewer), !mentions(reply, login: author) {
            lead = mention + " "
        }
        let quote = excerpt(of: original)
            .components(separatedBy: "\n")
            .filter { !$0.isEmpty }
            .map { "> \($0)" }
            .joined(separator: "\n")
        return quote.isEmpty ? lead + reply : "\(quote)\n\n\(lead)\(reply)"
    }

    /// 보내지 못했을 때 답글 칸 아래에 적을 말. 원문은 툴팁과 로그에 둔다.
    ///
    /// 응답이 늦었거나 서버 오류면 **이미 올라갔을 수 있다** — 그대로 다시 보내면 같은 글이 두 번 달린다.
    public static func failureMessage(for error: Error) -> String {
        switch RefreshFailure.classify(error) {
        case .timeout, .server:
            return "응답을 받지 못했습니다. GitHub 에 이미 올라갔을 수 있으니 확인한 뒤 다시 보내세요."
        case .network:
            return "인터넷에 연결할 수 없습니다. 쓴 글은 그대로 있습니다."
        case .rateLimited:
            return "GitHub 사용 한도에 걸렸습니다. 잠시 뒤 다시 보내세요."
        case .loggedOut:
            return "GitHub 로그인이 풀렸습니다. 터미널에서 `gh auth login` 을 다시 실행하세요."
        case .other:
            return "보내지 못했습니다. 쓴 글은 그대로 있습니다."
        }
    }
}
