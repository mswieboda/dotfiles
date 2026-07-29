# ~/dotfiles/zsh/common.zsh — shared aliases, functions, PATH, theme config

# --- PATH ---
export PATH=$HOME/bin:$HOME/.local/bin:/usr/local/bin:$PATH
export PATH="${HOMEBREW_PREFIX}/opt/openssl/bin:$PATH"
export PATH="/Applications/Sublime Text.app/Contents/SharedSupport/bin:$PATH"
# alias subl='/Applications/Sublime\ Text.app/Contents/SharedSupport/bin/subl'

# --- oh-my-zsh ---
export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="h4x0r"
DISABLE_UNTRACKED_FILES_DIRTY="true"

# Which plugins would you like to load?
# Standard plugins can be found in $ZSH/plugins/
# Custom plugins may be added to $ZSH_CUSTOM/plugins/
plugins=(
	# asdf
	git
	fasd
	fzf
	zsh-autosuggestions
	colorize
	# command-not-found
	# hitchhiker
	# httpie
	# magic-enter
	# rand-quote
)

source $ZSH/oh-my-zsh.sh

# initialise completions with ZSH's compinit
autoload -Uz compinit && compinit

# autoload functions
autoload -U zmv

# --- GENERAL PRODUCTIVITY / UTILITIES ---

# config dir
export XDG_CONFIG_HOME=~/.config

# iTerm shell integration
test -e "${HOME}/.iterm2_shell_integration.zsh" && source "${HOME}/.iterm2_shell_integration.zsh"

# --- EDITOR ---
export EDITOR=vim

# --- DIR ENV ---
eval "$(direnv hook zsh)"

# --- ZSH / SHELL extras ---

# chroma for less
# via: https://github.com/alecthomas/chroma?tab=readme-ov-file#command-line-interface
export LESSOPEN='| p() { chroma --fail "$1" || cat "$1"; }; p "%s"'

# use chroma for colorize
export ZSH_COLORIZE_TOOL=chroma

# Anthropic API key, pulled from macOS Keychain rather than hardcoded — same pattern
# should be used for any other tokens (see ~/.zshrc.local for machine-local secrets)
# export ANTHROPIC_API_KEY=$(security find-generic-password -s "Claude Code" -w)

# show every untracked file as a unified diff, one per file, via git's own pager
git_diff_untracked() {
  git ls-files --others --exclude-standard -z |
  while IFS= read -r -d '' f; do
    git diff --no-index -- /dev/null "$f"
  done
}
alias gdut='git_diff_untracked'
alias gdu='git diff --staged'
