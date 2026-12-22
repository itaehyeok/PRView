import Foundation
import PRayerCore

/// 내가 한 일의 기록(ActivityLog) — My 탭 한 줄기(MyTimelinePane).
///
/// 목록을 받을 때(`detectChangesAndNotify`)와 게시 뒤 PR 하나를 다시 받을 때(`replace(with:)`) 그 PR 에서 내 리뷰·코멘트를
/// 찾아 쌓는다. 켤 때는 지난 30일을 한 번 채우고(`backfillActivityIfNeeded`), 켜고 깰 때는 그동안 움직인 PR 을 따라잡는다
/// (`catchUpActivity`) — GitHub 웹에서 한 것도 여기서 들어온다.
extension AppModel {
    func loadActivityLog() async {
        if var log = await store.loadActivityLog() {
            if log.prune() { save(activityLog: log) }
            activityLog = log
        } else {
            let log = ActivityLog()
            activityLog = log
            save(activityLog: log)
        }
    }

    /// 받은 PR 에서 내가 한 일을 기록에 더한다.
    func absorbActivity(from prs: [PullRequestInfo]) {
        guard var log = activityLog, let login = githubAccount?.login, !prs.isEmpty else { return }
        // 제목·상태만 새로 적고 바뀐 것이 없으면 쓰지 않는다 — 받을 때마다 파일을 다시 쓰게 된다.
        guard log.absorb(prs, viewer: login) else { return }
        activityLog = log
        save(activityLog: log)
    }

    /// 앱이 꺼져 있거나 잠든 동안 움직인 PR 에서 내가 한 일을 찾는다 — 웹에서 한 Approve·코멘트도 여기서 들어온다.
    /// - Parameter since: 마지막으로 목록을 본 시각. 없으면(처음 켬) 채우기(`backfillActivityIfNeeded`)가 맡는다.
    func catchUpActivity(since: Date?) async {
        guard let since else { return }
        await fetchActivity(since: since, pageSize: 25, label: "따라잡기")
    }

    /// 지난 30일 활동을 한 번 채운다. 실패하면 다음에 켤 때 다시 한다.
    func backfillActivityIfNeeded() async {
        guard activityLog?.backfilledAt == nil else { return }
        let done = await fetchActivity(since: Date().addingTimeInterval(-ActivityLog.backfillWindow), pageSize: 50,
                                       label: "채움")
        guard done, var log = activityLog else { return }
        log.backfilledAt = Date()
        activityLog = log
        save(activityLog: log)
    }

    /// Activity 칸을 열 때 — 마지막으로 받은 뒤 움직인 것을 받는다. 목록 받기가 늘 도니 자주 할 필요는 없다.
    func refreshActivityIfStale() async {
        let now = Date()
        if let last = activityFetchedAt, now.timeIntervalSince(last) < 5 * 60 { return }
        let since = activityFetchedAt ?? now.addingTimeInterval(-24 * 3600)
        await fetchActivity(since: since.addingTimeInterval(-60), pageSize: 25, label: "칸 열기")
    }

    /// - Returns: 두 검색이 다 받혔는가.
    @discardableResult
    private func fetchActivity(since: Date, pageSize: Int, label: String) async -> Bool {
        guard !DemoMode.isOn, activityLog != nil, let login = githubAccount?.login else { return false }
        let repos = settings.enabledRepos.map(\.repo)
        guard !repos.isEmpty else { return false }
        let startedAt = Date()
        var found: [PullRequestInfo] = []
        do {
            for query in ActivityLog.queries(repos: repos, viewer: login, since: since) {
                found += try await github.searchSlice(query: query, pageSize: pageSize).prs
            }
        } catch {
            Log.info("내 활동 \(label) 실패: \(error.localizedDescription)", "app")
            return false
        }
        let before = activityLog?.records.count ?? 0
        absorbActivity(from: GitHubClient.deduped(found))
        absorbReplies(from: GitHubClient.deduped(found))
        activityFetchedAt = startedAt
        Log.info("내 활동 \(label) — PR \(found.count)건, 새 기록 \((activityLog?.records.count ?? 0) - before)건", "app")
        return true
    }

    /// Activity 칸의 줄 — 그 PR 을 고르고 개요 탭의 그 줄로 간다. 지금 탭 목록에 없는 PR(닫힘·다른 탭)이면 받아 온다.
    func openActivity(_ record: ActivityRecord) {
        select(prKey: record.prKey) { [weak self] in
            guard let self, self.selectedPRID == record.prKey else { return }
            self.detailTab = .overview
            self.mentionJump = MentionJump(prID: record.prKey, entryID: record.entryID, isMention: false)
        }
    }

    private func save(activityLog log: ActivityLog) {
        guard !DemoMode.isOn else { return }
        Task { [store] in await store.save(activityLog: log) }
    }
}
