#!/usr/bin/env bash
# ============================================================================
# BACKUP COPY — NOT LIVE, NOT SYMLINKED. This is a point-in-time snapshot
# for version-control/rollback purposes only. Claude Code reads the real,
# possibly-newer version from:
#   ~/.claude/skills/android-run/run.sh
# ALWAYS diff against that path before trusting anything here as current.
# ============================================================================
# Build (Staging debug), install, and launch the tastytrade Android app
# on an emulator (booting it visibly if needed) or a connected real device.
#
# Usage: run.sh [avd-name|device]
#   (no arg)  -> boots/uses AVD "Pixel_9a"
#   device    -> the single connected real Android device
#   <name>    -> boots/uses the named AVD
set -euo pipefail

TARGET="${1:-Pixel_9a}"

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
BASENAME="$(basename "${REPO_ROOT:-}")"
if [[ -z "$REPO_ROOT" || ! ( "$BASENAME" == "boulangerie-workspace" || "$BASENAME" == boulangerie-workspace-wt-* ) ]]; then
  echo "ERROR: not inside boulangerie-workspace or a boulangerie-workspace-wt-* worktree (found: ${REPO_ROOT:-<none>})" >&2
  exit 1
fi
cd "$REPO_ROOT"

if [[ "$TARGET" == "device" ]]; then
  DEVICES=()
  while IFS= read -r line; do
    [[ -n "$line" ]] && DEVICES+=("$line")
  done < <(adb devices -l | awk 'NR>1 && $1!="" && $0 !~ /emulator-/ {print $1}')
  if [[ ${#DEVICES[@]} -eq 0 ]]; then
    echo "ERROR: no connected real Android device found. 'adb devices -l':" >&2
    adb devices -l >&2
    exit 1
  elif [[ ${#DEVICES[@]} -gt 1 ]]; then
    echo "ERROR: multiple real devices connected, unplug all but one: ${DEVICES[*]}" >&2
    exit 1
  fi
  SERIAL="${DEVICES[0]}"
  echo "Using connected device: $SERIAL"
else
  if ! emulator -list-avds | grep -qx "$TARGET"; then
    echo "ERROR: AVD '$TARGET' not found. Available AVDs:" >&2
    emulator -list-avds >&2
    exit 1
  fi

  SERIAL=""
  for s in $(adb devices | awk 'NR>1 && $2=="device" {print $1}'); do
    if [[ "$s" == emulator-* ]]; then
      name=$(adb -s "$s" emu avd name 2>/dev/null | head -1 | tr -d '\r')
      if [[ "$name" == "$TARGET" ]]; then
        SERIAL="$s"
        break
      fi
    fi
  done

  if [[ -z "$SERIAL" ]]; then
    echo "Booting AVD '$TARGET'..."
    nohup emulator -avd "$TARGET" >/tmp/emulator-"$TARGET".log 2>&1 &
    disown
    for _ in $(seq 1 90); do
      SERIAL=$(adb devices | awk 'NR>1 && $2=="device" {print $1}' | grep '^emulator-' | tail -1 || true)
      if [[ -n "$SERIAL" ]]; then
        booted=$(adb -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
        [[ "$booted" == "1" ]] && break
      fi
      sleep 2
    done
    if [[ -z "$SERIAL" ]]; then
      echo "ERROR: emulator '$TARGET' did not boot in time. See /tmp/emulator-$TARGET.log" >&2
      exit 1
    fi
  fi
  echo "Using emulator: $TARGET ($SERIAL)"
fi

ANDROID_SERIAL="$SERIAL" ./gradlew :android-trading:app:installStagingDebug
adb -s "$SERIAL" shell am start -n com.ig.tastyworks.app/com.tastyworks.app.AppActivity
echo "Installed and launched com.ig.tastyworks.app on $SERIAL"
