import Foundation

/// 커밋 메시지 전체를 대화 탭 커밋 줄에 맞게 제목과 본문으로 가른다.
///
/// 목록 질의는 제목(`messageHeadline`)만 받는다. 본문은 커밋 줄을 펼칠 때 메시지 전체(`message`)로 받아 여기서 가른다 —
/// 제목은 첫 줄, 본문은 그 아래 전부다. git 의 제목(첫 문단)과 달리 첫 줄만 제목으로 둬서, 첫 문단이 여러 줄이어도
/// 둘째 줄부터는 본문에 그대로 남는다(버리는 줄이 없다).
public enum CommitMessage {
    public struct Parts: Equatable, Sendable {
        public var title: String
        /// 앞뒤 빈 줄을 뺀 본문. 없으면 빈 글.
        public var body: String

        public init(title: String, body: String) {
            self.title = title
            self.body = body
        }
    }

    public static func split(_ message: String) -> Parts {
        let normalized = message.replacingOccurrences(of: "\r\n", with: "\n")
        // 맨 앞 빈 줄은 제목이 아니다(메시지를 빈 줄로 시작하는 도구가 있다).
        var lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.removeFirst()
        }
        guard let title = lines.first else { return Parts(title: "", body: "") }
        let body = lines.dropFirst().joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Parts(title: title.trimmingCharacters(in: .whitespaces), body: body)
    }
}
