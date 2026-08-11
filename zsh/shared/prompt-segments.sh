#!/bin/bash
# Canonical prompt-segment helpers: pwd collapsing and git-status rendering,
# shared by any zsh theme and by the Claude Code / Antigravity status lines.
#
# One shared set of design decisions lives here - git_prompt_classify's
# state -> color/glyph mapping, and the _scaled_maxlen truncation policy -
# so changing a color or glyph in one place updates every consumer. There is
# no separate "AI statusline" implementation to keep in sync with the theme.
# Each consumer instead renders through its own native color mechanism:
# git_prompt_zsh_segment for a zsh theme's `%F{}`/`print -P` prompt, and
# git_prompt_ansi_segment for a plain bash script's raw ANSI. Both call the
# same colorless facts+classification layer underneath.
#
# Sourced, never executed. Targets bash 3.2 (the /bin/bash macOS ships) AND
# zsh, so no mapfile, no ${var^^}, no associative arrays, no zsh-only
# parameter-expansion flags (${(@f)}, ${(z)}, etc).

# Escape byte, used by the color literals here and by visible_len below.
SL_E=$'\033'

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

# ---------------------------------------------------------------------------
# _scaled_maxlen <base> <min> [refwidth]
#
# Scales a max-length value with $COLUMNS so prompt segments shrink on
# narrow terminals but stay full-size at >= refwidth. Returns in $REPLY
# rather than echoing: a $(...) fork costs ~0.6ms and this is called several
# times per prompt render.
# ---------------------------------------------------------------------------
_scaled_maxlen() {
  local base=$1 min=$2 refwidth=${3:-100}
  local cols=${COLUMNS:-$refwidth}
  local len=$(( cols * base / refwidth ))
  (( len > base )) && (( len = base ))
  (( len < min )) && (( len = min ))
  REPLY=$len
}

# ---------------------------------------------------------------------------
# theme_render_columns <available-columns>
#
# Sets $THEME_COLUMNS: the value to assign to $COLUMNS before calling
# collapse_pwd/git_prompt_*_segment so their own _scaled_maxlen truncation
# keeps the rendered line inside <available-columns>.
#
# Why this is not just <available-columns>: collapse_pwd budgets the path at
# 75% and the branch at 50% of $COLUMNS (against a reference width of 100),
# so a worst-case line runs about 1.25 * COLUMNS + 15 columns. Inverting that
# gives COLUMNS = 0.8 * avail - 12.
#
# NOTE: those 75/50/100 figures are _scaled_maxlen calls in collapse_pwd and
# the git_prompt_*_segment functions below - change them there and this
# inversion needs the same change. Deliberately kept in this file rather than
# a caller's file, so the two can never drift out of sync.
#
# Left empty when there is no width worth advertising, in which case
# _scaled_maxlen falls back to its minimum segment lengths as before.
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

# ---------------------------------------------------------------------------
# collapse_pwd [dir]
#
# Prints [dir] (default $PWD) with $HOME swapped for "~" and the middle
# truncated to fit the current _scaled_maxlen budget.
# ---------------------------------------------------------------------------
collapse_pwd() {
  local pwd_in="${1:-$PWD}"

  # How many characters of the path should be kept
  _scaled_maxlen 75 15; local pwdmaxlen=$REPLY

  # Indicate that there has been dir truncation
  local trunc_symbol="…"
  local dir=${pwd_in##*/}
  _scaled_maxlen 50 10; local dir_head=$REPLY
  _scaled_maxlen 50 15; local dir_tail=$REPLY
  local orig_dir=$dir

  if (( ${#dir} > dir_head + dir_tail + ${#trunc_symbol} )); then
    dir="${dir:0:$dir_head}${trunc_symbol}${dir: -$dir_tail}"
  fi

  pwdmaxlen=$(( ( pwdmaxlen < ${#dir} ) ? ${#dir} : pwdmaxlen ))

  local adjusted_pwd=$pwd_in
  if [[ "$dir" != "$orig_dir" ]]; then
    adjusted_pwd="${pwd_in%/*}/${dir}"
  fi

  # swaps $HOME with ~
  local new_pwd=${adjusted_pwd/$HOME/\~}
  local pwdoffset=$(( ${#new_pwd} - pwdmaxlen ))

  if [ "$pwdoffset" -gt "0" ]; then
    new_pwd=${new_pwd:$pwdoffset:$pwdmaxlen}
    new_pwd=${trunc_symbol}/${new_pwd#*/}
  fi

  echo "$new_pwd"
}

# ---------------------------------------------------------------------------
# git_prompt_status [dir]
#
# Facts only - no color, no glyphs, no truncation. Runs a SINGLE
# `git status --porcelain=v2 --branch` against [dir] (default $PWD) and
# sets:
#   GIT_PROMPT_REF            branch/tag/short-sha, "" if not a repo
#   GIT_PROMPT_AHEAD          commits ahead of upstream
#   GIT_PROMPT_HAS_STAGED     1 if any staged change
#   GIT_PROMPT_HAS_UNSTAGED   1 if any unstaged change
#   GIT_PROMPT_HAS_UNTRACKED  1 if any untracked file
# Returns non-zero (with GIT_PROMPT_REF empty) when [dir] isn't a repo.
#
# Each git invocation costs ~30ms on macOS regardless of the work it does -
# process spawn dominates - so this folds branch name, ahead count, staged,
# unstaged and untracked state into the one v2-porcelain call rather than
# four separate ones.
#
# NOTE (2026-08-11): core.fsmonitor + core.untrackedcache are on globally
# (~/.machine.gitconfig) to speed up `git status` on large monorepos (~1.1s ->
# ~0.2s on work laptop). If lock-related errors reappear here, suspect
# fsmonitor's background `fsmonitor--daemon` first (the GIT_OPTIONAL_LOCKS=0
# above exists to avoid those) - not untrackedcache, which has no background
# process.
#   git config --get core.fsmonitor; ps aux | grep fsmonitor--daemon
#   git config --unset core.fsmonitor   # per-repo disable
# ---------------------------------------------------------------------------
git_prompt_status() {
  local dir="${1:-$PWD}"

  GIT_PROMPT_REF=""
  GIT_PROMPT_AHEAD=0
  GIT_PROMPT_HAS_STAGED=0
  GIT_PROMPT_HAS_UNSTAGED=0
  GIT_PROMPT_HAS_UNTRACKED=0

  local status_output
  status_output=$(GIT_OPTIONAL_LOCKS=0 git -C "$dir" status --porcelain=v2 --branch 2>/dev/null) || return 1

  local line x y
  while IFS= read -r line; do
    case "$line" in
      "# branch.head "*)
        GIT_PROMPT_REF=${line#"# branch.head "}
        ;;
      "# branch.ab "*)
        GIT_PROMPT_AHEAD=${line#"# branch.ab "}
        GIT_PROMPT_AHEAD=${GIT_PROMPT_AHEAD%% *}   # "+2 -0" -> "+2"
        GIT_PROMPT_AHEAD=${GIT_PROMPT_AHEAD#+}     # "+2" -> "2"
        ;;
      "1 "*|"2 "*)
        x=${line:2:1}
        y=${line:3:1}
        [ "$x" != "." ] && GIT_PROMPT_HAS_STAGED=1
        [ "$y" != "." ] && GIT_PROMPT_HAS_UNSTAGED=1
        ;;
      "?"*)
        GIT_PROMPT_HAS_UNTRACKED=1
        ;;
    esac
  done <<<"$status_output"

  # Detached HEAD reports "(detached)" as the branch name - only then do we
  # pay for the extra call to name it by tag, else short sha
  if [ "$GIT_PROMPT_REF" = "(detached)" ]; then
    GIT_PROMPT_REF=$(GIT_OPTIONAL_LOCKS=0 git -C "$dir" describe --tags --exact-match HEAD 2>/dev/null) \
      || GIT_PROMPT_REF=$(GIT_OPTIONAL_LOCKS=0 git -C "$dir" rev-parse --short HEAD 2>/dev/null) \
      || GIT_PROMPT_REF=""
  fi

  [ -n "$GIT_PROMPT_REF" ]
}

# ---------------------------------------------------------------------------
# git_prompt_classify
#
# The single source of truth for "which glyph/color represents this git
# state". Reads the GIT_PROMPT_HAS_*/GIT_PROMPT_AHEAD globals set by
# git_prompt_status and sets:
#   GIT_PROMPT_GLYPH   one of ✓ ● ? ✗ ^
#   GIT_PROMPT_COLOR   a semantic color name (red/green/yellow/orange) -
#                      translated to a literal code by the *_color_code
#                      functions below, never a literal escape/token itself.
# ---------------------------------------------------------------------------
git_prompt_classify() {
  if [ "$GIT_PROMPT_HAS_STAGED" = 0 ] && [ "$GIT_PROMPT_HAS_UNSTAGED" = 0 ] && [ "$GIT_PROMPT_HAS_UNTRACKED" = 0 ]; then
    if [ "$GIT_PROMPT_AHEAD" -gt 0 ]; then
      GIT_PROMPT_GLYPH="^"; GIT_PROMPT_COLOR="orange"
    else
      GIT_PROMPT_GLYPH="✓"; GIT_PROMPT_COLOR="green"
    fi
  elif [ "$GIT_PROMPT_HAS_STAGED" = 1 ] && [ "$GIT_PROMPT_HAS_UNSTAGED" = 0 ] && [ "$GIT_PROMPT_HAS_UNTRACKED" = 0 ]; then
    GIT_PROMPT_GLYPH="●"; GIT_PROMPT_COLOR="green"
  elif [ "$GIT_PROMPT_HAS_STAGED" = 0 ] && [ "$GIT_PROMPT_HAS_UNSTAGED" = 0 ] && [ "$GIT_PROMPT_HAS_UNTRACKED" = 1 ]; then
    GIT_PROMPT_GLYPH="?"; GIT_PROMPT_COLOR="yellow"
  elif [ "$GIT_PROMPT_HAS_STAGED" = 1 ] && [ "$GIT_PROMPT_HAS_UNSTAGED" = 0 ] && [ "$GIT_PROMPT_HAS_UNTRACKED" = 1 ]; then
    GIT_PROMPT_GLYPH="●"; GIT_PROMPT_COLOR="orange"
  else
    GIT_PROMPT_GLYPH="✗"; GIT_PROMPT_COLOR="red"
  fi
}

# ---------------------------------------------------------------------------
# git_prompt_zsh_color_code / git_prompt_ansi_color_code <semantic-name>
#
# Backends: translate a semantic color name (red/green/yellow/orange/grey/
# lime/reset) into this consumer's native color syntax, in $REPLY. These are
# the only two places that know an actual color code - everything above only
# ever talks about semantic names, so a palette change here is the one edit
# that reaches every consumer.
# ---------------------------------------------------------------------------
git_prompt_zsh_color_code() {
  case "$1" in
    red)    REPLY='%F{red}' ;;
    green)  REPLY='%F{green}' ;;
    yellow) REPLY='%F{yellow}' ;;
    orange) REPLY='%F{208}' ;;
    grey)   REPLY='%F{#454545}' ;;
    lime)   REPLY='%F{#99FF33}' ;;
    reset)  REPLY='%f' ;;
    *)      REPLY='' ;;
  esac
}

git_prompt_ansi_color_code() {
  case "$1" in
    red)    REPLY=$'\033[31m' ;;
    green)  REPLY=$'\033[32m' ;;
    yellow) REPLY=$'\033[33m' ;;
    orange) REPLY=$'\033[38;5;208m' ;;
    grey)   REPLY=$'\033[38;5;238m' ;;
    lime)   REPLY=$'\033[38;5;155m' ;;
    reset)  REPLY=$'\033[0m' ;;
    *)      REPLY='' ;;
  esac
}

# ---------------------------------------------------------------------------
# git_prompt_zsh_segment [dir]
#
# Prints "<ref> glyph" using zsh %F{}/%f prompt-expansion tokens - only
# renders correctly through `print -P` / an active zsh PROMPT (prompt_subst
# + colors loaded), i.e. from inside a zsh theme. Empty when [dir] isn't a
# repo.
# ---------------------------------------------------------------------------
git_prompt_zsh_segment() {
  local dir="${1:-$PWD}"
  git_prompt_status "$dir" || return 0
  git_prompt_classify

  local ref="$GIT_PROMPT_REF"
  _scaled_maxlen 50 15
  (( ${#ref} > REPLY )) && ref="${ref:0:$REPLY}…"
  # :gs (zsh-only) globally substitutes literal text, unlike bash's ${var//x/y}
  # which zsh instead reads as an end-of-string anchor - this line only ever
  # runs under zsh (git_prompt_zsh_segment has no bash caller), so that's fine.
  ref=${ref:gs/%/%%}   # a literal % in a ref name would otherwise read as a prompt escape

  git_prompt_zsh_color_code grey;               local c_grey=$REPLY
  git_prompt_zsh_color_code lime;                local c_lime=$REPLY
  git_prompt_zsh_color_code reset;               local c_reset=$REPLY
  git_prompt_zsh_color_code "$GIT_PROMPT_COLOR"; local c_state=$REPLY

  echo "${c_grey}<${c_reset}${c_lime}${ref}${c_reset}${c_grey}>${c_reset} ${c_state}${GIT_PROMPT_GLYPH}${c_reset}"
}

# ---------------------------------------------------------------------------
# git_prompt_ansi_segment [dir] [reset-code]
#
# Prints "<ref> glyph" using raw ANSI escapes - safe to echo/printf directly
# from bash, no theme, no zsh, no print -P involved. Empty when [dir] isn't
# a repo.
#
# [reset-code] overrides what each color transitions back to, instead of a
# hard terminal reset (\033[0m) - pass a caller's own "default" color so this
# segment's resets return to that instead of the terminal's true default,
# e.g. when the caller paints its whole line in one color and only wants
# this segment's explicit colors (branch, state) to stand out within it.
# ---------------------------------------------------------------------------
git_prompt_ansi_segment() {
  local dir="${1:-$PWD}"
  local reset_code="${2:-$'\033[0m'}"

  git_prompt_status "$dir" || return 0
  git_prompt_classify

  local ref="$GIT_PROMPT_REF"
  _scaled_maxlen 50 15
  [ "${#ref}" -gt "$REPLY" ] && ref="${ref:0:$REPLY}…"

  git_prompt_ansi_color_code grey;               local c_grey=$REPLY
  git_prompt_ansi_color_code lime;                local c_lime=$REPLY
  git_prompt_ansi_color_code "$GIT_PROMPT_COLOR"; local c_state=$REPLY

  echo "${c_grey}<${reset_code}${c_lime}${ref}${reset_code}${c_grey}>${reset_code} ${c_state}${GIT_PROMPT_GLYPH}${reset_code}"
}
