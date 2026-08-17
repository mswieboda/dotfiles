<!--
============================================================================
BACKUP COPY — NOT LIVE, NOT SYMLINKED. Point-in-time snapshot only.
Claude Code reads the real, possibly-newer version from:
  ~/.claude/skills/iphone-run/SKILL.md
ALWAYS diff against that path before trusting anything here as current.
============================================================================
-->
---
name: iphone-run
description: Use when asked to build, install, run, or launch the tastytrade iOS app on an iPhone simulator or a connected real iPhone — compiles the Staging configuration and starts it.
---

# iphone-run

DEFAULT_SIM="iPhone 17 (26.5)"

Builds the `Staging` scheme / `Debug (Staging)` configuration and installs it
on an iPhone Simulator (boots it with its window visible if not already
running) or the single connected real iPhone. Bundle id
`com.tastyworks.mobile.iphone`.

Must be run from `boulangerie-workspace` or a `boulangerie-workspace-wt-*`
worktree (the script verifies this).

## Usage

Run `~/.claude/skills/ios-run-common/run-ios.sh "iPhone 17 (26.5)" "<arg>"`
via Bash, where `<arg>` is exactly what the user typed after `/iphone-run`
(empty string if nothing):

| User typed | `<arg>` passed |
|---|---|
| `/iphone-run` | `` (empty — script falls back to the default sim above) |
| `/iphone-run device` | `device` |
| `/iphone-run "iPhone 16 (18.5)"` | `iPhone 16 (18.5)` |

To keep the default in sync with newly-installed Xcode simulator runtimes,
use the `ios-run-update-latest` skill — it edits the `DEFAULT_SIM=` line
above directly, so don't hand-edit that line without also considering
whether that skill should be run instead.

## Common mistakes

- **Simulator name/OS not found**: the script errors and lists
  `xcrun simctl list devices available` — it does not auto-create
  simulators. Check the exact device type + OS version.
- **Multiple real iPhones connected**: the script refuses to guess; connect
  only one for the `device` case.
- Only the last parenthesized group in the sim spec is the OS version, so
  `"iPad (A16) (26.5)"`-shaped strings parse correctly even though the
  device name itself contains parens — don't try to reformat this.
