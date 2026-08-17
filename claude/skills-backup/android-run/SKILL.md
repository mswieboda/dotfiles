<!--
============================================================================
BACKUP COPY — NOT LIVE, NOT SYMLINKED. Point-in-time snapshot only.
Claude Code reads the real, possibly-newer version from:
  ~/.claude/skills/android-run/SKILL.md
ALWAYS diff against that path before trusting anything here as current.
============================================================================
-->
---
name: android-run
description: Use when asked to build, install, run, or launch the tastytrade Android app on an emulator (AVD) or a connected real device — compiles the Staging debug variant and starts it.
---

# android-run

Builds `:android-trading:app:installStagingDebug`, installs it, and launches
`com.ig.tastyworks.app` on an Android emulator or a connected real device.

Must be run from `boulangerie-workspace` or a `boulangerie-workspace-wt-*`
worktree — the script itself verifies this via `git rev-parse --show-toplevel`
and errors out otherwise.

## Usage

Run `~/.claude/skills/android-run/run.sh <arg>` via Bash, where `<arg>` is
whatever the user typed after `/android-run`:

| User typed | `<arg>` passed to the script |
|---|---|
| `/android-run` | (empty — script defaults to AVD `Pixel_9a`) |
| `/android-run device` | `device` |
| `/android-run Pixel_3a` | `Pixel_3a` |

The script:
1. Resolves the target: `device` → the single connected real Android device
   (errors if zero or more than one is connected — plug in exactly one);
   otherwise the named AVD (default `Pixel_9a`), booting it **with its GUI
   window visible** if it isn't already running.
2. Runs `ANDROID_SERIAL=<serial> ./gradlew :android-trading:app:installStagingDebug`
   from the repo root (the fully-qualified task path matters in this
   monorepo — `./gradlew installStagingDebug` alone from inside
   `android-trading/` silently ignores the workspace config).
3. Launches it: `adb -s <serial> shell am start -n com.ig.tastyworks.app/com.tastyworks.app.AppActivity`.

## Common mistakes

- **AVD name doesn't exist**: the script errors and prints `emulator -list-avds`
  output — it does not auto-create AVDs. Check spelling or create the AVD in
  Android Studio first.
- **Multiple devices/emulators connected**: the script refuses to guess which
  one you meant for `device` mode. Disconnect extras.
- **Wrong directory**: must be run from a `boulangerie-workspace*` checkout;
  the script errors immediately otherwise rather than running gradle in the
  wrong place.
