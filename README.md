# dotfiles

Shared shell/git/theme config, split into common vs. machine-specific pieces, installed via symlinks.

## Layout

```
zsh/
├── loader.zsh       # sources common.zsh, then ~/.zshrc.machine, then work.zsh/personal.zsh, then ~/.zshrc.local
├── common.zsh       # shared aliases, functions, PATH, theme config
├── work.zsh         # work-machine-only env vars/aliases
├── personal.zsh     # personal-machine-only env vars/aliases
└── oh-my-zsh/
    └── themes/
        └── h4x0r.zsh-theme  # custom oh-my-zsh prompt theme
git/
└── common.gitconfig # shared git aliases/settings
scripts/
└── example.sh       # placeholder for future custom utility scripts
install.sh           # symlinks the above into $HOME
```

Two untracked, machine-local files, neither ever committed:
- `~/.zshrc.machine` — sets `DOTFILES_MACHINE=work` or `DOTFILES_MACHINE=personal`. Sourced early
  (before the work/personal branch) so it can actually govern which file loads. Keeps machine
  identity out of the tracked repo entirely — no hostnames hardcoded in git. Falls back to
  `personal.zsh` if unset.
- `~/.zshrc.local` — secrets/tokens and any other per-machine overrides. Sourced *last*, after
  everything else, so it can override anything set by `common.zsh`/`work.zsh`/`personal.zsh`.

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
