# Scales a max-length value with the current terminal width so prompt
# segments shrink on narrow terminals but stay full-size at >= refwidth.
_scaled_maxlen() {
  local base=$1 min=$2 refwidth=${3:-100}
  local cols=${COLUMNS:-$refwidth}
  local len=$(( cols * base / refwidth ))
  (( len > base )) && (( len = base ))
  (( len < min )) && (( len = min ))
  echo $len
}

function collapse_pwd {
  # How many characters of the $PWD should be kept
  local pwdmaxlen=$(_scaled_maxlen 75 15)

  # Indicate that there has been dir truncation
  local trunc_symbol="…"
  local dir=${PWD##*/}
  local dir_head=$(_scaled_maxlen 50 10) dir_tail=$(_scaled_maxlen 50 15)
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

git_state() {
  __git_prompt_git rev-parse --git-dir &> /dev/null || return 0
  [[ "$(__git_prompt_git config --get oh-my-zsh.hide-info 2>/dev/null)" == 1 ]] && return 0

  local red=$'\e[31m'
  local green=$'\e[32m'
  local yellow=$'\e[33m'
  local orange=$'\e[38;5;208m'
  local reset=$'\e[0m'

  local status_output
  status_output=$(git status --porcelain=v2 --branch 2>/dev/null) || return

  local has_staged=0 has_unstaged=0 has_untracked=0 ahead=0

  # calc the vars, from one pure `status_output` git call
  while IFS= read -r line; do
    case "$line" in
      "# branch.ab"*) ahead=${${(z)line}[3]#+} ;;   # e.g. "+2 -0" -> 2
      "1 "*|"2 "*)
        local xy="${line[3,4]}"
        [[ "${xy[1]}" != "." ]] && has_staged=1
        [[ "${xy[2]}" != "." ]] && has_unstaged=1
        ;;
      "?"*) has_untracked=1 ;;
    esac
  done <<< "$status_output"

  if (( has_staged == 0 && has_unstaged == 0 && has_untracked == 0 )); then
    if (( ahead > 0 )); then
      echo "${orange}^${reset}"
    else
      echo "${green}✓${reset}"
    fi
  elif (( has_staged == 1 && has_unstaged == 0 && has_untracked == 0 )); then
    echo "${green}●${reset}"
  elif (( has_staged == 0 && has_unstaged == 0 && has_untracked == 1 )); then
    echo "${yellow}?${reset}"
  elif (( has_staged == 1 && has_unstaged == 0 && has_untracked == 1 )); then
    echo "${orange}●${reset}"
  else
    echo "${red}✗${reset}"
  fi
}

git_branch() {
  local ref
  ref=$(__git_prompt_git symbolic-ref --short HEAD 2> /dev/null) \
    || ref=$(__git_prompt_git describe --tags --exact-match HEAD 2> /dev/null) \
    || ref=$(__git_prompt_git rev-parse --short HEAD 2> /dev/null) \
    || return 0

  local maxlen=$(_scaled_maxlen 50 15)
  (( ${#ref} > maxlen )) && ref="${ref:0:$maxlen}…"

  local grey=$'\e[38;2;69;69;69m'   # dark grey #454545
  local lime=$'\e[38;2;153;255;51m'   # #99FF33
  local reset=$'\e[0m'
  local left_paren="${grey}<${reset}"
  local right_paren="${grey}>${reset}"

  echo "${left_paren}${lime}${ref:gs/%/%%}${reset}${right_paren}"
}

local time="%{$FG[243]%}%*%{$reset_color%}"
local prompt_chars=$'\n'"%F{#66FF00}%B$%b%f "

PROMPT='${time} $(collapse_pwd) $(git_branch) $(git_state) %{$reset_color%}${prompt_chars}'
