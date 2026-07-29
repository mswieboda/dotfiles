# dotfiles

Shared shell/git/theme config, split into common vs. machine-specific pieces, installed via symlinks.

## Layout

```
zsh/
├── loader.zsh       # sources common.zsh, then work.zsh or personal.zsh by hostname
├── common.zsh       # shared aliases, functions, PATH, theme config
├── work.zsh         # work-machine-only env vars/aliases
└── personal.zsh     # personal-machine-only env vars/aliases
zsh-theme/
└── h4x0r.zsh-theme  # custom oh-my-zsh prompt theme
git/
└── common.gitconfig # shared git aliases/settings
scripts/
└── example.sh       # placeholder for future custom utility scripts
install.sh           # symlinks the above into $HOME
```

Machine-local secrets (tokens, etc.) never go in this repo — put them in an untracked
`~/.zshrc.local`, which `loader.zsh` sources automatically if present.

## Install / test

```sh
git clone <this repo> ~/dotfiles
cd ~/dotfiles
./install.sh
source ~/.zshrc-sample   # try it out before touching your real ~/.zshrc
```

Everything installs with a `-sample` suffix (`~/.zshrc-sample`, `h4x0r-sample.zsh-theme`,
`~/.gitconfig-sample`) so you can validate it risk-free. Once you're happy, point your real
`~/.zshrc`, `ZSH_THEME`, and gitconfig `[include]` at these files.
