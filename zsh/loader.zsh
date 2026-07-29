# ~/dotfiles/zsh/loader.zsh — symlinked to ~/.zshrc-sample; sources shared + machine-specific config
source ~/dotfiles/zsh/common.zsh

# untracked, sets DOTFILES_MACHINE=work|personal — kept separate from ~/.zshrc.local so
# that file can stay sourced last below and truly override anything, including work/personal
[[ -f ~/.zshrc.machine ]] && source ~/.zshrc.machine

if [[ "$DOTFILES_MACHINE" == "work" ]] && [[ -f ~/dotfiles/zsh/work.zsh ]]; then
  source ~/dotfiles/zsh/work.zsh
elif [[ -f ~/dotfiles/zsh/personal.zsh ]]; then
  source ~/dotfiles/zsh/personal.zsh
fi

# untracked, machine-local secrets/overrides (never committed) — sourced last, overrides everything above
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local
true
