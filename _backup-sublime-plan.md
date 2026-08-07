# Implementation Plan - Sublime Text 4 Config Sharing & Backups

This plan outlines the design and step-by-step implementation for sharing Sublime Text 4 configurations across machines using symlinks, a `common` tier, `$machine` override support, and a dedicated `--backup-sublime` feature in `install.sh`.

## Goal Description
Provide seamless dotfile management for Sublime Text 4 configurations in `~/dotfiles/sublime/`, matching the pattern used for zsh and git in this repository:
- Track preferences, color schemes, themes, syntax highlight settings, and Package Control settings.
- Avoid binary `.sublime-package` clutter by leveraging Package Control automatic package synchronization.
- Support machine-specific overrides using `<filename>.example.<ext>` template conventions.
- Improve machine determination in `install.sh` so `~/.dotfiles.machine` is auto-detected across all script commands.
- Provide a dedicated `--backup-sublime` flag in `install.sh` to capture exact raw backups before exiting cleanly.

---

## User Review Required

> [!IMPORTANT]
> **Phase 1 Backup Checkpoint**: The absolute first step executed during implementation will be backing up your current Sublime Text 4 files to `sublime/raw-backups/[$machine]`. We will **stop and pause execution** to allow you to inspect, copy, or rename this backup directory before any files are linked or edited.

> [!NOTE]
> **Package Management Strategy**: Binary `.sublime-package` zip files will NOT be committed to git. Instead, Package Control synchronization is driven by `sublime/common/User/Package Control.sublime-settings`. When Sublime Text launches, Package Control will auto-install all listed packages.

> [!NOTE]
> **Template Extension Naming**: Per-machine template examples will follow the `<name>.example.<ext>` convention (e.g. `Preferences.example.sublime-settings`) so syntax highlighters recognize the file format natively.

---

## Proposed Directory Layout

```
sublime/
├── common/
│   └── User/
│       ├── Preferences.sublime-settings
│       ├── Package Control.sublime-settings
│       ├── h4x0r.sublime-color-scheme
│       ├── Adaptive.sublime-theme
│       ├── Crystal.sublime-settings
│       ├── Zsh.sublime-settings
│       ├── Git Config.sublime-settings
│       └── Plain text.sublime-settings
├── work/
│   └── User/
│       └── Preferences.example.sublime-settings
├── personal/
│   └── User/
│       └── Preferences.example.sublime-settings
└── raw-backups/
    ├── personal/        # Raw backup of actual ST4 files (committed/tracked)
    └── work/
```

---

## Proposed Changes

### 1. Generalize Machine Resolution in `install.sh`
Update `install.sh` machine detection function:
1. Check `-m` / `--machine` command line argument.
2. If omitted, check `~/.dotfiles.machine` for an existing saved machine name.
3. If `~/.dotfiles.machine` does not exist or is empty, prompt interactively and save to `~/.dotfiles.machine`.

### 2. Add `--backup-sublime` Option in `install.sh`
- Parse `--backup-sublime` flag.
- Resolve `$machine` using the updated machine resolution logic.
- Target folder: `sublime/raw-backups/[$machine]`.
- Copy actual contents of `~/Library/Application Support/Sublime Text/Packages/User/` (dereferencing symlinks if any exist).
- Print confirmation and **exit cleanly immediately** without performing symlink installation.

### 3. Add Sublime Config Linking to `install.sh`
- Detect OS path: macOS (`~/Library/Application Support/Sublime Text/Packages/User`).
- Create target `Packages/User` directory if missing.
- Link each file in `sublime/common/User/` to `Packages/User/`.
- If a machine override exists in `sublime/$machine/User/<file>`, link the machine override instead of common (or merge if applicable).

---

## Plan Phases & Verification Strategy

### Phase 1: Raw Backup & Verification Pause (FIRST ACTION)
- Perform raw copy of ST4 `Packages/User` to `sublime/raw-backups/[$machine]`.
- **STOP & PAUSE**: Request user to review and verify backup files and optionally duplicate/rename the backup directory.

### Phase 2: Create `./sublime` Repository Structure
- Populate `sublime/common/User/` with active ST4 configs.
- Create `sublime/work/User/Preferences.example.sublime-settings` and `sublime/personal/User/Preferences.example.sublime-settings`.

### Phase 3: Update `install.sh` & Documentation
- Implement updated machine auto-detection, `--backup-sublime` command, and Sublime symlinking logic in `install.sh`.
- Update `README.md` to document Sublime Text layout and usage.

### Phase 4: Runtime Verification
- Test `./install.sh --backup-sublime`.
- Test `./install.sh` symlinking.
- Launch/Inspect Sublime Text 4 to confirm theme, scheme, preferences, and packages load cleanly.
