import SwiftUI
import AppKit
import PRayerCore

/// My 탭의 목록 — 나를 부른 글과 내가 한 일을 한 줄기로, 날마다 묶어서(시안 A, 2026-12-21 사용자 결정).
/// 위 칩(All · @me · Mine, MyTabPane)으로 한쪽만 볼 수 있다. 멘션 줄은 앞자리 아바타와 시각 옆 @me 칩으로 가른다(MentionRow, 시안 H).
/// 같은 PR 에서 두 번 했으면 두 줄이다. 줄을 누르면 그 PR 의 개요 탭에서 그 글로 간다.
struct MyTimelinePane: View {
    @Environment(AppModel.self) private var model
    /// 마지막으로 누른 줄. 오른쪽 상세가 보여 주는 글이라 테두리를 두른다.
    @State private var openedID: String?

    var body: some View {
        let filter = model.myFilter
        let items = MyTimeline.items(mentions: model.mentionLog?.records ?? [],
                                     activity: model.activityLog?.records ?? [],
                                     filter: filter)
        Group {
            if items.isEmpty {
                empty(filter)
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
                model.openMention(prKey: record.prKey, entryID: record.entryID)
            }
        case .activity(let record):
            MyActivityRow(record: record, isOpened: item.id == openedID) {
                openedID = item.id
                model.recordUsage(.activityRowOpen)
                model.openActivity(record)
            }
        }
    }

    @ViewBuilder
    private func empty(_ filter: MyTimelineFilter) -> some View {
        switch filter {
        case .all:
            ContentUnavailableView {
                Label("아직 기록이 없습니다", systemImage: "clock.arrow.circlepath")
            } description: {
                Text("켜 둔 레포에서 나를 @멘션한 글과, 내가 남의 PR 에 남긴 Approve·리뷰·코멘트를 시간순으로 모읍니다.")
            }
            .frame(maxHeight: .infinity)
        case .mentions:
            ContentUnavailableView {
                Label("아직 나를 부른 글이 없습니다", systemImage: "at")
            } description: {
                Text("켜 둔 레포의 PR 본문·코멘트·리뷰·코드 코멘트에서 나를 @멘션한 글을 여기에 모읍니다. 알림을 꺼도 쌓입니다.")
            }
            .frame(maxHeight: .infinity)
        case .mine:
            ContentUnavailableView {
                Label("아직 내가 남긴 기록이 없습니다", systemImage: "clock.arrow.circlepath")
            } description: {
                Text("켜 둔 레포에서 남의 PR 에 남긴 Approve·리뷰·코멘트를 시간순으로 모읍니다. GitHub 웹에서 한 것도 들어옵니다.")
            }
            .frame(maxHeight: .infinity)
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

/// 한 줄기 줄의 앞자리 — 확인 안 함 점 자리를 내가 한 일 줄도 비워 두어, 아바타·아이콘과 글이 두 줄에서 같은 세로줄에 선다.
enum MyTimelineRowLayout {
    static let dotSlot: CGFloat = 6
    static let spacing: CGFloat = 6
    static let leading: CGFloat = 8
}

/// 내가 한 일 한 줄 — 한 일·자리·시각, 어느 PR, 내가 쓴 글의 첫머리. 멘션 줄과 같이 바탕은 칠하지 않는다.
struct MyActivityRow: View {
    @Environment(AppModel.self) private var model
    let record: ActivityRecord
    var isOpened = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: MyTimelineRowLayout.spacing) {
                Color.clear
                    .frame(width: MyTimelineRowLayout.dotSlot, height: 6)
                Image(systemName: style.symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(style.color)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(style.color.opacity(0.15)))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(style.label)
                            .font(model.fonts.ui(delta: -1, weight: .semibold))
                            .lineLimit(1)
                        if let place = placeLabel {
                            Text(place)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer(minLength: 6)
                        Text(record.at.formatted(date: .omitted, time: .shortened))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 5) {
                        Text(verbatim: "#\(record.prNumber)")
                            .foregroundStyle(.secondary)
                        Text(record.prTitle)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if let state = MentionRow.DoneState(prState: record.prState) {
                            state.chip
                        }
                    }
                    .font(model.fonts.ui(delta: -1))
                    if !record.excerpt.isEmpty {
                        Text(record.excerpt)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.leading, MyTimelineRowLayout.leading)
            .padding(.trailing, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(MyTimelineHoverBackground())
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isOpened ? Color.accentColor.opacity(0.35) : .clear, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("이 리뷰·코멘트로 가기")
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
        case .commented, .comment: return Style(label: "Commented", symbol: "text.bubble", color: .secondary)
        case .dismissed: return Style(label: "Dismissed", symbol: "xmark", color: .secondary)
        }
    }

    /// 한 일 옆의 자리 — 어디에 무엇을 남겼나.
    private var placeLabel: String? {
        let file = record.path.map { ($0 as NSString).lastPathComponent }
        let spot = file.map { name in record.line.map { "\(name):\($0)" } ?? name }
        let code: String? = {
            guard record.codeComments > 0 else { return nil }
            if record.isReply { return record.codeComments == 1 ? "코드 답글" : "코드 답글 \(record.codeComments)" }
            return record.codeComments == 1 ? "코드 코멘트" : "코드 코멘트 \(record.codeComments)"
        }()
        switch record.action {
        case .comment:
            return "개요 코멘트"
        case .dismissed:
            return "무효가 된 리뷰"
        case .commented where record.excerpt.isEmpty == false && code == nil:
            return "리뷰"
        default:
            guard let code else { return nil }
            return [code, spot].compactMap { $0 }.joined(separator: " · ")
        }
    }
}
