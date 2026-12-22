import SwiftUI

/// 다른 곳(My 탭 줄 · 목록 행 @me)에서 눌러 상세 대화의 한 글로 옮겨 왔을 때, 그 글 상자를 두 번 천천히 깜빡이고 사라지게
/// 하는 색 — "어디로 왔는지" 보이게(2026-12-21 사용자 결정: 2.8초 · 늘 파랑 · 옅게). 상자 바탕과 테두리를 같이 칠한다.
///
/// 11-05 에는 멘션으로 올 때 상자 전체를 깜빡이던 것을 글 안 @형광펜만 깜빡이게 바꿨다(상자가 칠해져 부른 자리가 묻혔다).
/// 그러자 @ 가 없는 내 리뷰·코멘트로 올 때는 아무것도 깜빡이지 않았다. 이번 것은 옅고 곧 사라져 형광펜이 같이 보인다.
enum ArrivalFlash {
    static let color = Color.blue
    /// 가장 짙을 때 바탕 진하기.
    static let fill = 0.14
    /// 가장 짙을 때 테두리 진하기.
    static let stroke = 0.36
    /// 두 번 켜고 끄는 걸음(초). 합이 2.8초다 — 마지막 꺼짐을 길게 둬 천천히 사라진다.
    static let steps: [(level: Double, seconds: Double)] = [(1, 0.56), (0, 0.56), (1, 0.62), (0, 1.06)]
}

/// 나를 부른 글로 옮겨 왔을 때 깜빡일 문단 — 그 글에서 @내 아이디가 처음 나오는 블록(`MyMentions.firstMentionBlockIndex`).
/// 스레드 전체가 아니라 그 문단으로 스크롤하고 그 문단만 깜빡인다(2026-12-21 사용자 결정 — 시안 B "멘션 문단만").
/// 색·빠르기는 글 상자 깜빡임(ArrivalFlash)과 같다.
///
/// 내 코멘트에 온 답글로 옮겨 왔을 때(종 탭의 Reply)는 @ 가 없어 가리킬 문단이 없다 — 스레드 안의 그 답글 하나를 통째로
/// 깜빡인다(`isWholeReply`).
struct MentionParagraphFocus: Equatable {
    /// 스레드면 그 안의 어느 글인지(`MyCommentReply.id` 꼴). 본문·코멘트·리뷰 글은 글이 하나라 nil.
    var replyID: String?
    /// 깜빡임 진하기(0~1).
    var level: Double
    /// 문단이 아니라 그 답글 전체를 깜빡이나.
    var isWholeReply = false
    /// 스크롤해 갈 자리. 한 번에 한 문단에만 단다(MarkdownText).
    static let anchorID = "mention-paragraph"
}

extension EnvironmentValues {
    /// 옮겨 온 글 상자의 깜빡임 진하기(0~1). 그 글에만 넘긴다(PRDetailView.focusMention).
    @Entry var arrivalFlash: Double = 0
    /// 나를 부른 문단으로 옮겨 오는 중이면 그 글에만 넘긴다. 스레드는 ThreadCard 가 그 답글에만 다시 넘긴다.
    @Entry var mentionParagraph: MentionParagraphFocus? = nil
}

extension View {
    /// 글 상자 모양에 맞춰 깜빡임 바탕·테두리를 얹는다. 누르기를 가로채지 않는다.
    func arrivalFlash(_ level: Double, cornerRadius: CGFloat, inset: EdgeInsets = EdgeInsets()) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: cornerRadius)
                .fill(ArrivalFlash.color.opacity(ArrivalFlash.fill * level))
                .overlay(RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(ArrivalFlash.color.opacity(ArrivalFlash.stroke * level), lineWidth: 1))
                .padding(inset)
                .allowsHitTesting(false)
        }
    }
}
