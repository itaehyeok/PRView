import Foundation
import PRayerCore

/// 목록 우클릭 "제목 복사 · 링크 복사". 상세 제목 줄의 Copy 메뉴와 같은 글을 복사하고(PRCopy), 우클릭한 행 아래에
/// 같은 초록 토스트를 띄운다(2026-12-17 사용자 결정, 시안 A — GitHub에서 보기 아래 두 줄).
extension AppModel {
    /// 토스트에 다 보일 PR 수. 넘으면 나머지는 "외 N개" 한 줄로 줄인다 — 복사는 전부 한다.
    static let listCopyShownLimit = 4

    /// - Parameters:
    ///   - prs: 복사할 PR. 같이 고른 것 안에서 우클릭하면 고른 것 전부, 밖이면 그 PR 하나(listTargets·slackTargets).
    ///   - anchor: 우클릭한 행. 토스트를 그 행 아래에 붙인다.
    func copyFromList(_ kind: PRCopy.Kind, prs: [PullRequestInfo], anchor: PullRequestInfo) {
        let lines = Self.listCopyLines(kind, prs: prs, host: settings.githubHost)
        guard !lines.isEmpty else { return }
        // 여럿이면 한 줄에 하나씩 — 슬랙·메모에 붙여 넣으면 그대로 목록이 된다.
        PRCopy.write(lines.joined(separator: "\n"))
        recordUsage(kind == .title ? .listCopyTitle : .listCopyLink)
        showListCopyNotice(kind, lines: lines, anchor: anchor, fades: true)
    }

    static func listCopyLines(_ kind: PRCopy.Kind, prs: [PullRequestInfo], host: String) -> [String] {
        switch kind {
        case .title: return prs.map(PRCopy.title)
        case .link: return prs.compactMap { PRCopy.link($0, host: host) }
        }
    }

    /// 토스트만 띄운다. 화면만 찍는 확인용(DEBUG, PRAYER_DEBUG_LIST_COPIED)은 복사하지 않고 옅어지지도 않게 부른다 —
    /// 찍을 때 사용자의 클립보드를 덮으면 안 되고, 이미 투명하면 모양을 볼 수 없다.
    func showListCopyNotice(_ kind: PRCopy.Kind, lines: [String], anchor: PullRequestInfo, fades: Bool) {
        let limit = Self.listCopyShownLimit
        var shown = lines.prefix(limit).joined(separator: "\n")
        if lines.count > limit { shown += "\n외 \(lines.count - limit)개" }
        listCopySerial += 1
        listCopyNotice = ListCopyNotice(anchorID: anchor.id, kind: kind, count: lines.count,
                                        shown: shown, fades: fades, serial: listCopySerial)
        listCopyReset?.cancel()
        guard fades else { return }
        let serial = listCopySerial
        listCopyReset = Task { [weak self] in
            try? await Task.sleep(for: .seconds(CopyToast.fadeSeconds))
            guard !Task.isCancelled, let self, self.listCopyNotice?.serial == serial else { return }
            self.listCopyNotice = nil
        }
    }
}
