import SwiftUI
import PRayerCore

/// 목록 탭 줄의 "@me" — 나를 부른 글의 기록(MentionLog)을 목록 칸에 연다(2026-12-01 사용자 결정, 시안 B).
///
/// 11-23 에는 툴바 단추 → 팝오버(시안 A)로 만들었다. 팝오버는 좁고, 줄을 누르면 닫혀서 멘션을 차례로 훑기 불편했다.
/// 목록 칸에 열면 줄을 누를 때 오른쪽 상세가 그 PR 의 그 글로 가고, 목록은 그대로 남아 다음 줄을 이어 누를 수 있다.
///
/// 확인 안 한 수는 탭에 숫자로 단다 — 툴바 배지가 하던 일이다. 탭 줄이 아주 좁을 때만 "me" 를 빼고 @ 와 숫자만
/// 둔다(`compact`, PRListView.scopeTabs 가 폭을 보고 정한다).
struct MentionsTab: View {
    @Environment(AppModel.self) private var model
    var compact = false
    /// 탭 글자 크기 — 다른 탭과 같이 줄어든다(PRListView.tabRowStyle).
    var labelSize: CGFloat = 12

    var body: some View {
        // 눌러 두고 목록을 아직 안 바꿨으면 누른 탭이 먼저 고른 모양이 된다(AppModel+ListTab).
        let isSelected = model.shownListTab == .mentions
        let unread = model.unreadMentionCount
        return Button {
            model.switchListTab(to: .mentions)
        } label: {
            HStack(spacing: compact ? 3 : 4) {
                // 이름은 "@me" — 목록 행의 @me 칩·필터의 @me·개요의 "@me N ↓" 와 같은 말이다(2026-12-01 사용자 결정, 시안 C).
                // 처음엔 "@ Mentions" 였는데 길어서 기본 목록 폭에서 탭 글자를 다 줄여야 했다. 내 아이디(@sam-lee 같은)는
                // "그 사람의 PR" 로 읽히고 길이가 사람마다 달라 뺐다.
                if compact {
                    Image(systemName: "at")
                        .font(.system(size: labelSize - 1, weight: isSelected ? .semibold : .regular))
                } else {
                    Text(verbatim: MentionStyle.label)
                        .font(.system(size: labelSize, weight: isSelected ? .semibold : .regular))
                        .lineLimit(1)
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
            .padding(.horizontal, compact ? (labelSize <= 10 ? 5 : 6) : 8)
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
        .help(unread > 0 ? "나를 부른 글 — 확인 안 한 것 \(unread)건 (⌘4)" : "나를 부른 글 (⌘4)")
    }
}

/// @me 탭의 목록 칸. 머리 줄(확인 안 함 · 모두 확인) 아래에 새것부터 한 줄씩.
struct MentionListPane: View {
    @Environment(AppModel.self) private var model
    /// 마지막으로 누른 줄. 오른쪽 상세가 보여 주는 글이라 PR 목록의 고른 행처럼 테두리를 두른다.
    @State private var openedID: String?

    var body: some View {
        let records = model.mentionLog?.records ?? []
        VStack(spacing: 0) {
            header(unread: model.unreadMentionCount, total: records.count)
            Divider()
            if records.isEmpty {
                empty
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(records) { record in
                            MentionRow(record: record, isOpened: record.id == openedID) {
                                openedID = record.id
                                model.recordUsage(.mentionsRowOpen)
                                model.openMention(prKey: record.prKey, entryID: record.entryID)
                            }
                            .padding(.horizontal, 6)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
    }

    private func header(unread: Int, total: Int) -> some View {
        HStack(spacing: 6) {
            Text(unread > 0 ? "확인 안 함 \(unread) · 전체 \(total)" : "멘션 \(total)건")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            // 다 확인했으면 단추를 빼둔다 — 눌러도 할 일이 없다.
            if unread > 0 {
                Button("모두 확인") {
                    model.recordUsage(.mentionsMarkAll)
                    model.markAllMentionsRead()
                }
                    .buttonStyle(.link)
                    .font(.caption)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("아직 나를 부른 글이 없습니다", systemImage: "at")
        } description: {
            Text("켜 둔 레포의 PR 본문·코멘트·리뷰·코드 코멘트에서 나를 @멘션한 글을 여기에 모읍니다. 알림을 꺼도 쌓입니다.")
        }
        .frame(maxHeight: .infinity)
    }
}

/// 기록 한 줄 — 누가·어디서·언제, 어느 PR, 멘션 자리부터의 미리보기. 누르면 그 글로 가고 확인한 것이 된다.
///
/// 끝난 PR 은 줄 전체를 상태색으로 옅게 칠하고 제목 옆에 같은 색 칩을 단다 — 머지 보라·닫힘 빨강(시안 1-B, 바탕 10%,
/// 2026-12-01 사용자 결정). 목록 행의 Merged·Closed 태그와 같은 색이다. 확인 안 함은 바탕이 아니라 왼쪽 파란 점이다 —
/// 11-23 에는 옅은 남색 바탕이었는데, 머지된 줄의 보라 바탕과 거의 같은 색이라 둘이 겹치면 가를 수 없다.
struct MentionRow: View {
    @Environment(AppModel.self) private var model
    let record: MentionRecord
    /// 오른쪽 상세가 지금 이 글을 보여 주는가.
    var isOpened = false
    let action: () -> Void

    @State private var isHovering = false

    /// 끝난 PR 줄의 바탕 진하기(시안 1-B 를 사용자가 슬라이더로 고른 값).
    static let doneRowOpacity = 0.10

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 6) {
                Circle()
                    .fill(record.isRead ? Color.clear : Color.accentColor)
                    .frame(width: 6, height: 6)
                    .padding(.top, 8)
                    .accessibilityLabel(record.isRead ? "" : "확인 안 함")
                Avatar(login: record.author, name: model.settings.displayName(record.author), size: 22)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(model.settings.displayName(record.author))
                            .font(model.fonts.ui(delta: -1, weight: .semibold))
                            .lineLimit(1)
                        Text(placeLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 6)
                        Text(RelativeTime.compact(record.at))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 5) {
                        Text(verbatim: "#\(record.prNumber)")
                            .foregroundStyle(.secondary)
                        Text(record.prTitle)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if let state = doneState {
                            stateChip(state)
                        }
                    }
                    .font(model.fonts.ui(delta: -1))
                    Text(MentionStyle.highlighted(record.excerpt, viewer: model.githubAccount?.login))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.leading, 6)
            .padding(.trailing, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background)
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isOpened ? Color.accentColor.opacity(0.35) : .clear, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("이 글로 가기")
        .contextMenu {
            if record.isRead {
                Button("확인 안 함으로 표시") { model.markMentionUnread(record.id) }
            } else {
                Button("확인함으로 표시") { model.markMentionsRead(prKey: record.prKey, entryID: record.entryID) }
            }
        }
    }

    /// 끝난 PR 은 상태색, 열린 PR 은 바탕 없음. 마우스를 올리면 그 위에 옅은 회색을 한 겹 더한다.
    private var background: some View {
        ZStack {
            if let state = doneState {
                state.color.opacity(Self.doneRowOpacity)
            }
            if isHovering { Color.primary.opacity(0.05) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func stateChip(_ state: DoneState) -> some View {
        HStack(spacing: 3) {
            Image(systemName: state.symbol)
                .font(.system(size: 9, weight: .semibold))
            Text(state.label)
                .font(.caption2)
                .lineLimit(1)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 1)
        .foregroundStyle(state.color)
        .background(state.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
        .fixedSize()
    }

    private var placeLabel: String {
        switch record.place {
        case .body: return "PR 본문"
        case .comment: return "코멘트"
        case .review: return "리뷰"
        case .codeComment:
            guard let path = record.path else { return "코드 코멘트" }
            let file = (path as NSString).lastPathComponent
            return record.line.map { "코드 코멘트 · \(file):\($0)" } ?? "코드 코멘트 · \(file)"
        }
    }

    /// 끝난 PR 의 모양. 열린 PR 은 nil — 대부분이 열린 PR 이라 줄마다 붙이면 같은 말이 선다.
    private var doneState: DoneState? {
        switch record.prState {
        case "MERGED": return .merged
        case "CLOSED": return .closed
        default: return nil
        }
    }

    /// 머지 보라·닫힘 빨강 — 목록 행의 Merged·Closed 태그(PRRow.statusTags)와 같은 색.
    enum DoneState {
        case merged, closed

        var label: String { self == .merged ? "머지됨" : "닫힘" }
        var color: Color { self == .merged ? .purple : .red }
        var symbol: String { self == .merged ? "arrow.triangle.merge" : "xmark.circle" }
    }
}
