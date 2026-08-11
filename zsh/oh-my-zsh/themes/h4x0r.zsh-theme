# collapse_pwd and the git prompt segment are canonical, shared with any
# other zsh theme and with the Claude Code / Antigravity status lines - see
# zsh/shared/prompt-segments.sh for the design (one shared state->color/glyph
# table, rendered here through zsh's %F{}/print -P and by the AI statuslines
# through raw bash ANSI).
source "$HOME/dotfiles/zsh/shared/prompt-segments.sh"

local time="%F{#767676}%*%f"
local prompt_chars=$'\n'"%F{#66FF00}%B$%b%f "

AGY_PROMPT='${time} $(collapse_pwd) $(git_prompt_zsh_segment) %{$reset_color%}'
PROMPT="${AGY_PROMPT}${prompt_chars}"
