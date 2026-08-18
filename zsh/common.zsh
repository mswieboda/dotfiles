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

# general alias for `cd ~` or `cd $HOME` etc

alias zh='cd $HOME'

# Ghostty config editing alias
alias ghostty-config-edit='subl "${XDG_CONFIG_HOME:-$HOME/.config}/ghostty/config.ghostty"'
alias gconfig='ghostty-config-edit'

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

# preview every delta syntax-theme against a real diff, using our own [delta] config
# (`delta --show-syntax-themes` renders a fixed built-in demo that ignores minus/plus-style,
# side-by-side, etc. -- `--syntax-theme` on the CLI does layer on top of gitconfig, so loop)
# each theme becomes its own file in one `less` session:  ] next  [ prev  q quit
# (`n` still repeats a search within a theme; the ]/[ rebind needs less >= 582)
# usage: delta-themes [git-diff-args...]   e.g. `delta-themes HEAD~3`, `delta-themes --staged`
# pathspecs work too, to aim it at a good sample: `delta-themes HEAD~3 -- '*.rb'`
# falls back to `git show HEAD` when the working tree is clean
# the diff is capped (see max_files/max_lines) so all ~28 themes stay a quick, comparable read
delta-themes() {
  local diff capped note tmpdir fname
  local max_files=5 max_lines=35 total shown before after
  local -a themes

  # NOTE: no --color=always -- delta re-highlights anyway (output is byte-identical), and git's
  # escape sequences would break the `^diff --git` anchors the cap below relies on
  diff="$(git diff -U1 "$@" 2>/dev/null)"
  [[ -z "$diff" ]] && diff="$(git show -U1 "${@:-HEAD}" 2>/dev/null)"
  if [[ -z "$diff" ]]; then
    print -u2 -- "delta-themes: nothing to preview (not a git repo, or no diff for these args)"
    return 1
  fi

  # git has no per-file line cap, so: keep the first $max_files files, and within each keep the
  # header plus $max_lines lines of hunk body. delta renders a diff cut off mid-hunk just fine.
  total=$(print -r -- "$diff" | grep -c '^diff --git ')
  before=$(print -r -- "$diff" | wc -l)
  capped="$(print -r -- "$diff" | awk -v maxf=$max_files -v maxl=$max_lines '
    /^diff --git / { nf++; body = 0; inbody = 0 }
    nf > maxf      { next }
    /^@@/          { inbody = 1 }
    !inbody        { print; next }
    body < maxl    { print; body++ }
  ')"
  after=$(print -r -- "$capped" | wc -l)
  shown=$(( total < max_files ? total : max_files ))
  local -a bits
  (( total > max_files )) && bits+=("$shown of $total files")
  (( after < before ))    && bits+=("<=$max_lines lines per file")
  (( $#bits ))            && note=$'\e[2m'"capped: ${(j:, :)bits}"$'\e[0m'

  themes=("${(@f)$(delta --list-syntax-themes | awk -F'\t' '{ print $2 }')}")
  tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/delta-themes.XXXXXXXX")"

  {
    # ] / [ jump between themes; less's own :n / :p keep working
    print -rl -- '#command' '] next-file' '[ prev-file' > "$tmpdir/lesskey"

    local i
    for i in {1..$#themes}; do
      # zero-padded so the *.diff glob below sorts in --list-syntax-themes order
      fname="$(printf '%02d-%s.diff' $i "${themes[$i]// /-}")"
      {
        print -r -- $'\e[1m'"${themes[$i]}"$'\e[0m'"  ($i/$#themes)  $note"
        # delta can't detect the width when writing to a file, so hand it the terminal's
        print -r -- "$capped" | delta --syntax-theme="${themes[$i]}" \
          --paging=never --width="${COLUMNS:-120}"
      } > "$tmpdir/$fname"
    done

    # cd in a subshell: less labels files exactly as passed, so relative names keep its
    # status line readable (`07-Dracula.diff (file 7 of 28)`) instead of a /var/folders path
    # --no-lessopen: these are already-rendered ANSI, so our chroma $LESSOPEN must keep out
    # (it also mangles the parens in names like `Solarized-(dark)`)
    ( cd "$tmpdir" && less -R --no-lessopen --lesskey-src=lesskey -- *.diff )
  } always {
    [[ -n "$tmpdir" ]] && rm -rf -- "$tmpdir"
  }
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
