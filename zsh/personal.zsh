# ~/dotfiles/zsh/personal.zsh — personal-machine-only env vars, aliases
# export GIT_TOKEN="$(security find-generic-password -s 'github-token' -w)"
# alias projects='cd ~/Projects'

# personal/extra local bins
export PATH="$HOME/.local/bin:$PATH"

# asdf
# . "$HOME/.asdf/asdf.sh"
export PATH="${ASDF_DATA_DIR:-$HOME/.asdf}/shims:$PATH"

# # fnm (Fast Node Manager, better then nvm)
eval "$(fnm env --use-on-cd --shell zsh)"

# # SDL3_mixer manual installation
# export C_INCLUDE_PATH="$HOME/ext_libs/sdl3_mixer/include:$C_INCLUDE_PATH"
# export LIBRARY_PATH="$HOME/ext_libs/sdl3_mixer/lib:$LIBRARY_PATH"
# export PKG_CONFIG_PATH="$HOME/ext_libs/sdl3_mixer/lib/pkgconfig:$PKG_CONFIG_PATH"
# export DYLD_LIBRARY_PATH="$HOME/ext_libs/sdl3_mixer/lib:$DYLD_LIBRARY_PATH"

# # beads rust, suppresses low-level dependency logging
# export RUST_LOG=error

# --- AI TUIs ---
# CTRL+G opens the prompt in Sublime; --wait blocks so the TUI waits for the save/close
alias agy='EDITOR="subl --new-window --wait" agy'
# CTRL+G opens the prompt in Sublime; --wait blocks so the TUI waits for the save/close
alias claude='EDITOR="subl --new-window --wait" claude'

# Pi (AI agent TUI)
# export PATH="$HOME/.local/share/fnm/node-versions/v22.19.0/installation/bin:$PATH"

# # for native Android / React Native Android (brew info --cask zulu11)
# # export JAVA_HOME=/Library/Java/JavaVirtualMachines/zulu-11.jdk/Contents/Home
# export ANDROID_HOME=$HOME/Library/Android/sdk
# export PATH=$PATH:$ANDROID_HOME/emulator
# export PATH=$PATH:$ANDROID_HOME/platform-tools
# export ANDROID_NDK_HOME=$ANDROID_HOME/ndk/30.0.14904198

# # llvm
# export PATH="/usr/local/opt/llvm/bin:$PATH"

# # rbenv
# eval "$(rbenv init - zsh)"

# # jenv - Java JDK env switcher
# export PATH="$HOME/.jenv/bin:$PATH"
# eval "$(jenv init -)"

# # VCPKG to compile android BDW_GC_VERSION for crystal android app development
# export VCPKG_ROOT=$HOME/ext_libs/vcpkg
# export PATH=$VCPKG_ROOT:$PATH

# --- Postgres libpq ---
export PATH="/opt/homebrew/opt/libpq/bin:$PATH"

# --- AETHERLUX (ALX) WORKTREE HELPERS ---

_alx_matches() {
  local candidates=()
  local item
  for item in $HOME/code/cpp/alx(N:t) $HOME/code/cpp/alx-wt-*(N:t); do
    candidates+=("$item")
  done
  candidates=(${(u)candidates})
  local term
  for term in "$@"; do
    candidates=(${(f)"$(printf '%s\n' "${candidates[@]}" | grep -i -- "$term")"})
  done
  candidates=(${candidates:#})
  printf '%s\n' "${candidates[@]}"
}


al() {
  local raw="$(_alx_matches "$@")"
  if [[ -z "$raw" ]]; then
    echo "no matches for '$*'" >&2
    echo "alx"
    return
  fi
  echo "$raw"
}

az() {
  if [[ "$*" == "" ]]; then
    cd "$HOME/code/cpp/alx"
    return
  fi

  local raw_matches="$(_alx_matches "$@")"
  local matches=()
  if [[ -n "$raw_matches" ]]; then
    matches=("${(@f)raw_matches}")
    matches=(${matches:#})
  fi

  case ${#matches[@]} in
    0)
      echo "no matches for '$*', defaulting to main repository:" >&2
      cd "$HOME/code/cpp/alx"
      ;;
    1)
      if [[ -n "${matches[1]}" && -d "$HOME/code/cpp/${matches[1]}" ]]; then
        cd "$HOME/code/cpp/${matches[1]}"
      elif [[ -n "${matches[1]}" && -d "$HOME/code/${matches[1]}" ]]; then
        cd "$HOME/code/${matches[1]}"
      else
        echo "directory not found: '${matches[1]}', defaulting to main repository:" >&2
        cd "$HOME/code/cpp/alx"
      fi
      ;;
    *)
      local full_paths=()
      local m
      for m in "${matches[@]}"; do
        if [[ -d "$HOME/code/cpp/$m" ]]; then
          full_paths+=("$HOME/code/cpp/$m")
        elif [[ -d "$HOME/code/$m" ]]; then
          full_paths+=("$HOME/code/$m")
        fi
      done
      if [[ ${#full_paths[@]} -eq 0 ]]; then
        echo "no valid directories found, defaulting to main repository:" >&2
        cd "$HOME/code/cpp/alx"
        return
      fi
      local newest
      newest="$(ls -dt "${full_paths[@]}" | head -1)"
      echo "multiple matches, picking most recent:" >&2
      printf '  %s\n' "${matches[@]}" >&2
      cd "$newest"
      ;;
  esac
}

# requires `fzf`
azz() {
  local candidates=()
  local dir
  for dir in $HOME/code/cpp/alx(N) $HOME/code/cpp/alx-wt-*(N); do
    [[ -d "$dir" ]] && candidates+=("$dir")
  done
  candidates=(${(u)candidates})
  local query="$*"
  local match
  match="$(printf '%s\n' "${candidates[@]:t}" | fzf --query "$query")"
  if [[ -n "$match" ]]; then
    if [[ -d "$HOME/code/cpp/$match" ]]; then
      cd "$HOME/code/cpp/$match"
    elif [[ -d "$HOME/code/$match" ]]; then
      cd "$HOME/code/$match"
    fi
  else
    echo "no selection, defaulting to main repository:" >&2
    cd "$HOME/code/cpp/alx"
  fi
}
