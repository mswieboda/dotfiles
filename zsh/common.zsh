# ~/dotfiles/zsh/common.zsh — shared aliases, functions, PATH, theme config
# alias ll='ls -lah'
# alias gs='git status'
# export PATH="$HOMEBREW_PREFIX/bin:$PATH"
# ZSH_THEME="h4x0r-sample"

# show every untracked file as a unified diff, one per file, via git's own pager
git_diff_untracked() {
  git ls-files --others --exclude-standard -z |
  while IFS= read -r -d '' f; do
    git diff --no-index -- /dev/null "$f"
  done
}
alias gdut='git_diff_untracked'
alias gdu='git diff --staged'
