# CursorAwake

A macOS 14+ menu bar app and CLI for one local session. Choose display sleep prevention on its own or add periodic pointer movement while idle.

<p>
  <img src="docs/ready.png" alt="Ready to run until stopped" width="290">
  <img src="docs/active.png" alt="Countdown and next movement" width="290">
  <img src="docs/settings.png" alt="Session settings" width="290">
</p>

The previews use sample session data.

### Day cycle

<p>
  <img src="docs/sunrise.png" alt="Sunrise at the start" width="212">
  <img src="docs/noon.png" alt="Midday halfway through" width="212">
  <img src="docs/sunset.png" alt="Sunset near the end" width="212">
  <img src="docs/night.png" alt="Moon and stars after the session" width="212">
</p>

Timed sessions move from sunrise through midday to night. Sunset warms over the final five minutes or the last quarter of a short session, whichever is shorter. **Until stopped** shows night while idle and midday light with drifting clouds while active. Pausing freezes the landscape. Resuming catches up with the timer. Reduce Motion disables drifting clouds and animated transitions.

## Quick start

[Download the Apple Silicon build](https://github.com/leue21/cursorawake/releases/latest) for macOS 14 or later. Extract the ZIP and keep the app and CLI together. From the extracted directory, run `open CursorAwake.app`.

Version 0.2.0 is ad hoc signed and has not been notarized by Apple. Gatekeeper may block a downloaded copy. To verify the download, place the accompanying checksum file next to the ZIP and run `shasum -a 256 -c CursorAwake-0.2.0-arm64.zip.sha256`.

### Build from source

From source, use Xcode's Swift toolchain and an Apple Development signing identity.

```sh
git clone https://github.com/leue21/cursorawake.git
cd cursorawake
make build
open CursorAwake.app
./cursorawake status --json
```

Without a development certificate, use `make SIGNING_IDENTITY=- build`. Ad hoc builds may lose Accessibility approval after recompilation. For a packaged build keep the app beside the CLI or install the app in Applications.

Open Settings with Cmd+, in the popover. Use **Keep awake only** for display sleep prevention without Accessibility access. Pointer mode requires approving the app in macOS settings and passing its movement test. Movement pauses during input. Verification checks the pointer coordinates. The app does not read Teams presence.

The menu bar icon is outlined when idle and filled during a session. Secondary activation opens a quick menu with presets, resume, stop and quit. Enable the optional Control+Option+Command+A global toggle under General. Launch at login is managed by macOS and may require approval in Login Items.

## CLI

```sh
cursorawake start 30m
cursorawake duration 2h
cursorawake duration forever
cursorawake status
cursorawake status --json
cursorawake stop
cursorawake start 2h
cursorawake toggle
cursorawake start forever
cursorawake stop
cursorawake 15                 # foreground, Ctrl+C to stop
cursorawake config edit        # $EDITOR or nvim
cursorawake --init             # create missing config
cursorawake --config           # show effective settings
```

During a session, choose any preset or run `cursorawake duration 15m` to set the remaining time from now. Selecting the same preset resets its countdown. Use ∞ or `duration forever` to remove the deadline. The session ID, pause state and movement schedule stay intact. The landscape follows the new timer. CLI changes apply only to the active session.

Start and toggle launch the app in the background if necessary. The CLI uses a local message port scoped to the login and config file. Status and stop can run without launching the app. Only one session runs per configuration. Explicit durations override the selected preset for one session. Bare durations and no arguments wait in the foreground. Durations accept 1–1440 minutes or 1–24 whole hours.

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
resume_on_unlock = 0
work_hours = 0
start_hour = 9
end_hour = 17
auto_update = 0
preset_1 = 15
preset_2 = 30
preset_3 = 60
preset_4 = 120
```

- Locking pauses movement and releases the display assertion. Time continues counting down while the Mac is awake. Use Resume after unlocking or opt into automatic resume.
- Battery mode prevents new sessions on battery and stops a running session when unplugged.
- Working hours limit manual sessions to a daily local-time window. The end is exclusive. Overnight windows work, and equal hours allow all day. The schedule never starts a session.
- Four timed presets accept 1–1440 minutes. The fifth always means until stopped. Remembered selections are stored separately from the file.
- Updates are opt-in. A standard Apple Silicon Homebrew install can run `brew upgrade --cask leue21/tap/cursorawake` manually or automatically when stopped, at launch and then daily. Reopen the app after an upgrade. Local development builds skip upgrades. The cask must be published first.

## Development

```sh
make test          # core, CLI, signatures and plist
make ui-test       # invisible SwiftUI settings test
make check         # both suites, real CLI/app integration, formatting
make screenshots   # regenerate README previews
make format
make release       # optimized ZIP, checksum and arm64 cask
```

Use a logged-in macOS session for UI tests. Tests use temporary config files. The integration test briefly prevents sleep in its own background app process without moving the pointer. Session unit tests simulate input, time, and assertions. A local release archive uses ad hoc signing by default. Run a clean build after changing the signing identity.

## Distribution

The CI workflow checks and packages changes without publishing. The signed release workflow is manually triggered on the version tag, for example `v0.2.0`. It requires a GitHub environment named `release` with secrets `P12_BASE64` (Developer ID Application identity), `P12_PASSWORD`, `APPLE_ID`, `TEAM_ID` and `APP_PASSWORD` (app-specific). It prepares a GitHub draft release. Update both bundle version fields before tagging a new version.

For local distribution builds use `make RELEASE_IDENTITY="Developer ID Application" NOTARY_PROFILE=CursorAwake release` with a configured notarytool profile. The package script submits the ZIP, staples the app, verifies the extracted signatures, minimum OS and Gatekeeper assessment, and calculates the final checksum. The arm64 cask uses `GITHUB_REPOSITORY` or defaults to `leue21/cursorawake`.

Verify the notarized download on a clean Mac, including first launch, permission approval and revocation, locking, login, battery transitions and stop. Publish the matching ZIP before placing the generated `dist/cursorawake.rb` in `Casks/` in the Homebrew tap. Once published, install with `brew install --cask leue21/tap/cursorawake`. Test a real upgrade from the prior version.
