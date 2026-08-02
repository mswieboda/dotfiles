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

# --- oh-my-zsh PLUGINS load dynamically if available ---
# sets plugins=(foo bar) via: with common, work, personal like ./loader.zsh
source $HOME/dotfiles/zsh/oh-my-zsh/common-omz-plugins.zsh

# --- LOAD oh-my-zsh ---
source $ZSH/oh-my-zsh.sh

# initialise completions with ZSH's compinit
autoload -Uz compinit && compinit

# autoload functions
autoload -U zmv

# --- GENERAL PRODUCTIVITY / UTILITIES ---

# config dir
export XDG_CONFIG_HOME=$HOME/.config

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
alias gl='git log --graph --pretty=format:"%C(auto)%h %s %C(auto)%d"'
alias gpl='git pull'
alias gs='git status'
# run any git command with delta side-by-side disabled (unified view) for easy copying
gud() {
  if (( $# == 0 )); then
    git -c delta.side-by-side=false diff
  else
    git -c delta.side-by-side=false "$@"
  fi
}

# run any git command with delta side-by-side forced enabled
unalias gsd 2>/dev/null
gsd() {
  if (( $# == 0 )); then
    git -c delta.side-by-side=true diff
  else
    git -c delta.side-by-side=true "$@"
  fi
}

# --- DOTFILES INTROSPECTION ---

# renders the *actual* chain of files loaded by ~/.zshrc (loader.zsh -> common/machine/local)
# in place — each `source` line is replaced by a BEGIN/END block containing that file's own
# (recursively rendered) content, so it reads like one plain file instead of a trace log.
# driven by really re-running loader.zsh in a subshell (shadowing `source`), so it follows
# the real conditionals (actual machine, actual ~/.zshrc.local) rather than guessing.
# generated fresh each run; never the source of truth, never committed.
#
# NOTE: don't name a local `path` anywhere in here — it's a special zsh parameter tied to
# $PATH, and shadowing it silently breaks external-command lookup (e.g. mktemp) for the
# rest of that function's scope.
# --- flat-render-skip: SKIPPING flat_zshrc() function, see ./zsh/common.zsh to view it ---
flat_zshrc() {
  local outfile=~/dotfiles/.zshrc.flattened.zsh
  local skip=("*/oh-my-zsh.sh")  # external frameworks to skip inlining; add more paths here as needed

  (
    render_file() {
      local srcfile=$1 dest=$2
      local -a lines
      lines=("${(@f)"$(<$srcfile)"}")

      # collapse any `# --- flat-render-skip: <note> ---` ... `# --- flat-render-skip-end ---`
      # region down to a single comment line — without changing the array's length, so real
      # source-line numbers elsewhere in this file (used for in-place substitution above)
      # stay aligned with what's actually on disk.
      local i note_text in_skip=0
      for (( i = 1; i <= ${#lines}; i++ )); do
        if (( ! in_skip )) && [[ ${lines[$i]} == '# --- flat-render-skip: '*' ---' ]]; then
          note_text=${lines[$i]#'# --- flat-render-skip: '}
          note_text=${note_text%' ---'}
          lines[$i]="# --- $note_text ---"
          in_skip=1
        elif (( in_skip )); then
          [[ ${lines[$i]} == '# --- flat-render-skip-end ---' ]] && in_skip=0
          lines[$i]=""
        fi
      done

      source() {
        local file=$1
        local trace=${funcfiletrace[1]}
        local lineno=${trace##*:}

        # `source` calls triggered from inside `eval "$(...)"` (e.g. `eval "$(jenv init -)"`)
        # report a lineno that keeps counting through the eval'd string as if it were part of
        # this file — it doesn't point at a real line here. detect that and append instead of
        # clobbering (or silently missing) whatever real line happens to sit at that index.
        local origline="" known=1 plain=0
        if (( lineno >= 1 && lineno <= ${#lines} )) && [[ ${lines[$lineno]} == *source* ]]; then
          origline=${lines[$lineno]}
          # only annotate with the original line when it's more than a bare `source <file>` —
          # e.g. a compound conditional like `[[ -f x ]] && source x` — so plain lines stay clean
          local trimmed=$origline
          trimmed=${trimmed#"${trimmed%%[![:space:]]*}"}
          if [[ $trimmed == source\ * && $trimmed != *'&&'* && $trimmed != *'||'* && $trimmed != *';'* ]]; then
            plain=1
          fi
        else
          known=0
        fi

        local pattern matched=0
        for pattern in "${skip[@]}"; do
          if [[ $file == ${~pattern} ]]; then
            matched=1
            break
          fi
        done

        # `eval`-triggered sources are never a literal line in one of *our* dotfiles — they're
        # always third-party tool init output (jenv, direnv, nvm, ...) — so treat them the same
        # as an explicit skip: never recurse into external internals, just note where they came from.
        local block
        if (( ! known )); then
          block="# ============================================================
# --- SKIPPED: $file
# --- (triggered via \`eval\`, not a literal source line -- treated as external)
# ============================================================"
        elif (( matched )); then
          local note=""
          (( plain )) || note=$'\n# --- (was: `'"$origline"'`)'
          block="# ============================================================
# --- SKIPPED: $file (external, not part of dotfiles)$note
# ============================================================"
        else
          local note=""
          (( plain )) || note=$'\n# --- (was: `'"$origline"'`)'
          local childfile=$(mktemp)
          render_file "$file" "$childfile"
          local child=$(<$childfile)
          rm -f "$childfile"
          block="# ============================================================
# --- BEGIN: $file$note
# ============================================================
$child
# ============================================================
# --- END: $file
# ============================================================"
        fi

        if (( known )); then
          lines[$lineno]="$block"
        else
          lines+=("$block")
        fi
      }

      builtin source "$srcfile" >/dev/null 2>&1
      print -r -- "${(F)lines}" > "$dest"
    }

    local tmpfile=$(mktemp)
    render_file ~/dotfiles/zsh/loader.zsh "$tmpfile"

    {
      print "# GENERATED by flat_zshrc() from zsh/loader.zsh — do not edit, never committed."
      print "# May contain secrets from ~/.zshrc.local. Regenerated: $(date)"
      print ""
      cat "$tmpfile"
    } > "$outfile"
    rm -f "$tmpfile"
  )

  print "flattened -> $outfile"
  print "(edit instead: subl $outfile)"
  bat "$outfile"
}
# --- flat-render-skip-end ---
