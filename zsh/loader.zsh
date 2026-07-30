# ~/dotfiles/zsh/loader.zsh — symlinked to ~/.zshrc; sources shared + machine-specific config

# local/untracked, sets DOTFILES_MACHINE=work|personal — kept separate from ~/.zshrc.local so
# that file can stay sourced last below and truly override anything, including work/personal
# it should contain just raw 'work' and this will parse it:
#
# USAGE: echo "work" >> ~/.dotfiles.machine
if [[ -f $HOME/.dotfiles.machine ]]; then
  DOTFILES_MACHINE=$(< $HOME/.dotfiles.machine)
  DOTFILES_MACHINE=${DOTFILES_MACHINE##[[:space:]]}
  DOTFILES_MACHINE=${DOTFILES_MACHINE%%[[:space:]]}
fi

source $HOME/dotfiles/zsh/common.zsh

# --- load a specfic ./[machine].zsh (if it exists in this repo) ---
machine=${DOTFILES_MACHINE}
machine=${machine#"${machine%%[![:space:]]*}"}  # ltrim
machine=${machine%"${machine##*[![:space:]]}"}  # rtrim

if [[ -n $machine && $machine != "loader" && $machine != "common" && -f $HOME/dotfiles/zsh/"$machine.zsh" ]]; then
  source $HOME/dotfiles/zsh/"$machine.zsh"
fi

# local/untracked, machine-local secrets/overrides (never committed) — sourced last, overrides everything above
[[ -f $HOME/.zshrc.local ]] && source $HOME/.zshrc.local

true
