import SwiftUI
import PRayerCore

/// 리뷰 전(Not reviewed) PR 행에 마우스를 올리면 시각 자리에 뜨는 버튼 둘. 누르면 PR 을 열지 않고 그 자리에서 리뷰를 건다
/// (시안 G, 2026-11-03 사용자 결정). 예전에는 목록에서 리뷰를 시작하려면 눈에 안 보이는 우클릭 메뉴를 쓰거나 PR 을 열어
/// AI 리뷰 탭의 카드까지 가야 했다.
///
/// 칩에 마우스를 올리면 말풍선이 뜨는 안(시안 A)을 먼저 써 봤는데, 기다리게 하면 굼뜨고 바로 띄우면 목록을 훑을 때마다
/// 튀었다. 행 안의 작은 버튼이라 기다릴 것도 튈 것도 없고, 누를 자리가 칩보다 넓다.
///
/// - 같이 고른 행이 여럿이어도 이 버튼은 이 PR 하나만 리뷰한다(우클릭 메뉴는 고른 것 전부 — reviewFromList).
/// - 시작은 우클릭 메뉴와 같은 `reviewNow` 라서 첫 클론 확인·변경이 많을 때의 리뷰 전 창이 그대로 걸린다.
/// - 버튼이 행의 누르기를 가져가므로 버튼을 눌러도 행은 고르지 않는다 — 리뷰가 걸리면 이 자리에 진행 알약(RowQueuePill)이 뜬다.
struct RowReviewButtons: View {
    @Environment(AppModel.self) private var model
    let pr: PullRequestInfo
    /// 좁은 목록에서 "전체 리뷰" 를 "전체" 로 줄인다 — 번호가 밀려 두 줄로 접히지 않게(목록 행의 RowTrailingSlot 이 자리를 보고 고른다).
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            // 전체 리뷰를 앞에 둔다 — 더 꼼꼼한 쪽이다(우클릭 메뉴·리뷰 전 카드와 같은 순서). diff 는 폭을 아끼려고 아이콘을 뺐다.
            button(.worktree, title: compact ? "전체" : "전체 리뷰", showsSymbol: true)
            button(.diff, title: "diff", showsSymbol: false)
        }
        .fixedSize()
    }

    private func button(_ launch: ReviewLaunch, title: String, showsSymbol: Bool) -> some View {
        Button {
            model.recordUsage(.reviewFromRow)
            model.reviewNow(pr: pr, deep: launch == .worktree)
        } label: {
            HStack(spacing: 3) {
                if showsSymbol {
                    Image(systemName: launch.symbol)
                        .font(.system(size: 9))
                }
                Text(title)
                    .font(.caption2.weight(.medium))
            }
        }
        .buttonStyle(RowReviewButtonStyle())
        // 마우스를 올려야 보이는 버튼인데 안 보일 때도 행에 그려 둔다(RowTrailingSlot) — 키보드 탐색이 안 보이는 버튼에 머물지 않게
        // 초점을 받지 않는다.
        .focusable(false)
        // 무엇이 다른지·어느 모델로 도는지·어디에 남는지는 버튼에 다 못 적어 툴팁으로(리뷰 전 카드와 같은 말).
        .help("\(launch.cardPoints.first?.text ?? "") · \(model.reviewModelLabel(model.reviewModelChoice(for: pr))) · 초안만 이 맥에 만듭니다")
    }
}

/// 행에 마우스를 올리면 시각 자리 맨 오른쪽에 뜨는 Save 단추(시안 C, 2026-12-18 사용자 결정). 리뷰 단추와 같은 모양이다.
/// 넣으면 Saved 탭에 모이고, 넣은 동안은 "Saved" 로 바뀌어 다시 누르면 뺀다. 행의 누르기는 가져가므로 눌러도 행을 고르지 않는다.
struct RowSaveButton: View {
    @Environment(AppModel.self) private var model
    let pr: PullRequestInfo

    var body: some View {
        let saved = model.isSaved(pr)
        Button {
            model.toggleSaved(pr)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: saved ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 9))
                Text(saved ? "Saved" : "Save")
                    .font(.caption2.weight(.medium))
            }
        }
        .buttonStyle(RowReviewButtonStyle())
        .focusable(false)
        .help(saved ? "저장 취소 — Saved 탭에서 뺍니다" : "저장 — Saved 탭에 모읍니다")
        .fixedSize()
    }
}

/// 리뷰가 도는 중이거나 큐에서 기다리는 PR 행의 진행 알약(RowQueuePill)에 마우스를 올리면 같은 자리에 뜨는 취소 버튼.
/// 행 어디에 올려도 뜨던 것을 알약에 올릴 때만으로 좁혔다(2026-12-01 사용자 결정). 우클릭 메뉴의 "리뷰 취소" 와
/// 같은 일을 한다 — 우클릭은 눈에 안 보여서, 리뷰를 건 자리에서 바로 거둘 수 있게 했다(사용자, 2026-11-03).
/// 확인은 묻지 않는다 — 초안은 리뷰가 끝나야 저장되므로 취소해서 잃는 것은 그때까지 쓴 토큰뿐이고, 전에 만든 초안은
/// 그대로 남는다(우클릭 취소와 같다).
struct RowCancelReviewButton: View {
    @Environment(AppModel.self) private var model
    let jobID: String
    let isQueued: Bool
    /// 전체 리뷰인가. 행 알약(RowQueuePill)은 전체·diff 를 가르지 않으므로 무엇을 걸었는지는 이 버튼의 툴팁에만 남긴다.
    let deep: Bool
    /// 좁은 목록에서 "리뷰 취소" 를 "취소" 로 줄인다(RowReviewButtons.compact 와 같다).
    var compact = false

    var body: some View {
        Button {
            model.cancel(jobID: jobID)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .semibold))
                Text(compact ? "취소" : "리뷰 취소")
                    .font(.caption2.weight(.medium))
            }
        }
        .buttonStyle(RowReviewButtonStyle(tint: .red))
        // 안 보일 때도 행에 그려 두는 버튼이라 초점을 받지 않는다(RowReviewButtons 와 같다).
        .focusable(false)
        .fixedSize()
        .help(isQueued ? "\(kind)를 큐에서 뺍니다 — 아직 시작하지 않았습니다" : "\(kind)를 멈춥니다 — 이번 리뷰의 초안은 만들어지지 않습니다")
    }

    private var kind: String { deep ? "전체 리뷰" : "diff 리뷰" }
}

/// 목록 행 오른쪽 자리(RowTrailingSlot)에 그릴 리뷰 진행. PRRow 가 그 PR 의 잡과 큐 자리를 보고 만든다.
enum RowQueueStatus: Equatable {
    /// 돌고 있다 — 시작한 때부터 흐른 시간을 센다.
    case running(since: Date)
    /// 돌기 시작했는데 그 레포의 PR 스냅샷을 처음 받는 중이다(전체 리뷰, 레포마다 한 번) — 클론 진행(0…1, `ReviewJob.cloneFraction`).
    case cloning(fraction: Double)
    /// 기다린다 — 도는 잡을 1번째로 세어, 지금 걸린 잡(도는 것 + 기다리는 것) `total` 개 가운데 몇 번째인가(`AppModel.queueSpot`).
    case queued(position: Int, total: Int)
    /// 방금 끝났다 — `until` 까지 "Done" 을 보이고 시각으로 돌아간다. 알약이 사라지기만 하면 끝났는지 취소됐는지 갈리지 않는다.
    case finished(until: Date)

    /// "Done" 을 얼마나 남기나. 왼쪽 칩이 판정으로 바뀌는 것을 같이 볼 만큼만.
    static let doneLinger: TimeInterval = 2

    /// 알약(RowQueuePill)으로 그리는가 — 도는 중·기다리는 중. 끝남은 알약 없이 "Done" 글자다.
    var drawsPill: Bool {
        if case .finished = self { return false }
        return true
    }
}

/// 리뷰를 건 PR 행의 시각 자리에 늘 떠 있는 알약. 도는 중이면 "◌ Reviewing · 1:24", 기다리면 "⏳ Queued · 2 of 3"
/// (시안 A2 + 문구 E4, 2026-11-30 사용자 결정).
///
/// 예전에는 왼쪽 상태 칩이 Reviewing 으로 바뀌었고 몇 번째로 기다리는지는 어디에도 없었다. 리뷰를 건 자리(전체 리뷰·diff
/// 버튼)에서 바로 보이게 옮기고, 앞 리뷰가 끝날 때마다 순번이 하나씩 줄어드는 것이 보이게 했다.
/// - 도는 중과 기다리는 중은 같은 틀(아이콘 · 글자 · 값)에 같은 파랑, 진하기와 테두리만 다르다 — 차례가 오면 옅은 알약이
///   그 자리에서 진해지며 테두리를 두른다.
/// - 전체 리뷰·diff 는 가르지 않는다(사용자 결정). 무엇을 걸었는지는 취소 버튼 툴팁에 있다.
/// - 순번에 "#" 를 쓰지 않는다 — 바로 옆 PR 번호(#128)로 읽힌다.
/// - PR 스냅샷을 처음 받는 동안은 "Cloning · 45%" 로 시작해 "Reviewing · 0:42" 로 이어진다. 예전에는 왼쪽 칩이 "Cloning 45%"
///   로 바뀌어 알약과 두 곳에 진행이 떴다(2026-11-30 사용자 결정으로 알약 한 곳에).
/// - 알약에 마우스를 올리면 감추고 취소 버튼을 띄우므로(RowTrailingSlot) 알약에는 툴팁을 달지 않는다 — 떠도 볼 수 없다.
struct RowQueuePill: View {
    let status: RowQueueStatus
    /// 좁은 목록에서는 "Reviewing"·"Queued" 를 빼고 아이콘과 값만 둔다(RowTrailingSlot 이 자리를 보고 고른다).
    var compact = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5)
        HStack(spacing: 3) {
            icon
                .frame(width: 10, height: 10)
            if !compact {
                Text(verbatim: label)
                    .fontWeight(.medium)
                Text(verbatim: "·")
            }
            value
                .monospacedDigit()
        }
        .font(.caption2)
        .lineLimit(1)
        // 여백·높이는 행 버튼(RowReviewButtonStyle)과 같다 — 마우스를 올려 취소 버튼으로 바뀌어도 자리가 흔들리지 않는다.
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .foregroundStyle(Color.blue.opacity(isRunning ? 1 : 0.78))
        // 도는 중은 예전 Reviewing 칩과 같은 파랑·진하기(BadgeChip 연한 칩) + 테두리, 기다리는 중은 같은 파랑을 옅게 깐 바탕만
        // (시안 1안, 2026-12-01 사용자 결정). 예전 기다리는 중은 바탕 없는 회색 테두리라 흰 칸으로 보였고, 안 누른 행 버튼과도
        // 모양이 같았다.
        .background(shape.fill(Color.blue.opacity(isRunning ? 0.14 : 0.06)))
        .overlay(shape.strokeBorder(Color.blue.opacity(isRunning ? 0.35 : 0), lineWidth: 0.5))
        .fixedSize()
        .animation(.easeOut(duration: 0.35), value: status)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// 도는 중인가 — 클론도 리뷰가 돌기 시작한 뒤의 단계라 같은 파랑이다.
    private var isRunning: Bool {
        switch status {
        case .running, .cloning: return true
        case .queued, .finished: return false
        }
    }

    private var label: String {
        switch status {
        case .running: return "Reviewing"
        case .cloning: return "Cloning"
        case .queued, .finished: return "Queued"
        }
    }

    private static func percent(_ fraction: Double) -> Int { Int((fraction * 100).rounded()) }

    @ViewBuilder
    private var icon: some View {
        if isRunning {
            ReviewSpinner()
                .frame(width: 9, height: 9)
        } else {
            Image(systemName: "hourglass")
                .font(.system(size: 9))
        }
    }

    @ViewBuilder
    private var value: some View {
        switch status {
        case .running(let since):
            // 1초마다 — 도는 잡은 하나뿐이라 행 하나만 다시 그린다.
            TimelineView(.periodic(from: since, by: 1)) { context in
                Text(verbatim: Self.elapsed(context.date.timeIntervalSince(since)))
            }
        case .cloning(let fraction):
            Text(verbatim: "\(Self.percent(fraction))%")
                .contentTransition(.numericText())
        case .queued(let position, let total):
            // 앞 리뷰가 끝나 순번이 줄면 숫자가 굴러 내려간다.
            Text(verbatim: "\(position) of \(total)")
                .contentTransition(.numericText(countsDown: true))
        case .finished:
            EmptyView()
        }
    }

    private var accessibilityText: String {
        switch status {
        case .running(let since): return "리뷰 중, \(Self.elapsed(Date().timeIntervalSince(since))) 지남"
        case .cloning(let fraction): return "리뷰 준비, PR 스냅샷 클론 \(Self.percent(fraction))%"
        case .queued(let position, let total): return "리뷰 대기, \(total)개 중 \(position)번째"
        case .finished: return "리뷰 끝남"
        }
    }

    /// "0:07" · "12:34" · "1:02:03".
    static func elapsed(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let hours = total / 3600, minutes = total / 60 % 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }
}

/// 리뷰가 방금 끝난 행의 시각 자리에 잠깐 뜨는 "✓ Done"(RowQueueStatus.finished).
struct RowDoneLabel: View {
    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "checkmark")
                .font(.system(size: 8, weight: .semibold))
            Text(verbatim: "Done")
                .font(.caption2.weight(.medium))
        }
        .foregroundStyle(.green)
        .lineLimit(1)
        .fixedSize()
    }
}

/// 행 버튼 모양. 평소엔 회색 테두리만, 올리면 `tint` 색 — 행 안에서 시각 글자 자리를 차지하므로 튀지 않게 옅게 그린다.
/// 높이는 상태 칩보다 낮게 둬서 버튼이 떠도 행 높이가 바뀌지 않는다.
private struct RowReviewButtonStyle: ButtonStyle {
    var tint: Color = .accentColor

    func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration, tint: tint)
    }

    private struct Styled: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color
        @State private var isHovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 5)
            configuration.label
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .foregroundStyle(isHovering ? tint : Color.secondary)
                .background(shape.fill(tint.opacity(configuration.isPressed ? 0.22 : (isHovering ? 0.12 : 0))))
                .overlay(shape.strokeBorder(isHovering ? tint.opacity(0.55) : Color.primary.opacity(0.18),
                                            lineWidth: 0.5))
                .contentShape(shape)
                .onHover { isHovering = $0 }
        }
    }
}
