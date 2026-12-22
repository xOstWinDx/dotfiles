# dotfiles

**Modern Linux workstation bootstrap.** One command opens a TUI, installs a curated toolchain, and turns a fresh Ubuntu or Arch machine into a fast, consistent, beautiful Bash environment.

No Python runtime. No fish migration. No manual symlink dance. Just Bash 5, a clean package plan, and a backing-out strategy for every file it touches.

```bash
curl -fsSL https://raw.githubusercontent.com/xOstWinDx/dotfiles/main/install.sh | bash
```

If `~/dotfiles` already exists, the bootstrap fast-forwards it before applying, so re-running the same command upgrades an older checkout. Local modifications are never discarded; update skips when the checkout is dirty.

Or clone and run (works even if the executable bit was lost in a Windows checkout):

```bash
git clone https://github.com/xOstWinDx/dotfiles.git ~/dotfiles
cd ~/dotfiles
bash install.sh
```

---

## What it does

- **Curated toolchain** across sysv-style apt and rolling-release pacman systems.
- **A real terminal UI** built with [gum](https://github.com/charmbracelet/gum): profile picker, confirmations, spinners, and a summary card.
- **Modern Bash** with Starship, fzf, zoxide, direnv, mise, Atuin, completion, and useful aliases/functions.
- **Cohesive Tokyo Night theme** for Kitty, Starship, tmux, btop, Micro, fzf, bat, and the Bash fallback prompt.
- **Nerd Font setup** for desktop installs.
- **Safe deployment**: symlinks for read-only configs, copies for self-modifying ones, timestamped backups, managed shell blocks that preserve your distro's `.bashrc`.
- **Idempotent and resumable**: re-run after failures; completed steps are kept and conflicts are backed up again if needed.
- **No hidden state**: everything lives in the repository; user state lives under `~/.local/state/dotfiles`.

## Supported systems

| System | Package management | Notes |
|---|---|---|
| Ubuntu 24.04 LTS | apt | Modern tools absent from apt are installed from official release binaries |
| Ubuntu 26.04 LTS | apt | Same |
| Ubuntu-based desktops (Linux Mint, Pop!_OS) | apt | Same package set as their Ubuntu base |
| Debian 12+ | apt | Best effort; packages available in Debian are installed, missing ones are reported |
| Arch Linux | pacman | Full `pacman -Syu` when packages are missing |
| CachyOS / EndeavourOS / Manjaro | pacman | Detected through `os-release` |

Requires **Bash 5+**, `git`, and `curl` or `wget`; the bootstrap script can install those prerequisites on a bare apt/pacman system. Supported architectures: `x86_64` and `aarch64`.

## Profiles

| Profile | For | Included |
|---|---|---|
| `minimal` | Containers, tiny VMs, a shell you can carry anywhere | core CLI tools + Bash config + Starship |
| `server` | Headless and SSH machines | minimal + tmux, Micro, btop, fastfetch, tealdeer, duf, delta, gh, lazygit, lazydocker, mise, uv, Atuin |
| `desktop` | Workstations | server + Kitty + JetBrainsMono Nerd Font + fontconfig |

Interactive installs let you choose a profile. The default is automatic: SSH or no GUI session → `server`; desktop session → `desktop`. The chosen profile is saved so `dotfiles update` can re-apply it.

## Usage

```bash
# interactive TUI (default)
dotfiles

# explicit profile
dotfiles install --profile desktop

# preview without changing anything
dotfiles install --dry-run --yes --profile server

# non-interactive install
dotfiles install --yes --profile server

# only configs / only packages
dotfiles deploy
dotfiles install --skip-configs
dotfiles install --skip-packages

# pull the repo and re-apply the saved profile
dotfiles update

# inspect what is configured and what is missing
dotfiles doctor

# restore files from a backup
dotfiles restore
dotfiles restore ~/.local/state/dotfiles/backups/20261222-081918 --yes
```

### Options

| Option | Meaning |
|---|---|
| `-p, --profile <minimal|server|desktop>` | Select profile |
| `-y, --yes` | Accept defaults; no prompts |
| `--dry-run` | Show the plan; do not change system or config files |
| `--skip-packages` | Skip packages and fonts |
| `--skip-configs` | Skip config deployment and shell changes |
| `--no-chsh` | Leave the login shell untouched |
| `-v, --verbose` | Stream command output instead of hiding it behind spinners |
| `--plain` | Force the ANSI/plain UI instead of gum |

## What gets installed

### Shell and navigation

`bash`, `bash-completion`, `starship`, `fzf`, `zoxide`, `direnv`, `mise`, `uv`, `atuin`, `ripgrep`, `fd`, `bat`, `eza`

### TUI and monitoring

`btop`, `fastfetch`, `tealdeer` (`tldr`), `duf`, `tmux`, `micro`, `lazygit`, `lazydocker`, `gh`, `git-delta`, `gum`

### Desktop

`kitty`, `fontconfig`, **JetBrainsMono Nerd Font**

Tools that are not shipped by Ubuntu's archive (`starship`, `gum`, `fastfetch`, `lazygit`, `lazydocker`, `mise`, `uv`, `atuin`) are fetched from their official release binaries/installers into `~/.local/bin`. Arch provides them through official repositories.

## Bash environment

`~/.bashrc` stays distro-owned. The installer appends one managed block:

```bash
# >>> dotfiles >>>
if [ -n "${BASH_VERSION:-}" ] && [ -r "${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/bash/bashrc" ]; then
  . "${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/bash/bashrc"
fi
# <<< dotfiles <<<
```

The same idea is applied to the active login file (`.bash_profile`, `.bash_login`, or `.profile`) only when needed.

Inside the managed Bash config:

- `env.bash` — PATH, XDG dirs, editor/pager defaults, history settings
- `theme.bash` — Tokyo Night ANSI palette for the fallback prompt
- `aliases.bash` — guarded aliases for eza, bat, git, lazygit, lazydocker, navigation, package upgrades
- `functions.bash` — `mkcd`, `take`, `bak`, `extract`, `serve`, `gclone`
- `integrations.bash` — bash-completion, fzf, zoxide, direnv, mise, Atuin (with vendored bash-preexec), and Starship
- `prompt.bash` — Starship when available, otherwise a fast Tokyo Night PS1

The login shell is switched to Bash automatically when possible (`--no-chsh` opts out; the current session keeps its old shell until you reopen it).

## Config deployment

`XDG_CONFIG_HOME` is respected when set; the table below shows the default
`~/.config` layout.

| Repository path | Target | Strategy |
|---|---|---|
| `configs/` | `~/.config/dotfiles` | Symlink |
| `configs/starship.toml` | `~/.config/starship.toml` | Symlink |
| `configs/bat/config` | `~/.config/bat/config` | Symlink |
| `configs/micro/settings.json` | `~/.config/micro/settings.json` | Symlink |
| `configs/micro/colorschemes/tokyonight.micro` | `~/.config/micro/colorschemes/tokyonight.micro` | Symlink |
| `configs/tmux/tmux.conf` | `~/.tmux.conf` | Symlink |
| `configs/fastfetch/config.jsonc` | `~/.config/fastfetch/config.jsonc` | Symlink |
| `configs/btop/btop.conf` | `~/.config/btop/btop.conf` | Copy (btop writes to it) |
| `configs/btop/themes/tokyonight.theme` | `~/.config/btop/themes/tokyonight.theme` | Symlink |
| `configs/kitty/` | `~/.config/kitty` | Symlink (desktop only) |
| `bin/dotfiles` | `~/.local/bin/dotfiles` | Executable launcher (`exec bash ...`) |

Application config targets (starship, bat, btop, micro, fastfetch, kitty)
follow `XDG_CONFIG_HOME` as well; tmux uses `~/.tmux.conf` for compatibility.

Existing files that conflict are moved or copied into:

```
~/.local/state/dotfiles/backups/<timestamp>/
├── files/          # original files and directories, preserving structure
├── manifest.tsv    # target → backup mapping
├── info
└── displaced/      # created by `dotfiles restore`
```

`dotfiles restore` restores the paths recorded in a backup's manifest and moves the current versions into `displaced/`. Newly created paths that did not exist before the backup are left in place; run `dotfiles deploy` to re-apply the dotfiles.

## Safety and failure handling

- **Dry-run never installs or deploys.** It only prints the plan (a log file is still written).
- **Package failures do not abort the whole install.** Config deployment, fonts, and shell setup still run; the final summary lists failures and exits non-zero.
- **Re-running is safe.** Correct symlinks are skipped, identical copies are skipped, and managed blocks are updated in place.
- **Backups are never silently overwritten.** Each run has its own timestamped backup directory; prefix collisions get a numeric suffix.
- **Privilege escalation is lazy and minimal.** `sudo` is requested only when packages actually need installing; config-only runs never ask for a password.
- **Arch package installation is done correctly.** When packages are missing, the installer runs `pacman -Syu --needed --noconfirm` instead of a partial `-Sy`.
- **Logs live in** `~/.local/state/dotfiles/logs/`; failed commands point to the log. Use `--verbose` for inline output.
- **No sudo for user tools.** Starship, gum, fastfetch, lazygit, lazydocker, mise, uv, and Atuin install into `~/.local/bin`.

## Repository layout

```
.
├── install.sh              # one-command bootstrap (also piped via curl)
├── bin/dotfiles            # CLI dispatcher
├── lib/
│   ├── common.sh           # logging, colors, privileges
│   ├── detect.sh           # distro, package manager, arch, GUI/SSH
│   ├── ui.sh               # gum TUI + ANSI fallback
│   ├── packages.sh         # package manifest, apt/pacman, upstream releases
│   ├── configs.sh          # symlinks, copies, backups, managed shell blocks
│   ├── fonts.sh            # Nerd Font installer
│   ├── shell.sh            # chsh / login shell handling
│   ├── install.sh          # install flow and summary
│   ├── state.sh            # backup, restore, managed-block helpers
│   └── cli.sh              # commands and argument parsing
├── configs/
│   ├── bash/               # Bash modules + vendored bash-preexec
│   ├── kitty/              # kitty.conf + Tokyo Night theme
│   ├── starship.toml
│   ├── bat/config
│   ├── btop/               # config + theme
│   ├── micro/              # settings + Tokyo Night colorscheme
│   ├── tmux/tmux.conf
│   ├── fastfetch/config.jsonc
│   └── inputrc
├── Makefile
└── LICENSE
```

## Customizing

- **Colors:** each app config carries its own Tokyo Night values:
  `configs/kitty/theme.conf`, `configs/starship.toml`, `configs/btop/themes/tokyonight.theme`,
  `configs/micro/colorschemes/tokyonight.micro`, `configs/tmux/tmux.conf`, `configs/bash/theme.bash`.
- **Packages:** edit `TOOL_APT`, `TOOL_PACMAN`, `TOOL_UPSTREAM` and the profile arrays in `lib/packages.sh`.
- **Config links:** edit `_CONFIG_ENTRIES` in `lib/configs.sh` (`source|target|symlink|copy`).
- **Shell behavior:** edit `configs/bash/`. Because `~/.config/dotfiles` is a symlink to `configs/`, changes are live for new shells immediately.
- **Quality gate:** `make check` runs `bash -n` on scripts and configs, ShellCheck when installed, and `jq` validation of JSON configs.

## License

MIT — see [LICENSE](LICENSE). `configs/bash/third_party/bash-preexec.sh` is MIT licensed by Ryan Caloras and contributors; see the bundled license file.
