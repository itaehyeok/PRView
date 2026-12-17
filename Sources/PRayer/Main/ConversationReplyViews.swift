import SwiftUI
import PRayerCore

/// 개요 탭 대화 상자 끝의 "쉽게 설명 · 답글" 줄과, 누르면 그 아래 펼쳐지는 답글 칸(시안 A, 2026-12-17 사용자 결정 —
/// 늘 보이는 입력 줄(B)·올리면 나오는 버튼(C)은 고르지 않았다).
///
/// 칸은 상자 안 마지막 답글 아래(접기 바로 위)에 열린다 — 다음 답글이 올 자리라 대화를 읽는 순서와 같다.
/// 설명을 열어 둔 상자면 설명 아래에 열려 설명을 보며 쓸 수 있다.
struct ConversationReplyFooter: View {
    @Environment(AppModel.self) private var model
    let target: ConversationReply.Target
    /// "쉽게 설명" 대상. 리뷰 글처럼 설명 버튼이 없는 상자는 nil.
    let explain: ExplainTarget?
    let pr: PullRequestInfo

    private var key: String { model.replyKey(target, in: pr) }
    private var isOpen: Bool { model.openReplyKey == key }
    private var hasDraft: Bool {
        !(model.replyDrafts[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 설명이 펼쳐져 있으면 설명 상자가 폭을 다 쓰므로 답글 링크를 그 아래 줄로 내린다.
            if let explain, model.explanation(for: explain) != nil {
                ExplainBox(target: explain, pr: pr)
                replyButton
            } else {
                HStack(spacing: 14) {
                    if let explain {
                        ExplainBox(target: explain, pr: pr)
                    }
                    replyButton
                }
            }
            if isOpen {
                ConversationReplyEditor(target: target, pr: pr)
            }
        }
        .onAppear(perform: openForDebugIfAsked)
    }

    /// `PRAYER_DEBUG_OPEN_REPLY` — 처음 그려지는 그 종류의 칸을 연 채로 띄운다(화면 확인용, 보내지 않는다).
    private func openForDebugIfAsked() {
        guard let kind = DebugLaunch.openReply, model.openReplyKey == nil,
              (kind == "thread") == target.isThread else { return }
        model.replyDrafts[key] = DebugLaunch.replyText ?? "확인했습니다. 다음 커밋에서 고칠게요."
        model.openReply(target, in: pr)
        if DebugLaunch.replyError {
            model.replyErrors[key] = (ConversationReply.failureMessage(for: GitHubError.cli("error connecting to api.github.com")),
                                      "error connecting to api.github.com")
        }
    }

    private var replyButton: some View {
        Button {
            model.openReply(target, in: pr)
        } label: {
            Label(label, systemImage: "arrowshape.turn.up.left")
                .font(.caption)
        }
        .buttonStyle(.link)
        .help(target.isThread
              ? "이 스레드에 답글을 답니다"
              : "원문을 인용한 코멘트를 대화 맨 끝에 답니다 — GitHub 은 이 글에 답글 자리가 없습니다")
    }

    /// 닫아 둔 칸에 쓰던 글이 있으면 그것을 알린다 — 다시 누르면 그 글이 그대로 나온다.
    private var label: String {
        if hasDraft, !isOpen { return "쓰던 답글" }
        return target.isThread ? "답글" : "인용해서 답글"
    }
}

/// 답글 칸. 쓰는 글은 모델(`replyDrafts`)에 두어 칸을 닫거나 PR 을 옮겨 다녀와도 남는다.
/// 보내기(⌘↩)를 눌렀을 때만 GitHub 에 올라간다.
struct ConversationReplyEditor: View {
    @Environment(AppModel.self) private var model
    let target: ConversationReply.Target
    let pr: PullRequestInfo
    @FocusState private var focused: Bool

    /// 칸을 열 때 개요 탭이 이 자리까지 내린다(OverviewTab, `openReplyKey`).
    static func anchorID(_ replyKey: String) -> String { "reply-editor:\(replyKey)" }

    private var key: String { model.replyKey(target, in: pr) }
    private var isSending: Bool { model.sendingReplies.contains(key) }
    private var isEmpty: Bool {
        (model.replyDrafts[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var text: Binding<String> {
        Binding(get: { model.replyDrafts[key] ?? "" },
                set: { model.replyDrafts[key] = $0 })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if case .quote(_, _, let original) = target {
                quotePreview(original)
            }
            TextEditor(text: text)
                .font(model.fonts.comment())
                .focused($focused)
                .frame(minHeight: 54)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.accentColor.opacity(focused ? 0.6 : 0.25), lineWidth: 1))
                .disabled(isSending)
            HStack(spacing: 8) {
                status
                Spacer(minLength: 8)
                if isSending {
                    ProgressView()
                        .controlSize(.small)
                }
                Button("취소") { model.closeReply(target, in: pr) }
                    .keyboardShortcut(.cancelAction)
                    .help("칸을 닫습니다. 쓴 글은 남아 다시 열면 그대로 나옵니다(esc)")
                Button(target.isThread ? "답글 보내기" : "코멘트 보내기") {
                    Task { await model.sendReply(target, in: pr) }
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(isEmpty || isSending)
                .help("GitHub 에 올립니다(⌘↩)")
            }
            .controlSize(.small)
        }
        .id(Self.anchorID(key))
        // 누르자마자 쓰게 — "답글" 을 누른 손이 바로 글을 친다.
        .onAppear { focused = true }
    }

    /// 보내지 못했으면 그 까닭을, 아니면 어디로 올라가는지 적는다.
    @ViewBuilder
    private var status: some View {
        if let error = model.replyErrors[key] {
            Text(error.message)
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
                .help(error.detail)
        } else {
            Text(hint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var hint: String {
        switch target {
        case .thread:
            return "⌘↩ 보내기 · esc 취소"
        case .quote(_, let author, _):
            // 인용만으로는 쓴 사람에게 알림이 가지 않아 멘션을 붙인다(`ConversationReply.body`) — 붙는다는 것을 미리 알린다.
            if let mention = ConversationReply.mention(author: author, viewer: model.githubAccount?.login) {
                return "대화 맨 끝에 새 코멘트로 올라가고 \(mention) 에게 알림이 갑니다 · ⌘↩ 보내기"
            }
            return "대화 맨 끝에 새 코멘트로 올라갑니다 · ⌘↩ 보내기"
        }
    }

    /// 함께 올라갈 인용. 보낼 본문과 같은 규칙으로 자른 것을 보인다(`ConversationReply.excerpt`).
    private func quotePreview(_ original: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Rectangle()
                .fill(.tertiary)
                .frame(width: 3)
            Text(ConversationReply.excerpt(of: original))
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .fixedSize(horizontal: false, vertical: true)
        .help("이 인용이 답글 앞에 붙어 올라갑니다")
    }
}
