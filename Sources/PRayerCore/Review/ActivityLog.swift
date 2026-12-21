import Foundation

/// 내가 한 일 하나 — My 탭 › Activity 칸의 한 줄. 리뷰 하나 · 개요 코멘트 하나가 한 줄이다. 같은 PR 에서 두 번 했으면 두 줄이다
/// (2026-12-21 사용자 결정, 시안 A 시간순).
public struct ActivityRecord: Codable, Sendable, Hashable, Identifiable {
    /// 무엇을 했나. 줄 첫머리의 굵은 글자다.
    public enum Action: String, Codable, Sendable {
        case approved
        case changesRequested
        /// 리뷰로 남긴 코멘트 — 리뷰 본문이나 코드 코멘트·코드 답글.
        case commented
        /// Approve·변경 요청이 나중에 무효가 됐다. GitHub 은 무효가 되면 원래 상태를 지운다.
        case dismissed
        /// 개요(대화)에 단 코멘트.
        case comment
    }

    /// `PullRequestInfo.id` 와 개요 줄 id(`PRTimelineEntry.id`)를 이었다 — 같은 리뷰는 무효가 돼도 같은 키다.
    public var id: String
    /// `PullRequestInfo.id`(`owner/name#번호`).
    public var prKey: String
    public var prNumber: Int
    public var prTitle: String
    public var prAuthor: String
    /// OPEN · MERGED · CLOSED. 받을 때마다 새로 적는다.
    public var prState: String
    public var action: Action
    /// 이 리뷰로 단 코드 코멘트 수. 리뷰가 아니거나 없으면 0.
    public var codeComments: Int
    /// 남이 연 스레드에 단 답글인가 — 코드 코멘트 자리에 "코드 답글" 이라 적는다.
    public var isReply: Bool
    public var path: String?
    public var line: Int?
    /// 내가 쓴 글의 첫머리. 리뷰 본문이 없으면 첫 코드 코멘트, 그것도 없으면 빈 글이다(본문 없는 Approve).
    public var excerpt: String
    public var at: Date
    /// 개요 탭에서 갈 줄. 코드 코멘트만 단 리뷰는 개요에 줄이 없어(PRTimelineBuilder) 그 스레드 줄로 간다.
    public var entryID: String

    public init(id: String, prKey: String, prNumber: Int, prTitle: String, prAuthor: String, prState: String,
                action: Action, codeComments: Int = 0, isReply: Bool = false, path: String? = nil, line: Int? = nil,
                excerpt: String, at: Date, entryID: String) {
        self.id = id
        self.prKey = prKey
        self.prNumber = prNumber
        self.prTitle = prTitle
        self.prAuthor = prAuthor
        self.prState = prState
        self.action = action
        self.codeComments = codeComments
        self.isReply = isReply
        self.path = path
        self.line = line
        self.excerpt = excerpt
        self.at = at
        self.entryID = entryID
    }
}

/// 내가 한 일의 기록 — My 탭 › Activity 칸(2026-12-21 사용자 요청: "예전에 내가 했던 걸 다시 클릭해서 볼 수 있게").
///
/// 앱에서 한 것만 적으면 GitHub 웹에서 한 Approve·코멘트가 빠진다. 그래서 받은 PR 의 리뷰·코멘트에서 내 것을 찾아 쌓는다 —
/// 멘션 기록(MentionLog)과 같은 방식이다. 목록을 받을 때·게시 뒤 PR 하나를 다시 받을 때 들어오고, 켤 때 지난 것을 채운다.
///
/// 내가 올린 PR 은 넣지 않는다 — 거기 단 코멘트는 리뷰어에게 답한 것이라 "내가 리뷰한 기록" 을 덮는다. 내 PR 은 Open 맨 위 묶음과
/// Closed 탭(끝난 내 PR 은 셋째 줄 "by me")이 맡는다.
public struct ActivityLog: Codable, Sendable, Equatable {
    /// 새것이 앞이다.
    public var records: [ActivityRecord]
    /// 지난 활동을 한 번 채운 때(`backfillQueries`). nil 이면 아직 — 켤 때 채운다.
    public var backfilledAt: Date?

    /// 이만큼 지난 기록은 버린다 — 멘션 기록과 같다.
    public static let memory: TimeInterval = 90 * 24 * 3600
    public static let maxRecords = 500
    static let excerptLength = 200
    /// 코드 코멘트를 리뷰에 짝지을 때 봐줄 시간. 코멘트 시각이 그 리뷰의 게시 시각보다 조금 늦게 찍히기도 한다.
    static let pairingSlack: TimeInterval = 5

    public init(records: [ActivityRecord] = []) {
        self.records = records
    }

    /// 받은 PR 에서 내가 한 일을 찾아 기록에 더한다. 이미 있는 것은 PR 제목·상태와 내용(무효가 됨·코드 코멘트 수)을 새로 적는다.
    /// - Returns: 바뀐 것이 있는가(저장할지 정한다).
    @discardableResult
    public mutating func absorb(_ prs: [PullRequestInfo], viewer: String?, now: Date = Date()) -> Bool {
        guard let viewer, !viewer.isEmpty else { return false }
        let before = records
        var index = Dictionary(records.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var appended = false
        var floor = now.addingTimeInterval(-Self.memory)
        if records.count >= Self.maxRecords, let oldest = records.last?.at { floor = max(floor, oldest) }
        for pr in prs {
            for found in Self.actions(in: pr, viewer: viewer) {
                if let at = index[found.id] {
                    // 받는 개수 밖으로 밀린 코드 코멘트는 다시 못 센다 — 센 수가 줄었으면 앞의 수를 둔다.
                    var updated = found
                    if found.codeComments < records[at].codeComments {
                        updated.codeComments = records[at].codeComments
                        updated.path = records[at].path
                        updated.line = records[at].line
                        updated.isReply = records[at].isReply
                        if found.excerpt.isEmpty { updated.excerpt = records[at].excerpt }
                    }
                    records[at] = updated
                    continue
                }
                guard found.at > floor else { continue }
                index[found.id] = records.count
                records.append(found)
                appended = true
            }
        }
        if appended {
            records.sort { $0.at > $1.at }
            prune(now: now)
        }
        return records != before
    }

    /// 오래된 기록과 상한을 넘친 기록을 버린다.
    @discardableResult
    public mutating func prune(now: Date = Date()) -> Bool {
        let cutoff = now.addingTimeInterval(-Self.memory)
        let before = records.count
        records = Array(records.filter { $0.at >= cutoff }.prefix(Self.maxRecords))
        return records.count != before
    }

    // MARK: - 켤 때 채우기·따라잡기

    /// 지난 활동을 한 번 채우는 기간. 기간 없이 긁으면 결과가 많아 GitHub 이 502 로 끊는다(CLAUDE.md 함정).
    public static let backfillWindow: TimeInterval = 30 * 24 * 3600

    /// 그 기간에 움직인 남의 PR 가운데 내가 리뷰한 것·대화에 코멘트한 것. GitHub 검색은 조건을 "또는" 으로 못 묶어 둘로 나눈다 —
    /// `reviewed-by:` 는 코드 코멘트·답글(리뷰로 감싸인다)까지, `commenter:` 는 개요 코멘트를 찾는다.
    public static func queries(repos: [RepoID], viewer: String, since: Date) -> [String] {
        let scope = repos.map { "repo:\($0.full)" }
        let tail = ["is:pr", "-author:\(viewer)", "updated:>=\(since.ISO8601Format())", "sort:updated-desc"]
        return ["reviewed-by:\(viewer)", "commenter:\(viewer)"].map { (scope + [$0] + tail).joined(separator: " ") }
    }

    // MARK: - 찾기

    /// 이 PR 에서 내가 한 일 전부 — 리뷰 하나씩, 개요 코멘트 하나씩. 내가 올린 PR 이면 없다.
    public static func actions(in pr: PullRequestInfo, viewer: String) -> [ActivityRecord] {
        let me = viewer.lowercased()
        guard !pr.viewerDidAuthor, pr.author.lowercased() != me else { return [] }
        func record(_ entryKey: String, action: ActivityRecord.Action, excerpt: String, at: Date, entryID: String,
                    codeComments: Int = 0, isReply: Bool = false, path: String? = nil, line: Int? = nil) -> ActivityRecord {
            ActivityRecord(id: "\(pr.id)|\(entryKey)", prKey: pr.id, prNumber: pr.number, prTitle: pr.title,
                           prAuthor: pr.author, prState: pr.state, action: action, codeComments: codeComments,
                           isReply: isReply, path: path, line: line,
                           excerpt: MarkdownPreview.text(excerpt, maxLength: excerptLength), at: at, entryID: entryID)
        }

        // 내 코드 코멘트 — 어느 리뷰에 들었는지는 받지 않아서 시각으로 짝짓는다(아래).
        struct CodeComment {
            let at: Date
            let body: String
            let path: String?
            let line: Int?
            let isReply: Bool
            let entryID: String
        }
        var codeComments: [CodeComment] = []
        for thread in pr.threads {
            guard let threadAt = thread.comments.first.flatMap({ PRActivityBuilder.isoDate($0.createdAt) }) else { continue }
            let entryID = PRTimelineEntry.thread(thread, at: threadAt).id
            for (offset, comment) in thread.comments.enumerated() where comment.author.lowercased() == me {
                guard let at = PRActivityBuilder.isoDate(comment.createdAt) else { continue }
                codeComments.append(CodeComment(at: at, body: comment.body, path: thread.path, line: thread.line,
                                                isReply: offset > 0, entryID: entryID))
            }
        }
        codeComments.sort { $0.at < $1.at }

        var found: [ActivityRecord] = []
        // 코드 코멘트는 그 뒤 처음 게시된 내 리뷰에 든다 — 보류 중 리뷰에 쓴 코멘트는 게시보다 먼저 찍히고, 낱개 코멘트·답글은
        // 같은 시각의 제 리뷰로 바로 감싸인다. "앞 리뷰 뒤" 로 자르면 Approve 하고 곧 단 답글이 Approve 쪽에 붙는다.
        let mine = pr.reviewEvents.filter { $0.author.lowercased() == me }.sorted { $0.submittedAt < $1.submittedAt }
        var pairedByReview: [Int: [CodeComment]] = [:]
        for comment in codeComments {
            guard let owner = mine.firstIndex(where: { $0.submittedAt >= comment.at.addingTimeInterval(-pairingSlack) })
            else { continue }
            pairedByReview[owner, default: []].append(comment)
        }
        for (offset, review) in mine.enumerated() {
            let paired = pairedByReview[offset] ?? []
            let body = review.body.trimmingCharacters(in: .whitespacesAndNewlines)
            let action: ActivityRecord.Action
            switch review.state.uppercased() {
            case "APPROVED": action = .approved
            case "CHANGES_REQUESTED": action = .changesRequested
            case "DISMISSED": action = .dismissed
            case "COMMENTED": action = .commented
            default: continue
            }
            let reviewEntry = PRTimelineEntry.review(review)
            // 본문 없는 코멘트 리뷰는 개요에 줄이 없다(스레드의 껍데기) — 그 스레드 줄로 간다.
            let entryID = (action == .commented && body.isEmpty) ? (paired.first?.entryID ?? reviewEntry.id) : reviewEntry.id
            // 본문도 코드 코멘트도 없는 코멘트 리뷰는 받는 개수 밖으로 밀린 껍데기다 — 보일 것이 없다.
            if action == .commented, body.isEmpty, paired.isEmpty { continue }
            found.append(record(reviewEntry.id, action: action, excerpt: body.isEmpty ? (paired.first?.body ?? "") : body,
                                at: review.submittedAt, entryID: entryID, codeComments: paired.count,
                                isReply: !paired.isEmpty && paired.allSatisfy(\.isReply),
                                path: paired.first?.path, line: paired.first?.line))
        }
        for comment in pr.issueComments where comment.author.lowercased() == me {
            let entry = PRTimelineEntry.comment(comment)
            found.append(record(entry.id, action: .comment, excerpt: comment.body, at: comment.createdAt, entryID: entry.id))
        }
        return found
    }
}
