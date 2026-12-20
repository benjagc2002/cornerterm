# Cornerterm

A native macOS floating terminal that lives collapsed in the bottom-right corner of your screen for quick one-off commands and live command status without notifications.

Built with Swift 6, SwiftUI, AppKit, and [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm). No Electron, no Dock icon, and no menu bar clutter.

**[⬇ Download Cornerterm for macOS](https://github.com/benjagc2002/cornerterm/releases/latest/download/Cornerterm.dmg)** — signed and notarized by Apple, macOS 14 Sonoma or later. Or with Homebrew: `brew tap benjagc2002/tap && brew trust benjagc2002/tap && brew install --cask cornerterm`.

<p align="center"><img src="docs/expanded.png" width="510" alt="Cornerterm expanded in the bottom-right corner"></p>

## Screenshots

### Collapsed status pill

When collapsed, Cornerterm shrinks into a tiny pill anchored to the bottom-right corner showing the status of your last or currently running command:

| Ready | Running | Failed |
| :---: | :---: | :---: |
| <img src="docs/pill-ready.png" width="160" alt="Cornerterm pill ready"> | <img src="docs/pill-running.png" width="240" alt="Cornerterm pill running npm run build"> | <img src="docs/pill-failed.png" width="260" alt="Cornerterm pill failed pod install"> |

- **Green (`#7EE2A0`)**: ready, or last command succeeded (with relative time).
- **Blue (`#8FB4FF`)**: command running with a live elapsed timer (`m:ss`).
- **Red (`#FF7B72`)**: last command exited with a non-zero status (`failed (exit N)`).

### Expanded card

Click the pill or press ``Control + ` `` to expand a 470 pt interactive terminal running your login shell (`$SHELL -l`), with your current directory and Git branch in the header and one-click saved command chips (`⌘1`–`⌘9`).

<p align="center"><img src="docs/expanded.png" width="510" alt="Cornerterm expanded card with saved command chips and terminal output"></p>

To regenerate these documentation PNGs offscreen with demo data (no window shown, no shell spawned, no hotkey registered):

```bash
/path/to/Cornerterm.app/Contents/MacOS/Cornerterm -snapshot ./docs
```

## Why

Most day-to-day commands are quick one-offs — running a test suite, kicking off a build, installing pods, checking `git status`, or deploying — that don't deserve a full terminal window or losing your place in your editor.

**Cornerterm** stays parked in the corner as a non-activating panel:

- **Never steals focus** at launch or while collapsed — only takes keyboard focus when you explicitly expand it, and returns focus to your previous app when you collapse it.
- **Keeps running in the background** — collapse the card while a build runs and watch the pill turn blue with an elapsed timer, then green or red when it finishes.
- **Zero notifications** — no Notification Center banners, no Dock badges, and no alert sounds.

## Shortcuts

| Shortcut | Action |
| :--- | :--- |
| ``Control + ` `` | Toggle Cornerterm globally (uses Carbon `RegisterEventHotKey`, no Accessibility permissions required). To change the default shortcut, edit the single constant `HotkeyConfiguration.togglePanel` in [GlobalHotkeyManager.swift](Sources/Cornerterm/System/GlobalHotkeyManager.swift). |
| `Esc` | Collapse the panel (or dismiss the Save command sheet). |
| `⌘1` – `⌘9` | Run the corresponding saved command chip. |
| `⌘N` | Save the current or last command as a chip (persisted in `~/Library/Application Support/Cornerterm/commands.json`). |
| `⌘K` | Clear the terminal. |
| `⌘C` | Copy the current selection, or copy the visible terminal output when nothing is selected (`⌘V` pastes). |
| `⌘Q` | Quit Cornerterm (when expanded). |

## How Status Works

When launching `zsh -l`, Cornerterm prepares a lightweight `ZDOTDIR` wrapper directory under `~/Library/Application Support/Cornerterm/shell-integration/` that:

1. Sources your real startup files (`~/.zshenv`, `~/.zprofile`, `~/.zshrc`) and immediately restores your original `ZDOTDIR`.
2. Registers `preexec` and `precmd` hooks via `add-zsh-hook` to emit FinalTerm **OSC 133** (`133;C;<command>` on start, `133;D;<exit>` on finish, `133;A` on prompt) and **OSC 7** (current working directory) escape sequences.

Cornerterm parses those sequences incrementally from the PTY stream to update the pill color, command name, elapsed timer, exit code, working directory, and Git branch (read directly from `.git/HEAD` without spawning `git`).

Other shells (`bash`, `fish`, etc.) still launch and work normally as interactive terminals, just without automatic status tracking unless they emit OSC 133 and OSC 7 sequences themselves.

## Build from Source

### Requirements

- macOS 14.0 (Sonoma) or later
- Xcode 16 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

### Build & Test

```bash
xcodegen
xcodebuild -scheme Cornerterm -configuration Release -destination 'platform=macOS' -derivedDataPath ./build build
```

Run the unit test suite:

```bash
xcodegen
xcodebuild -scheme Cornerterm -configuration Debug -destination 'platform=macOS' -derivedDataPath ./build test
```

You can also open the generated `Cornerterm.xcodeproj` in Xcode and run the `Cornerterm` scheme directly.

## Credits

- [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) by Miguel de Icaza (MIT License) — native Swift VT100/Xterm terminal emulator powering the embedded PTY.

## License

MIT License. See [LICENSE](LICENSE) for details.
