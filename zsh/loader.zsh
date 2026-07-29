# ~/dotfiles/zsh/loader.zsh — symlinked to ~/.zshrc; sources shared + machine-specific config

# local/untracked, sets DOTFILES_MACHINE=work|personal — kept separate from ~/.zshrc.local so
# that file can stay sourced last below and truly override anything, including work/personal
# it should contain just raw 'work' and this will parse it:
#
# USAGE: echo "work" >> ~/.zshrc.machine
if [[ -f ~/.zshrc.machine ]]; then
  DOTFILES_MACHINE=$(< ~/.zshrc.machine)
  DOTFILES_MACHINE=${DOTFILES_MACHINE##[[:space:]]}
  DOTFILES_MACHINE=${DOTFILES_MACHINE%%[[:space:]]}
fi

source ~/dotfiles/zsh/common.zsh

# --- load a specfic ./[machine].zsh (if it exists in this repo) ---
machine=${DOTFILES_MACHINE}
machine=${machine#"${machine%%[![:space:]]*}"}  # ltrim
machine=${machine%"${machine##*[![:space:]]}"}  # rtrim

if [[ -n $machine && $machine != "loader" && $machine != "common" && -f ~/dotfiles/zsh/"$machine.zsh" ]]; then
  source ~/dotfiles/zsh/"$machine.zsh"
fi

# local/untracked, machine-local secrets/overrides (never committed) — sourced last, overrides everything above
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local

true
