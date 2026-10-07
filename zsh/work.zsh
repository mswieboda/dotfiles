# ~/dotfiles/zsh/work.zsh — work-machine-only env vars, tokens, aliases
# secrets/tokens (JIRA_TOKEN, GIT_TOKEN, etc.) do NOT live here — see ~/.zshrc.local

# --- win defender anti-virus check ---
alias wdav-check="$HOME/dev/wdav-check/wdav-check.sh"

# --- RUBY ---
# alias be="bundle exec"

# tw and dough specific aliases
# alias twapijsupdate="cd $HOME/code/tastyworks-api-js && npm run build && cd $HOME/code/bad-trader-mobile-app && rm -rf node_modules/@badtraderapp/tastyworks-api/dist && cp -r ../tastyworks-api-js/dist node_modules/@badtraderapp/tastyworks-api/dist"
# alias twapijs="alias twapijsupdate && twapijsupdate"
# alias drs="./../ruby-deploy-utils/deploy-ruby-service.sh"
# alias release-gem="./../ruby-deploy-utils/release-gem.sh"
# alias run-chef="./../ruby-deploy-utils/run-chef.sh"

# rbenv
# eval "$(rbenv init -)"

# --- MOBILE DEV ---

_iphone_default_device="iPhone 17"
_android_default_device="Pixel_9a"

_boulangerie_matches() {
  local candidates=(${(f)"$(printf '%s\n' $HOME/dev/boulangerie-workspace*(N:t))"})
  local term
  for term in "$@"; do
    candidates=(${(f)"$(printf '%s\n' "${candidates[@]}" | grep -i -- "$term")"})
  done
  printf '%s\n' "${candidates[@]}"
}

ml() {
  _boulangerie_matches "$@"
}

mz() {
  if [[ "$*" == "" ]]; then
    cd "$HOME/dev/boulangerie-workspace"
    return
  fi

  local matches=("${(@f)$(_boulangerie_matches "$@")}")
  case ${#matches[@]} in
    0) echo "no match" >&2; return 1 ;;
    1) cd "$HOME/dev/${matches[1]}" ;;
    *)
      # multiple matches: fall back to most recently modified as the tiebreak
      local newest
      newest="$(ls -dt "${matches[@]/#/$HOME/dev/}" | head -1)"
      echo "multiple matches, picking most recent:" >&2
      printf '  %s\n' "${matches[@]}" >&2
      cd "$newest"
      ;;
  esac
}

# # both require `fasd`, and while they work for symlinks
# # they require you to have `cd`'d there before! so i replaced with above
# alias mz="fasd_cd -d $HOME/dev/boulangerie-workspace"
# alias ml="fasd -d -l $HOME/dev/boulangerie-workspace"

# requires `fzf`
mzz() {
  candidates=("$HOME/dev/boulangerie-workspace"*)
  local query="$*"
  match="$(printf '%s\n' "${candidates[@]:t}" | fzf --query "$query")"
  cd $HOME/dev/$match
}

# adds `idea` to PATH
export PATH="/Applications/IntelliJ IDEA.app/Contents/MacOS:$PATH"

# NOTE: does not load Android devices using this! use the `mij` workflow instead
#       same way, `mij wt hide` to fuzzy search.
#       TODO: copy workflow scripts here later to have them backed up
# # requires `fzf`
# mij() {
#   # NOTE: make sure `idea` is in PATH!
#   local dir=""
#
#   if [[ "$*" == "." || "$*" == ".." ]]; then
#     dir="$PWD/$*"
#   elif [[ -z "${*//[[:space:]]/}" ]]; then
#     dir="$HOME/dev/boulangerie-workspace"
#   else
#     dir="$(mzz $*)"
#   fi
#
#   # DO NOT DO -n because it can't find Android devices anymore!!!
#   # open -na "IntelliJ IDEA.app" --args "$dir"
#
#   open -a "IntelliJ IDEA.app" --args "$dir"
# }

android-em() {
  local args="${*:-$_android_default_device}"

  echo "Launching emulator: $args"

  nohup emulator -avd $args > /dev/null 2>&1 & disown
}

# resolves the adb serial for a device: "device" for the single connected
# real device, or an AVD name among currently RUNNING emulators. read-only,
# does not boot anything (for that, use android-em/android-run)
_android_resolve_serial() {
  local target="${1:-$_android_default_device}"

  if [[ "$target" == "device" ]]; then
    local devices=("${(f)$(adb devices -l | awk 'NR>1 && $1!="" && $0 !~ /emulator-/ {print $1}')}")
    if [[ ${#devices[@]} -ne 1 ]]; then
      echo "ERROR: expected exactly one connected real Android device, found ${#devices[@]}:" >&2
      adb devices -l >&2
      return 1
    fi
    echo "${devices[1]}"
    return 0
  fi

  local s name
  for s in $(adb devices | awk 'NR>1 && $2=="device" {print $1}'); do
    if [[ "$s" == emulator-* ]]; then
      name=$(adb -s "$s" emu avd name 2>/dev/null | head -1 | tr -d '\r')
      [[ "$name" == "$target" ]] && { echo "$s"; return 0; }
    fi
  done

  echo "ERROR: no running emulator found named '$target'. Connected devices:" >&2
  adb devices -l >&2
  return 1
}

android-log() {
  local default_filter=">>>"
  local filter="${*:-$default_filter}"
  local serial
  serial="$(_android_resolve_serial "$_android_default_device")" || return 1

  echo "Logging Android device: $serial filter: $filter"

  adb -s "$serial" logcat --pid=$(adb -s "$serial" shell pidof -s com.ig.tastyworks.app) \
    | tee /tmp/tastytrade-android-full.log \
    |  grep --line-buffered "$filter" \
    | bat -pp -l log
}

android-run() {
  local args="${*:-$_android_default_device}"

  echo "Building and running Android device: $args"

  ~/.claude/skills/android-run/run.sh "$args"
}

iphone-r-pkgs() {
  xcodebuild -resolvePackageDependencies -project ./ios-trading/app/tastytrade.xcodeproj
}

# scans installed iOS Simulator runtimes for a bare device name (e.g.
# "iPhone 17") and prints "<os_version> <udid>" for the newest installed
# runtime, or nothing (exit 1) if none is found
_iphone_scan_runtime() {
  local device_name="$1"

  xcrun simctl list devices available -j | python3 -c "
import json, sys
data = json.load(sys.stdin)
target = '''$device_name'''
best = None
for runtime, devices in data['devices'].items():
    if 'iOS' not in runtime:
        continue
    ver = runtime.split('iOS-')[-1].replace('-', '.')
    parts = tuple(int(x) for x in ver.split('.'))
    for d in devices:
        if d['name'] == target and d.get('isAvailable'):
            if best is None or parts > best[0]:
                best = (parts, ver, d['udid'])
if best:
    print(f'{best[1]} {best[2]}')
"
}

# prints the UDID of the newest installed simulator runtime for a bare
# device name (e.g. "iPhone 17"), defaulting to $_iphone_default_device
iphone-udid() {
  local device_name="${1:-$_iphone_default_device}"
  local result="$(_iphone_scan_runtime "$device_name")"

  if [[ -z "$result" ]]; then
    echo "ERROR: no installed simulator runtime found for '$device_name'" >&2
    return 1
  fi

  echo "${result#* }"
}

iphone-run() {
  local args="${*:-$_iphone_default_device}"
  local spec="$args"

  if [[ "$args" != "device" && "$args" != *" ("* ]]; then
    local result="$(_iphone_scan_runtime "$args")"
    if [[ -z "$result" ]]; then
      echo "ERROR: no installed simulator runtime found for '$args'" >&2
      return 1
    fi
    spec="$args (${result% *})"
  fi

  echo "Building and running iPhone from $PWD sim: $spec"

  ~/.claude/skills/ios-run-common/run-ios.sh "$spec"
}

# filters logs from iPhone (relaunches in sim)
iphone-log() {
  local default_filter=">>>"
  local filter="${*:-$default_filter}"
  local udid
  udid="$(iphone-udid "$_iphone_default_device")" || return 1

  echo "Logging iPhone udid: $udid filter: $filter"

  xcrun simctl spawn "$udid" log stream --level debug --predicate 'processImagePath contains "tastytrade"' --style compact \
    | tee /tmp/tastytrade-iphone-full.log \
    | grep --line-buffered "$filter" \
    | bat -pp -l log
}

# --- ALFRED WORKFLOWS backups ---
# backed up Alfred workflow scripts for `mij`
# Script Filter (keyword: mij Language: /bin/zsh --no-rcs)
# for dir in "$HOME/dev/boulangerie-workspace"*; do
#   name="${dir:t}"
#   cat <<EOF
# {"title": "$name", "arg": "$dir"}
# EOF
# done | jq -s '{items: .}'
# Run Script (Language: /bin/zsh --no-rcs)
# # clears out log
# echo -n "" > /tmp/alfred-debug.log
# echo ">>> RUN SCRIPT" >> /tmp/alfred-debug.log
#
# export PATH="$HOME/.jenv/bin:$PATH"
# echo ">>> HOME: $HOME" >> /tmp/alfred-debug.log
# echo ">>> PATH: $PATH" >> /tmp/alfred-debug.log
# eval "$(jenv init -)"
#
# boule_workspace_dir_name=$1
# echo ">>> boule_workspace_dir_name: $boule_workspace_dir_name" >> /tmp/alfred-debug.log
#
# # or version from `jenv local` inside of `$boule_workspace_dir_name`
# cd $boule_workspace_dir_name
# echo ">>> pwd: $PWD" >> /tmp/alfred-debug.log
# java_ver=$(jenv local)
# echo ">>> java_ver: $java_ver" >> /tmp/alfred-debug.log
# jenv shell $java_ver
#
# jenv_shell=$(jenv shell)
# echo ">>> jenv_shell: $jenv_shell" >> /tmp/alfred-debug.log
# echo ">>> JENV_VERSION: $JENV_VERSION" >> /tmp/alfred-debug.log
#
# echo ">>> OPENING IntelliJ" >> /tmp/alfred-debug.log
# open -a "IntelliJ IDEA.app" "$boule_workspace_dir_name"

# requires `fzf`
mxc() {
  local dir=""

  if [[ "$*" == "." || "$*" == ".." ]]; then
    dir="$PWD/$*"
  elif [[ -z "${*//[[:space:]]/}" ]]; then
    dir="$HOME/dev/boulangerie-workspace"
  else
    dir="$(mzz $*)"
  fi

  open -a "Xcode.app" "$dir/ios-trading/app/tastytrade.xcodeproj"
}

# mij_old() {
#   mz "$@"
#   open -a "IntelliJ IDEA.app" --args "./"
# }

# --- Android ---
# JAVA_HOME not needed, as it's done via jenv
export ANDROID_HOME=$HOME/Library/Android/sdk
export ANDROID_SDK_ROOT=$HOME/Library/Android/sdk
export PATH=$PATH:$ANDROID_HOME/emulator
export PATH=$PATH:$ANDROID_HOME/tools
export PATH=$PATH:$ANDROID_HOME/tools/bin
export PATH=$PATH:$ANDROID_HOME/platform-tools

# --- React Native ---
# Android ReactNative fastlane deployment to Google
# https://docs.fastlane.tools/getting-started/android/setup/#set-up-environment-variables
# export LC_ALL=en_US.UTF-8
# export LANG=en_US.UTF-8

# --- Java ---
# sdkman for java JDK zulu 11 (NOT USING - jenv instead!)
# THIS MUST BE AT THE END OF THE FILE FOR SDKMAN TO WORK!!!
# export SDKMAN_DIR="$HOME/.sdkman"
# [[ -s "$HOME/.sdkman/bin/sdkman-init.sh" ]] && source "$HOME/.sdkman/bin/sdkman-init.sh"

# jEnv - JDK env switcher like nvm, rbenv etc
export PATH="$HOME/.jenv/bin:$PATH"
eval "$(jenv init -)"

# --- JavaScript / Node / ETC ---
# yarn and node modules
# export PATH="$HOME/.yarn/bin:$HOME/.config/yarn/global/node_modules/.bin:$PATH"

# nvm Node Version Manager
# export NVM_DIR="$HOME/.nvm"
# [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
# [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

# fnm (Fast Node Manager, better then nvm)
eval "$(fnm env --use-on-cd --shell zsh)"


# --- Claude ---
# Anthropic API key, pulled from macOS Keychain rather than hardcoded — same pattern
# should be used for any other tokens (see ~/.zshrc.local for machine-local secrets)
# export ANTHROPIC_API_KEY=$(security find-generic-password -s "Claude Code" -w)

# CTRL+G opens the prompt in Sublime; --wait blocks so the TUI waits for the save/close
alias claude='EDITOR="subl --new-window --wait" claude'

# --- ASDF ---
# # asdf
# export ASDF_DATA_DIR="~/.asdf" # not needed, unless needs to customize
# export PATH="${ASDF_DATA_DIR:-$HOME/.asdf}/shims:$PATH"
# # append completions to fpath
# fpath=(${ASDF_DATA_DIR:-$HOME/.asdf}/completions $fpath)

# --- DIR ENV ---
# # direnv
# eval "$(direnv hook zsh)"



# --- Nomad ---
# tool to access tasty backend web servers
source "/Users/matt.swieboda@tastytrade.com/dev/tastyworks-developer-guides/nomad/nomad-commands.sh"
