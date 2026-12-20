import Foundation

/// Prepares a ZDOTDIR wrapper directory that transparently sources the user's
/// real zsh startup files (~/.zshenv, ~/.zprofile, ~/.zshrc, ~/.zlogin) and
/// injects OSC 133 (command start/end + exit code) and OSC 7 (CWD) hooks.
struct ShellIntegration: Sendable {
    let integrationDirectory: URL

    init(integrationDirectory: URL = ShellIntegration.defaultDirectory) {
        self.integrationDirectory = integrationDirectory
    }

    static var defaultDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("Cornerterm", isDirectory: true)
            .appendingPathComponent("shell-integration", isDirectory: true)
    }

    struct LaunchConfiguration: Sendable {
        let executable: String
        let args: [String]
        let environment: [String]
        let execName: String
    }

    func prepareZshWrapper() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: integrationDirectory, withIntermediateDirectories: true)

        let zshenv = """
        _cornerterm_orig="${CORNERTERM_ORIG_ZDOTDIR:-$HOME}"
        [[ -f "$_cornerterm_orig/.zshenv" ]] && source "$_cornerterm_orig/.zshenv"
        """

        let zprofile = """
        _cornerterm_orig="${CORNERTERM_ORIG_ZDOTDIR:-$HOME}"
        [[ -f "$_cornerterm_orig/.zprofile" ]] && source "$_cornerterm_orig/.zprofile"
        """

        let zshrc = """
        _cornerterm_orig="${CORNERTERM_ORIG_ZDOTDIR:-$HOME}"
        if [[ -n "${CORNERTERM_ORIG_ZDOTDIR:-}" ]]; then
          export ZDOTDIR="$CORNERTERM_ORIG_ZDOTDIR"
        else
          unset ZDOTDIR
        fi
        unset CORNERTERM_ORIG_ZDOTDIR

        [[ -f "$_cornerterm_orig/.zshrc" ]] && source "$_cornerterm_orig/.zshrc"
        unset _cornerterm_orig

        # Cornerterm OSC 133 + OSC 7 shell integration
        autoload -Uz add-zsh-hook
        typeset -g __cornerterm_cmd_running=0

        __cornerterm_osc_escape() {
          local s="$1"
          s="${s//$'\\n'/ }"
          s="${s//$'\\r'/ }"
          s="${s//$'\\e'/}"
          s="${s//$'\\a'/}"
          print -rn -- "$s"
        }

        __cornerterm_preexec() {
          __cornerterm_cmd_running=1
          local cmd
          cmd="$(__cornerterm_osc_escape "$1")"
          printf '\\033]133;C;%s\\007' "$cmd"
        }

        __cornerterm_precmd() {
          local exit_code=$?
          if (( __cornerterm_cmd_running )); then
            __cornerterm_cmd_running=0
            printf '\\033]133;D;%d\\007' "$exit_code"
          fi
          printf '\\033]7;file://%s%s\\007' "${HOST:-localhost}" "$PWD"
          printf '\\033]133;A\\007'
        }

        add-zsh-hook preexec __cornerterm_preexec
        add-zsh-hook precmd __cornerterm_precmd
        """

        try zshenv.write(to: integrationDirectory.appendingPathComponent(".zshenv"), atomically: true, encoding: .utf8)
        try zprofile.write(to: integrationDirectory.appendingPathComponent(".zprofile"), atomically: true, encoding: .utf8)
        try zshrc.write(to: integrationDirectory.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
    }

    func makeLaunchConfiguration(
        baseEnvironment: [String: String] = ProcessInfo.processInfo.environment
    ) -> LaunchConfiguration {
        let shell = baseEnvironment["SHELL"].flatMap { $0.isEmpty ? nil : $0 } ?? "/bin/zsh"
        let shellName = URL(fileURLWithPath: shell).lastPathComponent

        var env = baseEnvironment
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["TERM_PROGRAM"] = "Cornerterm"

        if shellName == "zsh" {
            if (try? prepareZshWrapper()) != nil {
                if let existingZdotdir = baseEnvironment["ZDOTDIR"], !existingZdotdir.isEmpty {
                    env["CORNERTERM_ORIG_ZDOTDIR"] = existingZdotdir
                } else {
                    env.removeValue(forKey: "CORNERTERM_ORIG_ZDOTDIR")
                }
                env["ZDOTDIR"] = integrationDirectory.path
            }
        }

        let envArray = env.map { "\($0.key)=\($0.value)" }.sorted()
        return LaunchConfiguration(
            executable: shell,
            args: ["-l"],
            environment: envArray,
            execName: "-" + shellName
        )
    }
}
