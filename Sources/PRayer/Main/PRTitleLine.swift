import AppKit
import PRayerCore
import SwiftUI

/// PR 머리 줄 맨 윗줄 — "#번호 제목" 과 오른쪽 끝 버튼 묶음(GitHub · Title · Link).
///
/// 제목을 누르면 GitHub 에서 PR 을 연다. 예전엔 머리 줄 오른쪽 끝에 "GitHub에서 보기" 버튼이 따로 있었는데, 제목이 곧
/// 그 PR 의 이름이라 GitHub 웹처럼 제목을 링크로 두고 버튼은 뺐다(사용자 요청, 2026-10-28). 글자색은 그대로 두고 올렸을 때만
/// 밑줄·손 모양 커서를 낸다 — 늘 파랗게 칠하면 머리 줄에서 제목만 튄다.
///
/// 올렸을 때만 보이는 밑줄로는 처음 쓰는 사람이 제목이 링크인 줄 몰라서, 번호를 GitHub 로고와 함께 테두리 칩으로
/// 묶었다(사용자 요청, 2026-10-28 시안 C). 칩도 같은 버튼 안이라 칩을 눌러도 제목을 눌러도 같은 PR 이 열린다.
///
/// 번호·제목을 끌어 고르던 텍스트 선택은 뺐다. 고르던 이유가 "번호와 제목을 같이 붙여 넣기" 였는데 복사 버튼이 한 번에
/// 한다. 남기면 끌어 고르는 것과 눌러 여는 것이 한 자리에서 겹친다.
///
/// 오른쪽 끝 버튼 묶음(시안 C, 2026-12-17 사용자 결정) — 제목 옆 복사 아이콘 하나는 번호·제목만 복사해서, 링크를
/// 붙여 넣으려면 GitHub 을 열어 주소를 따 와야 했다. 제목을 눌러 여는 길은 그대로 두고 GitHub 칸도 묶음에 둔다.
/// 글자는 영어(목록 라벨과 같은 결정), 툴팁은 한국어로 복사될 글까지 보인다. Title·Link 칸은 같은 복사 아이콘에
/// 글자로 가르고(사용자 결정), GitHub 칸만 바깥으로 나가는 화살표다.
struct PRTitleLine: View {
    @Environment(AppModel.self) private var model
    let pr: PullRequestInfo
    @State private var hovering = false
    /// 방금 복사한 칸. 2초 동안 그 칸만 "Copied" 로 바뀐다.
    @State private var copied: CopyTarget?
    @State private var copyReset: Task<Void, Never>?

    enum CopyTarget { case title, link }

    /// 붙여 넣는 꼴. 대화·슬랙·커밋 메시지에 PR 을 손으로 적던 꼴 그대로다.
    /// `"#\(n)"` 을 문자열 보간으로 만든다 — `Text` 의 LocalizedStringKey 보간처럼 자릿수 구분자가 붙지 않는다.
    static func copyText(for pr: PullRequestInfo) -> String { "#\(pr.number) \(pr.title)" }

    /// 링크 칸이 복사하는 주소. 설정의 GitHub 호스트(엔터프라이즈 포함)를 따른다.
    private var linkText: String? { pr.htmlURL(host: model.settings.githubHost)?.absoluteString }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Button(action: openOnGitHub) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    numberChip
                    Text(pr.title)
                        .font(.title3.bold())
                        .underline(hovering)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { inside in
                hovering = inside
                if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
            // 올린 채로 다른 PR 을 고르면 나갔다는 알림 없이 사라져 손 모양 커서가 남는다(CodeLink 와 같은 까닭).
            .onDisappear {
                if hovering { NSCursor.pop() }
            }
            .help("\(GitHubLink.title) — 이 PR 을 브라우저에서 엽니다")
            .accessibilityAddTraits(.isLink)

            Spacer(minLength: 8)
            // 묶음은 줄이지 않는다 — 자리가 모자라면 제목이 두 줄로 내려간다.
            actionGroup
                .fixedSize()
        }
        // 복사함 표시가 남은 채 다른 PR 로 넘어가면 그 PR 도 복사한 것처럼 보인다.
        .onChange(of: pr.id) {
            copyReset?.cancel()
            copied = nil
        }
    }

    /// [GitHub 로고] #번호 — 테두리 칩. 올리면 제목 밑줄과 함께 글자·테두리가 진해진다.
    private var numberChip: some View {
        HStack(alignment: .center, spacing: 4) {
            GitHubMark(size: 12)
            // `Text("#\(n)")` 는 LocalizedStringKey 보간이라 정수에 자릿수 구분자가 붙었다 — "#1,234".
            Text(verbatim: "#\(pr.number)")
                .font(.body.monospacedDigit())
        }
        .foregroundStyle(hovering ? .primary : .secondary)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .overlay {
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(Color(nsColor: hovering ? .secondaryLabelColor : .tertiaryLabelColor), lineWidth: 1)
        }
    }

    /// GitHub · Title · Link 한 묶음. 테두리 하나에 칸을 나눠 담아 세 버튼이 한 무리로 읽히게 한다.
    private var actionGroup: some View {
        HStack(spacing: 0) {
            TitleLineAction(symbol: "arrow.up.right.square", label: "GitHub",
                            help: "\(GitHubLink.title) — 이 PR 을 브라우저에서 엽니다",
                            accessibilityName: GitHubLink.title) {
                openOnGitHub()
                model.recordUsage(.detailOpenGitHub)
            }
            TitleLineAction(symbol: "doc.on.doc", label: "Title", copied: copied == .title, separated: true,
                            help: "번호와 제목 복사 — \(Self.copyText(for: pr))",
                            accessibilityName: "PR 번호와 제목 복사") { copy(.title) }
            TitleLineAction(symbol: "doc.on.doc", label: "Link", copied: copied == .link, separated: true,
                            help: "링크 복사 — \(linkText ?? "")",
                            accessibilityName: "PR 링크 복사") { copy(.link) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        }
    }

    private func openOnGitHub() {
        if let url = pr.htmlURL(host: model.settings.githubHost) { NSWorkspace.shared.open(url) }
    }

    /// 눌렀다는 표시를 2초만 남긴다(ChatDrawer 의 터미널 명령 복사와 같다). 복사는 되돌릴 일이 없어 창을 띄우지 않는다.
    private func copy(_ target: CopyTarget) {
        let text: String?
        switch target {
        case .title: text = Self.copyText(for: pr)
        case .link: text = linkText
        }
        guard let text else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        model.recordUsage(target == .title ? .detailCopyTitle : .detailCopyLink)
        copied = target
        copyReset?.cancel()
        copyReset = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = nil }
        }
    }
}

/// 머리 줄 버튼 묶음의 한 칸. 올리면 그 칸만 옅게 칠한다.
private struct TitleLineAction: View {
    let symbol: String
    let label: String
    /// 복사 칸이면 방금 복사했는지, 여는 칸이면 nil.
    var copied: Bool?
    /// 앞 칸과 나누는 세로선을 왼쪽에 긋는가. 묶음의 첫 칸은 테두리가 있어 긋지 않는다.
    var separated = false
    let help: String
    let accessibilityName: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Group {
                if let copied {
                    // 두 모양을 겹쳐 두고 하나만 보인다 — "Copied" 로 바뀔 때 칸 폭이 바뀌면 옆 칸이 밀린다.
                    ZStack {
                        face(symbol: symbol, text: label)
                            .opacity(copied ? 0 : 1)
                        face(symbol: "checkmark", text: "Copied")
                            .foregroundStyle(Color.green)
                            .opacity(copied ? 1 : 0)
                    }
                } else {
                    face(symbol: symbol, text: label)
                }
            }
            .font(.callout)
            .foregroundStyle(hovering ? Color.primary : Color.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.primary.opacity(hovering ? 0.06 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .leading) {
            if separated {
                Rectangle()
                    .fill(Color(nsColor: .separatorColor))
                    .frame(width: 1)
            }
        }
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(copied == true ? "복사함" : accessibilityName)
    }

    /// 아이콘과 글자. 아이콘을 Text 에 넣어야 글자와 바닥선이 맞는다 — Image 만 두면 바닥이 아래 끝이라 위로 뜬다.
    private func face(symbol: String, text: String) -> some View {
        Text("\(Image(systemName: symbol)) \(Text(verbatim: text))")
    }
}
