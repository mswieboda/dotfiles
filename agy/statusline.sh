#!/bin/bash

# ${#var} counts BYTES unless LC_CTYPE is a UTF-8 locale, which silently breaks
# the right-aligned padding below by 2 columns for every multibyte glyph we
# print (bar blocks, state icons, the theme's <branch> markers). Only LC_CTYPE
# is forced, so the LC_NUMERIC=C float formatting further down still applies.
unset LC_ALL
export LC_CTYPE="en_US.UTF-8"

# Read the JSON payload from standard input
input=$(cat)

# Extract every field we need in a single jq pass, one value per line.
# One read per line (not a tab split) so an empty value stays an empty field -
# tab is IFS whitespace, so `IFS=$'\t' read` would collapse it and shift the
# rest. used_percentage is normalised here as well (payloads carry either a
# 0-1 float or a 0-100 percentage), which replaces a separate awk process.
{
  IFS= read -r CWD
  IFS= read -r MODEL
  IFS= read -r USED_PCT
  IFS= read -r AGENT_STATE
  IFS= read -r PROD
  IFS= read -r VER
  IFS= read -r COLS
  IFS= read -r INPUT_TOKENS
} <<<"$(jq -r '[
    (.project.path // .workspace.project_root // .workspace.path // .workspace.current_dir // .cwd // ""),
    (.model.display_name // .model.id // "Gemini 3.5 Flash"),
    ((.context_window.used_percentage // 0) | if . > 0 and . <= 1 then . * 100 else . end),
    (.agent_state // .agentState // .state // .status // "idle"),
    (.product // "antigravity"),
    (.version // "1.0.7"),
    (.terminal_width // ""),
    (.context_window.total_input_tokens // "")
  ] | .[]' <<<"$input" 2>/dev/null)"

# Guard against unparseable input leaving values empty
: "${MODEL:=Gemini 3.5 Flash}" "${USED_PCT:=0}" "${AGENT_STATE:=idle}" \
  "${PROD:=antigravity}" "${VER:=1.0.7}"

# Fall back to pwd when the payload carries no directory
if [ -z "$CWD" ]; then
  CWD=$(pwd)
fi

# Terminal width came from the payload above; fall back to tput
if [ -z "$COLS" ] || [ "$COLS" = "null" ]; then
  COLS=$(tput cols 2>/dev/null || echo 80)
fi
[ -z "$COLS" ] && COLS=80

# collapse_pwd/git_prompt_ansi_segment/visible_len are canonical, shared with
# claude/statusline.sh and with h4x0r.zsh-theme's own interactive prompt (the
# zsh theme renders through the sibling git_prompt_zsh_segment in the same
# file instead - same state/color/glyph decisions, zsh's own color syntax).
# Located relative to this script (no fork) so a surprising $HOME cannot
# silently blank out row 2.
SL_LIB="${BASH_SOURCE[0]%/*}/../zsh/shared/prompt-segments.sh"
[ -r "$SL_LIB" ] || SL_LIB="$HOME/dotfiles/zsh/shared/prompt-segments.sh"
source "$SL_LIB"

# Width available to row 2: everything except the anti-wrap margin, less the
# product badge and its separating space when that badge will be kept (see the
# ROW 2 section - it is dropped below 60 columns).
BADGE_LEN=${#PROD}; BADGE_LEN=$((BADGE_LEN + ${#VER} + 2))   # "prod vVER"
ROW2_AVAIL=$((COLS - 1))
if [ "$COLS" -ge 60 ]; then
  ROW2_AVAIL=$((ROW2_AVAIL - BADGE_LEN - 1))
fi

# Render the pwd + git segments for the current workspace directory, telling
# them how much room they have (theme_render_columns explains the conversion)
theme_render_columns "$ROW2_AVAIL"
COLUMNS="$THEME_COLUMNS"
collapsed_pwd=$(collapse_pwd "$CWD")
git_segment=$(git_prompt_ansi_segment "$CWD")
PROMPT_LINE2="$collapsed_pwd"
[ -n "$git_segment" ] && PROMPT_LINE2="${PROMPT_LINE2} ${git_segment}"

# ─── ANSI Colors & Styles (From statusline_example.sh) ───────────────────────
# Real escape bytes rather than "\033" text, so visible_len() below can match
# them with parameter expansion instead of shelling out to sed.
E=$'\033'
R="${E}[0m"         # Reset
B="${E}[1m"         # Bold

FG_GREEN="${E}[32m"
FG_YELLOW="${E}[33m"
FG_RED="${E}[31m"
FG_WHITE="${E}[37m"
FG_CYAN="${E}[36m"

FG_GRAY="${E}[90m"
FG_BRIGHT_RED="${E}[91m"
FG_BRIGHT_GREEN="${E}[92m"
FG_BRIGHT_YELLOW="${E}[93m"
FG_BRIGHT_CYAN="${E}[96m"
FG_BRIGHT_MAGENTA="${E}[95m"
FG_BRIGHT_WHITE="${E}[97m"

NUM_COLOR="${FG_BRIGHT_WHITE}${B}"

# Format a token count as e.g. 520, 170.4k, 1.4M
format_tokens() {
  local n=$1 tenths
  case "$n" in
    ''|*[!0-9]*) format_tokens_str="? tks"; return 0 ;;
  esac

  if [ "$n" -ge 1000000 ]; then
    tenths=$(( (n + 50000) / 100000 ))
    printf -v format_tokens_str "%d.%dM" $((tenths / 10)) $((tenths % 10))
  elif [ "$n" -ge 1000 ]; then
    tenths=$(( (n + 50) / 100 ))
    printf -v format_tokens_str "%d.%dk" $((tenths / 10)) $((tenths % 10))
  else
    format_tokens_str="${n}"
  fi
}

format_tokens "$INPUT_TOKENS"
TOK_STR=$format_tokens_str

# Format for display (float with 1 decimal place, e.g. 7.9)
LC_NUMERIC=C printf -v PCT_FMT "%.1f" "$USED_PCT"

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
visible_len "$LEFT_LINE1"; len_left1=$visible_len_out

# Calculate length of the right part without the bar itself
ctx_label="ctx"
tok_label=" ${NUM_COLOR}${TOK_STR}${R}"
right1_spacer="  |  "

if [ "$COLS" -lt 60 ]; then
  ctx_label=""
  tok_label=""
  right1_spacer=" "
fi

visible_len "${FG_GRAY}${ctx_label}${R}${tok_label}${NUM_COLOR}${PCT_FMT}%${R}${right1_spacer}${FG_CYAN}${MODEL}${R}"
len_right1_no_bar=$visible_len_out

TARGET_BAR_LEN=60

# Dynamically calculate the maximum bar length we can fit in the terminal.
# We want: len_left1 + BAR_LEN + len_right1_no_bar + 4 <= COLS, where the 4 is
# the space either side of the bar (2), the minimum padding (1) and the
# anti-wrap safety margin (1). Reserving only 3 made row 1 land on exactly
# COLS - a column too far - once the bar got clamped.
MAX_ALLOWED_BAR_LEN=$((COLS - len_left1 - len_right1_no_bar - 4))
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
RIGHT_LINE1="${FG_GRAY}${ctx_label}${R}${tok_label}${BAR_COLOR}${BAR}${NUM_COLOR}${PCT_FMT}%${R}${right1_spacer}${FG_CYAN}${MODEL}${R}"

# True printable length of Line 1's right side, color codes excluded
visible_len "$RIGHT_LINE1"; len_right1=$visible_len_out

# Calculate padding spaces needed for Line 1 (with a 1-character safety margin to prevent wrap)
padding_len1=$((COLS - len_left1 - len_right1 - 1))
if [ $padding_len1 -lt 1 ]; then
  padding_len1=1
fi

printf -v padding1 '%*s' "$padding_len1" ""
LINE1_CONTENT="${LEFT_LINE1}${padding1}${RIGHT_LINE1}"

# ==============================================================================
# ROW 2: CWD & VCS  │  Product Info (Right-aligned)
# ==============================================================================
# Left part of Row 2: collapsed pwd + git segment built above
LEFT_LINE2="${PROMPT_LINE2}"

# Right part of Row 2: Subtle dimmed grey product badge. Dropped on narrow
# terminals, and whenever the theme prompt is long enough that keeping it would
# push the row past COLS - row 2 carries the theme prompt, which sets its own
# length, so the badge is the only part we can give up to avoid wrapping.
visible_len "$LEFT_LINE2"; len_left2=$visible_len_out

RIGHT_LINE2="${FG_GRAY}${PROD} v${VER}${R}"
visible_len "$RIGHT_LINE2"; len_right2=$visible_len_out

if [ "$COLS" -lt 60 ] || [ $((len_left2 + len_right2 + 2)) -gt "$COLS" ]; then
  RIGHT_LINE2=""
  len_right2=0
fi

# Calculate padding spaces needed for Line 2 (with a 1-character safety margin
# to prevent wrap). With no badge there is nothing to right-align against, so
# the row is left as-is rather than padded with trailing spaces.
padding2=""
if [ -n "$RIGHT_LINE2" ]; then
  padding_len2=$((COLS - len_left2 - len_right2 - 1))
  if [ $padding_len2 -lt 1 ]; then
    padding_len2=1
  fi

  printf -v padding2 '%*s' "$padding_len2" ""
fi
LINE2_CONTENT="${LEFT_LINE2}${padding2}${RIGHT_LINE2}"

# ==============================================================================
# OUTPUT THE STATUS BAR
# ==============================================================================
echo -e "${LINE1_CONTENT}"
echo -e "${LINE2_CONTENT}"
