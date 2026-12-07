import Foundation

/// 지금 나와 있는 계열별 최신 모델과 최신 CLI 버전 — 이 맥의 Claude Code 가 새 모델을 아직 모르는지 가린다.
///
/// 별칭이 무슨 모델로 풀리는지는 CLI 안에 든 목록이 정한다(`ModelProbe`). 그래서 새 모델이 나와도 CLI 를 올리기
/// 전에는 모델 칸이 그대로고, 사용자는 앱이 낡은 줄 안다(실측: 자동 업데이트를 꺼 둔 CLI 가 두 달 묵어
/// 두 계열이 한 세대 뒤였다). 이 맥의 `claude` 는 데스크톱 앱이 올리는 CLI 와 따로라 혼자 뒤처질 수 있다.
///
/// CLI 가 스스로 받는 공개 파일 둘로 그 차이를 잡는다 — 로그인·토큰이 필요 없다.
/// - 모델 목록(`catalogURL`): 별칭마다 지금 가리킬 모델(`provider_alias_targets`)과 그 표시 이름.
/// - 최신 버전(`releasesURL` + 채널): `claude update` 가 올려 줄 버전. 이미 그 버전이면 올려도 바뀌지 않으니 권하지 않는다.
public struct ClaudeLatest: Sendable, Equatable {
    /// 별칭 → 지금 그 별칭이 가리킬 모델(Anthropic 에 바로 붙는 기준).
    public var aliasTargets: [String: ResolvedModel]
    /// 이 맥의 업데이트 채널에서 가장 새 CLI 버전.
    public var cliVersion: String
    public var checkedAt: Date

    public init(aliasTargets: [String: ResolvedModel], cliVersion: String, checkedAt: Date) {
        self.aliasTargets = aliasTargets
        self.cliVersion = cliVersion
        self.checkedAt = checkedAt
    }

    /// 이만큼 지나면 다시 받는다. 모델은 자주 바뀌지 않고, CLI 를 올린 뒤에는 버전 비교만으로 권하기를 거둔다.
    public static let maxAge: TimeInterval = 12 * 60 * 60

    public static let catalogURL = URL(string: "https://downloads.claude.ai/model-catalog/v1/catalog.json")!
    static let releasesURL = URL(string: "https://downloads.claude.ai/claude-code-releases/")!

    public static func releaseURL(channel: String) -> URL {
        releasesURL.appendingPathComponent(channel)
    }

    public func isFresh(now: Date = Date()) -> Bool {
        now.timeIntervalSince(checkedAt) < Self.maxAge
    }

    /// 이 맥의 CLI 로는 못 고르는 새 모델. CLI 를 올려도 바뀌지 않으면(이미 최신) nil.
    ///
    /// - Parameter catalog: 이 맥의 CLI 가 각 별칭을 푼 표. 없으면 모르는 것이라 nil.
    public func update(for catalog: ModelCatalog?, installedVersion: String?) -> ClaudeModelUpdate? {
        guard let catalog, let installedVersion,
              UpdateCheck.isNewer(cliVersion, than: installedVersion) else { return nil }
        let families = ClaudeModels.all.map(\.id) + catalog.extraFamilies
        // 앱이 아는 계열 순서대로, 그 뒤에 이 맥의 CLI 가 아예 모르는 새 계열.
        let unknownFamilies = aliasTargets.keys.sorted().filter { !families.contains($0) }
        let newModels = (families + unknownFamilies).compactMap { alias -> ResolvedModel? in
            guard let target = aliasTargets[alias],
                  ClaudeModels.family(ofModelID: target.modelID) == alias else { return nil }
            guard let local = catalog.models[alias] else {
                // 앱이 아는 계열인데 표에 없으면 묻다가 실패한 것이다 — 새 모델이라고 할 근거가 없다.
                return unknownFamilies.contains(alias) ? target : nil
            }
            return Self.isNewer(model: target.modelID, than: local.modelID) ? target : nil
        }
        guard !newModels.isEmpty else { return nil }
        return ClaudeModelUpdate(newModels: newModels, installedVersion: installedVersion, latestVersion: cliVersion)
    }

    /// 같은 계열에서 `a` 가 더 새 버전인가. 날짜 꼬리는 떼고 견준다(`claude-haiku-4-5-20251001`).
    /// 목록이 이 맥보다 **옛** 모델을 가리키면(연결 방식마다 별칭이 다를 수 있다) 새 모델로 치지 않는다.
    static func isNewer(model a: String, than b: String) -> Bool {
        let left = ClaudeModels.undatedModelID(a), right = ClaudeModels.undatedModelID(b)
        guard left != right else { return false }
        return left.compare(right, options: .numeric) == .orderedDescending
    }

    // MARK: - 읽기

    /// 모델 목록 → 별칭마다 가리킬 모델. 꼴이 바뀌어 못 읽으면 nil — 화면은 아무것도 권하지 않는다.
    ///
    /// `surfaces.cc` 가 Claude Code 몫이다. 별칭은 `provider_alias_targets.<별칭>.default`(Anthropic 에 바로 붙을 때),
    /// 이름은 같은 칸의 `models[].name`.
    public static func aliasTargets(inCatalog data: Data) -> [String: ResolvedModel]? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let surfaces = root["surfaces"] as? [String: Any],
              let cc = surfaces["cc"] as? [String: Any],
              let configs = cc["model_selector_config"] as? [[String: Any]],
              let config = configs.first(where: { $0["id"] as? String == "cc" }) ?? configs.first,
              let targets = config["provider_alias_targets"] as? [String: Any] else { return nil }
        var names: [String: String] = [:]
        for model in config["models"] as? [[String: Any]] ?? [] {
            if let id = model["id"] as? String, let name = model["name"] as? String {
                names[id] = name
            }
        }
        var result: [String: ResolvedModel] = [:]
        for (alias, value) in targets {
            guard alias.allSatisfy({ $0.isASCII && $0.isLowercase }),
                  let id = (value as? [String: Any])?["default"] as? String,
                  ClaudeModels.isModelName(id) else { continue }
            result[alias] = ResolvedModel(modelID: id, displayName: names[id] ?? ClaudeModels.displayName(forModelID: id))
        }
        return result.isEmpty ? nil : result
    }

    /// 버전 파일 본문(`2.1.335`) → 버전. 숫자와 점이 아니면 nil.
    public static func version(inRelease text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.range(of: #"\A\d+(\.\d+){1,3}\z"#, options: .regularExpression) != nil else { return nil }
        return value
    }

    /// `~/.claude/settings.json` 의 `autoUpdatesChannel` → `claude update` 가 따르는 채널.
    /// 비었거나 모르는 값이면 CLI 와 같이 `latest` 다. 주소에 넣는 값이라 아는 이름만 받는다.
    public static func channel(inSettings data: Data?) -> String {
        guard let data,
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let value = root["autoUpdatesChannel"] as? String,
              value == "stable" else { return "latest" }
        return value
    }

    // MARK: - 받기

    /// 두 파일을 받아 합친다. 하나라도 못 받으면 nil.
    public static func fetch(channel: String, session: URLSession = .shared, now: Date = Date()) async -> ClaudeLatest? {
        async let catalogData = data(from: catalogURL, session: session)
        async let releaseData = data(from: releaseURL(channel: channel), session: session)
        guard let catalog = await catalogData, let targets = aliasTargets(inCatalog: catalog),
              let release = await releaseData, let version = version(inRelease: String(decoding: release, as: UTF8.self))
        else { return nil }
        return ClaudeLatest(aliasTargets: targets, cliVersion: version, checkedAt: now)
    }

    private static func data(from url: URL, session: URLSession) async -> Data? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}

/// 이 맥의 CLI 를 올리면 쓸 수 있는 새 모델 — 모델 메뉴가 업데이트를 권할 때 보인다.
public struct ClaudeModelUpdate: Sendable, Equatable {
    /// 계열 순서(Opus · Fable · Sonnet · Haiku, 그 뒤 새 계열).
    public var newModels: [ResolvedModel]
    public var installedVersion: String
    public var latestVersion: String

    public init(newModels: [ResolvedModel], installedVersion: String, latestVersion: String) {
        self.newModels = newModels
        self.installedVersion = installedVersion
        self.latestVersion = latestVersion
    }

    /// "Fable 5.2 · Haiku 5.5"
    public var modelNames: String {
        newModels.map(\.displayName).joined(separator: " · ")
    }
}
