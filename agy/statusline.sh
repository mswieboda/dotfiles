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
} <<<"$(jq -r '[
    (.project.path // .workspace.path // ""),
    (.model.display_name // .model.id // "Gemini 3.5 Flash"),
    ((.context_window.used_percentage // 0) | if . > 0 and . <= 1 then . * 100 else . end),
    (.agent_state // .agentState // .state // .status // "idle"),
    (.product // "antigravity"),
    (.version // "1.0.7"),
    (.terminal_width // "")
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

# ==============================================================================
# HELPER: Render active Zsh theme prompt in standalone mode (~31ms execution,
# almost entirely the one `git status` the theme runs)
# ==============================================================================
render_zsh_theme_prompt() {
  local target_dir="$1"
  local theme_name="$2"

  (
    cd "$target_dir" 2>/dev/null || return 1
    # NOTE: COLUMNS is deliberately NOT passed through. A non-interactive zsh
    # with no tty reports COLUMNS=0, so the theme's _scaled_maxlen clamps every
    # segment to its minimum and the prompt line comes out short. Handing over
    # the real width makes the path readable but lets the theme's own budgets
    # (75 cols of path + 50 of branch) exceed the terminal and wrap row 2.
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

# Determine active Zsh theme from dotfiles config (defaults to h4x0r).
# Read with builtins - grep/cut here costs ~18ms per status line render.
ZSH_CONFIG="$HOME/dotfiles/zsh/common.zsh"
ACTIVE_THEME=""
if [ -r "$ZSH_CONFIG" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      ZSH_THEME=*)
        ACTIVE_THEME=${line#ZSH_THEME=}
        ACTIVE_THEME=${ACTIVE_THEME#\"}
        ACTIVE_THEME=${ACTIVE_THEME%\"}
        break
        ;;
    esac
  done < "$ZSH_CONFIG"
fi
ACTIVE_THEME=${ACTIVE_THEME:-"h4x0r"}

# Render Zsh theme prompt line for the current workspace directory
ZSH_THEME_PROMPT=$(render_zsh_theme_prompt "$CWD" "$ACTIVE_THEME")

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

# Width of a colored string in terminal columns, returned in $visible_len_out.
# Strips SGR escapes with parameter expansion rather than `echo -e | sed`,
# which cost ~11ms per call and was needed five times per render.
visible_len() {
  local s=$1 out=""
  while :; do
    case "$s" in
      *"${E}["*)
        out="${out}${s%%"${E}["*}"   # text before the escape
        s="${s#*"${E}["}"            # drop through the "ESC[" opener
        case "$s" in
          *m*) s="${s#*m}" ;;        # drop the parameters and final "m"
          *)   break ;;              # unterminated: no printable text left
        esac
        ;;
      *) out="${out}${s}"; break ;;
    esac
  done

  # ${#} counts code points; the wrench is the one double-width glyph we print
  visible_len_out=${#out}
  case "$out" in
    *🔧*) visible_len_out=$((visible_len_out + 1)) ;;
  esac
}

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
right1_spacer="  |  "

if [ "$COLS" -lt 60 ]; then
  ctx_label=""
  right1_spacer=" "
fi

visible_len "${FG_GRAY}${ctx_label}${NUM_COLOR}${PCT_FMT}%${R}${right1_spacer}${FG_CYAN}${MODEL}${R}"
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
RIGHT_LINE1="${FG_GRAY}${ctx_label}${BAR_COLOR}${BAR}${NUM_COLOR}${PCT_FMT}%${R}${right1_spacer}${FG_CYAN}${MODEL}${R}"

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
# Get Git branch and status directly using git commands (fallback)
render_fallback_prompt() {
  # $tilde, not a literal ~: unquoted `~` here would tilde-expand straight back
  # to $HOME (making the swap a no-op) and a quoted `\~` keeps the backslash
  local tilde="~"
  local cwd_display=${CWD/#$HOME/$tilde}
  local branch vcs
  branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
  if [ -n "$branch" ]; then
    if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
      vcs=" $FG_GRAY<$R$FG_GREEN${branch}$R ${E}[31;1mX$R$FG_GRAY>$R"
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
