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
} <<<"$(jq -r '[
    (.project.path // .workspace.project_root // .workspace.path // .workspace.current_dir // .cwd // ""),
    (.model.display_name // "Unknown"),
    (.effort.level // ""),
    (.context_window.used_percentage // 0),
    (.context_window.remaining_percentage // 100),
    (.cost.total_lines_added // 0),
    (.cost.total_lines_removed // 0),
    (.cost.total_duration_ms // 0),
    (.cost.total_cost_usd // 0),
    (.context_window.total_input_tokens // 0)
  ] | .[]' <<<"$input" 2>/dev/null)"

# Guard against unparseable input leaving values empty
: "${model:=Unknown}" "${context_used:=0}" "${context_remaining:=100}" \
  "${lines_added:=0}" "${lines_removed:=0}" "${duration_ms:=0}" "${total_cost:=0}" \
  "${input_tokens:=0}"

# Fall back to pwd when the payload carries no directory
if [ -z "$CWD" ]; then
  CWD=$(pwd)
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
    ''|*[!0-9]*) format_tokens_str="0.0k"; return 0 ;;
  esac

  if [ "$n" -ge 1000000 ]; then
    tenths=$(( (n + 50000) / 100000 ))
    printf -v format_tokens_str "%d.%dM" $((tenths / 10)) $((tenths % 10))
  else
    tenths=$(( (n + 50) / 100 ))
    printf -v format_tokens_str "%d.%dk" $((tenths / 10)) $((tenths % 10))
  fi
}

# These are the current context window's totals, not cumulative session usage
format_tokens "$input_tokens";  input_str=$format_tokens_str

# Colors (real escape bytes, so DEFAULT can also be handed to the shared git
# segment below as its "reset" target - see the call further down)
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

# collapse_pwd/git_prompt_ansi_segment are canonical, shared with
# agy/statusline.sh and with h4x0r.zsh-theme's own interactive prompt (the
# zsh theme renders through the sibling git_prompt_zsh_segment in the same
# file instead - same state/color/glyph decisions, zsh's own color syntax).
# Located relative to this script (no fork) so a surprising $HOME cannot
# silently blank the line.
SL_LIB="${BASH_SOURCE[0]%/*}/../zsh/shared/prompt-segments.sh"
[ -r "$SL_LIB" ] || SL_LIB="$HOME/dotfiles/zsh/shared/prompt-segments.sh"
source "$SL_LIB"

# No width hint: Claude Code's payload carries no terminal width, so there is
# nothing honest to hand over. COLUMNS=0 deliberately reproduces the
# "clamp every segment to its minimum" rendering this has always shown
# (previously an incidental side effect of a tty-less `zsh -c`; now explicit).
COLUMNS=0
collapsed_pwd=$(collapse_pwd "$CWD")
git_segment=$(git_prompt_ansi_segment "$CWD" "$DEFAULT")

CLAUDE_PROMPT_LINE="$collapsed_pwd"
[ -n "$git_segment" ] && CLAUDE_PROMPT_LINE="${CLAUDE_PROMPT_LINE} ${git_segment}"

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

# Build status line with original content, then Claude info on new line
echo -e "${DEFAULT}${CLAUDE_PROMPT_LINE}${RESET}"
echo -ne "${CYAN}${model}${RESET}${effort_segment}"
echo -ne "${DEFAULT} - ${context_color}${context_used}% u${RESET}"
echo -ne "${DEFAULT} | ${GREY}${context_remaining}% r${RESET}"
echo -ne "${DEFAULT} | ${RESET}sess: ${GREY_DIM}${duration_str}${RESET}"
echo -ne "${DEFAULT} | ${GREEN}+${lines_added}${RESET} ${RED}-${lines_removed}${RESET}"
echo -ne "${DEFAULT} | ${GOLD}\$${total_cost}${RESET}"
echo -ne "${DEFAULT} | ${RESET}${GREY_DIM}${input_str}${RESET} ctx tokens"
