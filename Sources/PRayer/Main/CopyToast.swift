import AppKit
import PRayerCore
import SwiftUI

/// PR 제목·링크 복사. 상세 제목 줄의 Copy 메뉴(PRTitleLine)와 목록 우클릭 메뉴가 같이 쓴다 — 둘이 다른 글을 복사하면
/// 같은 "제목 복사" 가 자리마다 다른 것을 붙여 넣는다.
enum PRCopy {
    enum Kind { case title, link }

    /// 제목은 번호까지 — 붙여 넣은 곳에서 어느 PR 인지 바로 알 수 있다.
    static func title(_ pr: PullRequestInfo) -> String { "#\(pr.number) \(pr.title)" }

    /// 설정의 GitHub 호스트(엔터프라이즈 포함)를 따른다.
    static func link(_ pr: PullRequestInfo, host: String) -> String? { pr.htmlURL(host: host)?.absoluteString }

    static func write(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// 목록 우클릭으로 복사한 뒤 우클릭한 행 아래에 띄울 토스트 내용(AppModel.copyFromList).
struct ListCopyNotice: Equatable {
    /// 토스트를 붙일 행 — 여럿을 같이 골랐어도 우클릭한 그 행 아래에 띄운다.
    let anchorID: PullRequestInfo.ID
    let kind: PRCopy.Kind
    let count: Int
    /// 토스트에 보일 글. 복사한 글과 같되, 여럿이면 앞 몇 줄만 보이고 나머지는 "외 N개" 로 줄인다.
    let shown: String
    let fades: Bool
    /// 고를 때마다 늘어 토스트를 새로 만든다 — 떠 있는 채로 다시 골라도 처음부터 다시 옅어진다.
    let serial: Int

    var headline: String {
        let what = kind == .title ? "제목" : "링크"
        return count > 1 ? "\(what) \(count)개를 복사했어요" : "\(what)\(kind == .title ? "을" : "를") 복사했어요"
    }
}

/// 우클릭으로 복사한 행의 자리. 토스트는 행 안이 아니라 목록 위 한 겹에 그린다(listCopyToastLayer).
struct ListCopyAnchorKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// 우클릭으로 복사한 행이면 그 자리를 알린다.
    func listCopyAnchor(_ notice: ListCopyNotice?, for id: PullRequestInfo.ID) -> some View {
        anchorPreference(key: ListCopyAnchorKey.self, value: .bounds) { notice?.anchorID == id ? $0 : nil }
    }

    /// 목록 스택 위에 복사 토스트를 그린다 — 알린 행 바로 아래, 행 폭 안에서 오른쪽에 붙여(시안 A). 자리를 차지하지 않아
    /// 목록이 밀리지 않는다. 행 안에 overlay 로 그리면 행 펼침 전환의 가림막(RowUnfold 의 mask)이 행 밖을 잘라 하나도
    /// 보이지 않았다(실측) — 그래서 행은 자리만 알리고 그리기는 스택이 맡는다. 스택 위라 아래 행에 가리지도 않는다.
    func listCopyToastLayer(_ notice: ListCopyNotice?) -> some View {
        overlayPreferenceValue(ListCopyAnchorKey.self) { anchor in
            GeometryReader { proxy in
                if let notice, let anchor {
                    let row = proxy[anchor]
                    CopyToast(headline: notice.headline, text: notice.shown, isLink: notice.kind == .link, fades: notice.fades)
                        .id(notice.serial)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: row.width, alignment: .trailing)
                        .offset(x: row.minX, y: row.maxY + 4)
                        .allowsHitTesting(false)
                }
            }
        }
    }
}

/// 복사 토스트 한 장. 뜨자마자 다 보이고, 곧바로 `fadeSeconds` 에 걸쳐 옅어져 사라진다(2026-12-17 사용자 요청 —
/// 다 보인 채 머물다 사라지는 것보다 "복사됐다" 만 알리고 바로 비켜 준다). 처음엔 천천히, 끝에 빨리 옅어져(easeIn)
/// 뜬 직후에는 글을 읽을 수 있다.
struct CopyToast: View {
    static let fadeSeconds: Double = 3

    let headline: String
    let text: String
    let isLink: Bool
    let fades: Bool
    @State private var faded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(headline, systemImage: "checkmark.circle.fill")
                .labelStyle(.titleAndIcon)
                .font(.caption.weight(.medium))
                // GitHub success 글자색과 같은 초록 — 시스템 초록은 밝은 바탕 위 글자로 대비가 모자라다.
                .foregroundStyle(BranchTint.base)
            Text(verbatim: text)
                .font(isLink ? .callout.monospaced() : .callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(CopyToastLook.fill, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(CopyToastLook.border))
        .opacity(faded ? 0 : 1)
        // 뜬 다음에 옅어지기 시작한다 — 넣는 순간 함께 바꾸면 처음부터 투명한 채로 들어온다.
        .onAppear {
            guard fades else { return }
            withAnimation(.easeIn(duration: Self.fadeSeconds)) { faded = true }
        }
        .accessibilityElement(children: .combine)
    }
}

/// 복사 토스트 색 — 옅은 초록 바탕 + 초록 테두리, 그림자 없음(2026-12-17 사용자 결정, 시안 B).
/// 처음엔 창 아래 안내 토스트처럼 반투명 소재(.regularMaterial) + 진한 그림자였는데, 흰 화면 위에서 회색으로 비치고
/// 둘레가 칙칙해 "너무 어둡다" 고 했다. 아래 브랜치 줄 글자가 비치지 않게 불투명하게 칠한다.
/// Copy 칸의 "Copied" 와 같은 성공 색이라 무엇이 일어났는지 한눈에 읽힌다.
enum CopyToastLook {
    static let fill = dynamic(light: NSColor(srgbRed: 0xEE / 255, green: 0xF7 / 255, blue: 0xF0 / 255, alpha: 1),
                              dark: NSColor(srgbRed: 0x17 / 255, green: 0x30 / 255, blue: 0x1F / 255, alpha: 1))
    static let border = dynamic(light: NSColor(srgbRed: 0xB9 / 255, green: 0xDF / 255, blue: 0xC3 / 255, alpha: 1),
                                dark: NSColor(srgbRed: 0x2C / 255, green: 0x5A / 255, blue: 0x3A / 255, alpha: 1))

    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }
}
