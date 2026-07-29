# ~/dotfiles/zsh/loader.zsh — symlinked to ~/.zshrc-sample; sources shared + machine-specific config
source ~/dotfiles/zsh/common.zsh

# TODO: replace "work-laptop" with a real hostname substring for your work machine
if [[ -f ~/dotfiles/zsh/work.zsh ]] && [[ "$(hostname)" == *"work-laptop"* ]]; then
  source ~/dotfiles/zsh/work.zsh
elif [[ -f ~/dotfiles/zsh/personal.zsh ]]; then
  source ~/dotfiles/zsh/personal.zsh
fi

# untracked, machine-local secrets/overrides (never committed)
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local
true
