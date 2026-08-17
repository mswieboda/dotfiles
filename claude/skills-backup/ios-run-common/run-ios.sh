#!/usr/bin/env bash
# ============================================================================
# BACKUP COPY — NOT LIVE, NOT SYMLINKED. This is a point-in-time snapshot
# for version-control/rollback purposes only. Claude Code reads the real,
# possibly-newer version from:
#   ~/.claude/skills/ios-run-common/run-ios.sh
# ALWAYS diff against that path before trusting anything here as current.
# ============================================================================
# Shared by the iphone-run and ipad-run skills. Builds the 'Staging' scheme
# / 'Debug (Staging)' configuration of the tastytrade iOS app and installs
# it on an iOS Simulator (booting it with its window visible) or the single
# connected real device.
#
# Usage: run-ios.sh "<Default Sim> (<OS>)" [raw-arg]
#   raw-arg empty          -> use the default sim spec (arg 1)
#   raw-arg == "device"    -> the single connected real iOS device
#   raw-arg == "Name (OS)" -> override simulator, e.g. "iPhone 16 (18.5)"
set -euo pipefail

DEFAULT_SIM="$1"
RAW_ARG="${2:-}"

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
BASENAME="$(basename "${REPO_ROOT:-}")"
if [[ -z "$REPO_ROOT" || ! ( "$BASENAME" == "boulangerie-workspace" || "$BASENAME" == boulangerie-workspace-wt-* ) ]]; then
  echo "ERROR: not inside boulangerie-workspace or a boulangerie-workspace-wt-* worktree (found: ${REPO_ROOT:-<none>})" >&2
  exit 1
fi

APP_DIR="$REPO_ROOT/ios-trading/app"
cd "$APP_DIR"

if [[ ! -f tastytrade.xcodeproj/project.pbxproj ]]; then
  echo "tastytrade.xcodeproj missing — running make project..."
  make project
fi

BUNDLE_ID="com.tastyworks.mobile.iphone"
SCHEME="Staging"
CONFIG="Debug (Staging)"

if [[ "$RAW_ARG" == "device" ]]; then
  MODE="DEVICE"
  DEVICE_LINES=$(xcrun xctrace list devices 2>&1 | sed -n '/== Devices ==/,/== Simulators ==/p' | grep -v '== ' | grep -v '^$' || true)
  COUNT=$(printf '%s\n' "$DEVICE_LINES" | grep -c . || true)
  if [[ "$COUNT" -ne 1 ]]; then
    echo "ERROR: expected exactly one connected iOS device, found $COUNT:" >&2
    printf '%s\n' "$DEVICE_LINES" >&2
    exit 1
  fi
  UDID=$(printf '%s\n' "$DEVICE_LINES" | grep -oE '\(([0-9A-Fa-f-]{8,40})\)$' | tail -1 | tr -d '()')
  DEST="platform=iOS,id=$UDID"
  echo "Target device: $DEVICE_LINES"
else
  MODE="SIM"
  TARGET="${RAW_ARG:-$DEFAULT_SIM}"
  if [[ "$TARGET" =~ ^(.*)\ \(([^()]+)\)$ ]]; then
    DEVICE_TYPE="${BASH_REMATCH[1]}"
    OS_VERSION="${BASH_REMATCH[2]}"
  else
    echo "ERROR: could not parse simulator spec '$TARGET' — expected format 'Device Name (OS version)'" >&2
    exit 1
  fi

  UDID=$(xcrun simctl list devices available -j | python3 -c "
import json, sys
data = json.load(sys.stdin)
target_name = '''$DEVICE_TYPE'''
target_os = '''$OS_VERSION'''
for runtime, devices in data['devices'].items():
    if 'iOS' not in runtime:
        continue
    ver = runtime.split('iOS-')[-1].replace('-', '.')
    if ver != target_os:
        continue
    for d in devices:
        if d['name'] == target_name and d.get('isAvailable'):
            print(d['udid'])
            sys.exit(0)
")
  if [[ -z "$UDID" ]]; then
    echo "ERROR: simulator '$TARGET' not found. Available devices:" >&2
    xcrun simctl list devices available >&2
    exit 1
  fi

  xcrun simctl boot "$UDID" 2>/dev/null || true
  open -a Simulator --args -CurrentDeviceUDID "$UDID"

  for _ in $(seq 1 60); do
    STATE=$(xcrun simctl list devices -j | python3 -c "
import json, sys
data = json.load(sys.stdin)
for r in data['devices'].values():
    for d in r:
        if d['udid'] == '$UDID':
            print(d['state'])
")
    [[ "$STATE" == "Booted" ]] && break
    sleep 1
  done
  DEST="platform=iOS Simulator,id=$UDID"
  echo "Target simulator: $TARGET ($UDID)"
fi

echo "Building $SCHEME / $CONFIG for $DEST ..."
xcodebuild build -project tastytrade.xcodeproj -scheme "$SCHEME" -configuration "$CONFIG" -destination "$DEST" -allowProvisioningUpdates

BUILT_PRODUCTS_DIR=$(xcodebuild -showBuildSettings -project tastytrade.xcodeproj -scheme "$SCHEME" -configuration "$CONFIG" -destination "$DEST" 2>/dev/null | sed -n 's/^ *BUILT_PRODUCTS_DIR = //p' | head -1)
APP_PATH="$BUILT_PRODUCTS_DIR/tastytrade.app"
if [[ ! -d "$APP_PATH" ]]; then
  echo "ERROR: built app not found at $APP_PATH" >&2
  exit 1
fi

if [[ "$MODE" == "DEVICE" ]]; then
  xcrun devicectl device install app --device "$UDID" "$APP_PATH"
  xcrun devicectl device process launch --device "$UDID" "$BUNDLE_ID"
else
  xcrun simctl install "$UDID" "$APP_PATH"
  xcrun simctl launch "$UDID" "$BUNDLE_ID"
fi

echo "Installed and launched $BUNDLE_ID on $UDID"
