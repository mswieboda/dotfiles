#!/usr/bin/env zsh
# ~/dotfiles/install.sh — symlinks repo files into $HOME
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${(%):-%x}")" && pwd)"
THEMES_DIR="$HOME/.oh-my-zsh/custom/themes"

mkdir -p "$THEMES_DIR"

link() {
  local src="$1" dest="$2"
  ln -sf "$src" "$dest"

  local src_disp dest_disp

  if [[ "$src" == "$HOME/"* ]]; then
    src_disp="~/${src#$HOME/}"
  else
    src_disp="$src"
  fi

  if [[ "$dest" == "$HOME/"* ]]; then
    dest_disp="~/${dest#$HOME/}"
  else
    dest_disp="$dest"
  fi

  echo "linked $dest_disp -> $src_disp"
}

link "$DOTFILES_DIR/zsh/loader.zsh" "$HOME/.zshrc"
link "$DOTFILES_DIR/zsh/oh-my-zsh/themes/h4x0r.zsh-theme" "$THEMES_DIR/h4x0r.zsh-theme"
link "$DOTFILES_DIR/git/common.gitconfig" "$HOME/.gitconfig"
link "$DOTFILES_DIR/git/common.gitignore" "$HOME/.gitignore"

# --- optional machine config ---
echo
read -r "REPLY?Enter machine name to load (~/.dotfiles.machine, e.g. work/personal/dev), or leave blank for none: "
machine="$REPLY"

# trim leading/trailing whitespace (includes newlines)
machine="${machine#"${machine%%[![:space:]]*}"}"  # ltrim
machine="${machine%"${machine##*[![:space:]]}"}"  # rtrim

if [[ -n "$machine" && $machine != "loader" && $machine != "common" ]]; then
  echo "$machine" > "$HOME/.dotfiles.machine"
  echo "Wrote machine '$machine' to ~/.dotfiles.machine"
else
  echo "No machine provided; not creating ~/.dotfiles.machine"
fi

echo
echo "Installed zshrc, oh-my-zsh theme, global git config."

if [[ -n "$machine" && $machine != "loader" && $machine != "common" ]]; then
  echo "Customized for '$machine' via ~/.dotfiles.machine file"
fi

echo
echo "Launch new terminal, or:"
echo "  source ~/.zshrc"
