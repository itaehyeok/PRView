import Foundation

/// 남이 나에게 쓴 글 하나 — 종 아이콘 탭의 한 줄. 나를 @멘션한 글이거나, @ 없이 내 코드 코멘트에 온 답글이다.
public struct MentionRecord: Codable, Sendable, Hashable, Identifiable {
    /// 무엇 때문에 기록했나. 내 코멘트 답글이면서 나를 부른 글은 멘션 하나로만 남긴다 — 같은 글이 두 줄로 나오면 안 된다.
    public enum Kind: String, Codable, Sendable {
        case mention
        case reply
    }

    /// 어디서 불렀나. 줄에 "코멘트"·"코드 코멘트 · 파일:줄" 처럼 적는다.
    public enum Place: String, Codable, Sendable {
        case body
        case comment
        case review
        case codeComment
    }

    /// PR 과 글을 함께 가리키는 키. 글에는 GitHub id 를 받지 않아서 쓴 사람과 시각으로 대신한다(`MyCommentReplies.key` 와 같은 방식).
    public var id: String
    /// `PullRequestInfo.id`(`owner/name#번호`).
    public var prKey: String
    public var prNumber: Int
    public var prTitle: String
    /// OPEN · MERGED · CLOSED. 받을 때마다 새로 적는다 — 머지된 PR 의 멘션도 기록에 남아서, 줄에 머지됨을 보인다.
    public var prState: String
    public var author: String
    public var place: Place
    public var path: String?
    public var line: Int?
    /// 멘션 자리부터 보이는 미리보기(`MyMentions.preview`). 글 첫머리를 보이면 왜 불렀는지 안 보인다.
    public var excerpt: String
    public var at: Date
    /// 개요 탭에서 갈 대화 줄(`PRTimelineEntry.id`, 본문은 `PRActivity.bodyEntryID`). 목록 활동 줄의 @me 가 가는 곳과 같다.
    public var entryID: String
    /// 코드 코멘트면 `MyCommentReply.id` 꼴의 키. 내 코멘트 답글이면서 나를 부른 글은 답글 알림과 겹치니 하나만 보내려고 둔다.
    public var replyID: String?
    public var isRead: Bool
    /// nil 이면 멘션이다 — 답글을 같이 쌓기 전(2026-12-22) 파일에는 이 키가 없다.
    public var kind: Kind?

    public var isReply: Bool { kind == .reply }

    public init(id: String, prKey: String, prNumber: Int, prTitle: String, prState: String, author: String,
                place: Place, path: String? = nil, line: Int? = nil, excerpt: String, at: Date, entryID: String,
                replyID: String? = nil, isRead: Bool = false, kind: Kind? = nil) {
        self.id = id
        self.prKey = prKey
        self.prNumber = prNumber
        self.prTitle = prTitle
        self.prState = prState
        self.author = author
        self.place = place
        self.path = path
        self.line = line
        self.excerpt = excerpt
        self.at = at
        self.entryID = entryID
        self.replyID = replyID
        self.isRead = isRead
        self.kind = kind
    }
}

/// 남이 나에게 쓴 글의 기록 — 종 아이콘 탭이 보인다(2026-12-01 사용자 결정, 시안 B — 11-23 에는 툴바 팝오버였다).
/// 나를 부른 글에 더해, @ 없이 내 코드 코멘트에 온 답글도 쌓는다(2026-12-22 사용자 결정).
///
/// 목록 활동 줄의 @me·필터의 @me 보기(MyMentions)는 지금 받아 둔 PR 만 본다. PR 이 닫혀 목록에서 빠지거나 코멘트가 받는
/// 개수 밖으로 밀리면 사라진다. 여기는 한 번 찾은 멘션을 남겨 둔다 — 알림을 꺼 둬도 쌓이고, 확인했는지도 기억한다.
///
/// 시각은 그 글이 달린 시각이다. 앱이 꺼져 있던 동안 온 멘션도 켜고 받을 때 찾아 제 시각으로 들어간다.
public struct MentionLog: Codable, Sendable, Equatable {
    /// 이 기능을 처음 켠 시각. 그 전에 달린 멘션은 확인한 것으로 넣는다 — 업데이트하자마자 지난 멘션이 전부 안 읽은 것으로
    /// 쌓이면 안 된다(MyReplyReadState 와 같은 까닭).
    public var since: Date
    /// 새것이 앞이다.
    public var records: [MentionRecord]
    /// 지난 멘션을 한 번 채운 때(`backfillQuery`). nil 이면 아직 — 켤 때 채운다. 처음엔 받는 목록(열린 PR)만 보니, 그 전에 닫히거나
    /// 머지된 PR 의 멘션이 빠져 기록이 빈 채로 시작했다(11-23 작업본 실측). 예전 파일에는 이 키가 없어 nil 로 읽힌다.
    public var backfilledAt: Date?

    /// 이만큼 지난 기록은 버린다. 무한히 쌓이면 파일이 계속 커진다.
    public static let memory: TimeInterval = 90 * 24 * 3600
    /// 기록을 이만큼만 남긴다. 한 번에 그려도 무겁지 않은 수다.
    public static let maxRecords = 300
    /// 저장할 미리보기 길이. 줄은 두 줄만 보인다.
    static let excerptLength = 200

    public init(since: Date, records: [MentionRecord] = []) {
        self.since = since
        self.records = records
    }

    public var unreadCount: Int { records.filter { !$0.isRead }.count }

    /// 받은 PR 에서 나를 부른 글과 내 코멘트 답글을 찾아 기록에 더한다. 이미 있는 것은 PR 제목·상태만 새로 적는다(확인 여부는 그대로).
    /// - Parameter replyRead: 답글을 어디까지 봤나. 그 PR 을 열어 이미 본 답글은 확인한 것으로 넣는다.
    /// - Parameter repliesOnly: 멘션은 넣지 않는다. 알림을 보내지 않는 받기(내 활동 받기)가 새 멘션을 먼저 넣어 버리면, 뒤이은
    ///   목록 받기가 이미 있는 것으로 보고 알리지 않는다. 답글 알림은 이 기록과 따로 간다(`PRChange.repliesToMyComments`).
    /// - Returns: 새로 더한 것 중 안 읽은 것. 알림이 쓴다.
    @discardableResult
    public mutating func absorb(_ prs: [PullRequestInfo], viewer: String?, replyRead: MyReplyReadState? = nil,
                                repliesOnly: Bool = false, now: Date = Date()) -> [MentionRecord] {
        guard let viewer, !viewer.isEmpty else { return [] }
        markAnsweredRepliesRead(prs, viewer: viewer)
        var index = Dictionary(records.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var added: [MentionRecord] = []
        var appended = false
        // 버릴 만큼 오래된 것은 넣지 않는다 — 넣었다가 정리에서 바로 빠지고, 다음에 받으면 또 들어온다. 꽉 찼으면 남은 것 중
        // 가장 오래된 것보다 오래된 것도 같은 까닭으로 넣지 않는다(기록은 새것이 앞이라 마지막이 가장 오래됐다).
        var floor = now.addingTimeInterval(-Self.memory)
        if records.count >= Self.maxRecords, let oldest = records.last?.at { floor = max(floor, oldest) }
        for pr in prs {
            let replies = MyCommentReplies.replies(in: pr, viewer: viewer)
            let seenReplies = Set(replies.filter { replyRead?.isUnread($0) == false }.map(\.id))
            for var found in (repliesOnly ? [] : Self.mentions(in: pr, viewer: viewer))
                + Self.plainReplies(replies, in: pr, viewer: viewer) {
                if let at = index[found.id] {
                    records[at].prTitle = found.prTitle
                    records[at].prState = found.prState
                    // 글을 고쳐 @ 를 넣거나 뺐을 수 있다.
                    records[at].kind = found.kind
                    continue
                }
                guard found.at > floor else { continue }
                found.isRead = found.at <= since || (found.isReply && found.replyID.map(seenReplies.contains) ?? false)
                index[found.id] = records.count
                records.append(found)
                appended = true
                if !found.isRead { added.append(found) }
            }
        }
        if appended {
            records.sort { $0.at > $1.at }
            prune(now: now)
        }
        return added.sorted { $0.at > $1.at }
    }

    /// - Returns: 바뀐 것이 있는가(저장할지 정한다).
    @discardableResult
    public mutating func markRead(_ ids: Set<String>) -> Bool {
        var changed = false
        for index in records.indices where !records[index].isRead && ids.contains(records[index].id) {
            records[index].isRead = true
            changed = true
        }
        return changed
    }

    /// 목록 활동 줄의 @me 처럼 PR 의 대화 줄 하나로 찾아갔다 — 그 줄의 멘션은 다 본 것이다.
    @discardableResult
    public mutating func markRead(prKey: String, entryID: String) -> Bool {
        markRead(Set(records.filter { $0.prKey == prKey && $0.entryID == entryID }.map(\.id)))
    }

    /// 그 PR 을 열었다 — 답글은 연 것으로 본 것이다(`MyReplyReadState` 와 같은 규칙). 멘션은 그 글로 찾아가야 확인한 것이라 두고 간다.
    @discardableResult
    public mutating func markRepliesRead(prKey: String) -> Bool {
        markRead(Set(records.filter { $0.prKey == prKey && $0.isReply }.map(\.id)))
    }

    /// 내가 그 스레드에 다시 답했으면(웹에서 했어도) 그 앞의 답글은 본 것이다.
    private mutating func markAnsweredRepliesRead(_ prs: [PullRequestInfo], viewer: String) {
        let waiting = records.filter { $0.isReply && !$0.isRead }
        guard !waiting.isEmpty else { return }
        let me = viewer.lowercased()
        var answered: Set<String> = []
        for pr in prs {
            for record in waiting where record.prKey == pr.id {
                guard let thread = pr.threads.first(where: { record.replyID?.hasPrefix("\($0.id)|") == true }),
                      let lastMine = thread.comments.filter({ $0.author.lowercased() == me })
                          .compactMap({ PRActivityBuilder.isoDate($0.createdAt) }).max(),
                      lastMine > record.at else { continue }
                answered.insert(record.id)
            }
        }
        markRead(answered)
    }

    @discardableResult
    public mutating func markAllRead() -> Bool {
        markRead(Set(records.map(\.id)))
    }

    /// 확인 안 한 것으로 되돌린다 — 줄의 우클릭 메뉴.
    @discardableResult
    public mutating func markUnread(_ id: String) -> Bool {
        guard let index = records.firstIndex(where: { $0.id == id }), records[index].isRead else { return false }
        records[index].isRead = false
        return true
    }

    /// 오래된 기록과 상한을 넘친 기록을 버린다. 버린 것이 다시 받혀도 `absorb` 가 다시 넣지 않는다(그 안의 `floor`).
    @discardableResult
    public mutating func prune(now: Date = Date()) -> Bool {
        let cutoff = now.addingTimeInterval(-Self.memory)
        let before = records.count
        records = Array(records.filter { $0.at >= cutoff }.prefix(Self.maxRecords))
        return records.count != before
    }

    // MARK: - 켤 때 따라잡기

    /// 앱이 꺼져 있거나 잠든 동안 닫히거나 머지된 PR 에서 나를 부른 것을 찾는 검색. 열린 PR 은 늘 받는 리뷰 대기 목록에 들어
    /// 있으니 닫힌 것만 묻는다(머지도 닫힘이다). `mentions:` 는 본문·코멘트에서 그 사람을 부른 PR 을 찾는다.
    /// 마지막으로 목록을 본 시각 이후에 움직인 것만 — 그 전 것은 그때 목록에서 이미 봤다.
    /// 지난 멘션을 한 번 채우는 검색 — 그 기간에 움직인 PR 가운데 나를 부른 것, 열림·닫힘 모두. 기간 없이 긁으면 결과가 많아
    /// GitHub 이 502 로 끊으므로(CLAUDE.md 함정) 기간을 건다.
    public static let backfillWindow: TimeInterval = 30 * 24 * 3600

    public static func backfillQuery(repos: [RepoID], viewer: String, now: Date = Date()) -> String {
        var parts = repos.map { "repo:\($0.full)" }
        let since = now.addingTimeInterval(-backfillWindow)
        parts += ["is:pr", "mentions:\(viewer)", "updated:>=\(since.ISO8601Format())", "sort:updated-desc"]
        return parts.joined(separator: " ")
    }

    public static func catchUpQuery(repos: [RepoID], viewer: String, since: Date) -> String {
        var parts = repos.map { "repo:\($0.full)" }
        parts += ["is:pr", "is:closed", "mentions:\(viewer)", "updated:>=\(since.ISO8601Format())", "sort:updated-desc"]
        return parts.joined(separator: " ")
    }

    // MARK: - 찾기

    /// 이 PR 에서 남이 나를 부른 글 전부. 범위는 목록의 @me 와 같다(`MyMentions.anywhere`) — 본문·리뷰 본문·대화 코멘트·
    /// 코드 코멘트. 확인 여부는 정하지 않는다(`absorb` 가 정한다).
    public static func mentions(in pr: PullRequestInfo, viewer: String) -> [MentionRecord] {
        let me = viewer.lowercased()
        func byOther(_ author: String, _ body: String) -> Bool {
            author.lowercased() != me && MyMentions.mentions(body, viewer: viewer)
        }
        func record(_ key: String, author: String, place: MentionRecord.Place, body: String, at: Date,
                    entryID: String, path: String? = nil, line: Int? = nil, replyID: String? = nil) -> MentionRecord {
            let preview = MyMentions.preview(of: body, viewer: viewer) ?? MarkdownPreview.text(body, maxLength: excerptLength)
            return MentionRecord(id: "\(pr.id)|\(key)", prKey: pr.id, prNumber: pr.number, prTitle: pr.title,
                                 prState: pr.state, author: author, place: place, path: path, line: line,
                                 excerpt: String(preview.prefix(excerptLength)), at: at, entryID: entryID, replyID: replyID)
        }

        var found: [MentionRecord] = []
        // 본문은 PR 을 올린 시각으로 넣는다 — 본문을 고친 시각은 받지 않는다.
        if MyMentions.bodyMentions(pr, viewer: viewer) {
            found.append(record("body", author: pr.author, place: .body, body: pr.bodyText, at: pr.createdAt,
                                entryID: PRActivity.bodyEntryID))
        }
        for event in pr.reviewEvents where byOther(event.author, event.body) {
            let entry = PRTimelineEntry.review(event)
            found.append(record(entry.id, author: event.author, place: .review, body: event.body,
                                at: event.submittedAt, entryID: entry.id))
        }
        for comment in pr.issueComments where byOther(comment.author, comment.body) {
            let entry = PRTimelineEntry.comment(comment)
            found.append(record(entry.id, author: comment.author, place: .comment, body: comment.body,
                                at: comment.createdAt, entryID: entry.id))
        }
        for thread in pr.threads {
            // 스레드는 개요에서 첫 글 시각에 한 줄로 선다(PRTimelineBuilder) — 답글이 불러도 그 줄로 간다.
            guard let threadAt = thread.comments.first.flatMap({ PRActivityBuilder.isoDate($0.createdAt) }) else { continue }
            let entryID = PRTimelineEntry.thread(thread, at: threadAt).id
            for comment in thread.comments where byOther(comment.author, comment.body) {
                guard let at = PRActivityBuilder.isoDate(comment.createdAt) else { continue }
                let replyID = "\(thread.id)|\(MyCommentReplies.key(comment))"
                found.append(record("thread:\(replyID)", author: comment.author, place: .codeComment, body: comment.body,
                                    at: at, entryID: entryID, path: thread.path, line: thread.line, replyID: replyID))
            }
        }
        return found
    }
    /// 내 코멘트 답글 가운데 나를 부르지 않은 것. 부른 것은 `mentions` 가 넣는다. id 는 멘션과 같은 꼴이라, 글을 고쳐 @ 를
    /// 넣으면 새 줄이 생기지 않고 그 줄이 멘션으로 바뀐다.
    static func plainReplies(_ replies: [MyCommentReply], in pr: PullRequestInfo, viewer: String) -> [MentionRecord] {
        replies.compactMap { reply in
            guard !MyMentions.mentions(reply.comment.body, viewer: viewer),
                  let thread = pr.threads.first(where: { $0.id == reply.threadID }),
                  let threadAt = thread.comments.first.flatMap({ PRActivityBuilder.isoDate($0.createdAt) }) else { return nil }
            return MentionRecord(id: "\(pr.id)|thread:\(reply.id)", prKey: pr.id, prNumber: pr.number, prTitle: pr.title,
                                 prState: pr.state, author: reply.comment.author, place: .codeComment, path: thread.path,
                                 line: thread.line, excerpt: MarkdownPreview.text(reply.comment.body, maxLength: excerptLength),
                                 at: reply.at, entryID: PRTimelineEntry.thread(thread, at: threadAt).id, replyID: reply.id,
                                 kind: .reply)
        }
    }
}
