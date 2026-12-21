import Foundation
import PRayerCore

/// 탭 줄의 "My" — 나를 부른 글과 내가 한 일의 한 줄기(MyTimeline). 2026-12-21 까지는 My PRs · Mentions 두 칸이었다 — 내 PR 은
/// Open 맨 위 묶음과 Closed 의 My PRs 칸으로 옮겼고, 같은 날 내가 한 일의 기록을 더해 멘션과 한 줄기로 합쳤다(사용자 결정).
enum MyTabInfo {
    static let label = "My"
}

/// My 탭 위 칩의 이름. @me 는 목록 행의 @me 칩·필터의 @me 와 같은 말이다.
extension MyTimelineFilter {
    var label: String {
        switch self {
        case .all: return "All"
        case .mentions: return MentionStyle.label
        case .mine: return "Mine"
        }
    }
}

/// 탭 줄의 "Saved" — 내가 저장한 PR.
enum SavedTabInfo {
    static let label = "Saved"
}

/// Saved 탭(내가 저장한 PR).
///
/// Open·Closed 는 레포의 PR 을 받아 거르는 탭이라 목록(`prs`)이 탭마다 바뀐다. Saved 는 그 목록과 상관없이 내가 고른 것을
/// 모은다. 그래서 받아 둔 모든 탭의 목록(`listCache`)에서 찾고, 없는 것만 따로 받는다.
/// 줄을 누르면 검색 아래 구역처럼 연다(`clickExtraSearchPR`) — 지금 탭 목록 밖의 PR 이어도 오른쪽에 뜬다.
extension AppModel {
    /// 받아 둔 목록 전부에서 같은 PR 은 한 번만 — 여러 목록에 있으면 GitHub 에서 가장 늦게 바뀐 것(`updatedAt`)을 쓴다.
    /// 디스크에 남은 다른 탭의 목록(`listCache`)은 그 탭을 마지막으로 받은 때의 상태라, 몇 주 전 것일 수 있다. 머지되면
    /// `updatedAt` 도 늦어지므로 새로 받은 사본이 옛 "열림" 사본을 이긴다. 같으면 앞의 것(지금 탭 목록 `prs`)을 둔다.
    private var everyKnownPR: [PullRequestInfo] {
        var newest: [String: PullRequestInfo] = [:]
        var order: [String] = []
        for pr in prs + listCache.values.joined() {
            if let known = newest[pr.id] {
                if pr.updatedAt > known.updatedAt { newest[pr.id] = pr }
            } else {
                newest[pr.id] = pr
                order.append(pr.id)
            }
        }
        return order.compactMap { newest[$0] }
    }

    /// Saved 탭을 열 때 — 저장한 것 중 아직 모르는 PR 을 받는다.
    func refreshSavedTab() {
        Task { [weak self] in await self?.resolveSavedPRs() }
    }

    // MARK: - Saved

    func loadSavedPRs() async {
        guard !DemoMode.isOn else { return }
        if let list = await store.loadSavedPRs() { savedPRs = list }
    }

    func isSaved(_ pr: PullRequestInfo) -> Bool { savedPRs.contains(pr.id) }

    /// PR 을 저장하거나 저장을 취소한다. 행 호버의 Save·우클릭·상세 제목 줄 단추가 쓴다.
    func toggleSaved(_ pr: PullRequestInfo) {
        let saved = savedPRs.toggle(key: pr.id, title: pr.title)
        if saved { savedResolved[pr.id] = pr }
        guard !DemoMode.isOn else { return }
        let list = savedPRs
        Task { [store] in await store.save(savedPRs: list) }
    }

    /// 받지 못한 저장 항목을 뺀다 — 그 PR 을 모르니 키로.
    func removeSaved(key: String) {
        guard savedPRs.contains(key) else { return }
        savedPRs.toggle(key: key, title: "")
        guard !DemoMode.isOn else { return }
        let list = savedPRs
        Task { [store] in await store.save(savedPRs: list) }
    }

    /// Saved 탭의 줄 — 저장한 순서(최근 것이 위). 받아 둔 PR 이 없으면 저장할 때의 제목만으로 줄을 그린다.
    var savedRows: [(saved: SavedPR, pr: PullRequestInfo?)] {
        let known = Dictionary(everyKnownPR.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return savedPRs.items.map { item in
            (item, known[item.key] ?? savedResolved[item.key] ?? knownPRs[item.key])
        }
    }

    /// 받아 둔 목록에 없는 저장 항목을 하나씩 받는다. 끝나서 다른 탭 목록에서 빠진 PR 도 줄에 상태가 보이게.
    func resolveSavedPRs() async {
        guard !DemoMode.isOn else { return }
        let missing = savedRows.filter { $0.pr == nil }.map(\.saved)
        for item in missing {
            guard let location = item.location,
                  let fetched = try? await github.pullRequest(location.repo, number: location.number) else { continue }
            savedResolved[item.key] = fetched
            if savedPRs.refreshTitle(key: item.key, title: fetched.title) {
                let list = savedPRs
                Task { [store] in await store.save(savedPRs: list) }
            }
        }
    }

    /// Saved 탭에서 아직 못 받은 줄을 눌렀을 때 — 받아서 연다.
    func openSaved(_ item: SavedPR) {
        if let pr = savedRows.first(where: { $0.saved.key == item.key })?.pr {
            clickExtraSearchPR(pr)
            return
        }
        guard let location = item.location else { return }
        Task { [weak self] in
            guard let self, let fetched = try? await self.github.pullRequest(location.repo, number: location.number) else { return }
            self.savedResolved[item.key] = fetched
            self.clickExtraSearchPR(fetched)
        }
    }
}

private extension PullRequestInfo {
    /// 끝난 PR 을 줄 세우는 시각 — 머지·닫힌 시각, 모르면 마지막 활동 시각.
    var finishedAt: Date { mergedAt ?? closedAt ?? updatedAt }
}
