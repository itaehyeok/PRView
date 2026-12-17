import AppKit
import PRayerCore
import SwiftUI

/// PR 머리 줄 맨 윗줄 — "#번호 제목" 과 오른쪽 끝 버튼 묶음(GitHub · Copy).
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
/// 글자는 영어(목록 라벨과 같은 결정), 툴팁은 한국어다. 처음엔 GitHub · Title · Link 세 칸이었는데, 같은 날
/// GitHub · Copy 두 칸으로 줄이고 Copy 를 누르면 Title·Link 를 고르는 메뉴가 뜨게 했다(사용자 요청).
/// 메뉴 줄에 복사될 글을 통째로 적었더니 너무 길어서, 메뉴는 "Copy title"·"Copy link" 로 짧게 두고 무엇이 들어갔는지는
/// 고른 뒤 칸 아래에 2초 동안 짧게 보인다(시안 C, 같은 날 사용자 결정).
struct PRTitleLine: View {
    @Environment(AppModel.self) private var model
    let pr: PullRequestInfo
    @State private var hovering = false
    /// 방금 복사한 것. 2초 동안 Copy 칸이 "Copied" 로 바뀐다.
    @State private var copied: CopyTarget?
    @State private var copyReset: Task<Void, Never>?

    enum CopyTarget { case title, link }

    /// 붙여 넣는 꼴. 대화·슬랙·커밋 메시지에 PR 을 손으로 적던 꼴 그대로다.
    /// `"#\(n)"` 을 문자열 보간으로 만든다 — `Text` 의 LocalizedStringKey 보간처럼 자릿수 구분자가 붙지 않는다.
    static func copyText(for pr: PullRequestInfo) -> String { "#\(pr.number) \(pr.title)" }

    /// Copy 메뉴의 Link 줄이 복사하는 주소. 설정의 GitHub 호스트(엔터프라이즈 포함)를 따른다.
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
                // 칸 바로 아래에 띄운다 — 자리를 차지하지 않아 아래 브랜치 줄이 밀리지 않는다.
                .overlay(alignment: .bottomTrailing) { copyConfirmation }
        }
        // 복사함 표시가 남은 채 다른 PR 로 넘어가면 그 PR 도 복사한 것처럼 보인다.
        .onAppear {
            // 화면만 찍는 확인용(DEBUG) — 고른 뒤 모양을 2초 안에 찍을 수 없어서 켜 둔 채로 연다.
            if let shown = DebugLaunch.titleCopied { copied = shown == "link" ? .link : .title }
        }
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

    /// GitHub · Copy 한 묶음. 테두리 하나에 칸을 나눠 담아 두 버튼이 한 무리로 읽히게 한다.
    private var actionGroup: some View {
        HStack(spacing: 0) {
            TitleLineAction(symbol: "arrow.up.right.square", label: "GitHub",
                            help: "\(GitHubLink.title) — 이 PR 을 브라우저에서 엽니다",
                            accessibilityName: GitHubLink.title) {
                openOnGitHub()
                model.recordUsage(.detailOpenGitHub)
            }
            TitleLineCopyMenu(copied: copied != nil, hasLink: linkText != nil, copy: copy)
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        }
    }

    /// 고른 뒤 칸 아래에 2초 동안 뜨는 확인 줄. 무엇이 들어갔는지 짧게 보인다(복사되는 글은 줄이지 않는다).
    @ViewBuilder private var copyConfirmation: some View {
        if let copied {
            let text = confirmationText(for: copied)
            Text(verbatim: text)
                .font(.caption)
                // GitHub success 글자색과 같은 초록 — 시스템 초록은 밝은 바탕 위 글자로 대비가 모자라다.
                .foregroundStyle(BranchTint.base)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
                .fixedSize()
                // 높이 0 틀의 위에 붙여 아래로 넘치게 그린다 — 틀 바닥이 묶음 바닥에 맞으니 확인 줄은 묶음 바로 아래에 온다.
                // (alignmentGuide 로 내리려던 것은 overlay 안 조건 뷰에서 먹지 않아 버튼 위에 겹쳤다 — 실측)
                .frame(height: 0, alignment: .top)
                .offset(y: 4)
                .allowsHitTesting(false)
                .transition(.opacity)
                .accessibilityLabel("복사함: \(text)")
        }
    }

    /// 확인 줄 글. 제목은 32자까지, 링크는 "호스트/…/pull/번호" 로 줄인다.
    private func confirmationText(for target: CopyTarget) -> String {
        switch target {
        case .title:
            let full = Self.copyText(for: pr)
            return full.count > 32 ? String(full.prefix(32)) + "…" : full
        case .link:
            let host = linkText.flatMap { URL(string: $0)?.host } ?? "github.com"
            return "\(host)/…/pull/\(pr.number)"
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
        withAnimation(.easeOut(duration: 0.15)) { copied = target }
        copyReset?.cancel()
        copyReset = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { copied = nil } }
        }
    }
}

/// 머리 줄 버튼 묶음의 GitHub 칸. 올리면 그 칸만 옅게 칠한다.
private struct TitleLineAction: View {
    let symbol: String
    let label: String
    let help: String
    let accessibilityName: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            // 아이콘을 Text 에 넣어야 글자와 바닥선이 맞는다 — Image 만 두면 바닥이 아래 끝이라 위로 뜬다.
            Text("\(Image(systemName: symbol)) \(Text(verbatim: label))")
                .font(.callout)
                .foregroundStyle(hovering ? Color.primary : Color.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.primary.opacity(hovering ? 0.06 : 0))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(accessibilityName)
    }
}

/// 머리 줄 버튼 묶음의 Copy 칸 — 누르면 "Copy title"(#번호 제목)·"Copy link"(PR 주소)를 고르는 메뉴가 뜬다.
/// 고른 뒤 2초 동안 칸이 "Copied" 로 바뀐다(무엇이 들어갔는지는 PRTitleLine 이 칸 아래에 보인다).
private struct TitleLineCopyMenu: View {
    let copied: Bool
    let hasLink: Bool
    let copy: (PRTitleLine.CopyTarget) -> Void
    @State private var hovering = false

    var body: some View {
        Menu {
            // 아이콘으로도 가른다 — 제목은 복사 아이콘, 링크는 사슬.
            Button {
                copy(.title)
            } label: {
                Label("Copy title", systemImage: "doc.on.doc")
                    .labelStyle(.titleAndIcon)
            }
            if hasLink {
                Button {
                    copy(.link)
                } label: {
                    Label("Copy link", systemImage: "link")
                        .labelStyle(.titleAndIcon)
                }
            }
        } label: {
            // 여백까지 라벨 안에 둔다 — 칸 어디를 눌러도 메뉴가 열린다(GitHub 칸과 같게).
            ZStack {
                // 칸 폭을 "Copied" 에 맞춰 둔다 — 고른 뒤 글이 바뀔 때 묶음 폭이 바뀌면 왼쪽 GitHub 칸이 움직인다.
                face(symbol: "checkmark", text: "Copied")
                    .hidden()
                face(symbol: copied ? "checkmark" : "doc.on.doc", text: copied ? "Copied" : "Copy")
                    .foregroundStyle(copied ? Color.green : (hovering ? Color.primary : Color.secondary))
            }
            .font(.callout)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.primary.opacity(hovering ? 0.06 : 0))
            .contentShape(Rectangle())
        }
        // 테두리 없는 메뉴(.borderlessButton)는 글자를 메뉴 기본 크기로 그려 옆 GitHub 칸보다 커 보였고, 펼침 화살표도
        // 진하게 따로 달았다. 버튼 꼴 메뉴에 plain 을 주면 라벨을 그린 그대로 쓴다 — 화살표는 라벨에 직접 넣는다.
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(Color(nsColor: .separatorColor))
                .frame(width: 1)
        }
        .onHover { hovering = $0 }
        .help("번호와 제목, 또는 링크를 골라 복사합니다")
        .accessibilityLabel(copied ? "복사함" : "PR 번호와 제목 또는 링크 복사")
    }

    /// 아이콘 · 글자 · 작은 펼침 화살표. 아이콘을 Text 에 넣어야 글자와 바닥선이 맞는다.
    private func face(symbol: String, text: String) -> some View {
        Text("\(Image(systemName: symbol)) \(Text(verbatim: text)) \(Text(Image(systemName: "chevron.down")).font(.system(size: 8, weight: .semibold)))")
    }
}
