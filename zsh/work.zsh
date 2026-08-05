# ~/dotfiles/zsh/work.zsh — work-machine-only env vars, tokens, aliases
# secrets/tokens (JIRA_TOKEN, GIT_TOKEN, etc.) do NOT live here — see ~/.zshrc.local

# --- win defender anti-virus check ---
alias wdav-check="$HOME/dev/wdav-check/wdav-check.sh"

# --- AI TUIs ---
# CTRL+G opens the prompt in Sublime; --wait blocks so the TUI waits for the save/close
alias claude='EDITOR="subl --new-window --wait" claude'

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
  local device="Pixel_9a"
  local args="${*:-$device}"

  echo "Launching emulator: $device"

  nohup emulator -avd $args > /dev/null 2>&1 & disown
}

android-log() {
  local default_filter=">>>"
  local filter="${*:-$default_filter}"
  local device=$(adb devices | awk '/^emulator-/{print $1; exit}')

  echo "Logging Android device: $device filter: $filter"

  adb -s "$device" logcat --pid=$(adb -s "$device" shell pidof -s com.ig.tastyworks.app) \
    | tee /tmp/tastytrade-android-full.log \
    |  grep --line-buffered "$filter" \
    | bat -pp -l log
}

# TODO: add similar `android-run()` function to do same as iphone-run
# local device="Pixel_9a"
# local args="${*:-$device}"
alias android-run="~/.claude/skills/android-run/run.sh"

iphone-r-pkgs() {
  xcodebuild -resolvePackageDependencies -project ./ios-trading/app/tastytrade.xcodeproj
}

iphone-run() {
  local device="iPhone 17 (26.5)"
  local args="${*:-$device}"

  echo "Building and running iPhone from `${pwd}` sim: $args"

  ~/.claude/skills/ios-run-common/run-ios.sh "$args"
}

# filters logs from iPhone (relaunches in sim)
iphone-log() {
  local default_filter=">>>"
  local filter="${*:-$default_filter}"

  # TODO: add default device "iPhone 17 (26.5)"
  # and find the UDID via something inside of `~/.claude/skills/ios-run-common/run-ios.sh` maybe
  local udid="${1:-2076D815-7024-447A-B089-4B193065580A}"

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

# Android ReactNative fastlane deployment to Google
# https://docs.fastlane.tools/getting-started/android/setup/#set-up-environment-variables
# export LC_ALL=en_US.UTF-8
# export LANG=en_US.UTF-8

# sdkman for java JDK zulu 11 (NOT USING - jenv instead!)
# THIS MUST BE AT THE END OF THE FILE FOR SDKMAN TO WORK!!!
# export SDKMAN_DIR="$HOME/.sdkman"
# [[ -s "$HOME/.sdkman/bin/sdkman-init.sh" ]] && source "$HOME/.sdkman/bin/sdkman-init.sh"

# jEnv - JDK env switcher like nvm, rbenv etc
export PATH="$HOME/.jenv/bin:$PATH"
eval "$(jenv init -)"
