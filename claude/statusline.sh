#!/bin/bash

# Read the JSON payload from standard input
input=$(cat)

# Extract every field we need in a single jq pass, one value per line.
# One read per line (not a tab split) so an empty value stays an empty field -
# tab is IFS whitespace, so `IFS=$'\t' read` would collapse it and shift the rest.
{
  IFS= read -r CWD
  IFS= read -r model
  IFS= read -r effort_level
  IFS= read -r context_used
  IFS= read -r context_remaining
  IFS= read -r lines_added
  IFS= read -r lines_removed
  IFS= read -r duration_ms
  IFS= read -r total_cost
  IFS= read -r input_tokens
  IFS= read -r output_tokens
} <<<"$(jq -r '[
    (.workspace.current_dir // .cwd // .project.path // ""),
    (.model.display_name // "Unknown"),
    (.effort.level // ""),
    (.context_window.used_percentage // 0),
    (.context_window.remaining_percentage // 100),
    (.cost.total_lines_added // 0),
    (.cost.total_lines_removed // 0),
    (.cost.total_duration_ms // 0),
    (.cost.total_cost_usd // 0),
    (.context_window.total_input_tokens // 0),
    (.context_window.total_output_tokens // 0)
  ] | .[]' <<<"$input" 2>/dev/null)"

# Guard against unparseable input leaving values empty
: "${model:=Unknown}" "${context_used:=0}" "${context_remaining:=100}" \
  "${lines_added:=0}" "${lines_removed:=0}" "${duration_ms:=0}" "${total_cost:=0}" \
  "${input_tokens:=0}" "${output_tokens:=0}"

# Fall back to pwd when the payload carries no directory
if [ -z "$CWD" ]; then
  CWD=$(pwd)
fi

# Theme resolution, theme render and the fallback prompt are shared with
# agy/statusline.sh. Located relative to this script (no fork) so a surprising
# $HOME cannot silently turn the whole prompt line into a blank.
SL_LIB="${BASH_SOURCE[0]%/*}/../zsh/lib/statusline-prompt.sh"
[ -r "$SL_LIB" ] || SL_LIB="$HOME/dotfiles/zsh/lib/statusline-prompt.sh"
source "$SL_LIB"

resolve_active_theme

# Render Zsh theme prompt line for the current workspace directory.
#
# No width hint is passed: Claude Code's payload carries no terminal width, so
# there is nothing honest to hand over and the theme renders at its minimum
# segment lengths (as it always has here). If a width ever appears in the
# payload, feed it through theme_render_columns and pass the result as $3.
ZSH_THEME_PROMPT=$(render_zsh_theme_prompt "$CWD" "$ACTIVE_THEME")

if [ -n "$ZSH_THEME_PROMPT" ]; then
  CLAUDE_ZSH_PROMPT="${ZSH_THEME_PROMPT}"
else
  CLAUDE_ZSH_PROMPT=$(render_fallback_prompt "$CWD")
fi

# Round cost to 3 decimal places, context percentages to whole numbers.
# printf -v assigns in place, avoiding a subshell per value.
printf -v total_cost "%.3f" "$total_cost"
printf -v context_used "%.0f" "$context_used"
printf -v context_remaining "%.0f" "$context_remaining"

# Format duration as human-readable
format_duration() {
  local ms=$1
  local seconds=$((ms / 1000))
  local minutes=$((seconds / 60))
  local hours=$((minutes / 60))
  minutes=$((minutes % 60))

  if [ $hours -gt 0 ]; then
    echo "${hours}hr ${minutes}min"
  elif [ $minutes -gt 0 ]; then
    echo "${minutes}min"
  else
    echo "${seconds}s"
  fi
}

duration_str=$(format_duration "$duration_ms")

# Format a token count as 0.4k / 243.6k / 1.4M, rounded to one decimal.
# Integer arithmetic only: no float printf, no locale surprises, no subshell.
format_tokens() {
  local n=$1 tenths
  case "$n" in
    ''|*[!0-9]*) format_tokens_out="0.0k"; return 0 ;;
  esac

  if [ "$n" -ge 1000000 ]; then
    tenths=$(( (n + 50000) / 100000 ))
    printf -v format_tokens_out "%d.%dM" $((tenths / 10)) $((tenths % 10))
  else
    tenths=$(( (n + 50) / 100 ))
    printf -v format_tokens_out "%d.%dk" $((tenths / 10)) $((tenths % 10))
  fi
}

# These are the current context window's totals, not cumulative session usage
format_tokens "$input_tokens";  input_str=$format_tokens_out
format_tokens "$output_tokens"; output_str=$format_tokens_out

# Colors (real escape bytes, so they can also be substituted into theme output)
E=$'\033'
RESET="${E}[0m"
DEFAULT="${E}[38;2;0;255;0m"  # #00ff00 - default terminal foreground
CYAN="${E}[1;36m"
GREEN="${E}[32m"
YELLOW="${E}[33m"
RED="${E}[31m"
GREY="${E}[38;5;250m"
GREY_DIM="${E}[38;5;243m"
GOLD="${E}[38;5;136m"
ORANGE="${E}[38;5;208m"
DARK_RED="${E}[38;5;124m"
PURPLE="${E}[38;5;129m"
DARK_PURPLE="${E}[38;5;54m"

# Sequences the Zsh theme emits to hand color back to the terminal default.
# Claude Code renders unstyled status line text in its own dim grey, so these
# get swapped for DEFAULT below.
FG_DEFAULT="${E}[39m"   # ANSI "default foreground" (Zsh %f)
RESET_ALL="${E}[00m"    # Zsh $reset_color

# Color code context usage based on percentage
if [ "$context_used" -lt 50 ]; then
  context_color="$GREEN"
elif [ "$context_used" -lt 75 ]; then
  context_color="$YELLOW"
else
  context_color="$RED"
fi

# Effort level gets its own icon/color per tier (mirrors Claude Code's own
# effort picker) so it reads as a distinct signal, not a model-name suffix.
# Unrecognized/absent levels fall through to an empty icon, which suppresses
# the whole segment below rather than printing a bare "()".
case "$effort_level" in
  low)        effort_icon="○"; effort_color="$GREEN" ;;
  medium|med) effort_icon="◐"; effort_color="$YELLOW" ;;
  high)       effort_icon="●"; effort_color="$ORANGE" ;;
  xhigh)      effort_icon="◉"; effort_color="$DARK_RED" ;;
  max)        effort_icon="◈"; effort_color="$PURPLE" ;;
  ultra)      effort_icon="✦"; effort_color="$DARK_PURPLE" ;;
  *)          effort_icon=""; effort_color="" ;;
esac

effort_segment=""
if [ -n "$effort_icon" ]; then
  effort_segment="${DEFAULT} (${effort_color}${effort_icon} ${effort_level}${RESET}${DEFAULT})"
fi

# Repaint the prompt line's uncolored/reset text in DEFAULT instead of letting
# it fall back to Claude's grey (collapse_pwd emits no color of its own).
# RESET is swapped too so the fallback prompt, which resets after each segment,
# gets the same treatment as the theme's.
zsh_prompt="${CLAUDE_ZSH_PROMPT//"$FG_DEFAULT"/$DEFAULT}"
zsh_prompt="${zsh_prompt//"$RESET_ALL"/$DEFAULT}"
zsh_prompt="${zsh_prompt//"$RESET"/$DEFAULT}"

# Build status line with original content, then Claude info on new line
echo -e "${DEFAULT}${zsh_prompt}${RESET}"
echo -ne "${CYAN}${model}${RESET}${effort_segment}"
echo -ne "${DEFAULT} - ${context_color}${context_used}% used${RESET}"
echo -ne "${DEFAULT} | ${GREY}${context_remaining}% remaining${RESET}"
echo -ne "${DEFAULT} | ${RESET}session: ${GREY_DIM}${duration_str}${RESET}"
echo -ne "${DEFAULT} | ${GREEN}+${lines_added}${RESET} ${RED}-${lines_removed}${RESET}"
echo -ne "${DEFAULT} | ${GOLD}\$${total_cost}${RESET}"
echo -ne "${DEFAULT} | ${RESET}tokens: ${GREY_DIM}${input_str}${RESET} ctx / ${GREY_DIM}${output_str}${RESET} last"
