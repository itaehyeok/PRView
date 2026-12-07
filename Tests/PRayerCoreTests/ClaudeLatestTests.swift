import XCTest
@testable import PRayerCore

/// 이 맥의 CLI 가 새 모델을 모르는지 가리는 경로. 맞으면 모델 메뉴가 Claude Code 업데이트를 권한다.
final class ClaudeLatestTests: XCTestCase {
    /// 2026-12-03 받은 공개 모델 목록에서 읽는 칸만 남겼다(모델 다섯 개 · 별칭 넷 · 연결 방식별 칸 하나).
    static let catalogJSON = """
    {
      "schema_version": 1,
      "surfaces": {
        "cc": {
          "model_selector_config": [{
            "id": "cc",
            "models": [
              {"id": "claude-opus-5-5", "name": "Opus 5.5"},
              {"id": "claude-sonnet-5-5", "name": "Sonnet 5.5"},
              {"id": "claude-fable-5-2", "name": "Fable 5.2", "min_claude_code_version": "2.1.290"},
              {"id": "claude-haiku-5-5", "name": "Haiku 5.5"},
              {"id": "claude-fable-5-1", "name": "Fable 5.1"}
            ],
            "provider_alias_targets": {
              "fable": {"default": "claude-fable-5-2", "per_provider": {"gateway": "claude-fable-5"}},
              "haiku": {"default": "claude-haiku-5-5"},
              "opus": {"default": "claude-opus-5-5"},
              "sonnet": {"default": "claude-sonnet-5-5"}
            }
          }]
        }
      }
    }
    """

    /// 자동 업데이트를 꺼 둔 CLI(2.1.284)가 별칭을 푼 표 — 실측과 같다.
    static func oldCatalog(extra: [String: ResolvedModel] = [:], extraFamilies: [String] = []) -> ModelCatalog {
        var models = [
            "opus": ResolvedModel(modelID: "claude-opus-5-5", displayName: "Opus 5.5"),
            "fable": ResolvedModel(modelID: "claude-fable-5-1", displayName: "Fable 5.1"),
            "sonnet": ResolvedModel(modelID: "claude-sonnet-5-5", displayName: "Sonnet 5.5"),
            "haiku": ResolvedModel(modelID: "claude-haiku-4-5-20251001", displayName: "Haiku 4.5"),
        ]
        models.merge(extra) { $1 }
        return ModelCatalog(claudePath: "/usr/local/bin/claude", claudeVersion: "2.1.284", models: models,
                            checkedAt: Date(), effortLevels: [], extraFamilies: extraFamilies)
    }

    private func latest(cli: String = "2.1.335", targets: [String: ResolvedModel]? = nil) throws -> ClaudeLatest {
        let parsed = try XCTUnwrap(ClaudeLatest.aliasTargets(inCatalog: Data(Self.catalogJSON.utf8)))
        return ClaudeLatest(aliasTargets: targets ?? parsed, cliVersion: cli, checkedAt: Date())
    }

    // MARK: - 읽기

    func testCatalogGivesDefaultTargetWithItsName() throws {
        let targets = try XCTUnwrap(ClaudeLatest.aliasTargets(inCatalog: Data(Self.catalogJSON.utf8)))
        XCTAssertEqual(targets["fable"], ResolvedModel(modelID: "claude-fable-5-2", displayName: "Fable 5.2"),
                       "연결 방식별 칸(per_provider)이 아니라 Anthropic 에 바로 붙을 때의 값을 쓴다")
        XCTAssertEqual(targets["haiku"]?.displayName, "Haiku 5.5")
        XCTAssertEqual(Set(targets.keys), ["fable", "haiku", "opus", "sonnet"])
    }

    func testNameFallsBackToModelID() throws {
        let json = """
        {"surfaces":{"cc":{"model_selector_config":[{"id":"cc","models":[],
          "provider_alias_targets":{"opus":{"default":"claude-opus-6"}}}]}}}
        """
        let targets = try XCTUnwrap(ClaudeLatest.aliasTargets(inCatalog: Data(json.utf8)))
        XCTAssertEqual(targets["opus"]?.displayName, "Opus 6", "목록에 이름이 없으면 모델 ID 로 만든다")
    }

    func testUnreadableCatalogIsNil() {
        XCTAssertNil(ClaudeLatest.aliasTargets(inCatalog: Data("not json".utf8)))
        XCTAssertNil(ClaudeLatest.aliasTargets(inCatalog: Data(#"{"surfaces":{}}"#.utf8)),
                     "꼴이 바뀌면 아무것도 권하지 않는다")
        let odd = #"{"surfaces":{"cc":{"model_selector_config":[{"provider_alias_targets":{"Opus Max":{"default":"x y"}}}]}}}"#
        XCTAssertNil(ClaudeLatest.aliasTargets(inCatalog: Data(odd.utf8)), "별칭·모델 이름 꼴이 아니면 버린다")
    }

    func testReleaseVersion() {
        XCTAssertEqual(ClaudeLatest.version(inRelease: "2.1.335\n"), "2.1.335")
        XCTAssertNil(ClaudeLatest.version(inRelease: "<html>Not Found</html>"))
        XCTAssertNil(ClaudeLatest.version(inRelease: ""))
    }

    func testChannelFollowsCLISettings() {
        XCTAssertEqual(ClaudeLatest.channel(inSettings: nil), "latest")
        XCTAssertEqual(ClaudeLatest.channel(inSettings: Data(#"{"autoUpdatesChannel":"stable"}"#.utf8)), "stable")
        XCTAssertEqual(ClaudeLatest.channel(inSettings: Data(#"{"autoUpdatesChannel":"../x"}"#.utf8)), "latest",
                       "주소에 넣는 값이라 아는 이름만 받는다")
        XCTAssertEqual(ClaudeLatest.releaseURL(channel: "stable").absoluteString,
                       "https://downloads.claude.ai/claude-code-releases/stable")
    }

    // MARK: - 견주기

    func testOldCLIMissesNewModelsInFamilyOrder() throws {
        let update = try XCTUnwrap(try latest().update(for: Self.oldCatalog(), installedVersion: "2.1.284"))
        XCTAssertEqual(update.newModels.map(\.modelID), ["claude-fable-5-2", "claude-haiku-5-5"],
                       "Opus·Sonnet 은 같아서 빠진다. 날짜 붙은 Haiku 4.5 도 견준다")
        XCTAssertEqual(update.modelNames, "Fable 5.2 · Haiku 5.5")
        XCTAssertEqual(update.installedVersion, "2.1.284")
        XCTAssertEqual(update.latestVersion, "2.1.335")
    }

    func testNothingToOfferOnLatestCLI() throws {
        XCTAssertNil(try latest(cli: "2.1.284").update(for: Self.oldCatalog(), installedVersion: "2.1.284"),
                     "올려도 바뀌지 않으면 권하지 않는다 — 버튼이 사라지지 않고 남는다")
        XCTAssertNil(try latest(cli: "2.1.284").update(for: Self.oldCatalog(), installedVersion: "2.1.290"))
    }

    func testNothingToOfferWhenModelsMatch() throws {
        let current = Self.oldCatalog(extra: [
            "fable": ResolvedModel(modelID: "claude-fable-5-2", displayName: "Fable 5.2"),
            "haiku": ResolvedModel(modelID: "claude-haiku-5-5", displayName: "Haiku 5.5"),
        ])
        XCTAssertNil(try latest().update(for: current, installedVersion: "2.1.300"),
                     "CLI 가 최신이 아니어도 모델이 같으면 올릴 이유가 없다")
    }

    func testOlderTargetIsNotNew() throws {
        let targets = ["fable": ResolvedModel(modelID: "claude-fable-5", displayName: "Fable 5")]
        XCTAssertNil(try latest(targets: targets).update(for: Self.oldCatalog(), installedVersion: "2.1.284"),
                     "목록이 이 맥보다 옛 모델을 가리키면 새 모델이 아니다")
    }

    func testUnknownCatalogOrVersionOffersNothing() throws {
        XCTAssertNil(try latest().update(for: nil, installedVersion: "2.1.284"))
        XCTAssertNil(try latest().update(for: Self.oldCatalog(), installedVersion: nil))
    }

    func testFamilyMissingFromLocalTableIsNotNew() throws {
        var catalog = Self.oldCatalog()
        catalog.models["fable"] = nil
        let update = try XCTUnwrap(try latest().update(for: catalog, installedVersion: "2.1.284"))
        XCTAssertEqual(update.newModels.map(\.modelID), ["claude-haiku-5-5"],
                       "묻다가 실패한 계열은 새 모델이라고 할 근거가 없다")
    }

    func testBrandNewFamilyComesLast() throws {
        var targets = try latest().aliasTargets
        targets["mythos"] = ResolvedModel(modelID: "claude-mythos-1", displayName: "Mythos 1")
        targets["best"] = ResolvedModel(modelID: "claude-fable-5-2", displayName: "Fable 5.2")
        let update = try XCTUnwrap(try latest(targets: targets).update(for: Self.oldCatalog(), installedVersion: "2.1.284"))
        XCTAssertEqual(update.newModels.map(\.modelID), ["claude-fable-5-2", "claude-haiku-5-5", "claude-mythos-1"],
                       "이 맥의 CLI 가 모르는 새 계열은 맨 뒤. 다른 계열을 빌려 쓰는 별칭(best)은 빠진다")
    }

    func testFreshness() {
        let now = Date()
        XCTAssertTrue(ClaudeLatest(aliasTargets: [:], cliVersion: "1.0", checkedAt: now.addingTimeInterval(-60)).isFresh(now: now))
        XCTAssertFalse(ClaudeLatest(aliasTargets: [:], cliVersion: "1.0",
                                    checkedAt: now.addingTimeInterval(-ClaudeLatest.maxAge - 1)).isFresh(now: now))
    }
}
