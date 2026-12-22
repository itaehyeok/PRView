import AppKit
import PRayerCore

/// Claude 로그인을 사용자 대신 **시작해 주는** 것까지가 앱의 몫이다.
///
/// 앱이 직접 로그인할 수는 없다 — `claude auth login` 은 브라우저를 열고 코드를 붙여 넣는
/// 대화형 흐름이라 헤드리스로 돌릴 수 없다. 대신 터미널을 열고 그 명령을 대신 쳐 준다.
///
/// AppleScript(`osascript`)로 터미널을 조종하지 않는 이유: 자동화 권한을 따로 받아야 하고,
/// 거절당하면 조용히 아무 일도 안 일어난다. 실행 가능한 `.command` 파일을 열면 macOS 가
/// 알아서 터미널에서 실행하므로 추가 권한이 필요 없다.
///
/// 다만 터미널은 그 파일을 바로 돌리지 않는다 — 로그인 셸을 띄우고 경로를 **쳐 준다**. 셸 설정이 켜지면서 무언가를 물으면
/// (oh-my-zsh 업데이트 질문) 첫 글자를 대답으로 가져가 명령이 깨진다. 답하기 전까지 새 창마다 물어서 다시 눌러도 늘
/// 실패했다(2026-12-22 사용자). 그래서 로그인 창은 터미널을 따로 하나 더 띄우고 `ZDOTDIR` 로 빈 설정 폴더를 줘서 연다
/// (`openCleanTerminal`). `.terminal` 프로필 파일로 셸 없이 여는 길은 쓰지 않는다 — 열 때마다 사용자의 터미널 설정에 프로필이
/// 하나씩 쌓인다.
@MainActor
enum EngineLogin {
    static func command(path: String) -> String {
        let quoted = path.contains(" ") ? "\"\(path)\"" : path
        return "\(quoted) auth login"
    }

    /// `gh` 로그인도 같은 이유로 터미널을 열어 준다. 호스트를 주면 그 호스트로 붙는다.
    @discardableResult
    static func openGitHub(ghPath: String, host: String) -> String? {
        let quoted = ghPath.contains(" ") ? "\"\(ghPath)\"" : ghPath
        let command = "\(quoted) auth login --hostname \(host)"
        return run(title: "GitHub(\(host)) 로그인", command: command, fileName: "gh-login", loginTool: ghPath)
    }

    /// 터미널을 열어 로그인 명령을 실행한다. 실패하면 이유를 돌려준다.
    ///
    /// 실행 파일이 없으면 스크립트를 만들지 않는다. 없는 경로로 돌리면 터미널에
    /// "No such file or directory" 만 찍히고, 사용자는 로그인 문제로 읽는다(실측: 팀원 맥).
    @discardableResult
    static func open(path: String) -> String? {
        guard FileManager.default.isExecutableFile(atPath: path) else {
            return "Claude Code CLI 를 찾지 못했습니다(\(path)). 먼저 설치하세요."
        }
        return run(title: "Claude Code 로그인", command: command(path: path), fileName: claudeLoginName, reportsResult: true,
                   loginTool: path)
    }

    /// 공식 설치 스크립트로 CLI 를 깔고, 이어서 로그인까지 한 창에서 한다.
    ///
    /// 설치 스크립트는 `~/.local/bin/claude` 에 놓는다 — 앱이 제일 먼저 보는 자리라 돌아오면 바로 잡힌다.
    /// 데스크톱 앱만 쓰던 사람은 터미널용 CLI 가 따로 없어서 여기로 온다.
    @discardableResult
    static func openInstall() -> String? {
        let installed = "\(NSHomeDirectory())/.local/bin/claude"
        let command = "\(ClaudeRunner.installCommand) && \"\(installed)\" auth login"
        return run(title: "Claude Code 설치", command: command, fileName: claudeInstallName, reportsResult: true)
    }

    /// 이 맥의 CLI 를 올린다 — 새 모델은 앱이 아니라 CLI 업데이트로 들어온다(`ClaudeLatest`).
    ///
    /// 앱 안에서 몰래 돌리지 않고 터미널을 연다. 설치 방법(공식 설치·Homebrew·npm)에 따라 `claude update` 가
    /// 직접 올리지 못하고 할 일을 글로 알려 주기도 해서, 그 글을 사용자가 읽을 수 있어야 한다.
    @discardableResult
    static func openUpdate(path: String) -> String? {
        guard FileManager.default.isExecutableFile(atPath: path) else {
            return "Claude Code CLI 를 찾지 못했습니다(\(path)). 먼저 설치하세요."
        }
        let quoted = path.contains(" ") ? "\"\(path)\"" : path
        return run(title: "Claude Code 업데이트", command: "\(quoted) update", fileName: claudeUpdateName,
                   reportsResult: true, doneWord: "업데이트가")
    }

    static let claudeLoginName = "claude-login"
    static let claudeInstallName = "claude-install"
    static let claudeUpdateName = "claude-update"

    /// Codex 로그인 — `codex login` 이 브라우저를 열어 ChatGPT 로 붙는다. 이것도 대화형이라 터미널에서 한다.
    @discardableResult
    static func openCodex(path: String) -> String? {
        guard FileManager.default.isExecutableFile(atPath: path) else {
            return "Codex CLI 를 찾지 못했습니다(\(path)). 먼저 설치하세요."
        }
        let quoted = path.contains(" ") ? "\"\(path)\"" : path
        return run(title: "Codex 로그인", command: "\(quoted) login", fileName: codexLoginName, reportsResult: true,
                   loginTool: path)
    }

    /// Codex CLI 를 깔고 이어서 로그인한다. 공식 설치는 npm 이고, npm 이 없으면 Homebrew 로 깐다.
    /// 둘 다 없으면 무엇이 필요한지만 알리고 끝낸다 — 앱이 Node 까지 깔아 주지는 않는다.
    @discardableResult
    static func openCodexInstall() -> String? {
        let command = """
            if command -v npm >/dev/null 2>&1; then \(CodexRunner.installCommand)
            elif command -v brew >/dev/null 2>&1; then brew install codex
            else echo "npm(Node.js) 이나 Homebrew 가 있어야 Codex 를 깔 수 있습니다."; false
            fi && codex login
            """
        return run(title: "Codex 설치", command: command, fileName: codexInstallName, reportsResult: true)
    }

    static let codexLoginName = "codex-login"
    static let codexInstallName = "codex-install"

    /// 그 창이 끝나면서 결과를 남기는 파일(`LoginScript`). 앱이 이걸 기다렸다가 상태를 다시 본다.
    static func resultFile(_ fileName: String) -> URL {
        AppPaths.support.appendingPathComponent("\(fileName)-\(attempts[fileName, default: 0]).result")
    }

    /// 우리가 따로 띄운 터미널 — 창 이름(`fileName`)마다 하나.
    private static var terminals: [String: NSRunningApplication] = [:]
    /// 다시 누를 때마다 오르는 번호. 결과 파일 이름에 넣어, 앞 창이 닫히며 남긴 결과를 새 창의 것으로 읽지 않게 한다.
    private static var attempts: [String: Int] = [:]

    /// - Parameter loginTool: 로그인할 CLI 경로. 주면 셸 설정을 건너뛴 창에서 연다. 설치·업데이트는 npm·Homebrew 를 찾느라
    ///   사용자의 PATH 가 있어야 해서 주지 않는다(평소 셸로 연다).
    private static func run(title: String, command: String, fileName: String, reportsResult: Bool = false,
                            doneWord: String = "로그인이", loginTool: String? = nil) -> String? {
        // 앞서 열어 둔 우리 창이 있으면 닫는다 — 로그인을 다시 누르면 기다리는 창은 새 창 하나다.
        closeTerminal(fileName, force: true)
        // 지난 창의 결과가 남아 있으면 기다리자마자 그걸 읽는다.
        let old = resultFile(fileName)
        attempts[fileName, default: 0] += 1
        let result = resultFile(fileName)
        for file in [old, result] {
            try? FileManager.default.removeItem(at: file)
            try? FileManager.default.removeItem(at: LoginScript.startedFile(for: file))
        }
        let folders = loginTool.map {
            [URL(fileURLWithPath: $0).deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin"]
        }
        let script = LoginScript.text(appName: AppInfo.displayName, title: title, command: command,
                                      resultPath: reportsResult ? result.path : nil, doneWord: doneWord,
                                      pathFolders: folders ?? [])
        let url = AppPaths.support.appendingPathComponent("\(fileName).command")
        do {
            try script.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        } catch {
            return "로그인 스크립트를 만들지 못했습니다: \(error.localizedDescription)"
        }
        if loginTool != nil, openCleanTerminal(url, name: fileName) { return nil }
        guard NSWorkspace.shared.open(url) else {
            return "터미널을 열지 못했습니다. 직접 실행하세요: \(command)"
        }
        return nil
    }

    /// 셸 설정 없이 도는 터미널을 하나 더 띄워 연다. `.command` 를 다른 앱(iTerm 등)으로 열도록 정해 둔 맥이면 하지 않는다 —
    /// 그 앱이 환경 값을 어떻게 다루는지 모른다. 그때는 시작 확인(`LoginScript.waitForStart`)만 막힌 것을 알린다.
    /// - Returns: 맡았으면 true. 띄우는 데 실패하면 평소 방법으로 연다.
    private static func openCleanTerminal(_ url: URL, name: String) -> Bool {
        guard let terminal = NSWorkspace.shared.urlForApplication(toOpen: url),
              Bundle(url: terminal)?.bundleIdentifier == "com.apple.Terminal" else { return false }
        let shellFolder = AppPaths.support.appendingPathComponent("login-shell")
        do {
            // 빈 .zshrc 라도 있어야 한다 — 하나도 없으면 zsh 가 처음 쓰는 사람용 질문을 띄운다.
            try FileManager.default.createDirectory(at: shellFolder, withIntermediateDirectories: true)
            try "# \(AppInfo.displayName) 로그인 창은 셸 설정을 읽지 않습니다.\n"
                .write(to: shellFolder.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
        } catch {
            return false
        }
        let configuration = NSWorkspace.OpenConfiguration()
        // 이미 떠 있는 터미널에는 환경 값을 줄 수 없다.
        configuration.createsNewApplicationInstance = true
        configuration.environment = ["ZDOTDIR": shellFolder.path]
        // 사용자가 터미널 창 되살리기를 켜 뒀어도 이 창에서는 옛 창을 되살리지 않는다.
        configuration.arguments = ["-ApplePersistenceIgnoreState", "YES"]
        let attempt = attempts[name]
        Task {
            do {
                let app = try await NSWorkspace.shared.open([url], withApplicationAt: terminal, configuration: configuration)
                // 여는 사이 또 눌렀으면 이 창은 이미 옛것이다.
                if attempts[name] == attempt { terminals[name] = app } else { app.forceTerminate() }
            } catch {
                Log.info("로그인 터미널을 따로 띄우지 못함 — 평소 방법으로 연다: \(error.localizedDescription)", "app")
                NSWorkspace.shared.open(url)
            }
        }
        return true
    }

    /// 우리가 따로 띄운 터미널을 끈다. 사용자의 터미널은 건드리지 않는다.
    /// - Parameter force: 명령이 아직 도는 창도 묻지 않고 끈다(그냥 끄면 터미널이 "실행 중인 프로세스를 끝낼까요?" 를 묻는다).
    static func closeTerminal(_ name: String, force: Bool = false) {
        guard let app = terminals.removeValue(forKey: name), !app.isTerminated else { return }
        if force { app.forceTerminate() } else { app.terminate() }
    }
}
