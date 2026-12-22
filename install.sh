#!/usr/bin/env bash
# One-command bootstrap. Works from a checkout or via:
#   curl -fsSL https://raw.githubusercontent.com/xOstWinDx/dotfiles/main/install.sh | bash

set -Eeuo pipefail

REPO_URL=${DOTFILES_REPO_URL:-https://github.com/xOstWinDx/dotfiles.git}
REPO_DIR=${DOTFILES_DIR:-$HOME/dotfiles}
SCRIPT_DIR=""

if [[ -n ${BASH_SOURCE[0]:-} && -f ${BASH_SOURCE[0]} ]]; then
  SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
fi

# Running from a local checkout: just hand over to the CLI.
if [[ -n $SCRIPT_DIR && -f "$SCRIPT_DIR/bin/dotfiles" ]]; then
  if [[ ${1:-} == install ]]; then
    shift
  fi
  exec bash "$SCRIPT_DIR/bin/dotfiles" install "$@"
fi

as_root() {
  if [[ ${EUID:-$(id -u)} -eq 0 ]]; then
    "$@"
  elif command -v sudo >/dev/null 2>&1; then
    sudo "$@"
  else
    printf 'error: sudo is required to install prerequisites (git, curl, ca-certificates).\n' >&2
    exit 1
  fi
}

install_prerequisites() {
  printf '\n==> Installing prerequisites (git, curl, ca-certificates)\n' >&2
  if command -v apt-get >/dev/null 2>&1; then
    as_root env DEBIAN_FRONTEND=noninteractive apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y git curl ca-certificates
  elif command -v pacman >/dev/null 2>&1; then
    as_root pacman -Syu --needed --noconfirm git curl ca-certificates
  else
    printf 'error: unsupported system: neither apt-get nor pacman was found.\n' >&2
    exit 1
  fi
}

update_checkout() {
  if ! command -v git >/dev/null 2>&1; then
    return 0
  fi
  if ! git -C "$REPO_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    return 0
  fi
  if [[ -n $(git -C "$REPO_DIR" status --porcelain --untracked-files=no 2>/dev/null) ]]; then
    printf '\n==> Existing checkout in %s has local changes; skipping update.\n' "$REPO_DIR" >&2
    return 0
  fi
  printf '\n==> Updating existing checkout in %s\n' "$REPO_DIR" >&2
  if ! git -C "$REPO_DIR" pull --ff-only; then
    printf 'warning: could not update %s; continuing with the current checkout.\n' "$REPO_DIR" >&2
  fi
}

if [[ -f "$REPO_DIR/bin/dotfiles" ]]; then
  update_checkout
  if [[ ${1:-} == install ]]; then
    shift
  fi
  exec bash "$REPO_DIR/bin/dotfiles" install "$@"
fi

if [[ -e "$REPO_DIR" ]]; then
  printf 'error: %s exists but does not look like the dotfiles checkout.\n' "$REPO_DIR" >&2
  printf 'Set DOTFILES_DIR to a different path or remove it and retry.\n' >&2
  exit 1
fi

if ! command -v git >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1 || [[ ! -f /etc/ssl/certs/ca-certificates.crt ]]; then
  install_prerequisites
fi

printf '\n==> Cloning dotfiles into %s\n' "$REPO_DIR" >&2
git clone --depth 1 "$REPO_URL" "$REPO_DIR"

if [[ ${1:-} == install ]]; then
  shift
fi
exec bash "$REPO_DIR/bin/dotfiles" install "$@"
