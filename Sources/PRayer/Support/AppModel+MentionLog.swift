import Foundation
import PRayerCore

/// 남이 나에게 쓴 글의 기록(MentionLog) — My 탭 한 줄기(MyTimelinePane)와 멘션 알림. @ 없이 내 코멘트에 온 답글도 같이 쌓는다.
///
/// 받을 때마다(`detectChangesAndNotify`) 그 목록의 PR 에서 찾아 쌓는다. 앱을 켤 때·잠에서 깰 때는 그동안 닫히거나 머지된
/// PR 에서도 찾는다(`catchUpMentions`) — 늘 받는 리뷰 대기 목록은 열린 PR 만 받아서, 그사이 닫힌 PR 의 멘션은 안 보인다.
///
/// 확인은 사람이 그 글로 찾아갔을 때만 적는다: @me 탭의 줄·목록 활동 줄의 @me·멘션 알림을 누르거나 "모두 확인". PR 을 열기만
/// 해서는 적지 않는다 — AI 리뷰 탭을 보고 있었다면 그 글을 본 것이 아니다. 답글(`isReply`)은 PR 을 열면 확인한 것이다 —
/// 개요 탭의 "새 답글" 과 같은 규칙이다(`absorbRepliesOfSelectedPR`).
extension AppModel {
    /// 종 아이콘 탭의 숫자 — 확인 안 한 멘션과 답글.
    var unreadMentionCount: Int { mentionLog?.unreadCount ?? 0 }

    func loadMentionLog() async {
        if var log = await store.loadMentionLog() {
            if log.prune() { save(mentionLog: log) }
            mentionLog = log
        } else {
            // 처음 켰다 — 지금까지 달린 멘션은 기록에 넣되 확인한 것으로 친다(MentionLog.since).
            let log = MentionLog(since: Date())
            mentionLog = log
            save(mentionLog: log)
        }
    }

    /// 받은 PR 에서 나를 부른 글을 기록에 더한다.
    /// - Returns: 새로 들어온 안 읽은 멘션(알림이 쓴다). 답글 알림은 PR 변화 감지가 따로 보낸다.
    @discardableResult
    func absorbMentions(from prs: [PullRequestInfo]) -> [MentionRecord] {
        guard var log = mentionLog, let login = githubAccount?.login else { return [] }
        let added = log.absorb(prs, viewer: login, replyRead: myReplyRead).filter { !$0.isReply }
        // 제목·상태만 새로 적고 바뀐 것이 없으면 쓰지 않는다 — 받을 때마다 파일을 다시 쓰게 된다.
        guard log != mentionLog else { return added }
        mentionLog = log
        save(mentionLog: log)
        return added
    }

    /// 내 활동을 받은 PR(내가 리뷰·코멘트한 것, 닫힌 것도)에서 답글만 기록에 더한다. 멘션 검색은 @ 가 있는 PR 만 찾아서,
    /// 앱이 꺼진 동안 닫힌 PR 의 @ 없는 답글은 여기서만 들어온다.
    func absorbReplies(from prs: [PullRequestInfo]) {
        guard var log = mentionLog, let login = githubAccount?.login else { return }
        log.absorb(prs, viewer: login, replyRead: myReplyRead, repliesOnly: true)
        guard log != mentionLog else { return }
        mentionLog = log
        save(mentionLog: log)
    }

    /// 그 PR 을 열었다 — 그 PR 의 답글은 확인한 것이다.
    func markRepliesRead(prKey: String) {
        guard var log = mentionLog, log.markRepliesRead(prKey: prKey) else { return }
        mentionLog = log
        save(mentionLog: log)
    }

    /// 새 멘션을 PR 마다 알림 하나로 묶는다. 누르면 그 PR 에서 가장 새 멘션으로 간다.
    ///
    /// 같은 글로 알림이 둘 오면 안 된다 — 같은 PR 에 다른 알림이 같이 나가면 그쪽이 맡는 글은 뺀다:
    /// 내 코멘트 답글이면서 나를 부른 글은 "내 코멘트 답글" 이, 새로 올라온 PR 의 본문 멘션은 "새 PR" 이 알린다.
    func mentionNotifications(_ added: [MentionRecord], in prs: [PullRequestInfo],
                              alongside changeSets: [PRChangeSet] = [])
        -> [(PullRequestInfo, PRChange, ConversationTarget?)] {
        let prefs = settings.prChangeNotifications
        guard prefs.mentioned, !added.isEmpty else { return [] }
        let byKey = Dictionary(prs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [(PullRequestInfo, PRChange, ConversationTarget, Date)] = []
        for (prKey, records) in Dictionary(grouping: added, by: \.prKey) {
            guard let pr = byKey[prKey] else { continue }
            var records = records
            let otherAlerts = changeSets.filter { $0.pr.id == prKey }.flatMap(\.changes).filter(prefs.allows)
            if otherAlerts.contains(where: { if case .repliesToMyComments = $0 { return true }; return false }) {
                let replyIDs = Set(MyCommentReplies.replies(in: pr, viewer: githubAccount?.login).map(\.id))
                records.removeAll { $0.replyID.map(replyIDs.contains) ?? false }
            }
            if otherAlerts.contains(where: { if case .appeared = $0 { return true }; return false }) {
                records.removeAll { $0.place == .body }
            }
            guard let newest = records.max(by: { $0.at < $1.at }) else { continue }
            result.append((pr, .mentioned(count: records.count),
                           ConversationTarget(entryID: newest.entryID, replyID: newest.replyID), newest.at))
        }
        return result.sorted { $0.3 > $1.3 }.map { ($0.0, $0.1, $0.2) }
    }

    /// "내 코멘트 답글" 알림을 누르면 갈 곳 — 가장 새 답글. 예전에는 PR 만 열려서, 어느 글인지 찾아야 했고 그 글이 나를 부른
    /// 것이면 종 숫자도 그대로 남았다.
    func newestReplyTarget(in pr: PullRequestInfo) -> ConversationTarget? {
        guard let reply = MyCommentReplies.replies(in: pr, viewer: githubAccount?.login).max(by: { $0.at < $1.at }),
              let thread = pr.threads.first(where: { $0.id == reply.threadID }),
              let threadAt = thread.comments.first.flatMap({ PRActivityBuilder.isoDate($0.createdAt) }) else { return nil }
        return ConversationTarget(entryID: PRTimelineEntry.thread(thread, at: threadAt).id, replyID: reply.id)
    }

    /// 앱이 꺼져 있거나 잠든 동안 닫히거나 머지된 PR 에서 나를 부른 것을 찾아 기록에 넣는다(`MentionLog.catchUpQuery`).
    /// 한 번에 25건만 묻는다 — 기간 없는 검색처럼 오래된 PR 이 섞이면 많이 받을 때 GitHub 이 502 로 끊는다(CLAUDE.md 함정).
    /// - Parameter since: 마지막으로 목록을 본 시각. 없으면(처음 켬) 따라잡을 것이 없다.
    func catchUpMentions(since: Date?) async {
        guard !DemoMode.isOn, let since, let login = githubAccount?.login, mentionLog != nil else { return }
        let repos = settings.enabledRepos.map(\.repo)
        guard !repos.isEmpty else { return }
        do {
            let slice = try await github.searchSlice(query: MentionLog.catchUpQuery(repos: repos, viewer: login, since: since),
                                                     pageSize: 25)
            let added = absorbMentions(from: slice.prs)
            Log.info("멘션 따라잡기 — 닫힌 PR \(slice.prs.count)건, 새 멘션 \(added.count)건", "app")
            sendChangeNotifications(mentionNotifications(added, in: slice.prs))
        } catch {
            // 다음에 켜거나 깰 때 다시 묻는다. 열린 PR 의 멘션은 목록 받기가 따로 찾는다.
            Log.info("멘션 따라잡기 실패: \(error.localizedDescription)", "app")
        }
    }

    /// 지난 멘션을 한 번 채운다(`MentionLog.backfillQuery`, 최근 30일 · 열림·닫힘 모두 · 50건). 받는 목록은 열린 PR 만 보고
    /// 따라잡기는 지난번에 본 뒤 닫힌 것만 보니, 그 전에 머지된 PR 의 멘션은 어디서도 안 들어왔다 — 기록이 빈 채로 시작했다.
    /// 처음 켠 때(`since`) 전에 달린 것은 확인한 것으로 들어가 알림도 안 간다(`absorb`). 실패하면 다음에 켤 때 다시 한다.
    func backfillMentionsIfNeeded() async {
        guard !DemoMode.isOn, mentionLog?.backfilledAt == nil, let login = githubAccount?.login else { return }
        let repos = settings.enabledRepos.map(\.repo)
        guard !repos.isEmpty else { return }
        do {
            let slice = try await github.searchSlice(query: MentionLog.backfillQuery(repos: repos, viewer: login), pageSize: 50)
            let added = absorbMentions(from: slice.prs)
            guard var log = mentionLog else { return }
            log.backfilledAt = Date()
            mentionLog = log
            save(mentionLog: log)
            Log.info("지난 멘션 채움 — PR \(slice.prs.count)건, 새 기록 \(added.count)건(안 읽음), 전체 \(log.records.count)건", "app")
        } catch {
            Log.info("지난 멘션 채우기 실패: \(error.localizedDescription)", "app")
        }
    }

    // MARK: - 찾아가기·확인

    /// @me 탭의 줄·멘션 알림 — 그 PR 을 고르고 개요 탭의 그 글로 간다. 지금 탭 목록에 없는 PR(닫힘·다른 탭)이면 받아 온다.
    /// `replyID` 를 주면 스레드 안의 그 글로 간다(`MentionRecord.replyID`).
    func openMention(prKey: String, entryID: String, replyID: String? = nil) {
        markMentionsRead(prKey: prKey, entryID: entryID)
        select(prKey: prKey) { [weak self] in
            guard let self, self.selectedPRID == prKey else { return }
            self.detailTab = .overview
            self.mentionJump = MentionJump(prID: prKey, entryID: entryID, replyID: replyID)
        }
    }

    func markMentionsRead(prKey: String, entryID: String) {
        guard var log = mentionLog, log.markRead(prKey: prKey, entryID: entryID) else { return }
        mentionLog = log
        save(mentionLog: log)
    }

    func markAllMentionsRead() {
        guard var log = mentionLog, log.markAllRead() else { return }
        mentionLog = log
        save(mentionLog: log)
    }

    func markMentionUnread(_ id: String) {
        guard var log = mentionLog, log.markUnread(id) else { return }
        mentionLog = log
        save(mentionLog: log)
    }

    private func save(mentionLog log: MentionLog) {
        guard !DemoMode.isOn else { return }
        Task { [store] in await store.save(mentionLog: log) }
    }
}
