# Scales a max-length value with the current terminal width so prompt
# segments shrink on narrow terminals but stay full-size at >= refwidth.
# Returns in $REPLY rather than echoing: a $(...) fork costs ~0.6ms and this
# is called four times per prompt render.
_scaled_maxlen() {
  local base=$1 min=$2 refwidth=${3:-100}
  local cols=${COLUMNS:-$refwidth}
  local len=$(( cols * base / refwidth ))
  (( len > base )) && (( len = base ))
  (( len < min )) && (( len = min ))
  REPLY=$len
}

function collapse_pwd {
  # How many characters of the $PWD should be kept
  _scaled_maxlen 75 15; local pwdmaxlen=$REPLY

  # Indicate that there has been dir truncation
  local trunc_symbol="…"
  local dir=${PWD##*/}
  _scaled_maxlen 50 10; local dir_head=$REPLY
  _scaled_maxlen 50 15; local dir_tail=$REPLY
  local orig_dir=$dir

  if (( ${#dir} > dir_head + dir_tail + ${#trunc_symbol} )); then
    dir="${dir:0:$dir_head}${trunc_symbol}${dir: -$dir_tail}"
  fi

  pwdmaxlen=$(( ( pwdmaxlen < ${#dir} ) ? ${#dir} : pwdmaxlen ))

  local ADJUSTED_PWD=$PWD

  if [[ "$dir" != "$orig_dir" ]]; then
    ADJUSTED_PWD="${PWD%/*}/${dir}"
  fi

  # swaps $HOME with ~
  local NEW_PWD=${ADJUSTED_PWD/$HOME/\~}
  local pwdoffset=$(( ${#NEW_PWD} - pwdmaxlen ))

  if [ ${pwdoffset} -gt "0" ]
    then
    NEW_PWD=${NEW_PWD:$pwdoffset:$pwdmaxlen}
    NEW_PWD=${trunc_symbol}/${NEW_PWD#*/}
  fi

  echo $NEW_PWD
}

# Renders "<branch> state" from a SINGLE git call.
#
# The v2 porcelain output already carries the branch name (# branch.head) and
# ahead/behind counts (# branch.ab), so the separate symbolic-ref, rev-parse
# --git-dir and config --get calls this used to make are all redundant. Each
# git invocation costs ~30ms on macOS regardless of the work it does - process
# spawn dominates - so folding four into one takes the prompt from ~130ms to
# ~35ms. `git status` failing is itself the "not a repo" signal.
#
# If lock-related errors show up here too, see the fsmonitor/untrackedcache
# note in zsh/shared/statusline-prompt.sh before re-debugging from scratch.
git_info() {
  local status_output
  status_output=$(GIT_OPTIONAL_LOCKS=0 __git_prompt_git status --porcelain=v2 --branch 2>/dev/null) || return 0

  local red="%F{red}"
  local green="%F{green}"
  local yellow="%F{yellow}"
  local orange="%F{208}"
  local grey="%F{#454545}"   # dark grey #454545
  local lime="%F{#99FF33}"   # #99FF33
  local reset="%f"

  local ref="" has_staged=0 has_unstaged=0 has_untracked=0 ahead=0

  # calc the vars, from one pure `status_output` git call
  local line
  for line in "${(@f)status_output}"; do
    case "$line" in
      "# branch.head "*) ref=${line#"# branch.head "} ;;
      "# branch.ab"*) ahead=${${(z)line}[3]#+} ;;   # e.g. "+2 -0" -> 2
      "1 "*|"2 "*)
        local xy="${line[3,4]}"
        [[ "${xy[1]}" != "." ]] && has_staged=1
        [[ "${xy[2]}" != "." ]] && has_unstaged=1
        ;;
      "?"*) has_untracked=1 ;;
    esac
  done

  # Detached HEAD reports "(detached)" as the branch name - only then do we
  # pay for the extra call to name it by tag, else short sha
  if [[ "$ref" == "(detached)" ]]; then
    ref=$(GIT_OPTIONAL_LOCKS=0 __git_prompt_git describe --tags --exact-match HEAD 2>/dev/null) \
      || ref=$(GIT_OPTIONAL_LOCKS=0 __git_prompt_git rev-parse --short HEAD 2>/dev/null) \
      || ref=""
  fi
  [[ -z "$ref" ]] && return 0

  _scaled_maxlen 50 15
  (( ${#ref} > REPLY )) && ref="${ref:0:$REPLY}…"

  local state
  if (( has_staged == 0 && has_unstaged == 0 && has_untracked == 0 )); then
    if (( ahead > 0 )); then
      state="${orange}^${reset}"
    else
      state="${green}✓${reset}"
    fi
  elif (( has_staged == 1 && has_unstaged == 0 && has_untracked == 0 )); then
    state="${green}●${reset}"
  elif (( has_staged == 0 && has_unstaged == 0 && has_untracked == 1 )); then
    state="${yellow}?${reset}"
  elif (( has_staged == 1 && has_unstaged == 0 && has_untracked == 1 )); then
    state="${orange}●${reset}"
  else
    state="${red}✗${reset}"
  fi

  echo "${grey}<${reset}${lime}${ref:gs/%/%%}${reset}${grey}>${reset} ${state}"
}

local time="%F{#767676}%*%f"
local prompt_chars=$'\n'"%F{#66FF00}%B$%b%f "

AGY_PROMPT='${time} $(collapse_pwd) $(git_info) %{$reset_color%}'
PROMPT="${AGY_PROMPT}${prompt_chars}"
