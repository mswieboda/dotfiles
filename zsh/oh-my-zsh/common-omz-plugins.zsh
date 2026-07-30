# --- oh-my-zsh plugins ---
# plugins whose *plugin name* == the external command they need
plugins_cmd_dep=(git fasd fzf)

# plugins that don’t have a clear external command dependency (add unconditionally)
plugins_other=(zsh-autosuggestions colorize)

# others plugins_other to consider (likely not command dependent):
# command-not-found
# hitchhiker
# httpie
# magic-enter
# rand-quote

# --- work / personal additions: ---
# USAGE: reads files ./$DOTFILES_MACHINE.omz-plugins.yaml
# to add to plugins_cmd_dep and plugins_other automatically
# parse_plugin_yml expects the YAML (fake) file to be of format:
# cmd_dep:
#   - git
#   - fasd
#   - fzf
# other:
#   - zsh-autosuggestions
#   - colorize

# --- IGNORE THE BOTTOM HERE, used to parse the other files ---

# parse_plugin_yml expects the YAML (fake) file to be of format:
# cmd_dep:
#   - git
#   - fasd
#   - fzf
# other:
#   - zsh-autosuggestions
#   - colorize
parse_plugin_yml() {
  local file=$1
  local key val line
  local in_cmd_dep=0 in_other=0

  plugins_cmd_dep=()
  plugins_other=()

  while IFS= read -r line || [[ -n $line ]]; do
    # trim leading/trailing whitespace (simple form)
    line=${line##+([[:space:]])}
    line=${line%%+([[:space:]])}

    # skip empty lines and comments
    [[ -z $line || $line == \#* ]] && continue

    case "$line" in
      cmd_dep:*)
        in_cmd_dep=1 in_other=0
        continue
        ;;
      other:*)
        in_other=1 in_cmd_dep=0
        continue
        ;;
      -*)
        # list item: "- something"
        val=${line#-}
        val=${val##+([[:space:]])}
        [[ -z $val ]] && continue

        if (( in_cmd_dep )); then
          plugins_cmd_dep+=("$val")
        elif (( in_other )); then
          plugins_other+=("$val")
        fi
        continue
        ;;
      *)
        # ignore anything else (you can tighten this if you want)
        continue
        ;;
    esac
  done < "$file"
}


# --- load a specfic ./$DOTFILES_MACHINE.zsh (if it exists in this repo) ---
machine=${DOTFILES_MACHINE}
machine=${machine#"${machine%%[![:space:]]*}"}  # ltrim
machine=${machine%"${machine##*[![:space:]]}"}  # rtrim

if [[ -n $machine && $machine != "common" && -f $HOME/dotfiles/zsh/oh-my-zsh/"$machine.zsh" ]]; then
  parse_plugin_yml $HOME/dotfiles/zsh/oh-my-zsh/"$machine.omz-plugins.yaml"
fi

# start filtering!
filtered=()

# Filter cmd-dependent plugins
for p in "${plugins_cmd_dep[@]}"; do
  command -v "$p" >/dev/null 2>&1 && filtered+=("$p")
done

# Add the others without filtering
for p in "${plugins_other[@]}"; do
  filtered+=("$p")
done

plugins=("${filtered[@]}")
