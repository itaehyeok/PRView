import Foundation

/// Saved 탭 — 내가 직접 저장한 PR(2026-12-18 사용자 결정. 처음엔 My 탭 안 칸이었다가 같은 날 따로 탭으로 뺐다).
///
/// GitHub 에는 PR 을 저장해 두는 기능이 없어서 이 맥에만 둔다. 머지·닫혀도 내가 뺄 때까지 남는다 — "나중에 다시 볼 것" 이라
/// 끝났다고 저절로 사라지면 찾으러 왔을 때 없다. 제목은 저장할 때의 것을 같이 둔다 — 그 PR 을 아직 다시 받지
/// 못했어도 줄에 무엇인지 보여야 한다.
public struct SavedPR: Codable, Sendable, Equatable, Identifiable {
    /// `PullRequestInfo.id` 와 같은 꼴 — `owner/repo#번호`.
    public var key: String
    public var title: String
    public var savedAt: Date

    public var id: String { key }

    public init(key: String, title: String, savedAt: Date) {
        self.key = key
        self.title = title
        self.savedAt = savedAt
    }

    /// 키에서 레포와 번호를 꺼낸다. 다시 받을 때 쓴다.
    public var location: (repo: RepoID, number: Int)? {
        let parts = key.split(separator: "#")
        guard parts.count == 2, let repo = RepoID(full: String(parts[0])), let number = Int(parts[1]) else {
            return nil
        }
        return (repo, number)
    }
}

/// 저장한 PR 목록. 최근에 저장한 것이 앞이다.
public struct SavedPRList: Codable, Sendable, Equatable {
    public private(set) var items: [SavedPR]

    public init(items: [SavedPR] = []) {
        self.items = items
    }

    public func contains(_ key: String) -> Bool {
        items.contains { $0.key == key }
    }

    /// 저장했으면 빼고, 아니면 맨 앞에 넣는다. 바뀐 뒤 저장돼 있는지를 돌려준다.
    @discardableResult
    public mutating func toggle(key: String, title: String, now: Date = Date()) -> Bool {
        if let index = items.firstIndex(where: { $0.key == key }) {
            items.remove(at: index)
            return false
        }
        items.insert(SavedPR(key: key, title: title, savedAt: now), at: 0)
        return true
    }

    /// 다시 받은 PR 의 제목으로 바꿔 둔다 — 작성자가 제목을 고쳤어도 다음에 받기 전까지 새 제목이 보이게.
    /// 바뀐 것이 있으면 true.
    @discardableResult
    public mutating func refreshTitle(key: String, title: String) -> Bool {
        guard let index = items.firstIndex(where: { $0.key == key }), items[index].title != title else { return false }
        items[index].title = title
        return true
    }
}
