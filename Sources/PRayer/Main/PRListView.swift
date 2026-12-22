import SwiftUI
import AppKit
import PRayerCore

struct PRListView: View {
    @Environment(AppModel.self) private var model
    /// 목록이 방향키를 받는가. 행을 누르거나 검색칸에서 ↓ 를 누르면 목록으로 온다.
    @FocusState private var listFocused: Bool
    @FocusState private var searchFocused: Bool
    @AppStorage(MyPRSection.collapsedKey) private var myPRCollapsed = false
    /// 탭 줄의 폭. 폭에 따라 "@me" 를 접을지와 탭 글자 크기를 정한다(`tabRowStyle`).
    @State private var tabRowWidth: CGFloat = .infinity

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            // 레포 탭은 툴바 아래 창 너비 줄로 옮겼다(RepoStrip) — 목록 폭 안에서는 레포 둘만 있어도 넘쳤다.
            scopeTabs
            Divider()
            // 탭을 누르면 목록이 바뀌기 전에 이 칸을 흐리게 덮고 "여는 중" 을 띄운다(TabSwitchCover · AppModel+ListTab).
            VStack(spacing: 0) {
                // My·Saved 탭이면 목록 칸에 그 탭을 연다(MyTabPane·SavedList). 검색·필터는 PR 목록 몫이라 그동안 내린다.
                if model.showingSaved {
                    SavedList()
                } else if model.showingMy {
                    MyTabPane()
                } else {
                    // Open 안의 두 칸(2026-12-18 사용자 결정, 둘째 칸은 12-21 에 Approved).
                    if model.listScope.kind == .open {
                        PartBar(parts: ToReviewPart.allCases,
                                selected: model.reviewPart,
                                label: \.label,
                                count: { model.reviewPartCount($0) },
                                landing: { $0 == .approved ? .myApprovals : nil },
                                // 칸은 위 탭처럼 바로 바꾼다 — 애니메이션으로 감싸면 빠지는 행이 흐려지는 동안 새 칸의 행이 위에서부터
                                // 펼쳐지며(listRowTransition) 두 목록이 겹쳐 보였다(2026-12-21 사용자: "셀이 생기는 애니메이션이 이상해").
                                select: { part in model.reviewPart = part })
                        Divider()
                    }
                    // 임시 — "내가 한 일" 줄의 두 모양을 바꿔 보는 단추. 하나로 정하면 지운다(MyActivityStyle).
                    if model.listScope.kind == .recentAll {
                        MyActivityStylePicker()
                        Divider()
                    }
                    searchField
                    Divider()
                    // 건수·갱신 시각·새로고침. 받을 레포가 없으면 셀 것도 받을 것도 없다.
                    // All·@me·Replies 와 라벨 고르기는 검색줄의 필터 창 안에 있다(2026-11-05 사용자 결정 — 늘 펼쳐 둔 줄이 자리를 먹었다).
                    if !model.settings.enabledRepos.isEmpty {
                        ListHeader()
                    }
                    // @me·Replies 나 라벨로 좁혔다는 사실은 목록 위가 늘 말한다 — 안 그러면 "PR 이 왜 이것뿐이지" 가 된다.
                    // 켜진 것만 칩으로 나오고, 아무것도 안 켜졌으면 띠가 없다.
                    if model.filter.who != .all || !model.filter.onlyLabels.isEmpty {
                        activeFilterBar
                        Divider()
                    }
                    // 여럿 고른 것은 우클릭해야 쓸 수 있다 — 메뉴는 눈에 안 보이니 고른 사실과 할 일을 목록 위가 말한다.
                    // 탭·필터를 바꿔 고른 것이 안 보이게 되면 띠도 내린다(우클릭도 보이는 것만 다룬다 — listTargets).
                    let chosenCount = model.listSelection.isMultiple
                        ? model.visiblePRs.filter { model.listSelection.ids.contains($0.id) }.count : 0
                    if chosenCount > 1 {
                        selectionBar(count: chosenCount)
                        Divider()
                    }
                    ScrollViewReader { proxy in
                        ScrollView {
                            // 지연 스택(LazyVStack)을 쓰지 않는다 — Approve 칩이 날고 행이 빠지는 사이에 배치가 끝나지 않아 앱이
                            // 멈췄다(2026-10-30 실측, 0.6.2: CPU 100%, 메인 스레드가 `GraphHost.flushTransactions` 안에서
                            // `AllItemsPhaseMutation` → 배치 → `LazyLayoutViewCache.signalPrefetch` 를 끝없이 되풀이). 변경 파일 탭이
                            // 겪은 것과 같은 순환이다(DiffView `rowPageSize` 주석). 행 높이가 활동 목록 유무·제목 줄 수로 크게 달라
                            // 지연 스택의 높이 추정이 배치마다 바뀌는데, 그 사이 행이 애니메이션으로 빠지며 아래 행 자리가 매 프레임
                            // 바뀌었다. 목록은 많아야 탭 하나에 수십 건 + 검색 아래 구역 50건이라 다 그려도 된다.
                            VStack(spacing: 2) {
                                // 내가 올린 열린 PR 은 맨 위에 따로 묶는다 — To review·Approved 어느 칸이든(MyPRSection 주석 참고).
                                // 12-18 에 My 탭으로 옮겼다가 12-21 사용자 결정으로 되돌렸다. Open 탭이 아니면 비어 그리지 않는다.
                                MyPRSection(onRowTap: { listFocused = true })
                                ForEach(model.visiblePRs) { pr in
                                    PRRow(pr: pr) {
                                        listFocused = true
                                        model.clickListPR(pr)
                                    }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(rowBackground(pr))
                                        // 방금 새로 들어온 행은 옅은 바탕이 잠깐 남는다(AppModel.freshPRs). 고른 행의 바탕 뒤에 깐다.
                                        .background {
                                            if model.freshPRs.contains(pr.id) {
                                                RoundedRectangle(cornerRadius: 6)
                                                    .fill(Color.accentColor.opacity(0.09))
                                                    .transition(.opacity)
                                            }
                                        }
                                        .overlay(alignment: .leading) {
                                            if isMarked(pr) {
                                                RoundedRectangle(cornerRadius: 1.5)
                                                    .fill(Color.accentColor)
                                                    .frame(width: 3)
                                                    .padding(.vertical, 4)
                                            } else if Self.awaitsMyApproval(pr) {
                                                RoundedRectangle(cornerRadius: 1.5)
                                                    .fill(Color.orange)
                                                    .frame(width: 3)
                                                    .padding(.vertical, 4)
                                            }
                                        }
                                        // 처리를 마쳐 곧 빠지는 행은 남은 시간에 걸쳐 흐려진다.
                                        // `background`·선택 막대까지 같이 옅어지도록 그 **뒤**에 건다.
                                        .leavingFade(deadline: model.leavingDeadline(for: pr))
                                        // Approve 칩이 이 행에서 떠나면 행은 바로 감춘다 — 칩이 행에서 빠져나온 것처럼 보이게.
                                        .opacity(model.hasLaunchedFlight(pr) ? 0 : 1)
                                        .animation(.easeOut(duration: 0.16), value: model.hasLaunchedFlight(pr))
                                        .contentShape(Rectangle())
                                        // ⌘·⇧ 클릭으로 여러 개를 고른다 — 같이 고른 것을 우클릭해 한꺼번에 리뷰한다.
                                        .onTapGesture {
                                            listFocused = true
                                            model.clickListPR(pr)
                                        }
                                        .contextMenu { menu(for: pr) }
                                        // 우클릭으로 복사하면 이 행 바로 아래에 토스트가 뜬다(AppModel+ListCopy·listCopyToastLayer).
                                        .listCopyAnchor(model.listCopyNotice, for: pr.id)
                                        .padding(.horizontal, 6)
                                        .listRowTransition()
                                        .id(pr.id)
                                }
                                // 목록이 비어 있는 채로 받는 중이면 행이 들어올 자리에 빈 행을 깐다(사용자 선택 2026-10-28, 시안 C
                                // "빈 행 자리"). 지난 목록을 다시 받는 동안은 머리 줄(ListHeader)이, 뒤 페이지를 이어 받는 동안은
                                // 맨 아래 줄(ListFooter)이 말한다.
                                if let continuing = loadingSkeleton {
                                    LoadingSkeleton(
                                        title: "‘\(model.listScope.label)’ \(continuing ? "이어서 " : "")가져오는 중",
                                        detail: continuing
                                            ? PRListScope.continuingDescription(hiddenByFilters: model.emptyDiagnosis.allOffCount > 0)
                                            : model.listScope.fetchingDescription)
                                } else if !model.visiblePRs.isEmpty {
                                    // 맨 아래 줄("이어서 가져오는 중")은 마지막 행 바로 밑에 와야 목록이 이어지는 것으로
                                    // 읽힌다 — 필터 안내가 사이에 끼면 목록과 따로 논다(사용자 지적 2026-10-29). 둘을 한 덩어리로
                                    // 둔다 — 따로 두면 행이 펼쳐지는 동안 각자 다른 자리에서 미끄러져 와 잠깐 위아래가 뒤바뀌어 보였다.
                                    VStack(spacing: 0) {
                                        ListFooter()
                                        hiddenByFilterNote
                                    }
                                }
                                if showsExtraSearch {
                                    extraSearchSection
                                }
                            }
                            // 우클릭 복사 토스트 — 내 PR 줄·리뷰 목록·검색 아래 구역 어느 행이든 그 행 아래에.
                            .listCopyToastLayer(model.listCopyNotice)
                            .padding(.vertical, 6)
                        }
                        // ↑↓ 로 PR 을 옮기고 ⇧ 로 같이 고른다 — 클릭과 같은 규칙(RowSelection). 리뷰 대기를 차례로 훑을 때
                        // 마우스로 행을 하나씩 찾아 누르지 않게. 행을 누르면 목록이 키를 받는다(누르기만으로는 초점이 안 온다).
                        .focusable()
                        .focused($listFocused)
                        .focusEffectDisabled()
                        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                            let mine = MyPRSection.shown(model.myOpenPRs, collapsed: myPRCollapsed, showsAll: model.myPRShowsAll)
                            if let id = model.moveListCursor(by: press.key == .upArrow ? -1 : 1,
                                                             extend: press.modifiers.contains(.shift), mine: mine,
                                                             extra: showsExtraSearch ? model.extraSearchPRs : []) {
                                // 앵커를 주지 않으면 보일 만큼만 움직인다 — 화면 안에서 옮길 땐 목록이 가만히 있다.
                                proxy.scrollTo(id)
                            }
                            return .handled
                        }
                    }
                }
            }
            .modifier(TabSwitchCover())
        }
        .overlay {
            // 검색으로 아래 구역이 떠 있으면 위가 비어도 빈 화면을 덮지 않는다 — 위 구역 머리가 "… 에는 없음" 을 말한다.
            // 탭을 눌러 두고 바꾸기 전이면 "여는 중" 덮개가 말한다. 목록이 비었을 때만 읽는다 — 행이 있을 때 이 본문이
            // pendingListTab 을 읽으면 누를 때마다 행이 다 다시 돈다(AppModel+ListTab).
            if !model.showingMy, !model.showingSaved, model.visiblePRs.isEmpty, model.pendingListTab == nil, loadingSkeleton == nil,
               !showsExtraSearch {
                emptyState
            }
        }
        // Approve 한 PR 의 칩이 행에서 탭 줄의 Approved 탭으로 날아간다(ApprovalFlight). 탭 줄과 스크롤 목록을 함께 덮어야
        // 스크롤 가장자리에서 잘리지 않는다.
        .overlayPreferenceValue(ApprovalFlightAnchorsKey.self) { anchors in
            ApprovalFlightLayer(anchors: anchors)
        }
        .task { await showDebugListCopy() }
        .background {
            // ⌘F 로 검색칸에 간다. 메뉴 편집 › 찾기 의 ⌘F 는 글 칸에 있을 때만 켜지고, 꺼진 메뉴는 키를 가져가지
            // 않아서 겹치지 않는다(리뷰 본문을 고치는 중이면 그 글 안 찾기가 그대로 뜬다).
            Button("PR 검색") {
                // My·Saved 탭을 보고 있었으면 PR 목록으로 돌아와 검색칸을 연다 — 그 탭들에는 검색칸이 없다.
                model.showingMy = false
                model.showingSaved = false
                searchFocused = true
            }
                .keyboardShortcut("f", modifiers: .command)
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }

    /// 화면만 찍는 확인용(DEBUG, PRAYER_DEBUG_LIST_COPIED) — 고른 PR 행 아래에 복사 토스트를 띄워 둔다.
    /// 목록이 다 그려진 뒤에 띄운다. 복사는 하지 않고 옅어지지도 않는다(showListCopyNotice).
    private func showDebugListCopy() async {
        guard let raw = DebugLaunch.listCopied else {
            return
        }
        // 데모 목록·고른 PR 이 들어올 때까지 기다린다(길어야 몇 초).
        var found: PullRequestInfo?
        for _ in 0..<40 where found == nil {
            try? await Task.sleep(for: .milliseconds(250))
            if let id = model.selectedPRID {
                found = (model.myOpenPRs + model.visiblePRs).first { $0.id == id }
            }
        }
        guard let pr = found else {
            return
        }
        let kind: PRCopy.Kind = raw == "link" ? .link : .title
        model.showListCopyNotice(kind, lines: AppModel.listCopyLines(kind, prs: [pr], host: model.settings.githubHost),
                                 anchor: pr, fades: false)
    }

    /// 보고 있는 PR 이거나 같이 고른 PR. 둘을 같은 모양으로 그린다 — "내가 올린 PR" 과 같다.
    private func isMarked(_ pr: PullRequestInfo) -> Bool {
        pr.id == model.selectedPRID || model.isInListSelection(pr)
    }

    private func selectionBar(count: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Color.accentColor)
            Text("PR \(count)개 고름 · 우클릭으로 한꺼번에 리뷰")
                .font(.caption)
                .foregroundStyle(Color.accentColor)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button("선택 풀기") { model.clearListSelection() }
                .buttonStyle(.link)
                .font(.caption)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.accentColor.opacity(0.08))
    }

    /// 켜진 필터만 보여 주는 띠 — @me·Replies 와 고른 라벨이 행에서 고른 라벨과 같은 모양(강조색 바탕)의 칩으로 나온다.
    /// 칩을 누르면 그것 하나를 푼다(칩 안 ✕ — 사용자 선택 시안 A). 여럿이면 줄을 넘겨 잇는다. 숨길 사람·라벨은 늘 켜 두는
    /// 설정이라 여기 나오지 않는다(필터 창에만). 같이 고르기 띠와 같은 자리·같은 바탕이다.
    private var activeFilterBar: some View {
        HStack(spacing: 0) {
            FlowRow(spacing: 6, lineSpacing: 4) {
                if model.filter.who != .all {
                    let who = model.filter.who
                    ActiveFilterChip(icon: who.listIcon, text: who.listName,
                                     help: "누르면 ‘\(who.listName)’ 만 보기를 풀고 모든 PR 을 봅니다") {
                        model.setWho(.all)
                    }
                }
                ForEach(model.filter.onlyLabels, id: \.self) { label in
                    ActiveFilterChip(icon: "tag.fill", text: label,
                                     help: "누르면 ‘\(label)’ 라벨로 좁힌 것을 풉니다") {
                        model.togglePickedLabel(label)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.accentColor.opacity(0.08))
    }

    /// 행 우클릭 메뉴. 같이 고른 것 안에서 누르면 리뷰는 고른 것 전부에, 밖이면 그 PR 하나에 건다(`AppModel.listTargets`).
    /// 사람·라벨 숨기기는 누른 그 행의 것이다 — 이름이 메뉴에 그대로 나와 무엇을 숨기는지 헷갈리지 않는다.
    @ViewBuilder
    private func menu(for pr: PullRequestInfo) -> some View {
        let targets = model.listTargets(for: pr)
        let openCount = targets.filter(\.isOpen).count
        if targets.count > 1, openCount > 1 {
            // 여럿이면 묶음 확인 창이 한 번 묻는다(BatchReviewSheet) — 말줄임표가 "창이 하나 더 뜬다" 를 말한다.
            Button("전체 리뷰 \(openCount)개 (초안만 생성)…") { model.reviewFromList(pr, deep: true) }
            Button("diff 리뷰 \(openCount)개 (초안만 생성)…") { model.reviewFromList(pr, deep: false) }
            let active = targets.compactMap { model.job(for: $0) }.filter(\.isActive)
            if !active.isEmpty {
                Button("리뷰 취소 (\(active.count)개)") {
                    model.cancel(jobIDs: active.map(\.id))
                }
            }
            Button("선택 풀기") { model.clearListSelection() }
        } else {
            // 전체 리뷰를 앞에 둔다 — 더 꼼꼼한 쪽이다(머리 줄 버튼과 같은 순서).
            // 클론이 없어도 늘 된다 — 처음이면 PR 스냅샷을 받을지 먼저 묻는다.
            // 같이 고른 것 중 열린 것이 하나뿐이면 그 하나를 리뷰한다(reviewFromList).
            Button("전체 리뷰 (초안만 생성)") { model.reviewFromList(pr, deep: true) }
            Button("diff 리뷰 (초안만 생성)") { model.reviewFromList(pr, deep: false) }
            if let job = model.job(for: pr), job.isActive {
                Button("리뷰 취소") { model.cancel(jobID: job.id) }
            }
        }
        Divider()
        // 나중에 다시 볼 PR — Saved 탭에 모인다(2026-12-18).
        SaveMenuItem(pr: pr)
        Divider()
        // "이 사람 것은 안 봐도 되는데" 하는 생각이 드는 자리가 여기다.
        Button(model.settings.isIgnoredAuthor(pr.author)
               ? "\(model.settings.displayName(pr.author)) 다시 보기"
               : "\(model.settings.displayName(pr.author)) 의 PR 안 보기") {
            model.toggleIgnoredAuthor(pr.author)
        }
        // 라벨도 같은 자리에서 고른다. 안 볼 라벨(다른 파트·WIP·보류 등)은 팀마다 다르다.
        if !pr.labels.isEmpty {
            Menu("라벨로 숨기기") {
                ForEach(pr.labels, id: \.self) { label in
                    // 메뉴도 라벨은 태그 아이콘으로(PRLabels). 체크 표시는 메뉴가 그린다.
                    Toggle(isOn: Binding(
                        get: { model.settings.isHiddenLabel(label) },
                        set: { _ in model.toggleHiddenLabel(label) })) {
                        Label(label, systemImage: "tag")
                    }
                }
            }
        }
        Divider()
        Button {
            if let url = pr.htmlURL(host: model.settings.githubHost) { NSWorkspace.shared.open(url) }
        } label: {
            // 메뉴는 뷰를 그리지 않고 이미지만 받는다 — 로고는 에셋 이미지를 바로 넣는다.
            Label { Text(GitHubLink.title) } icon: { Image("GitHubMark") }
        }

        // 상세 제목 줄의 Copy 메뉴와 같은 글을 복사한다(PRCopy). 같이 고른 것 안이면 고른 것 전부를 한 줄에 하나씩.
        copyItems(targets: targets, anchor: pr)
    }

    @ViewBuilder
    private func copyItems(targets: [PullRequestInfo], anchor: PullRequestInfo) -> some View {
        let count = targets.count > 1 ? " (\(targets.count)개)" : ""
        Button { model.copyFromList(.title, prs: targets, anchor: anchor) } label: {
            Label("제목 복사\(count)", systemImage: "doc.on.doc")
        }
        Button { model.copyFromList(.link, prs: targets, anchor: anchor) } label: {
            Label("링크 복사\(count)", systemImage: "link")
        }
    }

    /// 목록이 비어 있는 채로 이 탭의 결과를 받는 중이면 행이 들어올 자리에 빈 행을 깐다(nil 이면 안 깐다). 값은
    /// 이어 받는 중인가 — 받은 것이 다 걸러졌는데 뒤 페이지가 남았다. 이때 "없습니다" 로 단정하면 조금 뒤 목록이
    /// 채워지며 거짓이 된다.
    ///
    /// 받은 지 얼마 안 된 탭·2분마다 다시 받을 때는 깔지 않는다(`isShowingCachedList` 가 거짓) — 이미 받은 "없습니다" 가
    /// 그때마다 빈 행으로 깜빡이면 안 된다. 레포가 하나도 없으면 받을 것이 없다.
    private var loadingSkeleton: Bool? {
        guard !model.settings.enabledRepos.isEmpty, model.visiblePRs.isEmpty else { return nil }
        if model.isRefreshing, model.isShowingCachedList { return false }
        if !model.prs.isEmpty, model.isLoadingMore { return true }
        return nil
    }

    /// 필터로 숨은 PR 이 있으면 몇 건인지, 어느 레포인지 알려 준다.
    /// 레포를 새로 추가했는데 아무것도 안 보이면 원인을 알 수 없어서 넣었다.
    @ViewBuilder
    private var hiddenByFilterNote: some View {
        // 레포 탭에서 뺀 레포의 PR 은 세지 않는다. 그건 위 레포 탭이 이미 보여 주고, 여기 섞으면
        // "필터 완화해서 보기" 를 눌러도(라벨·사람만 푼다) 숫자가 그대로 남는다. 라벨만 보기·@me·답글만 보기로 빠진 PR 도
        // 같은 이유로 세지 않는다 — 목록 위 띠와 머리 줄이 말한다.
        // 차례를 기다리는 새 행·떠나는 중인 머지된 행은 숨긴 것도 보이는 것도 아니다(AppModel.applyFetched) — 세면
        // 연출하는 1~2초 동안 숫자가 흔들린다.
        let pool = model.prs.filter {
            model.isRepoShown($0.repo) && PRFilterState.hasLabel($0.labels, model.filter.onlyLabels)
                && model.filter.who.matches($0, viewer: model.githubAccount?.login)
                && !model.heldBackArrivals.contains($0.id)
        }
        let hidden = pool.count - (model.visiblePRs.count - model.departingRows.count)
        // 목록이 비면 가운데 빈 화면이 같은 숫자를 레포별로 이미 말한다. 둘 다 띄우면
        // 한 화면에 같은 내용이 두 벌 있게 된다(실측: 상단 띠와 "레포별 숨김" 이 동일).
        if hidden > 0, model.listScope.kind == .open, !model.visiblePRs.isEmpty {
            let byRepo = Dictionary(grouping: pool.filter { pr in
                !model.visiblePRs.contains { $0.id == pr.id }
            }, by: { $0.repo.name })
            VStack(alignment: .leading, spacing: 3) {
                // 아직 받는 중이면 이 숫자는 최종이 아니다. 단정하면 스크롤하는 동안 혼자 늘어난다.
                Text("필터로 \(hidden)건\(model.isLoadingMore ? "+" : "") 숨김 — "
                     + byRepo.map { "\($0.key) \($0.value.count)건" }.sorted().joined(separator: " · ")
                     + (model.isLoadingMore ? " · 더 받는 중" : ""))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Button("필터 완화해서 보기") {
                    model.filter.hideIgnoredAuthors = false
                    model.filter.hideLabels = false
                }
                .buttonStyle(.link)
                .font(.caption2)
            }
            .padding(.horizontal, 16)
            .padding(.top, 2)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - 검색: 지금 탭 / 그 밖

    /// 검색어가 있을 때 목록 아래에 지금 탭 밖 구역을 붙이는가(AppModel+Search). 위 구역(지금 탭)의 이름과 건수는 목록
    /// 머리 줄(ListHeader — "Open 3건")이 이미 말해서 따로 머리를 달지 않는다 — 시안에는 있었지만 바로 아래에 같은 말이
    /// 두 번 나왔다. 아래까지 다 찾았는데 둘 다 비면 붙이지 않는다 — 지금의 빈 화면("검색어 지우기")이 그대로 뜬다.
    private var showsExtraSearch: Bool {
        guard model.extraSearchPlan != nil else { return false }
        if !model.searchTopPRs.isEmpty || loadingSkeleton != nil { return true }
        switch model.extraSearch.phase {
        case .searching, .failed, .rateLimited:
            return true
        case .idle, .done:
            return !model.extraSearchPRs.isEmpty
        }
    }

    /// 아래 구역 — 머리 줄, 행, 찾는 동안의 빈 행 자리, 다음 50건 받기.
    /// 행 모양은 위와 같다. 다만 같이 고르기·Approve 칩 연출은 탭 목록의 것이라 여기는 고른 표시만 둔다.
    @ViewBuilder
    private var extraSearchSection: some View {
        let search = model.extraSearch
        let rows = model.extraSearchPRs
        extraSearchHeader(search: search, count: rows.count,
                          name: PRSearchPlan.extraName(scope: model.listScope))
            .padding(.top, 8)
        ForEach(rows) { pr in
            PRRow(pr: pr) {
                listFocused = true
                model.clickExtraSearchPR(pr)
            }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(rowBackground(pr))
                .overlay(alignment: .leading) {
                    if isMarked(pr) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Color.accentColor)
                            .frame(width: 3)
                            .padding(.vertical, 4)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    listFocused = true
                    model.clickExtraSearchPR(pr)
                }
                .contextMenu { menu(for: pr) }
                .listCopyAnchor(model.listCopyNotice, for: pr.id)
                .padding(.horizontal, 6)
                .id(pr.id)
        }
        if search.phase == .searching {
            // 받아 둔 목록에서 찾은 것은 위에 바로 있고, 서버 결과가 올 자리를 빈 행으로 잡아 둔다.
            ForEach(0..<2, id: \.self) { index in
                SkeletonRow(delay: Double(index) * 0.12)
            }
        } else if search.phase == .done, search.hasNextPage {
            extraSearchMore(search)
        }
    }

    @ViewBuilder
    private func extraSearchHeader(search: ExtraSearchState, count: Int, name: String) -> some View {
        switch search.phase {
        case .searching:
            SearchSectionHeader(spinning: true, text: "\(name) 에서 찾는 중…")
        case .failed(let message):
            SearchSectionHeader(systemImage: "exclamationmark.triangle", text: "\(name) 검색 실패") {
                Button("다시 시도") { model.retryExtraSearch() }
                    .buttonStyle(.link)
            }
            .help(message)
        case .rateLimited:
            SearchSectionHeader(systemImage: "hourglass", text: "GitHub 검색 한도에 걸렸습니다") {
                Button("다시 시도") { model.retryExtraSearch() }
                    .buttonStyle(.link)
            }
        case .idle, .done:
            let older = model.listScope.kind == .recentAll
            SearchSectionHeader(systemImage: older ? "clock.arrow.circlepath" : "globe",
                                text: count > 0 ? "\(name) 에서 \(count)건 더" : "\(name) 에는 없음") {
                // All PRs 는 이름("30일 이전 PR")이 범위를 말한다.
                if !older {
                    Text("기간 제한 없음")
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    /// 단어 검색이 50건보다 많으면 사용자가 누를 때만 다음 페이지를 받는다 — 흔한 단어는 수백 건이다.
    private func extraSearchMore(_ search: ExtraSearchState) -> some View {
        HStack(spacing: 8) {
            if search.isLoadingMore {
                ProgressView()
                    .controlSize(.mini)
                Text("더 받는 중…")
            } else {
                Button("다음 \(AppModel.extraSearchBatch)건 받기") { model.loadMoreExtraSearch() }
                    .buttonStyle(.link)
            }
            if let total = search.wordsTotal {
                Text("검색 결과 \(total)건 중 \(search.wordsReceived)건 받음")
                    .foregroundStyle(.tertiary)
            }
        }
        .font(.caption)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 선택 표시를 List 기본값(전체를 파랗게 칠하고 글자를 흰색으로)에 맡기면
    /// 뱃지·+/-·활동 아이콘 색이 전부 죽는다. 옅은 배경 + 왼쪽 막대로 바꾼다.
    private func rowBackground(_ pr: PullRequestInfo) -> some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(rowFill(pr))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isMarked(pr) ? Color.accentColor.opacity(0.35) : .clear,
                            lineWidth: 1)
            }
    }

    /// 행 바탕 — 고른 행이 먼저, 그다음 나를 부른 PR, 그다음 리뷰했지만 승인 전인 PR.
    private func rowFill(_ pr: PullRequestInfo) -> Color {
        if isMarked(pr) {
            return Color.accentColor.opacity(0.13)
        }
        // 끝난 PR(머지·닫힘)은 칠하지 않는다(2026-12-21 사용자 결정) — 남색·주황은 "아직 볼 것이 있다" 는 표시라 끝난 PR 에서는
        // 뜻이 약하고, Closed 탭에서 남색 바탕이 Merged 의 보라와 헷갈렸다. 나를 부른 것은 활동 줄의 @me, 리뷰는 칩이 그대로 말한다.
        guard pr.isOpen else { return .clear }
        // 나를 부른 PR 은 행 전체를 옅은 남색으로 칠한다 — 활동 줄 끝의 작은 @me 하나로는 목록을 훑을 때 놓쳤다
        // (2026-12-08 사용자 결정, 시안 F). 범위는 활동 줄 @me·"@me" 보기와 같고(MyMentions.anywhere), 확인해도 남는다 —
        // @me 처럼 "누가 나를 불렀나" 의 기록이다. 승인 전 PR 이기도 하면 바탕은 남색, 왼쪽 주황 막대가 그 표시를 맡는다.
        if MyMentions.anywhere(in: pr, viewer: model.githubAccount?.login) {
            return MentionStyle.row
        }
        // 리뷰했지만 승인 전인 PR 은 옅게 칠해 눈에 띄게 둔다.
        if Self.awaitsMyApproval(pr) {
            return Color.orange.opacity(0.07)
        }
        return .clear
    }

    /// 주황 바탕·왼쪽 막대 — 내가 리뷰는 했지만 아직 Approve 하지 않은 남의 열린 PR. 끝난 PR 은 칠하지 않고(rowFill),
    /// 내 PR 도 뺀다(2026-12-21 사용자 결정) — 내 PR 에 코멘트를 달면 GitHub 이 그것도 내 리뷰(COMMENTED)로 쳐서 칠해졌는데,
    /// 내 PR 은 내가 Approve 할 수 없어 "승인 전" 이 뜻이 없다.
    private static func awaitsMyApproval(_ pr: PullRequestInfo) -> Bool {
        pr.isOpen && !pr.viewerDidAuthor && pr.viewerReviewedWithoutApproval
    }

    /// 목록을 무엇으로 채울지 고르는 탭.
    ///
    /// 기간이 있는 탭은 몸통과 화살표가 나뉜다 — 몸통을 누르면 그 탭으로만 옮겨 가고(기간은
    /// 그 탭이 기억하던 값), 화살표를 눌러야 기간 목록이 열린다. 탭을 옮기려다 기간 메뉴가
    /// 열리는 일이 없게 하려고 이렇게 나눴다.
    private var scopeTabs: some View {
        let style = Self.tabRowStyle(width: tabRowWidth)
        // 가장 좁은 단계(10pt)에서는 탭 사이도 좁힌다 — 그래야 320pt 목록에 넷이 잘리지 않고 들어간다.
        return HStack(spacing: style.labelSize <= 10 ? 2 : 4) {
            // Open · Closed · Saved · My(2026-12-18 사용자 결정, 이름은 12-21). Approved·All PRs 탭은 뺐다 — PRListScopeKind.tabKinds 주석.
            ForEach(PRListScopeKind.tabKinds) { kind in
                ScopeTab(kind: kind, labelSize: style.labelSize)
            }
            // PR 을 받는 탭이 아니라 뒤에 둔다.
            SavedTab(labelSize: style.labelSize)
            MyTab(labelSize: style.labelSize)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { tabRowWidth = $0 }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    /// 탭 줄 폭에 따라 "@me" 를 접을지와 탭 글자 크기를 정한다 — 그 모양이 들어가는 가장 큰 글자를 고른다.
    /// 넷이 모두 줄 때는 같이 줄인다. 한 탭에만 맡기면(minimumScaleFactor) "Approved 24h" 하나만 작아져 들쭉날쭉했다.
    /// 경계는 데모 사본 실측(탭 이름 "@me"): 12pt 에서 넷이 371pt(고른 탭이 굵으면 +2), 11pt 면 355pt, "@ N" 11pt 면 339pt.
    /// 가장 좁은 목록(320pt)은 10pt 까지 내린다 — 11pt 로는 PR 탭이 "Approved…" 처럼 잘렸다.
    static func tabRowStyle(width: CGFloat) -> (compactMentions: Bool, labelSize: CGFloat) {
        switch width {
        case 374...: return (false, 12)
        case 357..<374: return (false, 11)
        case 341..<357: return (true, 11)
        default: return (true, 10)
        }
    }

    private var searchField: some View {
        @Bindable var model = model
        // 접기 버튼은 여기 있었는데 툴바로 옮겼다. 패널 안에 두면 펼쳤을 때와 접었을 때
        // 버튼이 서로 다른 자리에 나타나서(패널 안 ↔ 툴바), 같은 버튼을 매번 다시 찾게 된다.
        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("번호·제목·작성자·브랜치", text: $model.filter.search)
                .textFieldStyle(.plain)
                .font(model.fonts.ui(delta: -1))
                .focused($searchFocused)
                // 걸러 놓고 ↓ 로 바로 목록에 내려가 고른다.
                .onKeyPress(.downArrow) {
                    listFocused = true
                    return .handled
                }
                .help("⌘F")
            if !model.filter.search.isEmpty {
                Button {
                    model.filter.search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
            FilterButton()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    @ViewBuilder
    private var emptyState: some View {
        // 꺼 둔 레포만 남아 있어도 받을 것이 없다 — 체크를 끄면 목록에서 지우지 않고 멈추기만 한다.
        if model.settings.enabledRepos.isEmpty {
            ContentUnavailableView {
                Label("리뷰할 레포가 없습니다", systemImage: "shippingbox")
            } description: {
                Text("위쪽 레포 줄 끝의 ⚙︎ 에서 레포를 찾아 켜면 열린 PR 을 가져옵니다.")
            } actions: {
                SettingsLink { Text("레포 추가…") }
            }
        } else if model.prs.isEmpty {
            // 받는 중이면 여기 오지 않는다 — 목록 자리에 빈 행이 깔린다(loadingSkeleton).
            if model.consecutiveRefreshFailures > 0 {
                refreshFailedState
            } else {
                nothingFetchedState
            }
        } else {
            let diagnosis = model.emptyDiagnosis
            if diagnosis.allOffCount == 0 {
                // 필터를 다 풀어도 안 나온다. "필터를 풀어 보세요" 는 거짓말이 된다.
                scopeEmptyState
            } else if diagnosis.searchIsOnlyBlocker {
                searchOnlyState(diagnosis)
            } else {
                filteredOutState(diagnosis)
            }
        }
    }

    /// 목록이 빈 네 경우가 **공통으로** 쓰는 제목.
    ///
    /// 탭·필터·검색어를 "조건" 한 단어로 덮는다. 왜 비었는지는 아래 설명 줄이 말한다.
    /// 예전에는 경우마다 제목이 달라서, 같은 빈 화면인데 매번 다른 문장을 읽어야 했다.
    /// 특히 "필터에 걸려 12건이 숨어 있습니다" 는 **필터를 문제로** 읽히게 했는데,
    /// 기본 설정에서 목록이 비는 가장 흔한 이유는 내 몫을 다 끝냈기 때문이다.
    static let emptyTitle = "조건에 맞는 PR 이 없습니다"

    /// ① 받은 PR 이 있는데 전부 필터에 걸린 경우 — 어느 필터가 몇 건을 숨기는지 그대로 보여 준다.
    private func filteredOutState(_ diagnosis: EmptyListDiagnosis) -> some View {
        ContentUnavailableView {
            Label(Self.emptyTitle, systemImage: "line.3.horizontal.decrease.circle")
        } description: {
            // 끄면 아무것도 안 나오는 필터는 아예 빼고, 실제로 뭔가 나오는 것만 남긴다.
            // 예전에는 "끄면 0건" 줄이 버튼도 없이 자리만 차지했다 — 읽어도 할 일이 없는 줄이다.
            // (그 줄들이 왜 0 인지는 아래 "겹쳐 걸린 PR" 안내가 말한다.)
            let actionable = diagnosis.gains.filter { $0.gain > 0 }
            VStack(spacing: 10) {
                Text("필터로 \(diagnosis.hiddenCount)건이 숨어 있습니다")
                VStack(spacing: 4) {
                    ForEach(actionable, id: \.kind) { entry in
                        HStack(spacing: 8) {
                            Text(filterTitle(entry.kind))
                                .font(.callout)
                            Spacer(minLength: 12)
                            Text("끄면 +\(entry.gain)건")
                                .font(.caption.monospacedDigit())
                            Button("끄기") { model.turnOff(entry.kind) }
                                .controlSize(.small)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.quinary.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                .frame(maxWidth: 420)

                if diagnosis.hasOverlap, !actionable.isEmpty {
                    Text("겹쳐 걸린 PR 이 있어 각 줄의 합과 아래 건수가 다릅니다.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                } else if actionable.isEmpty {
                    // 필터마다 하나만 꺼서는 아무것도 안 나온다 — 전부 두 개 이상에 걸려 있다.
                    // 줄이 하나도 없는데 "각 줄의 합" 을 말하면 무슨 줄인지 알 수 없다.
                    Text("한 개만 꺼서는 나오지 않습니다 — 모든 PR 이 필터 두 개 이상에 걸려 있습니다.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                if !diagnosis.byRepo.isEmpty {
                    Text("레포별 숨김: " + diagnosis.byRepo
                            .map { "\($0.name) \($0.count)건" }.joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        } actions: {
            HStack(spacing: 8) {
                Button("필터 모두 끄기") { model.turnOffAllFilters() }
                    .buttonStyle(.borderedProminent)
                Text("\(diagnosis.allOffCount)건 보기")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// 빈 화면 줄의 필터 이름. 라벨만 보기는 무슨 라벨인지, @me·답글만 보기는 어느 쪽인지까지 적는다.
    private func filterTitle(_ kind: PRFilterKind) -> String {
        if kind == .onlyLabel, !model.filter.onlyLabels.isEmpty {
            return model.filter.onlyLabels.map { "‘\($0)’" }.joined(separator: ", ") + " 라벨만 보기"
        }
        if kind == .who, model.filter.who != .all { return "‘\(model.filter.who.listName)’ 만 보기" }
        return kind.label
    }

    /// ② 검색어만 원인인 경우.
    private func searchOnlyState(_ diagnosis: EmptyListDiagnosis) -> some View {
        let activeFilters = model.filterState.active(in: model.listScope).filter { $0 != .search }.count
        return ContentUnavailableView {
            Label(Self.emptyTitle, systemImage: "magnifyingglass")
        } description: {
            VStack(spacing: 6) {
                Text("\"\(model.filter.search)\" 에 맞는 PR 이 없습니다 — 지우면 \(diagnosis.searchGain)건을 볼 수 있습니다.")
                if activeFilters > 0 {
                    Text("필터도 \(activeFilters)개 켜져 있습니다 — 모두 지우면 \(diagnosis.allOffCount)건")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } actions: {
            HStack(spacing: 8) {
                Button("검색어 지우기") { model.filter.search = "" }
                    .buttonStyle(.borderedProminent)
                if activeFilters > 0 {
                    Button("필터도 모두 끄기") { model.turnOffAllFilters() }
                }
            }
        }
    }

    /// ③④ 필터를 풀어도 안 나오는 경우 — 탭을 바꾸도록 안내한다.
    private var scopeEmptyState: some View {
        ContentUnavailableView {
            Label(Self.emptyTitle, systemImage: "checkmark.circle")
        } description: {
            Text(model.listScope.emptyDescription(receivedAny: true, part: model.reviewPart))
        } actions: {
            if let next = widerScope {
                Button("\(next.label) 보기") { model.switchListTab(to: .scope(next)) }
            }
        }
    }

    /// ③ 아무것도 받지 못한 경우(열린 PR 자체가 없음).
    private var nothingFetchedState: some View {
        ContentUnavailableView {
            Label(Self.emptyTitle, systemImage: "checkmark.circle")
        } description: {
            Text(model.listScope.emptyDescription(receivedAny: false))
        } actions: {
            if let next = widerScope {
                Button("\(next.label) 보기") { model.switchListTab(to: .scope(next)) }
            }
        }
    }

    /// ⑤ 갱신 실패로 비어 있는 경우 — 필터 탓으로 오해하지 않게 원인을 적는다.
    private var refreshFailedState: some View {
        ContentUnavailableView {
            Label("PR 목록을 아직 받지 못했습니다", systemImage: "exclamationmark.triangle")
        } description: {
            // 원문 대신 원인과 할 일을 적는다(`RefreshFailure`). 원문은 "로그 열기" 와 툴바 상태 팝오버에 있다.
            let failure = model.refreshFailure ?? .other
            VStack(spacing: 4) {
                Text("\(failure.headline) \(failure.advice)")
                    .fixedSize(horizontal: false, vertical: true)
                if let since = model.refreshFailingSince {
                    Text("\(RefreshFailure.sinceText(since))부터 받지 못하고 있습니다.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } actions: {
            HStack(spacing: 8) {
                Button("지금 새로고침") { Task { await model.refreshByUser() } }
                    .buttonStyle(.borderedProminent)
                Button("로그 열기") { model.openLogFile() }
            }
        }
    }

    /// 더 넓게 볼 수 있는 다음 탭. 기간을 한 칸 늘리고, 더 늘릴 수 없으면 종류를 넓힌다.
    private var widerScope: PRListScope? {
        let scope = model.listScope
        switch scope.kind {
        case .open:
            return .recentAll(model.window(for: .recentAll))
        case .myApprovals:
            // 가장 긴 기간이면 버튼을 내지 않는다(시안 결정). 설명도 "늘려 보세요" 를 말하지 않는다.
            guard let longer = scope.window?.longer else { return nil }
            return .myApprovals(longer)
        case .recentAll:
            guard let longer = scope.window?.longer else { return nil }
            return .recentAll(longer)
        }
    }

}

extension VerticalAlignment {
    /// 목록 행의 상태 칩 줄 + 제목 덩어리 가운데 — 왼쪽 아바타를 여기에 맞춘다(PRRow).
    /// 덩어리가 따로 정하지 않은 자리(다른 행 조각)는 위쪽을 쓴다.
    private enum PRTitleLine: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.top] }
    }

    static let prTitleLine = VerticalAlignment(PRTitleLine.self)
}

struct PRRow: View {
    @Environment(AppModel.self) private var model
    /// 목록이 좁아지면 덜 중요한 조각을 뺀다.
    @Environment(\.prRowDensity) private var density
    let pr: PullRequestInfo
    /// 행을 누른 것과 같은 고르기. 행 안의 답글 칩이 PR 을 열 때 쓴다 — 칩이 누르기를 가져가 행의 누르기가 불리지 않는다.
    var select: () -> Void = {}
    /// 마우스가 올라와 있나. 행 본문도 첫 줄 오른쪽 자리(RowTrailingSlot)도 읽지 않고, 그 안의 투명도 감싸개(HoverReveal)만
    /// 읽는다 — RowTrailingSlot 주석 참고.
    @State private var hover = RowHover()

    var body: some View {
        // 리뷰가 돌아도 왼쪽 칩은 원래 상태(Not reviewed·지난 판정)를 그대로 둔다 — 진행은 리뷰를 건 자리, 오른쪽 알약이
        // 보인다(RowQueuePill, 2026-11-30 사용자 결정). 예전에는 칩이 Reviewing 으로 바뀌었다.
        let badge = model.badge(for: pr, showsReviewing: false)
        let job = model.job(for: pr)
        let activeJob = job.flatMap { $0.isActive ? $0 : nil }
        // 눌렀지만 diff 를 받느라 아직 큐에 못 들어간 리뷰. 그동안도 알약을 먼저 띄우고 취소도 받는다 — 낙관적 표시
        // (AppModel.pendingRowReviews). 들어가면 진짜 잡이 이어받는다.
        let pending = activeJob == nil ? model.pendingRowReviews[pr.id] : nil
        // 마우스를 올리면 띄울 행 버튼 — 도는 중·대기 중이면 취소(알약에 올릴 때), 리뷰 전이면 리뷰(행에 올릴 때).
        // 좁아서 시각을 뺀 행에도 띄운다. 잡 id 는 PR id 라 큐에 들어가기 전의 요청도 같은 id 로 취소한다.
        let rowAction: RowAction? = activeJob.map { .cancel(jobID: $0.id, isQueued: $0.state == .queued, deep: $0.deep) }
            ?? pending.map { .cancel(jobID: pr.id, isQueued: true, deep: $0.deep) }
            // 내 PR 도 AI 리뷰는 돌릴 수 있다 — My PR 칩이 Not reviewed 를 대신할 뿐이라 리뷰 버튼은 그대로 띄운다.
            ?? ((badge.badge == .notReviewed || badge.badge == .myPR) && pr.isOpen ? .review : nil)
            // 어느 행이든 올리면 Save 가 뜬다 — 저장을 우클릭으로만 할 수 있으면 있는 줄 모른다(2026-12-18 사용자 결정, 시안 C).
            ?? .save
        let tags = statusTags(badge: badge)
        // 작성자 아바타를 행의 첫 요소로 둔다 — 이름을 읽지 않아도 색과 머리글자로 잡히게.
        // 높이는 **상태 칩 줄 + 제목을 합친 덩어리의 가운데**에 맞춘다(사용자 결정, 2026-10-20).
        // 제목 첫 줄에만 맞췄을 때는 아바타가 제목 쪽에 붙어 칩 줄이 따로 떠 보였다.
        // 행 세로 중앙은 안 된다 — 활동 목록을 펼치면 행이 길어져서 아바타가 제목에서 떨어져 허공에 뜬다.
        // (셋째 줄 이름 앞으로 옮기고 "by" 를 빼 봤는데 별로라 되돌렸다. 칩 줄을 아바타 열까지 왼쪽으로
        // 넓히는 안도 시안만 보고 접었다 — 사용자 결정)
        HStack(alignment: .prTitleLine, spacing: 8) {
            Avatar(login: pr.author, name: model.settings.displayName(pr.author), size: 22)
                .alignmentGuide(.prTitleLine) { $0[VerticalAlignment.center] }
                .help("작성자 \(pr.author)")
            VStack(alignment: .leading, spacing: 5) {
            // 첫 줄은 상태 칩 · 번호 · 시각만, 제목은 그 아래 혼자 한 줄(넘치면 두 줄)이다(사용자 결정).
            // 예전에는 한 줄에 칩·번호·제목·시각을 다 넣어서, 좁은 목록에서 제목이 폭의 1/3 도 못 받고
            // `[PROJ-1234][...` 처럼 꼬리표만 보이다 잘렸다.
            // 칩 줄과 제목을 한 덩어리로 묶어, 그 가운데를 아바타 정렬 기준(prTitleLine)으로 내보낸다.
            VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                // PR 스냅샷을 처음 받는 동안("Cloning · 45%")도 칩은 그대로 둔다 — 진행은 오른쪽 알약 한 곳에만 보인다
                // (2026-11-30 사용자 결정). 예전에는 이 칩 자리가 "Cloning 45%" 로 바뀌어 알약과 두 곳에 진행이 떴다.
                let isFlightSource = model.isFlightSource(pr)
                // 승인 뒤 아직 안 본 소식(AppModel+SinceApproval). 열면 사라진다.
                if model.listScope.kind == .myApprovals, model.hasApprovalNews(pr) {
                    Circle()
                        .fill(Color.blue)
                        .frame(width: 7, height: 7)
                        .help("승인 뒤 아직 안 본 소식이 있습니다 — 열면 사라집니다")
                }
                // 끝난 PR 에는 리뷰 칩을 그리지 않는다(2026-12-21 사용자 결정) — You commented·Non-blocker 같은 칩은 할 일이나
                // 내 상태를 알리는데, 머지·닫힌 PR 에는 할 일이 없다. 내 PR 만 열린 행과 같은 My PR 칩을 번호 앞에 둔다
                // (2026-12-22 사용자 결정 — 그 전에는 셋째 줄 작성자 자리의 "by me" 알약이었다).
                if !pr.isOpen, pr.viewerDidAuthor {
                    BadgeChip(result: BadgeResult(badge: .myPR))
                } else if badge.showsChip, pr.isOpen {
                    BadgeChip(result: badge)
                        // Approve 칩은 이 배지 자리에서 뜬다(ApprovalFlight). 날 차례인 행만 적는다.
                        .anchorPreference(key: ApprovalFlightAnchorsKey.self, value: .bounds) { anchor in
                            isFlightSource ? ApprovalFlightAnchors(sources: [pr.id: anchor]) : ApprovalFlightAnchors()
                        }
                }
                // 자릿수 구분자가 붙지 않게 verbatim(PRDetailView 주석 참고). 접히지 않게 둔다 — 좁은 목록에서 마우스를
                // 올린 행의 버튼에 밀려 `#298` / `3` 두 줄로 접히며 행 높이가 늘었다(사용자 지적, 2026-11-03).
                Text(verbatim: "#\(pr.number)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                // 저장한 PR — 어느 탭에서 보든 번호 옆에 작게 표시한다(Saved 탭).
                if model.isSaved(pr) {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.accentColor)
                        .help("저장함 — Saved 탭")
                }
                // 시각 자리 — 리뷰가 걸려 있으면 시각 대신 진행 알약을 늘 보인다. 리뷰 전이면 행에 마우스를 올릴 때 리뷰 버튼을,
                // 도는 중·대기 중이면 알약에 올릴 때 취소 버튼을 그 자리에 겹쳐 띄운다(RowTrailingSlot).
                // 마지막 활동 시각은 따로 찍지 않는다 — 아래 Recent activity 첫 줄이 곧 그 시각이다.
                RowTrailingSlot(pr: pr, action: rowAction, hover: hover, time: createdTime,
                                status: pending.map(pendingStatus) ?? queueStatus(job))
                // 처리를 마쳐 곧 빠지는 PR. 사라질 때까지 줄어드는 고리를 보여 준다.
                if let deadline = model.leavingDeadline(for: pr) {
                    RemovalCountdown(deadline: deadline, total: AppModel.removalGrace)
                }
            }
            // 두 줄에서 자른다 — 세 줄째부터는 행이 너무 길어지고, 앞 두 줄이면 무슨 PR 인지는 알 수 있다.
            // 글자는 UI 기본보다 한 단계 작게 — 제목이 혼자 한 줄을 차지하면서 기본 크기로는 행에서 너무 컸다(사용자).
            // 설정의 UI 글자 크기를 따라가도록 고정값이 아니라 차이로 준다.
            Text(pr.title)
                .font(model.fonts.ui(delta: -1))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .help(pr.title)
            }
            .alignmentGuide(.prTitleLine) { $0[VerticalAlignment.center] }
            // 셋째 줄: 누가·얼마나·승인, 그리고 PR 이 어떻게 됐나(상태 태그) │ 사람이 붙인 분류(라벨).
            // 다 들어가면 한 줄, 안 들어가면 "상태 태그 │ 라벨" 을 아랫줄 한 줄로, 그래도 안 들어가면 상태 태그와
            // 라벨을 한 줄씩(라벨이 길면 두 줄까지) 내린다 — 잘리지 않게, 세 줄까지는 괜찮다(사용자 결정).
            // 예전에는 한 줄에 몰아넣어 좁은 목록에서 `Co…`·`Re…` 처럼 잘렸고, 라벨은 폭에 따라 아예 뺐다.
            // 어느 배치로 놓을지는 PRRowFactsLayout 이 폭만 보고 고른다(그 주석 참고 — ViewThatFits 를 쓰지 않는 이유).
            PRRowFactsLayout {
                HStack(spacing: PRRowFactsLayout.gap) { whoAndSize }
                    .layoutValue(key: PRRowFactRoleKey.self, value: .who)
                repoChip
                    .layoutValue(key: PRRowFactRoleKey.self, value: .chip)
                ForEach(tags, id: \.text) { tag in
                    Tag(text: tag.text, color: tag.color)
                        .layoutValue(key: PRRowFactRoleKey.self, value: .tag)
                }
                if !tags.isEmpty, !pr.labels.isEmpty {
                    // 감싸기 배치에서는 레이아웃이 0×0 을 줘서 숨긴다. LabelSeparator 는 1×10 고정이라 틀로 감싸 잘라 낸다 —
                    // 최소값(0)을 같이 줘야 틀이 받은 0×0 으로 줄어든다(최대값만 주면 안쪽 1×10 을 따라가 그대로 그려졌다).
                    LabelSeparator()
                        .frame(minWidth: 0, maxWidth: 1, minHeight: 0, maxHeight: 10)
                        .clipped()
                        .layoutValue(key: PRRowFactRoleKey.self, value: .separator)
                }
                if !pr.labels.isEmpty {
                    // 한 줄 배치에서는 레이아웃이 폭을 정하지 않고 물어 한 줄 그대로, 감싸기 배치에서는 행 폭을 줘서 감싼다.
                    // 라벨을 누르면 그 라벨이 붙은 PR 만 보인다(PRLabelLinks).
                    PRLabelLinks(labels: pr.labels, limit: Self.labelLimit)
                        .layoutValue(key: PRRowFactRoleKey.self, value: .labels)
                }
            }
            // 끝난 PR 은 누가 했든 최근 활동 대신 **내가 한 일**만 한 줄로 보인다(2026-12-22 사용자 결정). 한 일이 없으면 줄이 없다.
            if pr.isOpen {
                RecentActivityList(pr: pr, select: select)
            } else if let mine = MyActivitySummary(pr: pr, viewer: model.githubAccount?.login) {
                MyActivityLine(summary: mine)
            }
            }
        }
        .padding(.vertical, 3)
        .onHover { hover.isOn = $0 }
    }

    /// 마우스를 올리면 첫 줄 시각 자리에 띄우는 행 버튼. 리뷰가 돌기 시작하면 리뷰 버튼이 취소 버튼으로 바로 바뀐다.
    fileprivate enum RowAction: Equatable {
        case cancel(jobID: String, isQueued: Bool, deep: Bool)
        /// 리뷰 단추 둘 + Save.
        case review
        /// 리뷰할 것이 없는 행(리뷰했거나 끝난 PR) — Save 만.
        case save
    }

    /// 시각 자리에 그릴 리뷰 진행. 끝난 잡은 잠깐만 "Done" 으로 남긴다 — 그 뒤엔 nil 이라 시각으로 돌아간다.
    /// 실패·취소는 따로 그리지 않는다(실패는 알림·상세 화면이, 취소는 사용자가 방금 한 일이라 정보 알림이 말한다).
    private func queueStatus(_ job: ReviewJob?) -> RowQueueStatus? {
        guard let job else { return nil }
        switch job.state {
        case .running:
            // 그 레포의 PR 스냅샷을 처음 받는 동안은 흐른 시간 대신 클론 진행 — 왜 오래 걸리는지 보이게.
            if let fraction = job.cloneFraction {
                return .cloning(fraction: fraction)
            }
            // 누르자마자 미리 "Reviewing" 으로 세던 잡이면 그 시계를 잇는다 — 시작 때로 다시 세면 시계가 뒤로 돈다.
            return .running(since: job.rowClockStart ?? job.startedAt ?? job.phaseAt)
        case .queued:
            return model.queueSpot(for: job.id).map { .queued(position: $0.position, total: $0.total) }
        case .done:
            let until = job.phaseAt.addingTimeInterval(RowQueueStatus.doneLinger)
            return Date() < until ? .finished(until: until) : nil
        case .failed, .cancelled:
            return nil
        }
    }

    /// 큐에 들어가기 전 요청의 알약 — 들어가면 될 모습을 미리 그린다. 돌 차례 1번이면 "Reviewing"(누른 때부터), 앞에 걸린
    /// 리뷰가 있으면 "Queued · N of M"(`queueSpot` 이 누른 순서대로 끼워 센다).
    private func pendingStatus(_ pending: PendingRowReview) -> RowQueueStatus? {
        guard let spot = model.queueSpot(for: pr.id) else { return nil }
        return spot.position == 1 ? .running(since: pending.pressedAt) : .queued(position: spot.position, total: spot.total)
    }

    /// 첫 줄 오른쪽 시각. 좁은 목록(PRRowDensity.tight)에서는 뺀다.
    /// "최근 승인" 탭은 승인 시각으로 거른다. 그 탭에서 PR 올린 시각을 보여 주면 거르는 기준과 보이는 값이 달라
    /// "24h 탭인데 1d ago" 로 읽힌다(실측).
    ///
    /// 끝난 PR(머지·닫힘)은 올린 시각 대신 상태와 끝난 시각("Merged · 1h ago")을 둔다 — 상태가 줄마다 같은 자리에 있게
    /// (2026-12-21 사용자 결정, 시안 B). 예전에는 셋째 줄 칩이라 폭에 따라 승인 수 뒤에 붙거나 아랫줄로 내려가 자리가
    /// 줄마다 달랐다. 끝난 PR 은 올린 때보다 끝난 때가 쓸모 있다. 좁은 목록에서도 상태는 시각 없이 남긴다.
    private var createdTime: RowTrailingSlot.Time? {
        if let ending = RowTrailingSlot.Ending(pr) {
            return RowTrailingSlot.Time(date: pr.mergedAt ?? pr.closedAt ?? pr.updatedAt, prefix: ending.label,
                                        ending: ending, showsDate: density.showsCreatedAt)
        }
        guard density.showsCreatedAt else { return nil }
        let approvedAt = model.listScope.requiresMyApproval ? model.viewerApprovedAt(pr) : nil
        return RowTrailingSlot.Time(date: approvedAt ?? pr.createdAt, prefix: approvedAt == nil ? "Created" : "내가 Approve")
    }

    /// 라벨은 몇 개까지 보이는가(PRLabels — 라벨이 나오는 곳은 다 이 모양). 넘치면 "외 N". 넘치면 아랫줄로 흐르므로 폭이
    /// 아니라 개수로만 막는다.
    private static let labelLimit = 4

    /// 셋째 줄 앞부분 — 작성자·증감·승인 수. 늘 한 줄이고 줄어들지 않는다.
    @ViewBuilder
    private var whoAndSize: some View {
        // 작성자가 이 줄의 첫 자리다. 예전에는 레포 이름이 앞에 있었는데,
        // 레포명과 로그인이 둘 다 회색 소문자 식별자라 어느 쪽이 사람인지
        // 읽어야 알 수 있었다. 레포는 칩으로 바꿔 줄 오른쪽 끝으로 보냈다.
        //
        // 칩이 들어갈 자리가 없는 폭에서는 점만 남긴다.
        if model.settings.enabledRepos.count > 1, !density.showsRepoChip {
            RepoDot(name: pr.repo.name)
        }
        authorLabel
            // 이름과 증감은 넉넉히 짧다. 줄바꿈되면 행 높이가 흔들리고 읽기도 어렵다
            // (좁을 때 다섯 글자 이름이 두 줄로 접혔다).
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        HStack(spacing: 3) {
            Text("+\(pr.additions)")
                .foregroundStyle(.green)
            Text("−\(pr.deletions)")
                .foregroundStyle(.red)
        }
        .font(.caption2.monospacedDigit())
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        ApprovalPill(count: pr.approvalCount, threshold: model.settings.approvalThreshold(for: pr),
                     changesRequested: pr.reviewDecision == "CHANGES_REQUESTED")
        let replies = model.replyCounts(for: pr)
        if replies.total > 0 {
            ReplyChip(count: replies.total, unread: replies.unread) { model.openReplies(of: pr, select: select) }
        }
    }

    /// 셋째 줄 맨 앞 작성자. 내 PR 인지는 첫 줄 My PR 칩이 말하므로 여기는 늘 이름이다.
    private var authorLabel: some View {
        HStack(spacing: 3) {
            Text("by")
                .font(.caption2)
                .foregroundStyle(.tertiary)
            Text(model.settings.displayName(pr.author))
                .font(model.fonts.ui(delta: -2, weight: .medium))
        }
        .help(pr.author)
    }

    private struct StatusTag {
        let text: String
        let color: Color
    }

    /// **PR 이 어떻게 됐나** — 배지(내 리뷰 상태)와 축이 다르다.
    /// 예전에는 이 자리가 "내가 승인"·"변경 요청함" 처럼 내 리뷰 상태를 말해서,
    /// 배지의 "게시됨" 과 같은 사실을 두 번 적고 있었다.
    ///
    /// Merged·Closed 는 여기 두지 않는다 — 첫 줄 오른쪽 시각 자리가 끝난 시각과 함께 말한다(createdTime, 시안 B).
    ///
    /// CI 실패 아이콘(✕)은 뺐다(사용자 결정) — 실패·취소는 상세의 개요 카드 CI 칸이 이름과 함께 말한다.
    ///
    /// "내 PR" 은 칩이 My PR 이면 빼고, 칩이 리뷰 결과(LGTM 등)를 말할 때만 남긴다 — 같은 말을 두 번 하지 않게.
    /// 끝난 내 PR 은 칩이 늘 My PR 이라 붙이지 않는다.
    private func statusTags(badge: BadgeResult) -> [StatusTag] {
        var tags: [StatusTag] = []
        // 충돌은 열린 PR 에만 뜻이 있다 — 닫힌 PR 에도 GitHub 이 마지막 값(CONFLICTING)을 남겨, Closed 탭에서 빨간 칩이 상태처럼 보였다.
        if pr.isOpen, pr.mergeable == .conflicting {
            tags.append(StatusTag(text: "Conflict", color: .red))
        }
        if pr.isDraft {
            tags.append(StatusTag(text: "Draft", color: .secondary))
        }
        if pr.viewerDidAuthor {
            if pr.isOpen, badge.badge != .myPR {
                tags.append(StatusTag(text: "내 PR", color: .secondary))
            }
        } else if pr.viewerHasReviewRequest, pr.viewerRequestedAsCodeOwner != true, !pr.viewerHasSubmittedReview {
            // 남이 나에게 요청한 것 — 내가 한 일이 아니므로 배지가 아니라 여기다.
            // CODEOWNERS 가 자동으로 건 요청은 뺀다 — 팀 전원이 코드 소유자면 모든 행에 붙어 구분이 안 됐다.
            // "Review requested" 는 좁은 폭에서 잘린다. 줄 맥락이 PR 리뷰라 짧아도 통한다.
            tags.append(StatusTag(text: "Requested", color: .accentColor))
        }
        return tags
    }

    /// 레포 이름 칩. 칩으로 두면 이름처럼 보이지 않는다. 제목 줄에 올리지 않은 이유는
    /// 제목이 이미 한 줄로 잘리는데 폭을 더 빼앗기 때문이다.
    @ViewBuilder
    private var repoChip: some View {
        if model.settings.enabledRepos.count > 1, density.showsRepoChip {
            Tag(text: pr.repo.name, color: .secondary, dot: RepoDot.color(for: pr.repo.name))
                // 자리가 부족하면 접히지 말고 뒤를 자른다. 잘린 이름은 툴팁으로 본다.
                .fixedSize(horizontal: false, vertical: true)
                .help(pr.repo.name)
        }
    }
}

/// 행 위에 마우스가 있나. PRRow 가 쥐고 HoverReveal 만 읽는다(RowTrailingSlot 주석).
@MainActor
@Observable
final class RowHover {
    var isOn = false
}

/// 목록 행 첫 줄 오른쪽 — 평소엔 만든(승인한) 시각(리뷰가 걸려 있으면 진행 알약), 마우스를 올리면 그 자리에 행 버튼
/// (리뷰 전이면 행에 올릴 때 리뷰 · 도는 중·기다리는 중이면 알약에 올릴 때 취소).
///
/// 버튼은 행을 그릴 때 미리 만들어 시각 위에 겹쳐(overlay) 두고, 마우스가 올라오면 시각과 버튼의 **투명도만** 맞바꾼다. 마우스
/// 상태는 이 뷰도 읽지 않는다 — 투명도를 바꾸는 감싸개(HoverReveal)만 읽는다. 버튼은 상태 칩보다 낮아(RowReviewButtonStyle) 줄
/// 밖으로 나가지 않는다.
///
/// 스크롤하면 커서 아래로 행이 지나가며 마우스가 계속 드나든다. 그때 행 안에서 배치를 가진 뷰의 본문이 다시 돌면 — 버튼을 넣고
/// 빼든, 투명도 값만 바꾸든 — SwiftUI 가 목록 전체를 다시 잰다. 목록은 지연 스택이 아니라(PRListView 주석) 행이 많을수록 비싸서
/// 버튼이 뜨는 행을 지날 때마다 스크롤이 끊겼다. 2026-11-09 실측(들어갈 때·나올 때 각각):
/// - 행 본문이 호버를 읽고 시각 자리를 버튼으로 바꿔 끼움: 80~470ms
/// - 이 뷰가 호버를 읽고 버튼을 겹쳐 넣음(0.6.6-beta.16): All PRs 88행 84~88ms, To review 7행 12~17ms
/// - 감싸개만 읽고 투명도만 바꿈(지금): 같은 목록 16~20ms, 2.5~3.5ms. 남은 것은 다시 재기가 아니라 창을 다시 그리는 값이다 —
///   행이 다 그려져 있어서 목록 밖에서 점 하나만 바뀌어도 같다.
///
/// 안 보이는 버튼에 키보드 초점이 가지 않게 하는 것은 버튼 쪽 `.focusable(false)` 다(RowReviewButtons). 여기서 `.disabled` 로 막으면
/// 마우스가 드나들 때마다 버튼까지 다시 그린다.
private struct RowTrailingSlot: View {
    struct Time {
        let date: Date
        let prefix: String
        /// 끝난 PR 이면 그 상태 — 상태 색으로 칠하고 앞에 아이콘을 둔다(PRRow.createdTime).
        var ending: Ending?
        /// false 면 시각 없이 상태만("Merged") — 좁은 목록이라 시각을 빼는 자리.
        var showsDate = true
    }

    /// 끝난 PR 의 상태. 예전 셋째 줄 칩(Merged 보라 · Closed 빨강)과 같은 색이다.
    enum Ending {
        case merged
        case closed

        init?(_ pr: PullRequestInfo) {
            if pr.isMerged {
                self = .merged
            } else if !pr.isOpen {
                self = .closed
            } else {
                return nil
            }
        }

        var label: String { self == .merged ? "Merged ·" : "Closed ·" }
        var name: String { self == .merged ? "Merged" : "Closed" }
        var symbol: String { self == .merged ? "arrow.triangle.merge" : "xmark.circle" }
        var color: Color { self == .merged ? .purple : .red }
    }

    let pr: PullRequestInfo
    let action: PRRow.RowAction?
    let hover: RowHover
    let time: Time?
    /// 리뷰가 걸려 있으면 시각 대신 진행 알약(RowQueuePill)이나 "Done"(RowDoneLabel)을 그린다. 좁아서 시각을 뺀 행에도 그린다.
    let status: RowQueueStatus?

    /// 진행 알약 위에 마우스가 있나. 도는 중·기다리는 중 행은 행이 아니라 알약에 올려야 취소 버튼이 뜬다(pillWithCancel).
    /// `hover` 와 같이 이 뷰는 읽지 않고 HoverReveal 만 읽는다.
    @State private var pillHover = RowHover()

    var body: some View {
        let forced = DebugLaunch.rowReviewButtons == pr.number
        if case .cancel(let jobID, let isQueued, let deep)? = action, let status, status.drawsPill {
            // 자리가 모자라면 "Reviewing"·"리뷰 취소" 를 함께 줄인다 — 둘이 같은 자리에서 맞바뀐다.
            ViewThatFits(in: .horizontal) {
                pillWithCancel(status, jobID: jobID, isQueued: isQueued, deep: deep, compact: false, forced: forced)
                pillWithCancel(status, jobID: jobID, isQueued: isQueued, deep: deep, compact: true, forced: forced)
            }
        } else {
            // 버튼이 뜨면 알약·시각은 자리만 남기고 감춘다 — 빼면 줄 배치가 바뀐다.
            // 버튼이 없는 행은 마우스와 무관하다 — 감싸개에 hover 를 넘기지 않아 아예 읽지 않는다.
            resting(reveal: HoverReveal(hover: action == nil ? nil : hover, forced: forced, showsOnHover: false))
            .overlay(alignment: .trailing) {
                if let action {
                    // 자리가 모자라면 버튼 글자를 줄인다("전체 리뷰" → "전체") — 배지·번호는 줄이지 않는다(PRRowDensity).
                    ViewThatFits(in: .horizontal) {
                        slot(action, compact: false)
                        slot(action, compact: true)
                    }
                    .modifier(HoverReveal(hover: hover, forced: forced, showsOnHover: true))
                }
            }
        }
    }

    /// 진행 알약과 그 자리에 겹친 취소 버튼 — 알약에 마우스를 올릴 때만 맞바꾼다(2026-12-01 사용자 결정). 예전에는 행 어디에
    /// 올려도 취소 버튼이 떠서, 목록을 훑기만 해도 알약이 사라지고 몇 번째로 기다리는지가 가려졌다.
    /// 마우스를 받는 곳은 알약과 버튼을 겹친 틀 전체다 — 버튼이 떠서 알약이 숨어도(누르기를 안 받아도) 그 틀 안이면 버튼이 남는다.
    private func pillWithCancel(_ status: RowQueueStatus, jobID: String, isQueued: Bool, deep: Bool, compact: Bool, forced: Bool) -> some View {
        HStack(spacing: 0) {
            Spacer(minLength: 4)
            ZStack(alignment: .trailing) {
                RowQueuePill(status: status, compact: compact)
                    .modifier(HoverReveal(hover: pillHover, forced: forced, showsOnHover: false))
                RowCancelReviewButton(jobID: jobID, isQueued: isQueued, deep: deep, compact: compact)
                    .modifier(HoverReveal(hover: pillHover, forced: forced, showsOnHover: true))
            }
            .contentShape(Rectangle())
            .onHover { pillHover.isOn = $0 }
        }
    }

    /// 마우스를 올리지 않았을 때의 자리 — 진행 알약, 방금 끝남, 아니면 시각.
    @ViewBuilder
    private func resting(reveal: HoverReveal) -> some View {
        if let status, status.drawsPill {
            // 자리가 모자라면 "Reviewing"·"Queued" 를 빼고 아이콘과 값만 둔다. 빈 자리를 안에 두는 까닭은 slot(_:compact:) 과 같다.
            ViewThatFits(in: .horizontal) {
                pill(status, compact: false)
                pill(status, compact: true)
            }
            .modifier(reveal)
        } else if case .finished(let until)? = status {
            HStack(spacing: 6) {
                Spacer(minLength: 4)
                DoneThenTime(until: until) { timeText }
                    // 다음 리뷰가 또 끝나면 새로 센다.
                    .id(until)
                    .modifier(reveal)
            }
        } else {
            HStack(spacing: 6) {
                Spacer(minLength: 4)
                timeText
                    .modifier(reveal)
            }
        }
    }

    @ViewBuilder
    private var timeText: some View {
        if let time, let ending = time.ending {
            HStack(spacing: 3) {
                Image(systemName: ending.symbol)
                if time.showsDate {
                    RelativeTimeText(date: time.date, style: .ago, prefix: time.prefix)
                } else {
                    Text(ending.name)
                        .help(time.date.formatted(date: .abbreviated, time: .shortened))
                }
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(ending.color)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        } else if let time {
            RelativeTimeText(date: time.date, style: .ago, prefix: time.prefix)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func pill(_ status: RowQueueStatus, compact: Bool) -> some View {
        HStack(spacing: 0) {
            Spacer(minLength: 4)
            RowQueuePill(status: status, compact: compact)
        }
    }

    /// 버튼 자리. 빈 자리(Spacer)를 안에 둔다 — 밖에 두면 HStack 이 남은 폭을 빈 자리와 반씩 나눠 줘서
    /// ViewThatFits 가 들어갈 자리가 있어도 좁은 쪽을 고른다.
    private func slot(_ action: PRRow.RowAction, compact: Bool) -> some View {
        HStack(spacing: 6) {
            Spacer(minLength: 4)
            switch action {
            case .cancel(let jobID, let isQueued, let deep):
                RowCancelReviewButton(jobID: jobID, isQueued: isQueued, deep: deep, compact: compact)
            case .review:
                RowReviewButtons(pr: pr, compact: compact)
                RowSaveButton(pr: pr)
            case .save:
                RowSaveButton(pr: pr)
            }
        }
    }
}

/// 방금 끝난 행의 시각 자리 — `until` 까지 "Done"(RowDoneLabel), 그다음 시각. 그 무렵 목록이 다시 그려진다는 보장이 없어
/// 스스로 넘어간다. 앞날 하나만 준 TimelineView(.explicit) 는 처음부터 그 날짜로 그려 "Done" 이 아예 안 보였다(실측).
private struct DoneThenTime<TimeView: View>: View {
    let until: Date
    let time: TimeView
    @State private var expired = false

    init(until: Date, @ViewBuilder time: () -> TimeView) {
        self.until = until
        self.time = time()
    }

    var body: some View {
        Group {
            if expired {
                time
            } else {
                RowDoneLabel()
            }
        }
        .task {
            let wait = until.timeIntervalSinceNow
            if wait > 0 {
                try? await Task.sleep(for: .seconds(wait))
            }
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { expired = true }
        }
    }
}

/// 마우스가 행 위에 있는지에 따라 감싼 것을 보이거나 감춘다. 투명도·누르기·접근성만 바꾸고 감싼 내용과 배치는 그대로 둔다 —
/// 그래야 목록을 다시 재지 않는다(RowTrailingSlot 주석). 감출 때는 누르기도 막는다 — 안 보이는 버튼이 클릭·호버를 가져가면 안 된다.
private struct HoverReveal: ViewModifier {
    /// nil 이면 마우스와 무관하게 늘 보인다(버튼이 없는 행의 시각).
    let hover: RowHover?
    /// 이 행의 버튼을 늘 띄운다 — 확인 캡처용(PRAYER_DEBUG_ROW_REVIEW).
    let forced: Bool
    /// 참이면 마우스가 올라왔을 때 보이고(버튼), 거짓이면 그때 감춘다(시각).
    let showsOnHover: Bool

    func body(content: Content) -> some View {
        let hovered = hover.map { forced || $0.isOn } ?? false
        let visible = hovered == showsOnHover
        content
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(visible)
            .accessibilityHidden(!visible)
    }
}

/// 필터는 목록에만 영향을 주므로 툴바가 아니라 목록 검색줄 끝에 둔다.
/// 창 안: 보기(All · @me · Replies) · 라벨(칩으로 여럿) · 숨기기(숨길 라벨·사람). 앞의 둘은 예전엔 검색줄 아래 늘 펼친
/// 줄이었는데 안 쓸 때도 자리를 먹어 이리로 옮겼다(2026-11-05 사용자 결정, 창 모양은 시안 3). 켜진 것은 목록 위 띠가 칩으로
/// 보여 주고, 단추의 숫자는 그 칩 수다 — 무언가로 좁혀 보고 있다는 사실이 늘 보인다.
struct FilterButton: View {
    @Environment(AppModel.self) private var model
    @State private var isPresented = false
    @State private var isEditingAuthors = false
    @State private var isEditingLabels = false

    /// 목록 위 띠에 나오는 칩 수 — @me·Replies 하나와 고른 라벨들. 숨길 사람·라벨은 늘 켜 두는 설정이라 세지 않는다
    /// (세면 평소에도 숫자가 떠서 "지금 좁혀 보는 중" 이라는 뜻이 흐려진다). 레포도 세지 않는다 — 위쪽 레포 탭이 늘 보여 준다.
    private var activeCount: Int {
        (model.filter.who == .all ? 0 : 1) + model.filter.onlyLabels.count
    }

    var body: some View {
        @Bindable var model = model
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                Text("필터")
                if activeCount > 0 {
                    Text("\(activeCount)")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.accentColor, in: Capsule())
                        .foregroundStyle(.white)
                }
            }
            .font(.caption)
        }
        .buttonStyle(.borderless)
        .help(activeCount > 0 ? "필터 \(activeCount)개가 켜져 있습니다 — 목록 위 띠의 칩으로도 풀 수 있습니다" : "필터")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("필터").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    // 보기·라벨만 푼다. 숨기기는 늘 켜 두는 설정이라 바로 아래 체크로 따로 끈다.
                    Button("모두 끄기") {
                        model.setWho(.all)
                        model.filter.onlyLabels = []
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                    .disabled(activeCount == 0)
                }

                sectionTitle("보기")
                WhoFilterPicker()

                sectionTitle("라벨")
                LabelChipPicker()

                sectionTitle("숨기기")
                VStack(alignment: .leading, spacing: 6) {
                    // 목록이 비면 켜 봐야 아무 일도 없다. 무엇이 들어 있는지와 고치는 길을
                    // 토글 **오른쪽**에 붙인다 — 아래 줄로 내리면 다음 토글과 붙어 보여서
                    // 어느 토글에 딸린 설명인지 헷갈린다.
                    listToggle(PRFilterKind.hideLabels.label, isOn: $model.filter.hideLabels,
                               summary: PRLabels.text(model.settings.hiddenLabels)) {
                        isEditingLabels = true
                    }
                    listToggle(PRFilterKind.hideIgnoredAuthors.label, isOn: $model.filter.hideIgnoredAuthors,
                               summary: model.settings.ignoredAuthors.isEmpty ? nil
                                   : Text(model.settings.ignoredAuthors.map { model.settings.displayName($0) }
                                       .joined(separator: " · "))) {
                        isEditingAuthors = true
                    }
                }
                .toggleStyle(.checkbox)

                if model.listScope.kind == .open {
                    Divider()
                        .padding(.top, 2)
                    // 끌 수 있는 선택지가 아니라 이 탭의 정의다. 말해 주지 않으면 "왜 안 보이지" 가 된다.
                    Text("'To review' 칸에는 닫힘·머지, 내가 Approve 한 PR, 초안이 나오지 않습니다 — 'Approved' 칸과 'Closed' 탭에서 보세요. 내가 올린 열린 PR 은 맨 위에 따로 묶입니다.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.caption)
            .padding(14)
            // 라벨 칩이 줄을 넘겨 흐르려면 폭이 정해져 있어야 한다.
            .frame(width: 300)
        }
        #if DEBUG
        // 버튼을 누를 수 없는 확인(화면만 찍는 실측)에서 창을 띄워 보려고 — `PRAYER_DEBUG_OPEN_POPOVER=filter`(ToolbarPopover 와 같다).
        .task {
            guard ProcessInfo.processInfo.environment["PRAYER_DEBUG_OPEN_POPOVER"] == "filter" else { return }
            try? await Task.sleep(for: .seconds(6))
            isPresented = true
        }
        #endif
        .sheet(isPresented: $isEditingAuthors) { IgnoredAuthorsEditor() }
        .sheet(isPresented: $isEditingLabels) { HiddenLabelsEditor() }
    }

    /// 창 안 칸 이름(보기·라벨·숨기기) — 칸 사이를 조금 띄우고 흐리게.
    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .padding(.top, 4)
    }

    /// 목록을 거르는 토글 한 줄: [토글] … 들어 있는 것 [편집…].
    /// - summary: 들어 있는 것. 라벨은 PRLabels 모양으로 넘긴다(라벨이 나오는 곳은 다 같은 모양).
    private func listToggle(_ title: String, isOn: Binding<Bool>, summary: Text?,
                            edit: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Toggle(title, isOn: isOn)
            Spacer(minLength: 16)
            (summary ?? Text("비어 있음"))
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.tail)
            // 팝오버 위에 시트를 띄우면 둘이 겹친다. 먼저 닫는다.
            Button("편집…") {
                isPresented = false
                edit()
            }
            .buttonStyle(.link)
            .font(.caption2)
            .fixedSize()
        }
    }
}

/// PR 목록 행 아래에 붙는 최근 리뷰 활동.
///
/// **항상 최근 3건이 보인다.** 3건보다 많으면 오른쪽에 "Show all (N)" 이 붙어, 누르면 받아 둔
/// 전체 내역이 뜬다(전체 모드에서는 커밋도 하나씩 나온다 — 3줄만 보일 때는 한 번의 푸시가
/// 줄을 다 먹지 않도록 최근 1건으로 접는다). 활동이 없으면 자리를 차지하지 않는다.
///
/// 조절 수단은 3건 ↔ 전체, 이 하나뿐이다. 활동을 통째로 감추는 접기는 없앴다.
struct RecentActivityList: View {
    @Environment(AppModel.self) private var model
    let pr: PullRequestInfo
    /// 행을 누른 것과 같은 고르기. 활동 줄의 @me 가 PR 을 열 때 쓴다 — 버튼이 누르기를 가져가 행의 누르기가 불리지 않는다.
    var select: () -> Void = {}

    private static let compactLimit = 3

    var body: some View {
        // 두 번 만든다. 접힌 목록은 커밋을 접고, 전체 목록은 펴야 해서 결과가 다르다.
        // 둘 다 이미 받아 둔 PR 데이터만 훑으므로 추가 요청은 없다.
        // 내 로그인을 줘 나를 부른 활동에 @me 를 단다(MyMentions).
        let viewer = model.githubAccount?.login
        let compact = PRActivityBuilder.build(from: pr, limit: Self.compactLimit, viewer: viewer)
        let isFull = model.isActivityFull(pr)
        let all = isFull || compact.count >= Self.compactLimit
            ? PRActivityBuilder.build(from: pr, limit: nil, collapseCommits: false, viewer: viewer)
            : compact
        // 나를 부른 활동이 접힌 3줄 밖으로 밀렸으면 가장 최근 것 하나를 아래에 붙인다 — 멘션은 펼치지 않아도 보이게
        // (2026-11-04 사용자 결정). 전체를 펼쳤으면 이미 다 있다.
        let compactIDs = Set(compact.map(\.id))
        let pinned = isFull ? nil : all.first { $0.mentionsViewer && !compactIDs.contains($0.id) }
        let shown = isFull ? all : compact + (pinned.map { [$0] } ?? [])
        let canShowMore = all.count > compact.count

        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(shown) { activity in
                    ActivityRow(activity: activity,
                                name: activity.actor.isEmpty ? "" : model.settings.displayName(activity.actor),
                                onMention: activity.mentionEntryID.map { entryID in
                                    { model.openMention(of: pr, entryID: entryID, select: select) }
                                })
                    // 3줄 밖에서 끌어온 줄 — 사이가 떨어져 있다는 것이 보이게 조금 띄운다.
                    .padding(.top, activity.id == pinned?.id ? 3 : 0)
                }
                // 이 줄은 셀 맨 아래에 둔다. 가운데 있으면 PR 을 고르려다 잘못 눌린다.
                //
                // 예전에는 왼쪽 "Recent activity" 가 **활동을 통째로 감추는** 접기 버튼이었다.
                // 3건은 접어서 아낄 만큼 길지도 않은데, 접어 두면 그 PR 에 무슨 일이 있었는지
                // 알려면 매번 다시 펴야 했다. 조절은 3건 ↔ 전체 하나로 충분하다.
                HStack(spacing: 3) {
                    Text("Recent activity")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)

                    Spacer()

                    if canShowMore || isFull {
                        Button {
                            // 애니메이션을 걸면 셀 높이가 변하는 동안 위쪽 행까지 다시 그려져 흔들린다.
                            model.toggleActivityFull(pr)
                        } label: {
                            Text(isFull ? "Show less" : "Show all (\(all.count))")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(isFull ? "최근 \(Self.compactLimit)건만 보기" : "받아 둔 전체 내역 보기")
                    }
                }
                .padding(.top, 2)
            }
            .padding(.top, 1)
        }
    }
}

struct ActivityRow: View {
    let activity: PRActivity
    let name: String
    /// 이 활동의 글이 나를 불렀으면 "Commented" 옆에 @me 를 달고, 누르면 이것을 부른다(그 글로 가기). nil 이면 달지 않는다.
    var onMention: (() -> Void)?

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: activity.kind.symbolName)
                .font(.caption2)
                .foregroundStyle(tint)
                .frame(width: 11)
            if !name.isEmpty {
                Text(name)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                    .frame(width: 62, alignment: .leading)
            }
            Text(activity.kind.label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let onMention {
                MentionButton(help: "\(name.isEmpty ? activity.actor : name) 님이 \(activity.kind == .opened ? "PR 본문에서 " : "")"
                                  + "나를 멘션했습니다 — 누르면 그 글로 갑니다",
                              action: onMention)
            }
            Spacer(minLength: 4)
            RelativeTimeText(date: activity.at)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)
        }
        .help(tooltip)
    }

    private var tint: Color {
        switch activity.kind {
        case .approved: return .green
        case .changesRequested: return .orange
        case .dismissed: return .orange
        case .merged: return .purple
        case .closed: return .red
        case .opened, .commented, .pushed, .reopened: return .secondary
        }
    }

    /// 코멘트는 본문 일부까지 보여준다. 본문이 없는 활동(Approve 등)은 한 줄로 끝난다.
    private var tooltip: String {
        let head = [activity.actor.isEmpty ? nil : activity.actor,
                    activity.kind.label,
                    RelativeTime.compact(activity.at)]
            .compactMap { $0 }
            .joined(separator: " · ")
        guard let excerpt = activity.excerpt else { return head }
        return "\(head)\n\n\"\(excerpt)\""
    }
}

struct BadgeChip: View {
    let result: BadgeResult

    var body: some View {
        if let followUp = result.followUp {
            // 승인한 PR 이 다시 떴다. Approved 는 승인만 한 PR 과 같은 색·자리 그대로 두고, 왜 다시 떴는지를
            // 오른쪽에 붙여 캡슐 하나로 읽히게 한다(사용자 결정, 시안 A) — 칩 둘을 띄워 두면 서로 다른 상태 둘로 읽혔다.
            HStack(spacing: 0) {
                label
                    .padding(.leading, 6)
                    .padding(.trailing, 5)
                    .padding(.vertical, 2)
                    .foregroundStyle(color)
                    .background(Self.half(leading: true).fill(color.opacity(0.14)))
                    .overlay(Self.half(leading: true).stroke(color.opacity(0.35), lineWidth: 0.5))
                    .help(followUp.detail)
                FollowUpChip(followUp: followUp, attached: true)
            }
            .fixedSize(horizontal: true, vertical: false)
        } else if let help = result.help {
            // Blocker·Non-blocker — 중요도별 개수(필수·권장·참고)는 마우스를 올리면 다 보인다.
            withNonBlockingTail(chip)
                .help(help)
        } else {
            chip
        }
    }

    /// 붙은 캡슐의 반쪽 — 바깥쪽만 둥글고 맞닿는 쪽은 곧다. FollowUpChip 이 오른쪽 반을 쓴다.
    static func half(leading: Bool) -> UnevenRoundedRectangle {
        let r: CGFloat = 8
        return leading
            ? UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: r)
            : UnevenRoundedRectangle(bottomTrailingRadius: r, topTrailingRadius: r)
    }

    /// Blocker 뒤에 권장·참고 개수를 초록 칩으로 붙인다 — 빨강 칩 밑에 깔려 삐져나온 모양(사용자 결정, 시안 10번 "겹친 칩").
    /// 초록 캡슐을 전체 폭으로 깔고 빨강 칩을 왼쪽에 얹어, 두 칩 높이가 늘 같다.
    @ViewBuilder
    private func withNonBlockingTail(_ chip: some View) -> some View {
        if let count = result.trailingNonBlockingCount {
            HStack(spacing: 4) {
                chip
                    // 빨강 칩 오른쪽 가장자리에 얇은 그늘 — 초록 위에 얹힌 것처럼 보이게.
                    .background(Capsule().fill(.black.opacity(0.22)).offset(x: 1))
                Text("\(count)")
                    .font(.caption2.weight(.medium).monospacedDigit())
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .padding(.trailing, 6)
            }
            .background(Self.nonBlockerFill, in: Capsule())
            .fixedSize(horizontal: true, vertical: false)
        } else {
            chip
        }
    }

    private var label: some View {
        HStack(spacing: 3) {
            Image(systemName: result.badge.symbolName)
                .font(.caption2)
            Text(result.text)
                .font(.caption2.weight(.medium))
                // 좁아지면 "미리뷰" 가 "미리 / 뷰" 로 접혔다. 뱃지는 늘 한 줄이다.
                .lineLimit(1)
            ForEach(result.overlays, id: \.rawValue) { overlay in
                Image(systemName: overlay.symbolName)
                    .font(.system(size: 8))
                    .help(overlay.label)
            }
        }
    }

    /// 판정(Blocker·Non-blocker·LGTM)은 꽉 채운다 — 진행 상태·GitHub 리뷰 상태(연한 칩)와 달리 리뷰가 끝난 결과라는 표시(사용자 결정).
    private var chip: some View {
        let solid = isVerdict
        return label
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(solid ? Color.white : color)
            .background(solid ? color : color.opacity(0.14), in: Capsule())
            .overlay {
                if !solid {
                    Capsule().stroke(color.opacity(0.35), lineWidth: 0.5)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
    }

    private var isVerdict: Bool { result.badge.isVerdict }

    // 판정 칩 바탕(사용자 결정 2026-10-29: 빨강 #E5484D · 초록 #30A46C · 하늘 #00A3FF).
    // LGTM 은 예전 아주르(#3D8EE6)가 회색기가 돌아 탁했다 — 채도를 끝까지 올리고 하늘색 쪽으로 옮겼다.
    // 하늘색 쪽이라 Reviewing·You commented 의 시스템 파랑(연한 칩)과도 덜 겹친다. 흰 글자 대비는 2.7 로 낮은 편이다(감수).
    // Non-blocker 초록은 푸른기를 섞어 Approved 의 시스템 초록(연한 칩)과 갈리게 했다.
    // 코드 코멘트 칸의 판정 칩(VerdictChipLabel)도 같은 색을 쓴다.
    static let blockerFill = Color(red: 0.898, green: 0.282, blue: 0.302)
    static let nonBlockerFill = Color(red: 0.188, green: 0.643, blue: 0.424)
    static let lgtmFill = Color(red: 0.0, green: 0.639, blue: 1.0)

    private var color: Color {
        switch result.badge {
        case .reviewing: return .blue
        // Non-blocker 는 승인해도 되는 쪽이라 경고색(주황) 대신 초록 — 막는 것만 빨강이다.
        case .blocker: return Self.blockerFill
        case .nonBlocker: return Self.nonBlockerFill
        // 초안이 깨끗한 것(LGTM)과 실제로 승인한 것(Approved)은 무게가 달라 색도 나눈다.
        // 둘 다 초록이면 "올렸나 안 올렸나" 가 한눈에 안 보인다 — LGTM 은 꽉 찬 하늘색, Approved 는 연한 초록.
        case .lgtm: return Self.lgtmFill
        case .approved: return .green
        case .changesRequested: return .red
        case .commented: return .blue
        case .dismissed: return .secondary
        case .reRequested: return .blue
        case .notReviewed: return .secondary
        // 개요 탭 작성자 칸의 "내가 올린 PR" 줄과 같은 색.
        case .myPR: return .accentColor
        }
    }
}

/// 리뷰가 도는 동안 목록 행 진행 알약(RowQueuePill)의 아이콘 자리에서 도는 고리. 모래시계만으로는 기다리는 중인지 돌고
/// 있는지, 멈춘 건 아닌지가 목록에서 안 보였다(사용자, 2026-11-03 — 그때는 Reviewing 칩 안에 있었다). 글자색을 따라간다.
/// 시스템 ProgressView 는 칩 색으로 칠할 수 없어 직접 그린다. 도는 잡은 하나뿐이라 매 프레임 그려도 부담이 없다 —
/// 그래도 RemovalCountdown 처럼 초당 30번으로 묶는다.
struct ReviewSpinner: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: false)) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9
            Circle()
                .trim(from: 0.12, to: 0.82)
                .stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                .rotationEffect(.degrees(turn * 360))
        }
    }
}

/// AI 리뷰 탭 코드 코멘트 칸 머리 줄·좁은 창 탭의 판정 칩 하나. BadgeChip 의 판정 칩(꽉 채운 캡슐)과 같은 아이콘·글꼴·
/// 여백·색이다 — 목록에서 본 그 칩으로 읽혀야 해서 모양을 따로 두지 않는다(VerdictChip 주석).
struct VerdictChipLabel: View {
    let chip: VerdictChip

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: chip.badge.symbolName)
                .font(.caption2)
            Text(chip.text)
                .font(.caption2.weight(.medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .foregroundStyle(Color.white)
        .background(fill, in: Capsule())
        .fixedSize()
    }

    private var fill: Color {
        switch chip {
        case .blocker: return BadgeChip.blockerFill
        case .nonBlocker: return BadgeChip.nonBlockerFill
        case .lgtm: return BadgeChip.lgtmFill
        }
    }
}

/// 승인한 PR 에 그 뒤로 생긴 일 — BadgeChip 이 Approved 오른쪽에 붙여 캡슐 하나로 만든다.
///
/// 아이콘만 그린다(2026-11-02 사용자 결정). 올리면 칩이 살짝 커지며 진해지고, 아래에 말풍선이 바로 뜬다 — 이름(영어,
/// 배지 이름과 같은 말투) · 짧은 설명 · 승인 뒤 바뀐 양. `.help` 툴팁은 1초쯤 늦게 떠서 쓰지 않는다.
/// 색은 급한 순서다: 파랑 다시 요청 · 주황 내 코멘트 단 파일(새 커밋을 아직 못 가른 것도) · 보라 강제 푸시 · 회색 그 밖.
struct FollowUpChip: View {
    let followUp: PRBadgeFollowUp
    /// Approved 오른쪽에 붙은 반쪽 — 왼쪽 모서리를 곧게 그린다.
    var attached = false
    @State private var isHovering = false

    var body: some View {
        let shape = attached ? AnyShape(BadgeChip.half(leading: false)) : AnyShape(Capsule())
        Image(systemName: followUp.symbolName)
            .font(.caption2)
            .padding(.leading, attached ? 5 : 4)
            .padding(.trailing, 5)
            .padding(.vertical, 2)
            .foregroundStyle(color)
            .background(shape.fill(color.opacity(isHovering ? 0.26 : 0.14)))
            .overlay(shape.stroke(color.opacity(isHovering ? 0.7 : 0.35), lineWidth: isHovering ? 1 : 0.5))
            .scaleEffect(isHovering ? 1.08 : 1)
            .animation(.easeOut(duration: 0.12), value: isHovering)
            .fixedSize()
            .contentShape(Rectangle())
            .onHover { isHovering = $0 }
            .popover(isPresented: $isHovering, arrowEdge: .bottom) {
                FollowUpTip(followUp: followUp, color: color)
            }
            .accessibilityLabel(followUp.label)
            .accessibilityHint(followUp.detail)
    }

    private var color: Color {
        switch followUp {
        case .reRequested: return .blue
        case .newCommits: return .orange
        case .sinceApproval(let since):
            switch since.kind {
            case .commentedFile: return .orange
            case .forcePushed: return .purple
            case .code: return .primary
            case .docsOnly, .baseMergeOnly: return .secondary
            }
        }
    }
}

/// 이유 칩에 마우스를 올리면 뜨는 말풍선.
private struct FollowUpTip: View {
    let followUp: PRBadgeFollowUp
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(followUp.label, systemImage: followUp.symbolName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
            Text(followUp.detail)
                .font(.caption)
            if let numbers = followUp.numbers {
                Text(numbers)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: 300, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct ApprovalPill: View {
    let count: Int
    let threshold: Int
    let changesRequested: Bool

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "person.2.fill").font(.system(size: 8))
            Text("\(count)/\(threshold)").font(.caption2.monospacedDigit())
            if changesRequested {
                Circle().fill(Color.red).frame(width: 5, height: 5)
                    .help("변경 요청이 있습니다")
            }
        }
        .foregroundStyle(count >= threshold ? .green : .secondary)
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// 내 코멘트에 온 답글 수(AppModel+Replies). 안 본 것이 있으면 꽉 채우고, PR 을 열어 다 보면 테두리만 남는다
/// (B안, 2026-11-05 사용자 결정 — 예전엔 열면 칩이 사라져 답글이 있었다는 것도 목록에서 지워졌다).
/// 꽉 찬 칩은 다른 칩(옅은 바탕)보다 무겁다 — "확인할 것" 이라 훑을 때 먼저 걸려야 한다.
/// 누르면 그 PR 을 열고 개요 탭의 첫 새 답글로, 다 봤으면 가장 최근 답글로 간다(AppModel.openReplies).
/// 올리면 밝아지며 살짝 떠올라 누를 수 있는 것을 알린다.
struct ReplyChip: View {
    /// 나에게 온 답글 전부(본 것 포함).
    let count: Int
    /// 그중 안 본 것.
    let unread: Int
    let action: () -> Void
    @State private var isHovering = false

    private var isRead: Bool { unread == 0 }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: isRead ? "arrowshape.turn.up.left" : "arrowshape.turn.up.left.fill")
                    .font(.system(size: 8, weight: .bold))
                Text("Replies \(count)")
                    .font(.caption2.weight(.semibold))
            }
            .lineLimit(1)
        }
        .buttonStyle(ReplyChipStyle(isHovering: isHovering, isRead: isRead))
        .fixedSize()
        .onHover { inside in
            isHovering = inside
            if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        // 내가 다시 답하면 그 앞 답글은 처리한 것이라(MyCommentReplies) 칩이 올린 채로 사라질 수 있다 — 나갔다는 알림이
        // 없어 손 모양 커서가 남는다(CodeLink 와 같다).
        .onDisappear {
            if isHovering { NSCursor.pop() }
        }
        .help(isRead ? "내 코멘트에 온 답글 \(count)건, 다 봤습니다 — 누르면 가장 최근 답글로 갑니다"
                     : "내 코멘트에 새 답글 \(unread)건(전체 \(count)건) — 누르면 그 답글로 갑니다")
    }
}

/// 답글 칩의 모양. 크기를 바꾸면 같은 줄의 다른 칩이 밀리므로 올렸을 때·눌렀을 때는 밝기·그림자·배율로만 다르게 그린다.
/// 다 본 칩의 테두리는 안쪽으로 긋는다 — 꽉 찬 칩과 크기가 같아야 읽은 순간 줄이 흔들리지 않는다.
private struct ReplyChipStyle: ButtonStyle {
    let isHovering: Bool
    let isRead: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .foregroundStyle(isRead ? Color.accentColor : .white)
            .background(Color.accentColor.opacity(isRead ? (isHovering ? 0.1 : 0) : 1), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.accentColor.opacity(isRead ? 1 : 0), lineWidth: 1))
            .brightness(configuration.isPressed ? -0.08 : (isHovering ? 0.08 : 0))
            .shadow(color: Color.accentColor.opacity(isHovering ? 0.5 : 0), radius: 3, y: 1)
            .scaleEffect(configuration.isPressed ? 0.96 : (isHovering ? 1.06 : 1))
            .animation(.easeOut(duration: 0.12), value: isHovering)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

struct Tag: View {
    let text: String
    let color: Color
    /// 글자 앞 색점. 레포 칩에서 그 레포의 색(RepoDot.color)을 단다 — 레포 탭·좁은 행의 점과 같은 색이다.
    var dot: Color? = nil

    var body: some View {
        HStack(spacing: 3) {
            if let dot {
                Circle()
                    .fill(dot)
                    .frame(width: 6, height: 6)
            }
            Text(text)
                .font(.caption2)
                // 태그는 항상 한 줄이다. 목록 행이 좁아지면 두 줄로 접혀 행 높이가 흔들렸다.
                .lineLimit(1)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 1)
        .foregroundStyle(color)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
    }
}


extension PRWhoFilter {
    /// 필터 창의 "보기" 세그먼트와 목록 위 띠 칩에 쓰는 이름. 목록의 짧은 라벨은 영어다(뱃지·탭과 맞춘다).
    var listName: String {
        switch self {
        case .all: return "All"
        case .mentions: return MentionStyle.label
        case .replies: return "Replies"
        }
    }

    /// 목록 위 띠 칩의 아이콘. @me 는 이름에 @ 가 있어 따로 달지 않고, Replies 는 행의 답글 칩과 같은 화살표다.
    var listIcon: String? {
        switch self {
        case .all, .mentions: return nil
        case .replies: return "arrowshape.turn.up.left.fill"
        }
    }
}

/// 필터 창의 "보기" — All · @me · Replies 중 하나만 고른다(예전 머리 줄 세그먼트를 그대로 옮겼다). 숫자는 그것을 고르면
/// 목록에 나올 PR 수다(`AppModel.whoCount`).
private struct WhoFilterPicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Picker("보기", selection: Binding(get: { model.filter.who }, set: { model.setWho($0) })) {
            ForEach(PRWhoFilter.allCases, id: \.self) { who in
                Text(verbatim: "\(who.listName) \(model.whoCount(who))").tag(who)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
        .fixedSize()
        .help("All · 나를 멘션한 PR · 내 코드 코멘트에 답글이 온 PR")
    }
}

/// 필터 창의 "라벨" — 지금 목록의 라벨을 PR 수와 함께 칩으로 늘어놓고 눌러서 여럿 고른다(시안 3, 2026-11-05 사용자 결정).
/// 켜진 칩은 목록 위 띠의 칩과 같은 강조색이라 고른 것이 띠로 이어 읽힌다. 라벨이 많으면 찾기 칸이 붙고, 더 많으면 칩 칸이
/// 스크롤된다(`AppModel.labelChoices` — 고른 라벨은 0건이어도 남아 풀 수 있다).
private struct LabelChipPicker: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""

    /// 이보다 많으면 찾기 칸을 단다.
    private static let searchAfter = 12
    /// 이보다 많으면 칩 칸에 스크롤을 단다 — 한 줄에 서너 개라 여덟 줄쯤이다.
    private static let scrollAfter = 30

    var body: some View {
        let all = model.labelChoices
        let needle = query.trimmingCharacters(in: .whitespaces)
        let choices = needle.isEmpty ? all : all.filter { $0.label.localizedCaseInsensitiveContains(needle) }
        VStack(alignment: .leading, spacing: 6) {
            if all.count > Self.searchAfter {
                TextField("라벨 찾기", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
            }
            if choices.isEmpty {
                Text(all.isEmpty ? "이 목록의 PR 에는 라벨이 없습니다" : "맞는 라벨이 없습니다")
                    .foregroundStyle(.secondary)
            } else if choices.count > Self.scrollAfter {
                ScrollView { chips(choices) }
                    .frame(height: 180)
            } else {
                chips(choices)
            }
        }
    }

    private func chips(_ choices: [(label: String, count: Int)]) -> some View {
        FlowRow(spacing: 5, lineSpacing: 5) {
            ForEach(choices, id: \.label) { choice in
                LabelPickChip(label: choice.label, count: choice.count, isOn: model.isOnlyLabel(choice.label)) {
                    model.togglePickedLabel(choice.label)
                }
            }
        }
    }
}

/// 필터 창의 라벨 칩 `[feature 5]`. 켜지면 강조색 바탕(목록 위 띠 칩과 같다), 꺼지면 테두리만.
private struct LabelPickChip: View {
    let label: String
    let count: Int
    let isOn: Bool
    let toggle: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 4) {
                Text(verbatim: label)
                    .fontWeight(isOn ? .semibold : .regular)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("\(count)")
                    .monospacedDigit()
                    .foregroundStyle(isOn ? AnyShapeStyle(Color.accentColor.opacity(0.7)) : AnyShapeStyle(.tertiary))
            }
            .foregroundStyle(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Color.accentColor.opacity(isOn ? (isHovering ? 0.26 : 0.16) : (isHovering ? 0.06 : 0)),
                        in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(isOn ? 0 : 0.2), lineWidth: 0.5))
            .contentShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        // 긴 라벨 하나가 칩 칸을 다 먹지 않게 — 잘린 이름은 툴팁으로 본다.
        .frame(maxWidth: 200, alignment: .leading)
        .onHover { isHovering = $0 }
        .help(isOn ? "누르면 ‘\(label)’ 을 뺍니다" : "‘\(label)’ 라벨이 붙은 PR 만 봅니다 — \(count)건")
    }
}

/// 목록 위 띠의 켜진 필터 칩 `[@me ✕]` `[🏷 라벨 ✕]`. 칩 전체가 푸는 버튼이다 — ✕ 만 누르게 하면 자리가 너무 작다.
/// 마우스를 올리면 바탕이 한 단계 짙어지고 손 모양 커서가 된다(행의 라벨과 같은 규칙).
private struct ActiveFilterChip: View {
    let icon: String?
    let text: String
    let help: String
    let clear: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: clear) {
            HStack(spacing: 3) {
                if let icon { Image(systemName: icon) }
                Text(verbatim: text)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .padding(.leading, 1)
            }
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.accentColor.opacity(isHovering ? 0.26 : 0.16), in: RoundedRectangle(cornerRadius: 4))
            .contentShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .onHover { inside in
            isHovering = inside
            if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        // 누르면 칩(마지막이면 띠째)이 사라진다 — 나갔다는 알림이 없어 손 모양 커서가 남는다(ReplyChip 과 같다).
        .onDisappear {
            if isHovering { NSCursor.pop() }
        }
        .help(help)
    }
}

/// 목록 탭 하나. 기간이 있는 탭은 [몸통 | ⌄] 두 조각이다.
private struct ScopeTab: View {
    @Environment(AppModel.self) private var model
    let kind: PRListScopeKind
    /// 탭 글자 크기 — 탭 줄이 좁으면 넷이 같이 11 로 줄어든다(PRListView.tabRowStyle).
    var labelSize: CGFloat = 12
    @State private var showPeriods = false
    /// 칩이 닿은 순간(ApprovalFlight) — 잠깐 탭 색으로 커졌다 돌아온다. Approved 는 초록, All PRs 는 파랑.
    @State private var landingHit = false
    @State private var showsPlusOne = false

    /// 멘션 기록을 보고 있으면 어느 PR 탭도 고른 것으로 그리지 않는다. 눌러 두고 목록을 아직 안 바꿨으면 누른 탭이 먼저
    /// 고른 모양이 된다(AppModel+ListTab).
    private var isSelected: Bool {
        if case .scope(let scope) = model.shownListTab { return scope.kind == kind }
        return false
    }
    /// 닿은 칩의 색 — 칩과 같다(Approved 배지 초록 · 그 밖은 탭 색).
    private var landingText: Color { kind == .myApprovals ? PostedStatusLabel.text : Color.accentColor }
    private var landingFill: Color { kind == .myApprovals ? PostedStatusLabel.fill : Color.accentColor }
    /// 이 탭을 누르면 될 범위. 선택된 탭이면 지금 보고 있는(눌러 둔) 범위 그대로다.
    private var target: PRListScope {
        if case .scope(let scope) = model.shownListTab, scope.kind == kind { return scope }
        return model.scope(for: kind)
    }

    var body: some View {
        HStack(spacing: 0) {
            Button {
                // 멘션 기록을 보다가 누르면 그 탭의 PR 목록으로 돌아온다 — 이미 그 탭이었어도.
                model.switchListTab(to: .scope(target))
            } label: {
                // 승인 뒤 안 본 소식 수는 달지 않는다 — Approved 목록의 행 앞 점만 둔다(2026-11-03 사용자 결정).
                Text(target.label)
                    .font(.system(size: labelSize, weight: isSelected ? .semibold : .regular))
                    // 목록이 좁으면(320pt) "최근 Approve 24h" 가 두 줄로 접혔다('승인' 을 'Approve' 로 바꾼 뒤 길어져서).
                    // 이름은 그대로 두고, 자리가 모자랄 때만 글자를 조금 줄여 한 줄을 지킨다(사용자 선택).
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.leading, 10)
                    .padding(.trailing, kind.usesWindow ? 6 : 10)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(target.help)

            if kind.usesWindow {
                Rectangle()
                    .fill(Color.primary.opacity(isSelected ? 0.18 : 0.12))
                    .frame(width: 1, height: 13)
                Button {
                    showPeriods = true
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("기간 고르기")
                .popover(isPresented: $showPeriods, arrowEdge: .bottom) {
                    periodList
                }
            }
        }
        .foregroundStyle(isSelected ? Color.white : (landingHit ? landingText : Color.primary))
        .background {
            RoundedRectangle(cornerRadius: 6)
                .fill(isSelected ? Color.accentColor : (landingHit ? landingText.opacity(0.2) : Color.primary.opacity(0.06)))
        }
        // 칩이 날아갈 자리(ApprovalFlight).
        .anchorPreference(key: ApprovalFlightAnchorsKey.self, value: .bounds) { anchor in
            ApprovalFlightAnchors(tabs: [kind: anchor])
        }
        // 탭에 개수를 늘 달아 두지는 않는다 — 탭 줄이 보여 주는 정보는 그대로 두고, 닿은 순간에만 "+1" 이 떴다 사라진다.
        .overlay(alignment: .topTrailing) {
            if showsPlusOne {
                Text(verbatim: "+\(model.tabLandings[kind]?.count ?? 1)")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(landingFill, in: Capsule())
                    .offset(x: 5, y: -6)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .scaleEffect(landingHit ? 1.07 : 1)
        .onChange(of: model.tabLandings[kind]) {
            land()
        }
    }

    private func land() {
        withAnimation(.spring(duration: 0.2, bounce: 0.3)) {
            landingHit = true
            showsPlusOne = true
        }
        Task {
            try? await Task.sleep(for: .seconds(0.32))
            withAnimation(.easeOut(duration: 0.25)) { landingHit = false }
            try? await Task.sleep(for: .seconds(0.5))
            withAnimation(.easeOut(duration: 0.25)) { showsPlusOne = false }
        }
    }

    private var periodList: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("기간")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.top, 6)
            ForEach(PRListWindow.allCases) { window in
                Button {
                    showPeriods = false
                    model.switchListTab(to: .scope(PRListScope(kind: kind, window: window)))
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .opacity(model.window(for: kind) == window ? 1 : 0)
                        Text(window.shortLabel)
                            .font(.system(size: 12))
                        Spacer(minLength: 12)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Text(kind == .myApprovals
                 ? "내가 그 기간 안에 Approve 한 PR 만 봅니다."
                 : "그 기간 안에 활동이 있었던 PR 전부 — 닫힘·머지 포함.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(width: 190, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.top, 4)
                .padding(.bottom, 8)
        }
        .padding(.vertical, 2)
        // 선택된 탭은 흰 글자라, popover 가 그것을 물려받으면 기간 이름이 안 보인다
        // (SplitActionButton.choiceList 와 같은 함정).
        .foregroundStyle(Color.primary)
    }
}

/// 탭을 눌러 두고 목록을 아직 안 바꾼 동안 목록 칸을 흐리게 덮고 위에 "All PRs 7d 여는 중" 을 띄운다(AppModel+ListTab).
///
/// 목록을 바꾸는 동안(행을 다 다시 그리는 0.2~0.6초) 메인 스레드가 멈춰 있어 애니메이션은 돌지 않는다 — 누른 틀에 나간
/// 모습이 그대로 멈춰 보인다. 그래서 흐림·덮개는 애니메이션 없이 그 틀에 다 그린다(서서히 흐려지게 하면 첫 틀이 거의
/// 그대로라 멈춘 동안 아무 표시도 없다). 이 수식어만 `pendingListTab` 을 읽는다 — 덮는 내용(목록 행)은 다시 돌지 않는다.
private struct TabSwitchCover: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        let pending = model.pendingListTab
        content
            .opacity(pending == nil ? 1 : 0.35)
            .allowsHitTesting(pending == nil)
            .overlay(alignment: .top) {
                if let pending {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text("\(pending.label) 여는 중")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
                    .padding(.top, 48)
                    .accessibilityElement(children: .combine)
                }
            }
    }
}

/// 목록에 새로 온 행이 위에서부터 펼쳐지며 들어온다(`AppModel.applyFetched` 가 애니메이션으로 감쌀 때만).
///
/// 행 높이는 처음부터 다 차지하고 아래 행들이 그만큼 미끄러져 내려간다. 그 사이 행 내용을 위에서부터 드러내
/// 벌어지는 틈과 같이 자라게 한다 — `scaleEffect` 로 행 자체를 눌렀다 펴면 글자가 찌그러져 보였다.
private struct RowUnfold: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .mask(alignment: .top) {
                Rectangle().scaleEffect(x: 1, y: progress, anchor: .top)
            }
    }
}

extension View {
    /// 빠질 때는 예전처럼 흐려지기만 한다 — 처리를 마친 행이 빠지는 것(`markLeaving`)은 "사라짐" 이라 접히는 모양이 어울리지 않는다.
    func listRowTransition() -> some View {
        transition(.asymmetric(insertion: .modifier(active: RowUnfold(progress: 0), identity: RowUnfold(progress: 1)),
                               removal: .opacity))
    }
}

/// 목록 맨 아래 한 줄 — 뒤 페이지를 이어 받는 동안만 "↻ 이어서 가져오는 중". 아래에 행이 더 올 수 있다는 것을 말하지
/// 않으면 목록이 거기서 끝난 것처럼 보인다.
///
/// 평소 보이던 "23건 · 14:32 갱신" 은 목록 머리 줄(ListHeader)로 올렸다(사용자 선택 2026-10-29, 시안 3-1). 그 전에는
/// 받을 때마다 빈 행 자리 하나가 숨 쉬고 "✓ 새로 2 · 빠짐 1" 을 잠깐 보이기도 했다.
private struct ListFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            if model.isLoadingMore {
                HStack(spacing: 4) {
                    ProgressView()
                        .controlSize(.mini)
                    Text("이어서 가져오는 중")
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
                .padding(.bottom, 10)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.25), value: model.isLoadingMore)
    }
}

/// 목록 맨 위 한 줄 — 왼쪽 "Open 24건", 오른쪽 "오후 2:40 갱신 ↻"(사용자 선택 2026-10-29, 시안 3-1). 검색줄
/// 바로 아래, 내가 올린 PR 칸보다 위라 스크롤해도 늘 보이고, 새로고침을 목록 가까이에서 누른다 — 툴바의 새로고침
/// 버튼은 이것과 겹쳐 지웠다(2026-11-02). ⌘R·↻ 로 다시 받을 때는 ↻ 자리에서 돌고, 2분마다 도는 폴링은 시각만 바뀐다(받을 때마다 움직이면 눈에 걸린다).
///
/// 지난 목록을 보이며 다시 받는 동안은 오른쪽이 "가져오는 중 · 오후 2:02 목록" 이 되고, 다 받으면 "최신 · 오후 2:40" 을
/// 잠깐 보인다. 받는 중 표시가 맨 아래에만 있으면 지난 목록을 이번 결과로 오해했고, 목록 위에 띄운 알약(구석 점으로
/// 접히던 것)은 첫 행을 가렸다(사용자 지적 2026-10-29). 줄이 늘 그 자리에 있어 표시가 바뀌어도 목록은 움직이지 않는다.
private struct ListHeader: View {
    @Environment(AppModel.self) private var model

    private enum Phase: Equatable {
        case idle
        /// 지난 목록을 보이며 받는 중. 조용히 다시 받을 때(`isShowingCachedList` 가 거짓 — 받은 지 얼마 안 된 탭·폴링)는
        /// 아니다. 여러 페이지 탭은 첫 페이지를 받으면 끝난다 — 뒤 페이지는 맨 아래 "이어서 가져오는 중" 이 이어 말한다.
        case staleFetching
        /// 지난 목록을 다 받았다 — 잠깐 보이고 걷힌다(AppModel.staleRefreshCheckedAt).
        case checked(Date)
        /// 툴바·⌘R·↻ 로 다시 받는 중.
        case userFetching
    }

    private var phase: Phase {
        // 빈 목록을 처음 채우는 동안은 행 자리에 깐 빈 행들이 "가져오는 중" 을 말한다.
        if model.isRefreshing, model.isShowingCachedList, !model.visiblePRs.isEmpty { return .staleFetching }
        if let at = model.staleRefreshCheckedAt { return .checked(at) }
        return model.isUserRefreshing ? .userFetching : .idle
    }

    var body: some View {
        HStack(spacing: 6) {
            count
                .fontWeight(.medium)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            // 평소의 시각은 흐리게, 받는 중·최신은 한 단계 짙게 — 지난 목록이라는 것은 읽혀야 한다.
            status
                .foregroundStyle(phase == .idle ? .tertiary : .secondary)
            icon
                .frame(width: 18, height: 18)
        }
        .font(.caption)
        .lineLimit(1)
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(height: 24)
        .animation(.easeInOut(duration: 0.25), value: phase)
    }

    /// "Open 24건" — 다 받고 연출이 끝났을 때의 수. 차례를 기다리는 새 행은 세고, 칩이 되어 떠나는 행은 뺀다 — 안
    /// 그러면 행이 날아가고 펼쳐지는 동안 "9건" → "7건" 처럼 숫자가 오르내리며 깜빡인다. 처음 받는 중(빈 행 자리)에는
    /// 셀 것이 없어 탭 이름만.
    private var count: Text {
        let label = model.listScope.label
        if model.visiblePRs.isEmpty, model.isRefreshing, model.isShowingCachedList { return Text(label) }
        let count = model.visiblePRs.filter { !model.isFlightSource($0) }.count + model.heldBackArrivals.count
        return Text("\(label) \(count)건")
    }

    /// "오후 2:40 갱신". 이 탭을 받은 적이 없으면 비운다. 갱신 시각은 여기에만 있다(상태 팝오버에서 뺐다, 2026-11-02).
    @ViewBuilder private var status: some View {
        switch phase {
        case .idle:
            if let at = model.lastFetched(model.listScope) {
                Text("\(at, style: .time) 갱신")
            }
        case .staleFetching:
            // 목록이 좁으면 언제 받은 목록인지를 뗀다.
            ViewThatFits(in: .horizontal) {
                staleListText
                Text("가져오는 중")
            }
        case .checked(let at):
            // 몇 건이 바뀌었는지는 말하지 않는다 — 행이 날아가고 펼쳐지는 것으로 보인다. 보던 목록이 이제 최신이라는
            // 것만(사용자 선택 2026-10-29 — "새로 2 · 빠짐 1" 이 어색했다).
            Text("최신 · \(at, style: .time)")
        case .userFetching:
            Text("가져오는 중")
        }
    }

    /// "가져오는 중 · 오후 2:02 목록" — 지금 보이는 것이 언제 받은 목록인지. 오늘이 아니면 날짜로, 이 탭을 받은 적이
    /// 없으면(다른 탭에서 본 PR 로 채운 목록) 시각을 뺀다.
    private var staleListText: Text {
        guard let at = model.lastFetched(model.listScope) else { return Text("가져오는 중") }
        guard Calendar.current.isDateInToday(at) else {
            return Text("가져오는 중 · \(at.formatted(.dateTime.month().day())) 목록")
        }
        return Text("가져오는 중 · \(at, style: .time) 목록")
    }

    @ViewBuilder private var icon: some View {
        switch phase {
        case .idle:
            Button {
                Task { await model.refreshByUser() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10.5, weight: .semibold))
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help("새로고침 (⌘R)")
        case .staleFetching, .userFetching:
            ProgressView()
                .controlSize(.mini)
        case .checked:
            Image(systemName: "checkmark")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(PostedStatusLabel.text)
        }
    }
}

/// 목록이 비어 있는 채로 이 탭을 받는 동안 행이 들어올 자리에 까는 빈 행들. 받으면 그 자리가 실제 행으로 바뀌어 위치가
/// 튀지 않는다 — 예전에는 가운데의 스피너와 글자가 사라지고 목록이 새로 나타났다(사용자 선택 2026-10-28, 시안 C).
private struct LoadingSkeleton: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let detail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            ForEach(0..<6, id: \.self) { index in
                SkeletonRow(delay: Double(index) * 0.12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.opacity)
    }
}

/// PR 행과 같은 틀의 빈 자리 — 아바타 동그라미, 칩 줄, 제목, 셋째 줄. 숨 쉬듯 옅어졌다 짙어진다(동작 줄이기면 멈춘다).
/// 행 사이에 `delay` 를 조금씩 두어 위에서 아래로 물결처럼 지나간다.
private struct SkeletonRow: View {
    var delay: Double = 0
    @State private var dim = false

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 7) {
                bar(width: 120, height: 14)
                bar(width: nil, height: 13)
                bar(width: 170, height: 11)
            }
        }
        .foregroundStyle(Color.primary.opacity(0.07))
        .frame(maxWidth: .infinity, alignment: .leading)
        // 행과 같은 안쪽·바깥쪽 여백(PRListView 의 ForEach).
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .opacity(dim ? 0.45 : 1)
        .onAppear {
            guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true).delay(delay)) {
                dim = true
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func bar(width: CGFloat?, height: CGFloat) -> some View {
        if let width {
            RoundedRectangle(cornerRadius: 4)
                .frame(width: width, height: height)
        } else {
            // 제목 줄은 행 폭을 따라 늘되 끝까지 채우지는 않는다 — 실제 제목도 끝이 들쭉날쭉하다.
            RoundedRectangle(cornerRadius: 4)
                .frame(height: height)
                .frame(maxWidth: .infinity)
                .padding(.trailing, 36)
        }
    }
}

/// 검색할 때 두 구역(지금 탭 · 그 밖)을 가르는 머리 줄. 옅은 띠 위에 아이콘·글·오른쪽 덧말.
private struct SearchSectionHeader<Trailing: View>: View {
    var systemImage: String?
    var spinning = false
    let text: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 6) {
            if spinning {
                ProgressView()
                    .controlSize(.mini)
            } else if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
            Spacer(minLength: 8)
            trailing
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quinary.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
        .padding(.horizontal, 6)
    }
}

extension SearchSectionHeader where Trailing == EmptyView {
    init(systemImage: String? = nil, spinning: Bool = false, text: String) {
        self.init(systemImage: systemImage, spinning: spinning, text: text) { EmptyView() }
    }
}
