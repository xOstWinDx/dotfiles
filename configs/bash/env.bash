# shellcheck shell=bash
# Environment defaults shared by interactive and non-interactive shells.

# Local binaries (upstream installers, shims and the dotfiles CLI).
for _df_dir in "$HOME/.local/bin" "$HOME/bin" "$HOME/.local/share/mise/shims" "$HOME/.atuin/bin"; do
  if [[ -d $_df_dir && ":$PATH:" != *":$_df_dir:"* ]]; then
    PATH="$_df_dir:$PATH"
  fi
done
unset _df_dir
export PATH

# XDG base directories.
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

# Default editor (respect an existing user choice).
if [[ -z ${EDITOR:-} ]]; then
  if command -v micro >/dev/null 2>&1; then
    EDITOR="micro"
  elif command -v vim >/dev/null 2>&1; then
    EDITOR="vim"
  else
    EDITOR="vi"
  fi
fi
export EDITOR
export VISUAL="${VISUAL:-$EDITOR}"

export PAGER="${PAGER:-less}"
export LESS="${LESS:--FRX}"
export BAT_PAGER="${BAT_PAGER:-less -FRX}"
export BAT_THEME="${BAT_THEME:-TwoDark}"
export STARSHIP_CONFIG="${STARSHIP_CONFIG:-$XDG_CONFIG_HOME/starship.toml}"
export INPUTRC="${INPUTRC:-$XDG_CONFIG_HOME/dotfiles/inputrc}"
export MISE_QUIET="${MISE_QUIET:-1}"

# Shell history.
export HISTCONTROL="${HISTCONTROL:-ignoreboth:erasedups}"
export HISTSIZE="${HISTSIZE:-100000}"
export HISTFILESIZE="${HISTFILESIZE:-200000}"

shopt -s histappend checkwinsize globstar 2>/dev/null || true
