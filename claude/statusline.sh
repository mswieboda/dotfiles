#!/bin/bash

# Read the JSON payload from standard input
input=$(cat)

# Extract every field we need in a single jq pass, one value per line.
# One read per line (not a tab split) so an empty value stays an empty field -
# tab is IFS whitespace, so `IFS=$'\t' read` would collapse it and shift the rest.
{
  IFS= read -r CWD
  IFS= read -r model
  IFS= read -r context_used
  IFS= read -r context_remaining
  IFS= read -r lines_added
  IFS= read -r lines_removed
  IFS= read -r duration_ms
  IFS= read -r total_cost
} <<<"$(jq -r '[
    (.workspace.current_dir // .cwd // .project.path // ""),
    (.model.display_name // "Unknown"),
    (.context_window.used_percentage // 0),
    (.context_window.remaining_percentage // 100),
    (.cost.total_lines_added // 0),
    (.cost.total_lines_removed // 0),
    (.cost.total_duration_ms // 0),
    (.cost.total_cost_usd // 0)
  ] | .[]' <<<"$input" 2>/dev/null)"

# Guard against unparseable input leaving values empty
: "${model:=Unknown}" "${context_used:=0}" "${context_remaining:=100}" \
  "${lines_added:=0}" "${lines_removed:=0}" "${duration_ms:=0}" "${total_cost:=0}"

# Fall back to pwd when the payload carries no directory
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

# Fallback CWD & Git status
render_fallback_prompt() {
  local cwd_display=$(echo "$CWD" | sed "s|^$HOME|~|")
  local branch vcs
  branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
  if [ -n "$branch" ]; then
    if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
      vcs=" \033[90m<\033[0m\033[32m${branch}\033[0m \033[31;1mX\033[0m\033[90m>\033[0m"
    else
      vcs=" \033[90m<\033[0m\033[32m${branch}\033[0m\033[90m>\033[0m"
    fi
  fi
  echo "${cwd_display}${vcs}"
}

if [ -n "$ZSH_THEME_PROMPT" ]; then
  CLAUDE_ZSH_PROMPT="${ZSH_THEME_PROMPT}"
else
  CLAUDE_ZSH_PROMPT="$(render_fallback_prompt)"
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

# Repaint the theme prompt's uncolored/reset text in DEFAULT instead of letting
# it fall back to Claude's grey (collapse_pwd emits no color of its own)
zsh_prompt="${ZSH_THEME_PROMPT//"$FG_DEFAULT"/$DEFAULT}"
zsh_prompt="${zsh_prompt//"$RESET_ALL"/$DEFAULT}"

# Build status line with original content, then Claude info on new line
echo -e "${DEFAULT}${zsh_prompt}${RESET}"
echo -ne "${CYAN}${model}${RESET}"
echo -ne "${DEFAULT} - ${context_color}${context_used}% used${RESET}"
echo -ne "${DEFAULT} | ${GREY}${context_remaining}% remaining${RESET}"
echo -ne "${DEFAULT} | ${RESET}session: ${GREY_DIM}${duration_str}${RESET}"
echo -ne "${DEFAULT} | ${GREEN}+${lines_added}${RESET} ${RED}-${lines_removed}${RESET}"
echo -ne "${DEFAULT} | ${GOLD}\$${total_cost}${RESET}"
