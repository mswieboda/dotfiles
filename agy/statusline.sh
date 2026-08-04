#!/bin/bash

# Read the JSON payload from standard input
input=$(cat)

# Dump the raw JSON to a debug file in scratch to inspect the schema
echo "$input" > /Users/matt/.gemini/antigravity-cli/scratch/statusline_debug.json 2>/dev/null

# Get CWD from agy input payload
CWD=$(echo "$input" | jq -r '.project.path // .workspace.path // empty')
if [ -z "$CWD" ]; then
  CWD=$(pwd)
fi

# ==============================================================================
# HELPER: Render active Zsh theme prompt in standalone mode (~2ms execution)
# ==============================================================================
render_zsh_theme_prompt() {
  local target_dir="$1"
  local theme_name="$2"

  (
    cd "$target_dir" 2>/dev/null || return 1
    zsh -c '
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

# Determine active Zsh theme from dotfiles config (defaults to h4x0r)
ACTIVE_THEME=$(grep -E '^ZSH_THEME=' "$HOME/dotfiles/zsh/common.zsh" 2>/dev/null | cut -d'"' -f2)
ACTIVE_THEME=${ACTIVE_THEME:-"h4x0r"}

# Render Zsh theme prompt line for the current workspace directory
ZSH_THEME_PROMPT=$(render_zsh_theme_prompt "$CWD" "$ACTIVE_THEME")

# ─── ANSI Colors & Styles (From statusline_example.sh) ───────────────────────
R="\033[0m"         # Reset
B="\033[1m"         # Bold

FG_GREEN="\033[32m"
FG_YELLOW="\033[33m"
FG_RED="\033[31m"
FG_WHITE="\033[37m"

FG_GRAY="\033[90m"
FG_BRIGHT_RED="\033[91m"
FG_BRIGHT_GREEN="\033[92m"
FG_BRIGHT_YELLOW="\033[93m"
FG_BRIGHT_CYAN="\033[96m"
FG_BRIGHT_MAGENTA="\033[95m"
FG_BRIGHT_WHITE="\033[97m"

NUM_COLOR="${FG_BRIGHT_WHITE}${B}"

# Extract fields with safe fallbacks
MODEL=$(echo "$input" | jq -r '.model.display_name // .model.id // "Gemini 3.5 Flash"')
PCT_RAW=$(echo "$input" | jq -r '.context_window.used_percentage // 0')

# Extract Agent State
AGENT_STATE=$(echo "$input" | jq -r '.agent_state // .agentState // .state // .status // "idle"')

# Extract Product and Version info
PROD=$(echo "$input" | jq -r '.product // "antigravity"')
VER=$(echo "$input" | jq -r '.version // "1.0.7"')

# Handle both float (0.0 - 1.0) and percentage (0 - 100) representations
USED_PCT=$(awk -v pct="$PCT_RAW" 'BEGIN {
  if (pct > 0 && pct <= 1.0) {
    print pct * 100
  } else {
    print pct
  }
}')

# Format for display (float with 1 decimal place, e.g. 7.9)
PCT_FMT=$(LC_NUMERIC=C printf "%.1f" "$USED_PCT")

# Extract the integer portion for the progress bar calculation
PCT_INT=${USED_PCT%.*}; PCT_INT=${PCT_INT:-0}

# Format context percentage color
# (Green for <50%, Yellow for 50-79%, Red for 80%+)
COLOR=""
if [ "$PCT_INT" -lt 50 ]; then
  COLOR="${FG_GREEN}"
elif [ "$PCT_INT" -lt 80 ]; then
  COLOR="${FG_YELLOW}"
else
  COLOR="${FG_RED}"
fi

# Extract the terminal width from the JSON payload (falling back to tput)
COLS=$(echo "$input" | jq -r '.terminal_width // empty')
if [ -z "$COLS" ] || [ "$COLS" = "null" ]; then
  COLS=$(tput cols 2>/dev/null || echo 80)
fi
[ -z "$COLS" ] && COLS=80

# ==============================================================================
# ROW 1: Agent Status  │  Context Bar & Model (Right-aligned)
# ==============================================================================
# Map state to Emoji, Uppercase label, and Color (from statusline_example.sh)
case "$AGENT_STATE" in
  idle)     S="${FG_BRIGHT_GREEN}${B}● READY${R}" ;;
  thinking) S="${FG_BRIGHT_YELLOW}${B}◆ THINKING${R}" ;;
  working)  S="${FG_BRIGHT_CYAN}${B}⚙ WORKING${R}" ;;
  tool_use) S="${FG_BRIGHT_MAGENTA}${B}🔧 TOOL${R}" ;;
  *)        S="${FG_WHITE}${B}⏳ $(echo "$AGENT_STATE" | tr '[:lower:]' '[:upper:]')${R}" ;;
esac

# Left part of Row 1: Dimmed timestamp followed by status
LEFT_LINE1="  ${S}"

if [ "$COLS" -lt 60 ]; then
  LEFT_LINE1="${S}"
fi

# Calculate clean text lengths to dynamically scale the context bar
clean_left1=$(echo -e "$LEFT_LINE1" | sed 's/\x1b\[[0-9;]*m//g')
len_left1=${#clean_left1}

# Calculate length of the right part without the bar itself
ctx_label="ctx"
right1_spacer="  |  "

if [ "$COLS" -lt 60 ]; then
  ctx_label=""
  right1_spacer=" "
fi

clean_right1_no_bar=$(echo -e "${FG_GRAY}${ctx_label}${NUM_COLOR}${PCT_FMT}%${R}${right1_spacer}\033[36m${MODEL}\033[0m" | sed 's/\x1b\[[0-9;]*m//g')
len_right1_no_bar=${#clean_right1_no_bar}

TARGET_BAR_LEN=60

# Dynamically calculate the maximum bar length we can fit in the terminal
# We want: len_left1 + BAR_LEN + len_right1_no_bar + 3 (safety padding) <= COLS
MAX_ALLOWED_BAR_LEN=$((COLS - len_left1 - len_right1_no_bar - 3))
BAR_LEN=$TARGET_BAR_LEN

if [ $BAR_LEN -gt $MAX_ALLOWED_BAR_LEN ]; then
  BAR_LEN=$MAX_ALLOWED_BAR_LEN
fi

# Build Context Bar using dynamic length
FILLED=$((PCT_INT * BAR_LEN / 100))
REMAINDER=$(( (PCT_INT * BAR_LEN) % 100 ))

# Pick color based on percentage
if [ "$PCT_INT" -ge 90 ]; then
  BAR_COLOR="${FG_BRIGHT_RED}"
elif [ "$PCT_INT" -ge 60 ]; then
  BAR_COLOR="${FG_BRIGHT_YELLOW}"
else
  BAR_COLOR="${FG_BRIGHT_WHITE}"
fi

# Build bar with partial-fill last block
BAR=""
for ((i = 0; i < BAR_LEN; i++)); do
  if [ "$i" -lt "$FILLED" ]; then
    BAR="${BAR}█"
  elif [ "$i" -eq "$FILLED" ]; then
    if [ "$REMAINDER" -ge 75 ]; then
      BAR="${BAR}▓"
    elif [ "$REMAINDER" -ge 50 ]; then
      BAR="${BAR}▒"
    elif [ "$REMAINDER" -ge 25 ]; then
      BAR="${BAR}░"
    else
      BAR="${BAR}·"
    fi
  else
    BAR="${BAR}·"
  fi
done

if [ $BAR_LEN -gt 0 ]; then
  BAR=" ${BAR} "
fi

# Right part of Row 1: Fine-grain unicode bar, percentage and Cyan model name
RIGHT_LINE1="${FG_GRAY}${ctx_label}${BAR_COLOR}${BAR}${NUM_COLOR}${PCT_FMT}%${R}${right1_spacer}\033[36m${MODEL}\033[0m"

# Strip ANSI color codes from Line 1 elements to compute their true printable lengths
clean_right1=$(echo -e "$RIGHT_LINE1" | sed 's/\x1b\[[0-9;]*m//g')
len_right1=${#clean_right1}

# Calculate padding spaces needed for Line 1 (with a 1-character safety margin to prevent wrap)
padding_len1=$((COLS - len_left1 - len_right1 - 1))
if [ $padding_len1 -lt 1 ]; then
  padding_len1=1
fi

padding1=$(printf '%*s' "$padding_len1" "")
LINE1_CONTENT="${LEFT_LINE1}${padding1}${RIGHT_LINE1}"

# ==============================================================================
# ROW 2: CWD & VCS  │  Product Info (Right-aligned)
# ==============================================================================
# Get Git branch and status directly using git commands (fallback)
render_fallback_prompt() {
  local cwd_display=$(echo "$CWD" | sed "s|^$HOME|~|")
  local branch vcs
  branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
  if [ -n "$branch" ]; then
    if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
      vcs=" $FG_GRAY<$R$FG_GREEN${branch}$R \033[31;1mX$R$FG_GRAY>$R"
    else
      vcs=" $FG_GRAY<$R$FG_GREEN${branch}$R$FG_GRAY>$R"
    fi
  fi
  echo "${cwd_display}${vcs}"
}

# Left part of Row 2: Zsh Theme Prompt
if [ -n "$ZSH_THEME_PROMPT" ]; then
  LEFT_LINE2="${ZSH_THEME_PROMPT}"
else
  LEFT_LINE2=$(render_fallback_prompt)
fi

# Right part of Row 2: Subtle dimmed grey product badge
RIGHT_LINE2="${FG_GRAY}${PROD} v${VER}${R}"

# Strip ANSI color codes from Line 2 elements to compute their true printable lengths
clean_left2=$(echo -e "$LEFT_LINE2" | sed 's/\x1b\[[0-9;]*m//g')
clean_right2=$(echo -e "$RIGHT_LINE2" | sed 's/\x1b\[[0-9;]*m//g')

len_left2=${#clean_left2}
len_right2=${#clean_right2}

# Calculate padding spaces needed for Line 2 (with a 1-character safety margin to prevent wrap)
padding_len2=$((COLS - len_left2 - len_right2 - 1))
if [ $padding_len2 -lt 1 ]; then
  padding_len2=1
fi

padding2=$(printf '%*s' "$padding_len2" "")
LINE2_CONTENT="${LEFT_LINE2}${padding2}${RIGHT_LINE2}"

# ==============================================================================
# OUTPUT THE STATUS BAR
# ==============================================================================
echo -e "${LINE1_CONTENT}"
echo -e "${LINE2_CONTENT}"
