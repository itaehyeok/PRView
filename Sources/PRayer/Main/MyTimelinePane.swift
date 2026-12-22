import SwiftUI
import AppKit
import PRayerCore

/// My 탭의 목록 — 나를 부른 글과 내가 한 일을 한 줄기로, 날마다 묶어서(시안 A, 2026-12-21 사용자 결정).
/// 늘 둘 다 본다(위 칩은 12-21 에 뺐다). 남이 나에게 쓴 글은 앞자리 진한 남색 원과 남색
/// "Mention"·"Reply" 로 가른다(MentionRow).
/// 같은 PR 에서 두 번 했으면 두 줄이다. 줄을 누르면 그 PR 의 개요 탭에서 그 글로 간다.
struct MyTimelinePane: View {
    @Environment(AppModel.self) private var model
    /// 마지막으로 누른 줄. 오른쪽 상세가 보여 주는 글이라 테두리를 두른다.
    @State private var openedID: String?

    var body: some View {
        let items = MyTimeline.items(mentions: model.mentionLog?.records ?? [],
                                     activity: model.activityLog?.records ?? [])
        Group {
            if items.isEmpty {
                ContentUnavailableView {
                    Label("아직 기록이 없습니다", systemImage: "clock.arrow.circlepath")
                } description: {
                    Text("켜 둔 레포에서 나를 @멘션한 글과 내 코멘트에 온 답글, 내가 남의 PR 에 남긴 Approve·리뷰·코멘트를 시간순으로 모읍니다.")
                }
                .frame(maxHeight: .infinity)
            } else {
                list(items)
            }
        }
        .task { await model.refreshActivityIfStale() }
    }

    private func list(_ items: [MyTimelineItem]) -> some View {
        ScrollView {
            // 지연 스택(LazyVStack)을 쓰지 않는다 — All 을 위아래로 스크롤하다 앱이 멈췄다(2026-12-21 실측: CPU 100%, 메인
            // 스레드가 `GraphHost.flushTransactions` 안에서 `AllItemsPhaseMutation` → `LazySubviewPlacements` 배치를 끝없이
            // 되풀이). PR 목록(PRListView, 10-30)·변경 파일 탭(DiffView `rowPageSize`, 10-21)이 겪은 것과 같은 순환이다.
            // 멘션 줄과 내가 한 일 줄은 높이가 달라(글 첫머리 줄 수·코드 코멘트 자리) 지연 스택의 높이 추정이 훑을 때마다
            // 바뀌었다(같은 목록이 6,691~9,105pt). 기록은 많아야 멘션 300 + 내가 한 일 500, 보통 수십 줄이라 다 그려도 된다.
            // 그래서 날짜 머리는 위에 붙어 있지 않고 목록과 같이 올라간다(일반 스택에는 머리 고정이 없다).
            VStack(alignment: .leading, spacing: 2) {
                ForEach(MyTimeline.days(items), id: \.day) { group in
                    Section {
                        ForEach(group.items) { item in
                            row(item)
                                .padding(.horizontal, 6)
                        }
                    } header: {
                        dayHeader(group.day)
                    }
                }
            }
            .padding(.bottom, 6)
        }
        .task {
            // `PRAYER_DEBUG_LIST_SWEEP`(DebugLaunch) — 이 목록을 위아래로 훑어 레이아웃 루프에 걸리는지 본다. 배포판은 늘 nil.
            if let step = DebugLaunch.listSweep {
                await DebugScrollSweep.run(step: step, keyToggles: DebugLaunch.sweepKeyToggles, target: .list)
            }
        }
    }

    @ViewBuilder
    private func row(_ item: MyTimelineItem) -> some View {
        switch item {
        case .mention(let record):
            MentionRow(record: record, isOpened: item.id == openedID) {
                openedID = item.id
                model.recordUsage(.mentionsRowOpen)
                model.openMention(prKey: record.prKey, entryID: record.entryID, replyID: record.replyID)
            }
        case .activity(let record):
            MyActivityRow(record: record, isOpened: item.id == openedID) {
                openedID = item.id
                model.recordUsage(.activityRowOpen)
                model.openActivity(record)
            }
        }
    }

    private func dayHeader(_ day: Date) -> some View {
        Text(Self.dayLabel(day))
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(.bar)
    }

    static func dayLabel(_ day: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        if calendar.isDate(day, inSameDayAs: now) { return "오늘" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(day, inSameDayAs: yesterday) {
            return "어제"
        }
        let year = calendar.component(.year, from: day)
        let prefix = year == calendar.component(.year, from: now) ? "" : "\(year)년 "
        let weekday = day.formatted(Date.FormatStyle(locale: Locale(identifier: "ko_KR")).weekday(.abbreviated))
        return "\(prefix)\(calendar.component(.month, from: day))월 \(calendar.component(.day, from: day))일 (\(weekday))"
    }

    /// "owner/repo#123" → 그 PR 의 GitHub 주소. 한 줄기의 두 줄(멘션·내가 한 일)이 우클릭 메뉴에서 같이 쓴다.
    static func githubURL(prKey: String, host: String) -> URL? {
        let parts = prKey.split(separator: "#")
        guard parts.count == 2 else { return nil }
        return URL(string: "https://\(host)/\(parts[0])/pull/\(parts[1])")
    }
}

/// 한 줄기 줄의 마우스 올림 바탕. 올림 상태를 이 수식어만 들고 있어, 스크롤하며 커서 아래로 줄이 지나가도 줄 본문은
/// 다시 돌지 않는다 — 일반 스택(VStack)에서는 줄 본문이 다시 돌면 목록 전체를 다시 잰다(PR 목록 `HoverReveal` 과 같은 까닭).
struct MyTimelineHoverBackground: ViewModifier {
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(isHovering ? Color.primary.opacity(0.05) : .clear)
            }
            .onHover { isHovering = $0 }
    }
}

/// 한 줄기 줄의 앞자리 — 확인 안 함 점 자리를 내가 한 일 줄도 비워 두어, 아이콘과 글이 두 줄에서 같은 세로줄에 선다.
enum MyTimelineRowLayout {
    static let dotSlot: CGFloat = 6
    static let spacing: CGFloat = 6
    static let leading: CGFloat = 8
}

/// 한 줄기 줄 하나의 모양 — 두 줄(시안 C, 2026-12-21 사용자 결정). 첫 줄은 PR 제목(앞의 [..] 태그는 뗀다)·#번호·시각,
/// 둘째 줄은 무슨 일인지 한마디(멘션 "Mention" · 내 줄 "Approved"), 일마다 색이 다르다.
/// 예전엔 세 줄이었다 — 한 일 옆 자리(코드 코멘트 · 파일:줄), 머지됨 칩, 글 첫머리 두 줄까지. 사용자가 "한 셀에 내용이 너무
/// 많다"고 해 뺐다. 글 첫머리는 마우스를 올리면 뜨고(help), 나머지는 누르면 오른쪽 상세에서 본다.
struct MyTimelineRowBody<Lead: View, Detail: View>: View {
    @Environment(AppModel.self) private var model
    let title: String
    let number: Int
    let at: Date
    @ViewBuilder let lead: Lead
    @ViewBuilder let detail: Detail

    var body: some View {
        HStack(alignment: .top, spacing: MyTimelineRowLayout.spacing) {
            lead
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(PRTitleTags.stripped(title))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(verbatim: "#\(number)")
                        .foregroundStyle(.secondary)
                        .fixedSize()
                    Spacer(minLength: 6)
                    Text(at.formatted(date: .omitted, time: .shortened))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
                .font(model.fonts.ui(delta: -1))
                detail
                    .font(.caption)
                    .lineLimit(1)
            }
        }
    }
}

/// 내가 한 일 한 줄 — 어느 PR 에 무엇을 했나(Approved · Commented …). 멘션 줄과 같이 바탕은 칠하지 않는다.
struct MyActivityRow: View {
    @Environment(AppModel.self) private var model
    let record: ActivityRecord
    var isOpened = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MyTimelineRowBody(title: record.prTitle, number: record.prNumber, at: record.at) {
                Color.clear
                    .frame(width: MyTimelineRowLayout.dotSlot, height: 6)
                Image(systemName: style.symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(style.color)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(style.color.opacity(0.15)))
            } detail: {
                Text(style.label)
                    .fontWeight(.medium)
                    .foregroundStyle(style.color)
            }
            .padding(.leading, MyTimelineRowLayout.leading)
            .padding(.trailing, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(MyTimelineHoverBackground())
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isOpened ? Color.accentColor.opacity(0.35) : .clear, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(record.excerpt.isEmpty ? "이 리뷰·코멘트로 가기" : record.excerpt)
        .contextMenu {
            Button {
                if let url = MyTimelinePane.githubURL(prKey: record.prKey, host: model.settings.githubHost) {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Label { Text(GitHubLink.title) } icon: { Image("GitHubMark") }
            }
        }
    }

    private struct Style {
        let label: String
        let symbol: String
        let color: Color
    }

    private var style: Style {
        switch record.action {
        case .approved: return Style(label: "Approved", symbol: "checkmark", color: .green)
        case .changesRequested: return Style(label: "Changes requested", symbol: "exclamationmark", color: .orange)
        // 셋(Approved 초록 · Commented 파랑 · 멘션 남색)이 서로 다른 색이다(2026-12-21 사용자 결정). 파랑은 목록 행
        // "You commented" 칩과 같은 색.
        case .commented, .comment: return Style(label: "Commented", symbol: "text.bubble", color: .blue)
        case .dismissed: return Style(label: "Dismissed", symbol: "xmark", color: .secondary)
        }
    }
}
