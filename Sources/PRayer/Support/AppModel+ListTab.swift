import Foundation
import PRayerCore

/// 목록 칸 위 탭 줄의 한 탭 — PR 탭(범위) 하나, Saved(저장한 PR), 또는 My(나를 부른 글).
enum ListTab: Equatable {
    case scope(PRListScope)
    case saved
    case my

    /// "여는 중" 덮개에 쓰는 이름.
    var label: String {
        switch self {
        case .scope(let scope): return scope.label
        case .saved: return SavedTabInfo.label
        case .my: return MyTabInfo.label
        }
    }
}

/// 탭 옮기기 — 누른 탭이 먼저 고른 모양이 되고, 목록은 그 모습이 화면에 나간 다음에 바뀐다.
///
/// 목록은 지연 스택이 아니라 탭을 옮기면 행을 다 다시 그린다(All PRs 7d 90행 남짓이면 0.2~0.6초, 실측 — PRListView 의
/// VStack 주석). 그 일을 누른 틀에서 하면 다 그릴 때까지 화면이 멈춰, 탭을 눌렀는지조차 안 보였다(2026-12-08 사용자 지적).
/// 그래서 누른 틀에는 탭 색과 목록 위 "여는 중"(TabSwitchCover)만 그리고, 무거운 교체는 그 틀이 나간 뒤에 한다.
/// 덮개와 탭만 `pendingListTab` 을 읽는다 — PRListView 본문이 읽으면 행마다 다시 돌아 누른 틀부터 무거워진다.
extension AppModel {
    /// 지금 열려 있는 탭.
    var currentListTab: ListTab {
        if showingSaved { return .saved }
        return showingMy ? .my : .scope(listScope)
    }

    /// 탭 줄에 고른 것으로 그릴 탭 — 눌러 두고 아직 안 바뀐 탭이 있으면 그것.
    var shownListTab: ListTab {
        pendingListTab ?? currentListTab
    }

    func switchListTab(to tab: ListTab) {
        // 지금 탭을 다시 눌렀다. 다른 탭으로 가려던 참이었으면 그것을 거둔다.
        if tab == currentListTab {
            pendingListTab = nil
            return
        }
        pendingListTab = tab
        Task { @MainActor in
            // 누른 틀을 먼저 화면에 내보낸다 — 런루프를 한 번 돌면 SwiftUI 가 그 틀을 그려 넘긴다. Task.yield 는 런루프를
            // 돌리지 않아 시간으로 비킨다. 한 틀(120Hz 8ms · 60Hz 17ms)보다 넉넉하게.
            try? await Task.sleep(for: .seconds(Self.listTabSwitchDelay))
            // 그사이 다른 탭을 눌렀으면 마지막에 누른 것만 연다.
            guard pendingListTab == tab else { return }
            switch tab {
            case .saved:
                showingMy = false
                showingSaved = true
                refreshSavedTab()
            case .my:
                showingSaved = false
                showingMy = true
            case .scope(let scope):
                showingMy = false
                showingSaved = false
                if listScope != scope { listScope = scope }
            }
            pendingListTab = nil
        }
    }

    /// 누른 틀을 내보내고 교체를 시작하기까지. 개발 빌드는 `PRAYER_DEBUG_TAB_HOLD=<초>` 로 늘려 덮개를 찍어 볼 수 있다.
    private static var listTabSwitchDelay: Double {
        DebugLaunch.tabSwitchHold ?? 0.03
    }
}
