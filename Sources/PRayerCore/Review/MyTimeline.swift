import Foundation

/// My 탭 한 줄기의 줄 하나 — 나를 부른 글이거나 내가 한 일.
public enum MyTimelineItem: Identifiable, Sendable, Hashable {
    case mention(MentionRecord)
    case activity(ActivityRecord)

    /// 두 기록의 id 는 서로 겹칠 수 있어 앞에 종류를 붙인다.
    public var id: String {
        switch self {
        case .mention(let record): return "mention|" + record.id
        case .activity(let record): return "activity|" + record.id
        }
    }

    public var at: Date {
        switch self {
        case .mention(let record): return record.at
        case .activity(let record): return record.at
        }
    }

    var isMention: Bool {
        if case .mention = self { return true }
        return false
    }
}

/// My 탭의 한 줄기 — 나를 부른 글(MentionLog)과 내가 한 일(ActivityLog)을 시간순으로 섞는다(시안 A, 2026-12-21 사용자 결정).
/// 12-21 오전에는 Mentions · Activity 두 칸이었다. 같은 날 위의 칩(All · @me · Mine)도 뺐다 — 늘 둘 다 본다(사용자 결정).
public enum MyTimeline {
    /// 두 기록을 새것부터. 시각이 같으면 멘션을 앞에 둔다 — 남이 나를 부른 글이 먼저 눈에 들어오게.
    public static func items(mentions: [MentionRecord], activity: [ActivityRecord]) -> [MyTimelineItem] {
        let items = mentions.map(MyTimelineItem.mention) + activity.map(MyTimelineItem.activity)
        return items.sorted { lhs, rhs in
            if lhs.at != rhs.at { return lhs.at > rhs.at }
            if lhs.isMention != rhs.isMention { return lhs.isMention }
            return lhs.id < rhs.id
        }
    }

    /// 새것부터 놓인 줄을 순서를 지키며 날마다 자른다.
    public static func days(_ items: [MyTimelineItem],
                            calendar: Calendar = .current) -> [(day: Date, items: [MyTimelineItem])] {
        var groups: [(day: Date, items: [MyTimelineItem])] = []
        for item in items {
            let day = calendar.startOfDay(for: item.at)
            if groups.last?.day == day {
                groups[groups.count - 1].items.append(item)
            } else {
                groups.append((day, [item]))
            }
        }
        return groups
    }
}
