import SwiftUI
import AppKit
import PRayerCore

/// 탭 줄 맨 뒤의 종 아이콘 탭 — 나를 부른 글과 내가 한 일의 한 줄기를 목록 칸에 연다(MyTabPane, 2026-12-18 사용자 결정, 12-21 한 줄기로).
///
/// 글자 없이 종 아이콘만 둔다(12-21 사용자 결정 — 그 전 이름은 "My"). 고르면 채운 종(`bell.fill`)이 된다 — 다른 탭이 고르면
/// 글자가 굵어지는 것과 같은 표시다. 뒤의 숫자는 확인 안 한 멘션·답글 수다 — 예전 "@me" 탭이 하던 일이다.
struct MyTab: View {
    @Environment(AppModel.self) private var model
    /// 탭 글자 크기 — 다른 탭과 같이 줄어든다(PRListView.tabRowStyle).
    var labelSize: CGFloat = 12

    var body: some View {
        // 눌러 두고 목록을 아직 안 바꿨으면 누른 탭이 먼저 고른 모양이 된다(AppModel+ListTab).
        let isSelected = model.shownListTab == .my
        let unread = model.unreadMentionCount
        return Button {
            model.switchListTab(to: .my)
        } label: {
            HStack(spacing: 4) {
                // 탭 높이는 다른 탭 글자와 같게 — 보이지 않는 글자 한 줄 위에 아이콘을 얹는다.
                Text(verbatim: "Saved")
                    .font(.system(size: labelSize))
                    .lineLimit(1)
                    .hidden()
                    .frame(width: labelSize + 2)
                    .overlay {
                        Image(systemName: isSelected ? MyTabInfo.symbol + ".fill" : MyTabInfo.symbol)
                            .font(.system(size: labelSize, weight: isSelected ? .semibold : .regular))
                    }
                if unread > 0 {
                    Text(unread > 99 ? "99+" : "\(unread)")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 15, minHeight: 14)
                        .background(Capsule().fill(isSelected ? Color.white.opacity(0.28) : MentionStyle.badge))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
            }
            .contentShape(Rectangle())
            .fixedSize()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(unread > 0 ? "\(MyTabInfo.label), 확인 안 한 글 \(unread)건" : MyTabInfo.label)
        .help(unread > 0
              ? "나를 부른 글 · 내 코멘트 답글 · 내가 한 일 — 확인 안 한 글 \(unread)건 (⌘4)"
              : "나를 부른 글 · 내 코멘트 답글 · 내가 한 일 (⌘4)")
    }
}

/// 탭 줄의 "Saved" — 내가 저장한 PR 을 목록 칸에 연다(SavedList). 처음엔 My 탭 안 칸이었는데, 같은 날 따로 탭으로 뺐다
/// (2026-12-18 사용자 결정). 숫자는 달지 않는다 — 저장한 수는 "봐야 할 것" 이 아니다.
struct SavedTab: View {
    @Environment(AppModel.self) private var model
    var labelSize: CGFloat = 12

    var body: some View {
        let isSelected = model.shownListTab == .saved
        return Button {
            model.switchListTab(to: .saved)
        } label: {
            Text(verbatim: SavedTabInfo.label)
                .font(.system(size: labelSize, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
                }
                .contentShape(Rectangle())
                .fixedSize()
        }
        .buttonStyle(.plain)
        .help("저장한 PR (⌘3)")
    }
}

/// 탭 아래 칸 고르기 줄 — Open(To review · Approved)·My(All · @me · Mine)가 같이 쓴다.
/// 고른 칸은 글자가 진하고 밑줄이 붙는다. 숫자는 그 칸을 고르면 보일 건수다(없으면 안 단다).
struct PartBar<Part: Hashable & Identifiable>: View {
    let parts: [Part]
    let selected: Part
    let label: (Part) -> String
    var count: (Part) -> Int? = { _ in nil }
    /// 숫자를 강조할 칸 — 확인 안 한 멘션처럼 "봐야 할 것" 이 있을 때.
    var emphasized: (Part) -> Bool = { _ in false }
    /// Approve 칩이 날아와 닿는 칸 — Open 의 Approved 칸이 `.myApprovals` 를 단다(ApprovalFlight).
    var landing: (Part) -> PRListScopeKind? = { _ in nil }
    let select: (Part) -> Void

    var body: some View {
        HStack(spacing: 14) {
            ForEach(parts) { part in
                let isOn = part == selected
                Button {
                    select(part)
                } label: {
                    HStack(spacing: 4) {
                        Text(label(part))
                            .font(.system(size: 11.5, weight: isOn ? .semibold : .regular))
                            .foregroundStyle(isOn ? Color.primary : Color.secondary)
                        if let number = count(part) {
                            Text("\(number)")
                                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(emphasized(part) ? Color.white : Color.secondary)
                                .padding(.horizontal, emphasized(part) ? 4 : 0)
                                .background {
                                    if emphasized(part) { Capsule().fill(MentionStyle.badge) }
                                }
                        }
                    }
                    // 칩이 닿는 칸은 이름과 숫자를 함께 감싸 반짝인다 — "+1" 이 숫자를 덮지 않고 그 오른쪽 위에 뜨게.
                    .modifier(PartLandingSlot(kind: landing(part)))
                    .padding(.vertical, 6)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(isOn ? Color.accentColor : .clear)
                            .frame(height: 2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
    }
}

/// 칩이 닿는 칸에만 도착 꾸밈을 단다.
private struct PartLandingSlot: ViewModifier {
    let kind: PRListScopeKind?

    func body(content: Content) -> some View {
        if let kind {
            content.modifier(PartLandingModifier(kind: kind))
        } else {
            content
        }
    }
}

/// My 탭의 목록 칸 — 나를 부른 글과 내가 한 일의 한 줄기(MyTimelinePane).
/// 2026-12-21 에 My PRs 칸을 Open 맨 위 묶음(MyPRSection)과 Closed 로 옮기고, 같은 날 Mentions · Activity 두 칸을
/// 한 줄기로 합쳤다(시안 A, 사용자 결정). 그 위의 칩(All · @me · Mine)도 같은 날 뺐다 — "정신없다", 늘 전체를 본다.
/// 확인 안 한 멘션·답글이 있을 때만 위에 한 줄(수 · "모두 확인")을 둔다. 다 확인하면 그 줄도 없다.
struct MyTabPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let unread = model.unreadMentionCount
        VStack(spacing: 0) {
            if unread > 0 {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 6, height: 6)
                    Text("확인 안 한 글 \(unread)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button("모두 확인") {
                        model.recordUsage(.mentionsMarkAll)
                        model.markAllMentionsRead()
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                Divider()
            }
            MyTimelinePane()
        }
    }
}

/// Saved 탭의 목록 칸 — 내가 저장한 PR, 최근에 넣은 것이 위. 머지·닫혀도 내가 뺄 때까지 남는다.
struct SavedList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let rows = model.savedRows
        VStack(spacing: 0) {
            HStack {
                Text("저장 \(rows.count)건")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            Divider()
            content(rows)
        }
    }

    @ViewBuilder
    private func content(_ rows: [(saved: SavedPR, pr: PullRequestInfo?)]) -> some View {
        if rows.isEmpty {
            ContentUnavailableView {
                Label("저장한 PR 이 없습니다", systemImage: "bookmark")
            } description: {
                Text("목록 행에 마우스를 올려 Save 를 누르거나 상세 제목 줄의 Save 를 누르면 여기에 모입니다. 머지되거나 닫혀도 직접 뺄 때까지 남습니다.")
            }
            .frame(maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(rows, id: \.saved.key) { row in
                        if let pr = row.pr {
                            MyTabRow(pr: pr) { PRRow(pr: pr) { model.clickExtraSearchPR(pr) } }
                        } else {
                            PendingSavedRow(item: row.saved)
                        }
                    }
                }
                .listCopyToastLayer(model.listCopyNotice)
                .padding(.vertical, 6)
            }
        }
    }
}

/// 아직 받지 못한 저장 항목 — 저장할 때의 제목으로 그린다. 누르면 받아서 연다.
private struct PendingSavedRow: View {
    @Environment(AppModel.self) private var model
    let item: SavedPR

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "bookmark.fill")
                .font(.caption2)
                .foregroundStyle(Color.accentColor)
            if let location = item.location {
                Text(verbatim: "#\(location.number)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text(item.title)
                .font(model.fonts.ui(delta: -1))
                .lineLimit(1)
            Spacer(minLength: 4)
            ProgressView().controlSize(.mini)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture { model.openSaved(item) }
        .contextMenu {
            Button("저장 취소") { model.removeSaved(key: item.key) }
        }
    }
}

/// Saved 탭 줄 하나의 겉 — 고른 표시·누르기·우클릭(저장·GitHub·복사).
private struct MyTabRow<Content: View>: View {
    @Environment(AppModel.self) private var model
    let pr: PullRequestInfo
    @ViewBuilder let content: () -> Content

    var body: some View {
        let isMarked = pr.id == model.selectedPRID
        content()
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(isMarked ? Color.accentColor.opacity(0.13) : .clear)
                    .overlay {
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(isMarked ? Color.accentColor.opacity(0.35) : .clear, lineWidth: 1)
                    }
            }
            .overlay(alignment: .leading) {
                if isMarked {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color.accentColor)
                        .frame(width: 3)
                        .padding(.vertical, 4)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { model.clickExtraSearchPR(pr) }
            .contextMenu {
                SaveMenuItem(pr: pr)
                // 예전 To review 맨 위 "내가 올린 PR" 묶음의 우클릭과 같은 일 — 열린 내 PR 이면 리뷰 요청 글을 만든다.
                if pr.viewerDidAuthor, pr.isOpen {
                    Button("Slack 리뷰 요청 메시지 만들기…") { model.slackRequest = SlackRequestDraft(prs: [pr]) }
                }
                Divider()
                Button {
                    if let url = pr.htmlURL(host: model.settings.githubHost) { NSWorkspace.shared.open(url) }
                } label: {
                    Label { Text(GitHubLink.title) } icon: { Image("GitHubMark") }
                }
                Button { model.copyFromList(.title, prs: [pr], anchor: pr) } label: {
                    Label("제목 복사", systemImage: "doc.on.doc")
                }
                Button { model.copyFromList(.link, prs: [pr], anchor: pr) } label: {
                    Label("링크 복사", systemImage: "link")
                }
            }
            .listCopyAnchor(model.listCopyNotice, for: pr.id)
            .padding(.horizontal, 6)
            .id(pr.id)
    }
}

/// 우클릭 메뉴의 저장 줄 — 목록 행·My 탭 행이 같이 쓴다.
struct SaveMenuItem: View {
    @Environment(AppModel.self) private var model
    let pr: PullRequestInfo

    var body: some View {
        if model.isSaved(pr) {
            Button { model.toggleSaved(pr) } label: { Label("저장 취소", systemImage: "bookmark.slash") }
        } else {
            Button { model.toggleSaved(pr) } label: { Label("저장", systemImage: "bookmark") }
        }
    }
}
