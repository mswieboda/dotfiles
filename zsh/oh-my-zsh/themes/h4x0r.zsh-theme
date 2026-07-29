function collapse_pwd {
  # How many characters of the $PWD should be kept
  local pwdmaxlen=39

  # Indicate that there has been dir truncation
  local trunc_symbol="…"
  local dir=${PWD##*/}
  local dir_head=10 dir_tail=20
  local orig_dir=$dir

  if (( ${#dir} > dir_head + dir_tail + ${#trunc_symbol} )); then
    dir="${dir:0:$dir_head}${trunc_symbol}${dir: -$dir_tail}"
  fi

  pwdmaxlen=$(( ( pwdmaxlen < ${#dir} ) ? ${#dir} : pwdmaxlen ))

  local ADJUSTED_PWD=$PWD
  if [[ "$dir" != "$orig_dir" ]]; then
    ADJUSTED_PWD="${PWD%/*}/${dir}"
  fi

  local NEW_PWD=${ADJUSTED_PWD/$HOME/\~}
  local pwdoffset=$(( ${#NEW_PWD} - pwdmaxlen ))
  if [ ${pwdoffset} -gt "0" ]
    then
    NEW_PWD=${NEW_PWD:$pwdoffset:$pwdmaxlen}
    NEW_PWD=${trunc_symbol}/${NEW_PWD#*/}
  fi

  # echo $(pwd | sed -e "s,^$HOME,~,")
  echo $NEW_PWD
}

git_state() {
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

local prompt_chars=$'\n'"%F{#66FF00}%B$%b%f "
local time="%{$FG[243]%}%*%{$reset_color%}"
PROMPT='${time} $(collapse_pwd) $(git_state) %{$reset_color%}${prompt_chars}'

ZSH_THEME_GIT_PROMPT_DIRTY="%{$fg_bold[red]%}✗%{$reset_color%}"
ZSH_THEME_GIT_PROMPT_CLEAN="%{$fg_bold[green]%}✓%{$reset_color%}"
