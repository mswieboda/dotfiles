# ~/dotfiles/zsh/personal.zsh — personal-machine-only env vars, aliases
# export GIT_TOKEN="$(security find-generic-password -s 'github-token' -w)"
# alias projects='cd ~/Projects'

# personal/extra local bins
export PATH="$HOME/.local/bin:$PATH"

# asdf
# . "$HOME/.asdf/asdf.sh"
export PATH="${ASDF_DATA_DIR:-$HOME/.asdf}/shims:$PATH"

# # fnm (Fast Node Manager, better then nvm)
# eval "$(fnm env --use-on-cd --shell zsh)"

# # SDL3_mixer manual installation
# export C_INCLUDE_PATH="$HOME/ext_libs/sdl3_mixer/include:$C_INCLUDE_PATH"
# export LIBRARY_PATH="$HOME/ext_libs/sdl3_mixer/lib:$LIBRARY_PATH"
# export PKG_CONFIG_PATH="$HOME/ext_libs/sdl3_mixer/lib/pkgconfig:$PKG_CONFIG_PATH"
# export DYLD_LIBRARY_PATH="$HOME/ext_libs/sdl3_mixer/lib:$DYLD_LIBRARY_PATH"

# # beads rust, suppresses low-level dependency logging
# export RUST_LOG=error

# --- AI TUIs ---
# CTRL+G opens the prompt in Sublime; --wait blocks so the TUI waits for the save/close
alias agy='EDITOR="subl --new-window --wait" agy'

# Pi (AI agent TUI)
# export PATH="$HOME/.local/share/fnm/node-versions/v22.19.0/installation/bin:$PATH"

# # for native Android / React Native Android (brew info --cask zulu11)
# # export JAVA_HOME=/Library/Java/JavaVirtualMachines/zulu-11.jdk/Contents/Home
# export ANDROID_HOME=$HOME/Library/Android/sdk
# export PATH=$PATH:$ANDROID_HOME/emulator
# export PATH=$PATH:$ANDROID_HOME/platform-tools
# export ANDROID_NDK_HOME=$ANDROID_HOME/ndk/30.0.14904198

# # llvm
# export PATH="/usr/local/opt/llvm/bin:$PATH"

# # rbenv
# eval "$(rbenv init - zsh)"

# # jenv - Java JDK env switcher
# export PATH="$HOME/.jenv/bin:$PATH"
# eval "$(jenv init -)"

# # VCPKG to compile android BDW_GC_VERSION for crystal android app development
# export VCPKG_ROOT=$HOME/ext_libs/vcpkg
# export PATH=$VCPKG_ROOT:$PATH
