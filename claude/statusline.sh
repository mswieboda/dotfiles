#!/bin/bash

# Read the JSON payload from standard input
input=$(cat)

# Get CWD from input payload or pwd
CWD=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // .project.path // empty')
if [ -z "$CWD" ]; then
  CWD=$(pwd)
fi
CWD_DISPLAY=$(echo "$CWD" | sed "s|^$HOME|~|")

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
  echo -e "${ZSH_THEME_PROMPT}"
else
  echo -e "$(render_fallback_prompt)"
fi
