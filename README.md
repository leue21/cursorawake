<p align="center">
  <img src="docs/overview.png" width="100%" alt="CursorAwake for macOS. A one-hour session started in the terminal appears in the menu bar with 42 minutes left.">
</p>

<p align="center">
  <a href="https://github.com/leue21/cursorawake/releases/latest"><strong>Download for Apple Silicon</strong></a> ·
  <a href="#install-with-homebrew">Homebrew</a> ·
  <a href="#cli">CLI</a> ·
  <a href="#configuration">Configuration</a> ·
  <a href="https://github.com/leue21/cursorawake/issues">Report a bug</a>
</p>

# CursorAwake for macOS

Keep your Mac awake during a presentation, a long build, or a screen share. Start a timer in the **menu bar** or **terminal** and change it from either one. CursorAwake is a native Swift app for macOS 14 Sonoma or later.

- **Keep awake only** prevents idle display sleep. No Accessibility permission needed.
- **Optional mouse jiggler** moves your pointer a few points and back when idle. Movement pauses when you use your Mac.
- **Session controls** let you change the time remaining, stop on battery power, or limit sessions to working hours.

## Install with Homebrew

The [Homebrew cask](https://github.com/leue21/homebrew-tap/blob/main/Casks/cursorawake.rb) installs both the app and `cursorawake` on Apple Silicon.

```sh
brew install --cask leue21/tap/cursorawake
open -a CursorAwake
```

If Homebrew asks you to trust the tap, review the cask above. To trust just this cask, run `brew trust --cask leue21/tap/cursorawake` and retry the install.

**Prefer a ZIP?** [Download CursorAwake 0.2.2](https://github.com/leue21/cursorawake/releases/download/v0.2.2/CursorAwake-0.2.2-arm64.zip) and its [SHA-256 checksum](https://github.com/leue21/cursorawake/releases/download/v0.2.2/CursorAwake-0.2.2-arm64.zip.sha256). Run `shasum -a 256 -c CursorAwake-0.2.2-arm64.zip.sha256` in the download directory. Extract the ZIP and keep the app beside the CLI or move the app to Applications.

Version 0.2.2 is ad hoc signed and has not been notarized by Apple. Gatekeeper may block downloaded builds. You can also [build from source](#build-from-source).

## Your first session

1. Open CursorAwake. In the popover, use `Cmd+,` for Settings.
2. Enable **Keep awake only** for display sleep prevention. For pointer movement, use **Test pointer movement**. If access is missing, use **Request pointer access**, grant permission in macOS, then retry. If the test succeeds despite a negative permission check, repeat it after relaunching.
3. Choose a preset and start. Select another duration at any time to reset the countdown, or choose **∞** to run until stopped.

<p align="center">
  <img src="docs/day-cycle.gif" width="300" alt="Accelerated one-hour timer showing sunrise, midday, sunset and night">
  &nbsp;
  <img src="docs/settings.png" width="258" alt="Session settings for pointer distance, interval, idle delay, duration and presets">
</p>

The accelerated preview uses sample data. [Sunrise](docs/sunrise.png) gives way to [midday](docs/noon.png), [sunset](docs/sunset.png), and [night](docs/night.png). Reduce Motion disables the transitions. **Until stopped** shows the moon and stars while idle and midday light while active.

### Read the menu bar at a glance

<img src="docs/menu-icons.png" width="240" alt="Idle, active, paused and error symbols on light and dark menu bars">

From left to right, the icons mean **idle**, **active**, **paused**, and **error**. The quick menu offers presets and session controls. Under General, you can show time remaining, launch at login, or enable `Control+Option+Command+A` to toggle a session.

## CLI

Start a 30-minute session, extend it to two hours from now, then check the result.

```sh
cursorawake start 30m
cursorawake duration 2h
cursorawake status --json
cursorawake stop
```

| Command | Effect |
| --- | --- |
| `cursorawake 15` | Run for 15 minutes in the foreground. Interrupt with `Ctrl+C`. |
| `cursorawake start forever` | Start without a deadline. |
| `cursorawake duration forever` | Remove the current deadline without restarting. |
| `cursorawake toggle` | Start or stop from a shortcut or script. |
| `cursorawake status` | Print the current state and remaining time. |
| `cursorawake config edit` | Edit settings with `$EDITOR` or Neovim. |
| `cursorawake --init` | Create the configuration file if missing. |
| `cursorawake --config` | Print the path and effective settings. |

Start and toggle launch the app in the background if needed. The app and CLI share a local session per configuration. Durations accept 1–1440 minutes or 1–24 whole hours. A duration change keeps the session ID, movement schedule, and pause state intact.

## Common questions

**When should I use this instead of `caffeinate`?** The built-in `caffeinate -di` works for a simple keep-awake task. CursorAwake adds a visible countdown, a shared CLI, saved presets, battery rules, and optional idle pointer movement.

**What happens when I lock my Mac?** The app pauses pointer movement and releases sleep prevention. By default, the session resumes automatically when you unlock your Mac if it hasn’t expired. The countdown continues while the Mac is awake.

**Does CursorAwake control Microsoft Teams or Slack presence?** No. It checks whether the pointer moved and returned. It does not read or set your status in other apps.

## Configuration

Edit `~/.config/cursorawake/config.toml` or use Settings while stopped. Set `CURSORAWAKE_CONFIG` to override the path. The app reads the file on opening the popover while stopped and before starting. Reload discards unsaved fields. Save preserves comments and symlinks and rejects conflicting edits. The file supports flat decimal integers and # comments. Switches use 1 for on and 0 for off.

```toml
distance_points = 2    # 1–100
interval_seconds = 45  # 1–3600
idle_seconds = 30      # 1–3600
duration_minutes = 60  # 0–1440, zero runs until stopped
awake_only = 0
show_time = 0
remember_duration = 1
global_shortcut = 0
stop_on_battery = 0
resume_on_unlock = 1
work_hours = 0
start_hour = 9
end_hour = 17
auto_update = 0
preset_1 = 15
preset_2 = 30
preset_3 = 60
preset_4 = 120
```

- Locking pauses movement and releases the display assertion. Time continues counting down while the Mac is awake. Set `resume_on_unlock = 0` to require manual resume after unlocking.
- Battery mode prevents new sessions on battery and stops a running session when unplugged.
- Working hours limit manual sessions to a daily local-time window. The end is exclusive. Overnight windows work, and equal hours allow all day. The schedule never starts a session.
- Four timed presets accept 1–1440 minutes. The fifth always means until stopped. Remembered selections are stored separately from the file.
- Updates are opt-in. A standard Apple Silicon Homebrew install can run `brew upgrade --cask leue21/tap/cursorawake` manually or automatically when stopped, at launch and then daily. Reopen the app after an upgrade. Local development builds skip upgrades.

## Build from source

With Xcode’s Swift toolchain installed, run the following for a local ad hoc build.

```sh
git clone https://github.com/leue21/cursorawake.git
cd cursorawake
make SIGNING_IDENTITY=- build
open CursorAwake.app
./cursorawake status --json
```

If you have an Apple Development certificate, use `make build` for a stable signing identity. Recompiling an ad hoc build may invalidate Accessibility approval.

<details>
<summary>Developer checks and release packaging</summary>

## Development

```sh
make test          # core, CLI, signatures and plist
make ui-test       # invisible SwiftUI settings test
make check         # both suites, real CLI/app integration, formatting
make screenshots   # regenerate README previews
make format
make package       # local ad hoc ZIP for testing only
```

Use a logged-in macOS session for UI tests. Tests use temporary config files. The integration test briefly prevents sleep in its own background app process without moving the pointer. Session unit tests simulate input, time, and assertions. Only use `make release` for distribution. It requires a Developer ID Application identity and a notarytool profile. Run a clean build after changing the signing identity.

## Distribution

The CI workflow checks and packages changes without publishing. The signed release workflow is manually triggered on the version tag, for example `v0.2.2`. It requires a GitHub environment named `release` with secrets `P12_BASE64` (Developer ID Application identity), `P12_PASSWORD`, `APPLE_ID`, `TEAM_ID` and `APP_PASSWORD` (app-specific). It prepares a GitHub draft release. Update both bundle version fields before tagging a new version.

For local distribution builds use `make RELEASE_IDENTITY="Developer ID Application" NOTARY_PROFILE=CursorAwake release` with a configured notarytool profile. The package script submits the ZIP, staples the app, verifies the extracted signatures, minimum OS and Gatekeeper assessment, and calculates the final checksum. The arm64 cask uses `GITHUB_REPOSITORY` or defaults to `leue21/cursorawake`.

Verify the notarized download on a clean Mac, including first launch, permission approval and revocation, locking, login, battery transitions and stop. Publish the matching ZIP before placing the generated `dist/cursorawake.rb` in `Casks/` in the Homebrew tap. Once published, install with `brew install --cask leue21/tap/cursorawake`. Test a real upgrade from the prior version.

</details>

## License

[MIT License](LICENSE) © 2026 Philipp Leuenberger.
