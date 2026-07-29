#!/usr/bin/env zsh
# ~/dotfiles/install.sh — symlinks repo files into $HOME with a -sample suffix so they can be
# tried out risk-free before replacing your real ~/.zshrc, theme, or gitconfig.
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${(%):-%x}")" && pwd)"
THEMES_DIR="$HOME/.oh-my-zsh/custom/themes"

mkdir -p "$THEMES_DIR"

link() {
  local src="$1" dest="$2"
  ln -sf "$src" "$dest"
  echo "linked $dest -> $src"
}

link "$DOTFILES_DIR/zsh/loader.zsh" "$HOME/.zshrc-sample"
link "$DOTFILES_DIR/zsh/oh-my-zsh/themes/h4x0r.zsh-theme" "$THEMES_DIR/h4x0r-sample.zsh-theme"
link "$DOTFILES_DIR/git/common.gitconfig" "$HOME/.gitconfig-sample"

echo
echo "Done. Try it out first:"
echo "  source ~/.zshrc-sample"
echo "Once you're happy with it, point your real ~/.zshrc, ZSH_THEME, and gitconfig [include] at these files."
