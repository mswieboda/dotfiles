#!/bin/bash
# Shared helpers for the Claude Code and Antigravity status lines: resolving the
# active Zsh theme, rendering its prompt line for an arbitrary directory, a
# fallback for when that render comes back empty, and fork-free text measuring.
#
# Sourced, never executed. Targets bash 3.2 (the /bin/bash macOS ships), so no
# mapfile, no ${var^^}, no associative arrays.

# Escape byte, used by the color literals here and by visible_len below.
SL_E=$'\033'

# ---------------------------------------------------------------------------
# resolve_active_theme [config-file]
#
# Sets $ACTIVE_THEME from the ZSH_THEME= line of zsh/common.zsh, defaulting to
# h4x0r. Builtins only: grep|cut here costs ~18ms of every status line render.
# ---------------------------------------------------------------------------
resolve_active_theme() {
  local config="${1:-$HOME/dotfiles/zsh/common.zsh}"
  local line

  ACTIVE_THEME=""
  if [ -r "$config" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      case "$line" in
        ZSH_THEME=*)
          ACTIVE_THEME=${line#ZSH_THEME=}
          ACTIVE_THEME=${ACTIVE_THEME#\"}
          ACTIVE_THEME=${ACTIVE_THEME%\"}
          break
          ;;
      esac
    done < "$config"
  fi
  ACTIVE_THEME=${ACTIVE_THEME:-h4x0r}
}

# ---------------------------------------------------------------------------
# theme_render_columns <available-columns>
#
# Sets $THEME_COLUMNS: the width to advertise to the theme so its own
# truncation keeps the rendered line inside <available-columns>.
#
# Why this is not just <available-columns>: a non-interactive `zsh -c` has no
# tty, so it reports COLUMNS=0 and h4x0r clamps every segment to its minimum -
# which is why an un-hinted status line shows a near-useless path. Handing over
# the true width goes too far the other way, because h4x0r budgets the path at
# 75% and the branch at 50% of $COLUMNS (against a reference width of 100),
# so a worst-case line runs about 1.25 * COLUMNS + 15 columns. Inverting that
# gives COLUMNS = 0.8 * avail - 12.
#
# NOTE: those 75/50/100 figures are _scaled_maxlen calls in h4x0r.zsh-theme -
# change them there and this inversion needs the same change.
#
# Left empty when there is no width worth advertising, in which case the theme
# falls back to its minimum segment lengths as before.
# ---------------------------------------------------------------------------
theme_render_columns() {
  local avail=$1

  THEME_COLUMNS=""
  case "$avail" in
    ''|*[!0-9]*) return 0 ;;
  esac

  local c=$(( (4 * avail / 5) - 12 ))
  if [ "$c" -ge 20 ]; then
    THEME_COLUMNS=$c
  fi
}

# NOTE (2026-08-11): core.fsmonitor + core.untrackedcache are on globally
# (~/.machine.gitconfig) to speed up `git status` on large monorepos (~1.1s ->
# ~0.2s on work laptop). If lock-related errors reappear below, suspect
# fsmonitor's background `fsmonitor--daemon` first (the GIT_* unsets exist to
# avoid those) - not untrackedcache, which has no background process.
#   git config --get core.fsmonitor; ps aux | grep fsmonitor--daemon
#   git config --unset core.fsmonitor   # per-repo disable

# ---------------------------------------------------------------------------
# render_zsh_theme_prompt <dir> <theme-name> [columns]
#
# Prints the theme's prompt line as rendered for <dir>. Empty on any failure
# (missing dir, missing theme file), so callers can fall back.
#
# [columns] should come from theme_render_columns, not straight from the
# terminal width - see the note there.
# ---------------------------------------------------------------------------
render_zsh_theme_prompt() {
  local target_dir="$1"
  local theme_name="$2"
  local columns="$3"

  (
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    export GIT_OPTIONAL_LOCKS=0

    cd "$target_dir" 2>/dev/null || return 1
    [ -n "$columns" ] && export COLUMNS="$columns"
    zsh -c '
      export GIT_OPTIONAL_LOCKS=0
      unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
      setopt prompt_subst
      autoload -Uz colors && colors
      __git_prompt_git() { git "$@"; }

      THEME_FILE="'"$HOME/dotfiles/zsh/oh-my-zsh/themes/${theme_name}.zsh-theme"'"
      if [ ! -f "$THEME_FILE" ]; then
        THEME_FILE="'"$HOME/.oh-my-zsh/themes/${theme_name}.zsh-theme"'"
      fi

      if [ -f "$THEME_FILE" ]; then
        source "$THEME_FILE" 2>/dev/null
        print -P "${AGY_PROMPT:-$PROMPT}" | head -n 1
      fi
    ' 2>/dev/null
  )
}

# ---------------------------------------------------------------------------
# render_fallback_prompt <cwd>
#
# Minimal "<path> <branch X>" line for when the theme render fails. Lock-safe
# and properly cd's into <cwd>.
# ---------------------------------------------------------------------------
render_fallback_prompt() {
  local cwd="$1"
  local grey="${SL_E}[90m" green="${SL_E}[32m" redb="${SL_E}[31;1m" reset="${SL_E}[0m"

  # $tilde, not a literal ~: unquoted `~` here would tilde-expand straight back
  # to $HOME (making the swap a no-op) and a quoted `\~` keeps the backslash
  local tilde="~"
  local cwd_display=${cwd/#$HOME/$tilde}

  local branch vcs
  branch=$( (
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    export GIT_OPTIONAL_LOCKS=0
    cd "$cwd" 2>/dev/null && git rev-parse --abbrev-ref HEAD 2>/dev/null
  ) )

  if [ -n "$branch" ]; then
    local is_dirty
    is_dirty=$( (
      unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
      export GIT_OPTIONAL_LOCKS=0
      cd "$cwd" 2>/dev/null && git status --porcelain 2>/dev/null
    ) )
    if [ -n "$is_dirty" ]; then
      vcs=" ${grey}<${reset}${green}${branch}${reset} ${redb}X${reset}${grey}>${reset}"
    else
      vcs=" ${grey}<${reset}${green}${branch}${reset}${grey}>${reset}"
    fi
  fi

  echo "${cwd_display}${vcs}"
}

# ---------------------------------------------------------------------------
# visible_len <string>
#
# Width of a colored string in terminal columns, returned in $visible_len_out.
# Strips SGR escapes with parameter expansion rather than `echo -e | sed`,
# which costs ~11ms per call.
# ---------------------------------------------------------------------------
visible_len() {
  local s=$1 out=""

  while :; do
    case "$s" in
      *"${SL_E}["*)
        out="${out}${s%%"${SL_E}["*}"   # text before the escape
        s="${s#*"${SL_E}["}"            # drop through the "ESC[" opener
        case "$s" in
          *m*) s="${s#*m}" ;;           # drop the parameters and final "m"
          *)   break ;;                 # unterminated: no printable text left
        esac
        ;;
      *) out="${out}${s}"; break ;;
    esac
  done

  # ${#} counts code points; the wrench is the one double-width glyph in use
  visible_len_out=${#out}
  case "$out" in
    *🔧*) visible_len_out=$((visible_len_out + 1)) ;;
  esac
}
