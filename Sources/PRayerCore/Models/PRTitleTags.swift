import Foundation

/// PR 제목 앞의 대괄호 태그.
public enum PRTitleTags {
    /// 제목 앞에 붙은 `[APP-123][IOS][Share]` 같은 대괄호 묶음을 뗀 나머지. My 탭 줄처럼 제목을 한 줄에 짧게 보일 때 쓴다 —
    /// 팀 규칙으로 붙는 앞머리만 20자쯤이라 그대로 두면 정작 무슨 PR 인지가 잘린다(2026-12-21 사용자 결정).
    /// 떼고 나면 아무것도 안 남거나 대괄호가 닫히지 않았으면 제목을 그대로 돌려준다.
    public static func stripped(_ title: String) -> String {
        var rest = Substring(title)
        while true {
            let trimmed = rest.drop(while: { $0 == " " })
            guard trimmed.first == "[", let close = trimmed.firstIndex(of: "]") else { break }
            rest = trimmed[trimmed.index(after: close)...]
        }
        let result = rest.trimmingCharacters(in: .whitespaces)
        return result.isEmpty ? title : result
    }
}
