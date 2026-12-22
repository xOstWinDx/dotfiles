#!/usr/bin/env bash
# Shared runtime, logging and privilege helpers.

if [[ -z ${BASH_VERSION:-} ]]; then
  echo "dotfiles requires Bash." >&2
  exit 1
fi

if (( BASH_VERSINFO[0] < 5 )); then
  echo "dotfiles requires Bash 5 or newer (found ${BASH_VERSION})." >&2
  exit 1
fi

if [[ -z ${HOME:-} ]]; then
  if command -v getent >/dev/null 2>&1; then
    HOME=$(getent passwd "$(id -u)" 2>/dev/null | cut -d: -f6 || true)
  fi
  if [[ -z ${HOME:-} && -n ${USERPROFILE:-} ]] && command -v cygpath >/dev/null 2>&1; then
    HOME=$(cygpath -u "$USERPROFILE")
  fi
  [[ -n ${HOME:-} ]] || HOME=$(pwd)
  export HOME
fi

VERSION="2.0.2"
FAILURES=()
record_failure() {
  FAILURES+=("$1")
  log_line "FAILURE: $1"
}

# Resolved by bin/dotfiles (and install.sh when run from a checkout).
REPO_ROOT="${REPO_ROOT:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
CONFIGS_DIR="$REPO_ROOT/configs"

# Tokyo Night hex values used for gum prompts.
HEX_ACCENT="#7aa2f7"
HEX_MUTED="#565f89"

# Logging/state locations. Overridable for tests and unusual setups.
DOTFILES_STATE_DIR="${DOTFILES_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles}"
DOTFILES_LOG_DIR="$DOTFILES_STATE_DIR/logs"
DOTFILES_BACKUP_ROOT="$DOTFILES_STATE_DIR/backups"
DOTFILES_PROFILE_FILE="$DOTFILES_STATE_DIR/profile"
DOTFILES_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DOTFILES_LOCAL_BIN="$HOME/.local/bin"
DOTFILES_CONFIG_LINK="$DOTFILES_CONFIG_HOME/dotfiles"
DOTFILES_RUN_ID="${DOTFILES_RUN_ID:-$(date '+%Y%m%d-%H%M%S')}"

export PATH="$DOTFILES_LOCAL_BIN:$HOME/bin:$PATH"
export DOTFILES_DRY_RUN="${DOTFILES_DRY_RUN:-0}"
export DOTFILES_STATE_DIR DOTFILES_LOG_DIR DOTFILES_BACKUP_ROOT
export DOTFILES_PROFILE_FILE DOTFILES_CONFIG_HOME DOTFILES_CONFIG_LINK
export DOTFILES_LOCAL_BIN DOTFILES_RUN_ID

# ── Colors ──────────────────────────────────────────────────────────────────
_use_color=0
if [[ -t 1 && -z ${NO_COLOR:-} && ${TERM:-dumb} != dumb ]]; then
  _use_color=1
fi
if [[ -n ${DOTFILES_FORCE_COLOR:-} ]]; then
  _use_color=1
fi

if (( _use_color )); then
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_FG=$'\033[38;2;192;202;245m'
  C_MUTED=$'\033[38;2;86;95;137m'
  C_BORDER=$'\033[38;2;59;66;97m'
  C_ACCENT=$'\033[38;2;122;162;247m'
  C_CYAN=$'\033[38;2;125;207;255m'
  C_GREEN=$'\033[38;2;158;206;106m'
  C_YELLOW=$'\033[38;2;224;175;104m'
  C_RED=$'\033[38;2;247;118;142m'
else
  C_RESET='' C_BOLD='' C_FG='' C_MUTED='' C_BORDER='' C_ACCENT='' C_CYAN=''
  C_GREEN='' C_YELLOW='' C_RED=''
fi

# ── Basic predicates ────────────────────────────────────────────────────────
have() { command -v -- "$1" >/dev/null 2>&1; }

is_tty() { [[ -t 0 && -t 1 ]]; }

# A piped bootstrap (curl ... | bash) gives install.sh stdin as the script
# itself. install.sh stops reading the pipe when it hands over to this file,
# so the file-based CLI can safely reconnect stdin to the controlling terminal.
reattach_stdin_tty() {
  [[ ! -t 0 && -p /dev/stdin ]] || return 0
  [[ -t 1 && -e /dev/tty ]] || return 0
  if (exec </dev/tty) 2>/dev/null; then
    exec </dev/tty
  fi
  return 0
}

is_root() { [[ ${EUID:-$(id -u)} -eq 0 ]]; }

timestamp() { date '+%Y-%m-%d %H:%M:%S'; }

die() {
  printf '%serror:%s %s\n' "$C_RED" "$C_RESET" "$*" >&2
  exit 1
}

# ── Logging ─────────────────────────────────────────────────────────────────
DOTFILES_LOG_FILE="${DOTFILES_LOG_FILE:-}"

init_log() {
  if [[ -z ${DOTFILES_LOG_FILE:-} ]]; then
    mkdir -p "$DOTFILES_LOG_DIR"
    DOTFILES_LOG_FILE="$DOTFILES_LOG_DIR/$(date '+%Y%m%d-%H%M%S')-$$.log"
    : >"$DOTFILES_LOG_FILE"
    export DOTFILES_LOG_FILE
  fi
}

init_runtime() {
  mkdir -p "$DOTFILES_STATE_DIR" "$DOTFILES_LOG_DIR"
  init_log
}

log_line() {
  [[ -n ${DOTFILES_LOG_FILE:-} ]] || return 0
  printf '%s %s\n' "$(timestamp)" "$*" >>"$DOTFILES_LOG_FILE"
}

log_cmd() {
  [[ -n ${DOTFILES_LOG_FILE:-} ]] || return 0
  printf '%s $ %s\n' "$(timestamp)" "$*" >>"$DOTFILES_LOG_FILE"
}

# ── Privileges ──────────────────────────────────────────────────────────────
# SUDO is an array: () for root, (sudo) otherwise. Populated lazily so that
# config-only runs never ask for a password.
SUDO=()

ensure_sudo() {
  if is_root; then
    SUDO=()
    return 0
  fi
  if ((${#SUDO[@]})); then
    return 0
  fi

  if ! have sudo; then
    ui_fail "sudo is required for package operations, but it is not installed."
    return 1
  fi

  # Non-interactive runs must not hang waiting for a password prompt.
  if ! is_tty; then
    if sudo -n true >/dev/null 2>&1; then
      SUDO=(sudo)
      return 0
    fi
    ui_fail "sudo requires a password, but no interactive terminal is attached."
    return 1
  fi

  printf '%sAdministrator access is required to install system packages.%s\n' "$C_MUTED" "$C_RESET" >&2
  if ! sudo -v; then
    ui_fail "sudo authentication failed."
    return 1
  fi
  SUDO=(sudo)
  return 0
}

# Refresh sudo's timestamp before a long retry loop.
refresh_sudo() {
  if ! is_root && ((${#SUDO[@]})); then
    sudo -v >/dev/null 2>&1 || true
  fi
}

# ── Misc ────────────────────────────────────────────────────────────────────
# Print a command in a copy-paste friendly form (for dry-run and logs).
format_cmd() {
  local out="" arg
  for arg in "$@"; do
    if [[ $arg =~ ^[A-Za-z0-9_./:=+@%,-]+$ ]]; then
      out+="${out:+ }$arg"
    else
      printf -v arg '%q' "$arg"
      out+="${out:+ }$arg"
    fi
  done
  printf '%s' "$out"
}

ensure_dir() {
  [[ -d $1 ]] || mkdir -p "$1"
}
