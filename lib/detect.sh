#!/usr/bin/env bash
# System, distro and environment detection.

OS_ID=""
OS_ID_LIKE=""
OS_VERSION_ID=""
OS_PRETTY_NAME=""
DISTRO_FAMILY=""      # debian | arch | unknown
PKG_MANAGER=""        # apt | pacman | unknown
PKG_MANAGER_BIN=""
IS_SSH=0
HAS_GUI=0
ARCH=""               # amd64 | arm64 | unknown
RAW_ARCH=""

_detect_os_release() {
  local file="${DOTFILES_OS_RELEASE:-/etc/os-release}"
  [[ -r $file ]] || return 1

  local key value
  while IFS='=' read -r key value; do
    value=${value%$'\r'}
    key=${key//[[:space:]]/}
    case $key in
      ID|ID_LIKE|VERSION_ID|PRETTY_NAME)
        # Strip one layer of matching quotes.
        if [[ $value == \"*\" || $value == \'*\' ]]; then
          value=${value:1:${#value}-2}
        fi
        case $key in
          ID) OS_ID=$value ;;
          ID_LIKE) OS_ID_LIKE=$value ;;
          VERSION_ID) OS_VERSION_ID=$value ;;
          PRETTY_NAME) OS_PRETTY_NAME=$value ;;
        esac
        ;;
    esac
  done <"$file"
}

_detect_family() {
  local ids="${OS_ID,,} ${OS_ID_LIKE,,}"

  if [[ $ids == *arch* || $ids == *manjaro* || $ids == *cachyos* || $ids == *endeavouros* || $ids == *garuda* ]]; then
    DISTRO_FAMILY="arch"
  elif [[ $ids == *ubuntu* || $ids == *debian* || $ids == *mint* || $ids == *pop* ]]; then
    DISTRO_FAMILY="debian"
  elif [[ -n $PKG_MANAGER_BIN ]]; then
    case ${PKG_MANAGER_BIN##*/} in
      apt-get) DISTRO_FAMILY="debian" ;;
      pacman) DISTRO_FAMILY="arch" ;;
    esac
  fi

  case $DISTRO_FAMILY in
    debian)
      PKG_MANAGER="apt"
      PKG_MANAGER_BIN=$(command -v apt-get || true)
      ;;
    arch)
      PKG_MANAGER="pacman"
      PKG_MANAGER_BIN=$(command -v pacman || true)
      ;;
    *)
      PKG_MANAGER="unknown"
      PKG_MANAGER_BIN=$(command -v apt-get || command -v pacman || true)
      ;;
  esac
}

_detect_arch() {
  RAW_ARCH=$(uname -m 2>/dev/null || printf 'unknown')
  case $RAW_ARCH in
    x86_64|amd64) ARCH="amd64" ;;
    aarch64|arm64) ARCH="arm64" ;;
    *) ARCH="unknown" ;;
  esac
}

detect_system() {
  OS_ID="" OS_ID_LIKE="" OS_VERSION_ID="" OS_PRETTY_NAME=""
  DISTRO_FAMILY="" PKG_MANAGER="" PKG_MANAGER_BIN=""

  _detect_os_release || true
  _detect_arch

  # Prefer the package manager that is actually present on PATH.
  if have apt-get; then
    PKG_MANAGER_BIN=$(command -v apt-get)
  elif have pacman; then
    PKG_MANAGER_BIN=$(command -v pacman)
  else
    PKG_MANAGER_BIN=""
  fi
  _detect_family

  IS_SSH=0
  if [[ -n ${SSH_CONNECTION:-} || -n ${SSH_CLIENT:-} || -n ${SSH_TTY:-} ]]; then
    IS_SSH=1
  fi

  HAS_GUI=0
  if (( ! IS_SSH )); then
    if [[ -n ${WAYLAND_DISPLAY:-} || -n ${DISPLAY:-} || -n ${XDG_CURRENT_DESKTOP:-} ]]; then
      HAS_GUI=1
    elif [[ -n ${XDG_SESSION_TYPE:-} && ${XDG_SESSION_TYPE:-} != tty ]]; then
      HAS_GUI=1
    fi
  fi

}

os_label() {
  if [[ -n $OS_PRETTY_NAME ]]; then
    printf '%s' "$OS_PRETTY_NAME"
  elif [[ -n $OS_ID ]]; then
    printf '%s %s' "$OS_ID" "${OS_VERSION_ID:-}"
  else
    printf 'Linux'
  fi
}

auto_profile() {
  if (( IS_SSH )) || (( ! HAS_GUI )); then
    printf 'server'
  else
    printf 'desktop'
  fi
}

require_supported_system() {
  case $PKG_MANAGER in
    apt|pacman) ;;
    *)
      die "Unsupported system: no apt-get or pacman found. Supported: Ubuntu/Debian family, Arch Linux and Arch-based distributions."
      ;;
  esac
  if [[ -z $PKG_MANAGER_BIN ]]; then
    die "The ${PKG_MANAGER} package manager binary was not found on PATH."
  fi
  case $ARCH in
    amd64|arm64) ;;
    *)
      die "Unsupported CPU architecture: ${RAW_ARCH}. Supported: x86_64 and aarch64."
      ;;
  esac
}

is_known_profile() {
  case $1 in
    minimal|server|desktop) return 0 ;;
    *) return 1 ;;
  esac
}

current_profile() {
  local p=""
  if [[ -r $DOTFILES_PROFILE_FILE ]]; then
    IFS= read -r p <"$DOTFILES_PROFILE_FILE" || true
  fi
  if [[ -n $p ]] && is_known_profile "$p"; then
    printf '%s' "$p"
  else
    auto_profile
  fi
}

save_profile() {
  mkdir -p "$(dirname -- "$DOTFILES_PROFILE_FILE")"
  printf '%s\n' "$1" >"$DOTFILES_PROFILE_FILE"
}
