#!/usr/bin/env bash
# Package manifest and installers (apt, pacman, upstream release binaries).

# ── Profiles ────────────────────────────────────────────────────────────────
BASE_TOOLS=(
  git curl wget jq unzip bash-completion
  fzf zoxide ripgrep fd bat eza direnv starship
)

SERVER_TOOLS=(
  "${BASE_TOOLS[@]}"
  gum tmux micro btop fastfetch tealdeer duf
  git-delta gh lazygit lazydocker mise uv atuin
)

DESKTOP_TOOLS=(
  "${SERVER_TOOLS[@]}"
  kitty fontconfig
)

BASE_PACKAGES_APT=(ca-certificates tar)
BASE_PACKAGES_PACMAN=(ca-certificates tar)

tools_for_profile() {
  case $1 in
    minimal) printf '%s\n' "${BASE_TOOLS[@]}" ;;
    server) printf '%s\n' "${SERVER_TOOLS[@]}" ;;
    desktop) printf '%s\n' "${DESKTOP_TOOLS[@]}" ;;
    *) return 1 ;;
  esac
}

# ── Tool metadata ───────────────────────────────────────────────────────────
# Associative arrays intentionally list every tool so that `set -u` stays safe.
declare -A TOOL_APT=(
  [git]=git [curl]=curl [wget]=wget [jq]=jq [unzip]=unzip
  [bash-completion]=bash-completion
  [fzf]=fzf [zoxide]=zoxide [ripgrep]=ripgrep [fd]=fd-find [bat]=bat [eza]=eza
  [direnv]=direnv [btop]=btop [tmux]=tmux [micro]=micro [tealdeer]=tealdeer
  [duf]=duf [git-delta]=git-delta [gh]=gh [kitty]=kitty [fontconfig]=fontconfig
  [starship]="" [gum]="" [fastfetch]="" [lazygit]="" [lazydocker]=""
  [mise]="" [uv]="" [atuin]=""
)

declare -A TOOL_PACMAN=(
  [git]=git [curl]=curl [wget]=wget [jq]=jq [unzip]=unzip
  [bash-completion]=bash-completion
  [fzf]=fzf [zoxide]=zoxide [ripgrep]=ripgrep [fd]=fd [bat]=bat [eza]=eza
  [direnv]=direnv [btop]=btop [tmux]=tmux [micro]=micro [tealdeer]=tealdeer
  [duf]=duf [git-delta]=git-delta [gh]=github-cli [kitty]=kitty
  [fontconfig]=fontconfig
  [starship]=starship [gum]=gum [fastfetch]=fastfetch [lazygit]=lazygit
  [lazydocker]=lazydocker [mise]=mise [uv]=uv [atuin]=atuin
)

declare -A TOOL_CHECK=(
  [git]="git" [curl]="curl" [wget]="wget" [jq]="jq" [unzip]="unzip"
  [bash-completion]="" [fzf]="fzf" [zoxide]="zoxide" [ripgrep]="rg"
  [fd]="fd fdfind" [bat]="bat batcat" [eza]="eza" [direnv]="direnv"
  [btop]="btop" [tmux]="tmux" [micro]="micro" [tealdeer]="tldr" [duf]="duf"
  [git-delta]="delta" [gh]="gh" [kitty]="kitty" [fontconfig]=""
  [starship]="starship" [gum]="gum" [fastfetch]="fastfetch"
  [lazygit]="lazygit" [lazydocker]="lazydocker" [mise]="mise" [uv]="uv"
  [atuin]="atuin"
)

declare -A TOOL_UPSTREAM=(
  [starship]=starship [gum]=gum [fastfetch]=fastfetch [lazygit]=lazygit
  [lazydocker]=lazydocker [mise]=mise [uv]=uv [atuin]=atuin
  [git]="" [curl]="" [wget]="" [jq]="" [unzip]="" [bash-completion]=""
  [fzf]="" [zoxide]="" [ripgrep]="" [fd]="" [bat]="" [eza]="" [direnv]=""
  [btop]="" [tmux]="" [micro]="" [tealdeer]="" [duf]="" [git-delta]=""
  [gh]="" [kitty]="" [fontconfig]=""
)

tool_installed() {
  local tool=$1 binary
  case $tool in
    bash-completion)
      [[ -r /usr/share/bash-completion/bash_completion ]]
      return
      ;;
    fontconfig)
      have fc-cache
      return
      ;;
  esac

  for binary in ${TOOL_CHECK[$tool]:-}; do
    if have "$binary"; then
      return 0
    fi
  done
  return 1
}

ensure_shims() {
  [[ ${DOTFILES_DRY_RUN:-0} == 1 ]] && return 0
  ensure_dir "$DOTFILES_LOCAL_BIN"

  # Debian/Ubuntu rename these binaries to avoid name collisions.
  if ! have fd && have fdfind; then
    ln -sfn "$(command -v fdfind)" "$DOTFILES_LOCAL_BIN/fd"
  fi
  if ! have bat && have batcat; then
    ln -sfn "$(command -v batcat)" "$DOTFILES_LOCAL_BIN/bat"
  fi
  hash -r 2>/dev/null || true
}

base_packages_missing() {
  case $PKG_MANAGER in
    apt)
      if have dpkg-query; then
        dpkg-query -W -f='${Status}' ca-certificates 2>/dev/null | grep -q 'install ok installed' || return 0
      else
        [[ -f /etc/ssl/certs/ca-certificates.crt ]] || return 0
      fi
      have tar || return 0
      return 1
      ;;
    pacman)
      if have pacman; then
        pacman -Q ca-certificates >/dev/null 2>&1 || return 0
      fi
      have tar || return 0
      return 1
      ;;
  esac
  return 0
}

apt_cache_has() {
  have apt-cache && apt-cache show "$1" >/dev/null 2>&1
}

# ── Upstream installers ─────────────────────────────────────────────────────
download_to() {
  local url=$1 dest=$2
  if have curl; then
    curl -fsSL --retry 3 --connect-timeout 20 -o "$dest" "$url"
  elif have wget; then
    wget -q -O "$dest" "$url"
  else
    echo "Neither curl nor wget is available for downloads." >&2
    return 1
  fi
}

github_asset_url() {
  local repo=$1 pattern=$2 json headers=()
  headers=(-H "Accept: application/vnd.github+json" -H "User-Agent: dotfiles-installer")
  if [[ -n ${GITHUB_TOKEN:-} ]]; then
    headers+=(-H "Authorization: Bearer $GITHUB_TOKEN")
  fi
  if have curl; then
    json=$(curl -fsSL --retry 2 --connect-timeout 20 "${headers[@]}" \
      "https://api.github.com/repos/$repo/releases/latest") || return 1
  elif have wget; then
    json=$(wget -qO- --header="Accept: application/vnd.github+json" \
      --header="User-Agent: dotfiles-installer" \
      "https://api.github.com/repos/$repo/releases/latest") || return 1
  else
    echo "Neither curl nor wget is available for downloads." >&2
    return 1
  fi

  local url
  url=$(printf '%s\n' "$json" \
    | grep -oE '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]+"' \
    | sed -E 's/.*"(https:\/\/[^"]+)"/\1/' \
    | grep -E "$pattern" | head -n1 || true)
  [[ -n $url ]] || return 1
  printf '%s' "$url"
}

gh_arch() {
  case $ARCH in
    amd64) printf 'x86_64' ;;
    arm64) printf 'aarch64' ;;
    *) return 1 ;;
  esac
}

_install_tar_binaries() {
  local url=$1
  shift
  local -a binaries=("$@")

  (
    set -Eeuo pipefail
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    mkdir -p "$tmp/src"
    download_to "$url" "$tmp/archive.tar.gz"
    tar -xzf "$tmp/archive.tar.gz" -C "$tmp/src"

    local binary found
    for binary in "${binaries[@]}"; do
      found=$(find "$tmp/src" -type f -name "$binary" -print -quit)
      if [[ -z $found ]]; then
        echo "Archive did not contain a '$binary' executable." >&2
        exit 1
      fi
      install -m 0755 "$found" "$DOTFILES_LOCAL_BIN/$binary"
    done
  )
}

upstream_starship() {
  local tmp rc=0
  tmp=$(mktemp)
  if ! download_to "https://starship.rs/install.sh" "$tmp"; then
    rm -f "$tmp"
    return 1
  fi
  sh "$tmp" --yes --bin-dir "$DOTFILES_LOCAL_BIN" || rc=$?
  rm -f "$tmp"
  return "$rc"
}

upstream_mise() {
  local tmp rc=0
  tmp=$(mktemp)
  if ! download_to "https://mise.run" "$tmp"; then
    rm -f "$tmp"
    return 1
  fi
  env MISE_QUIET=1 MISE_INSTALL_PATH="$DOTFILES_LOCAL_BIN/mise" sh "$tmp" || rc=$?
  rm -f "$tmp"
  return "$rc"
}

upstream_gum() {
  local arch url
  case $ARCH in
    amd64) arch="x86_64" ;;
    arm64) arch="arm64" ;;
    *) echo "Unsupported architecture for gum: $RAW_ARCH" >&2; return 1 ;;
  esac
  url=$(github_asset_url "charmbracelet/gum" "/gum_[0-9.]+_Linux_${arch}[.]tar[.]gz$") || return 1
  _install_tar_binaries "$url" gum
}

upstream_fastfetch() {
  local arch url
  case $ARCH in
    amd64) arch="amd64" ;;
    arm64) arch="aarch64" ;;
    *) echo "Unsupported architecture for fastfetch: $RAW_ARCH" >&2; return 1 ;;
  esac
  url=$(github_asset_url "fastfetch-cli/fastfetch" "/fastfetch-linux-${arch}[.]tar[.]gz$") || return 1
  _install_tar_binaries "$url" fastfetch
}

upstream_lazygit() {
  local arch url
  case $ARCH in
    amd64) arch="x86_64" ;;
    arm64) arch="arm64" ;;
    *) echo "Unsupported architecture for lazygit: $RAW_ARCH" >&2; return 1 ;;
  esac
  url=$(github_asset_url "jesseduffield/lazygit" "/lazygit_[0-9.]+_linux_${arch}[.]tar[.]gz$") || return 1
  _install_tar_binaries "$url" lazygit
}

upstream_lazydocker() {
  local arch url
  case $ARCH in
    amd64) arch="x86_64" ;;
    arm64) arch="arm64" ;;
    *) echo "Unsupported architecture for lazydocker: $RAW_ARCH" >&2; return 1 ;;
  esac
  url=$(github_asset_url "jesseduffield/lazydocker" "/lazydocker_[0-9.]+_Linux_${arch}[.]tar[.]gz$") || return 1
  _install_tar_binaries "$url" lazydocker
}

upstream_uv() {
  local arch url
  arch=$(gh_arch) || return 1
  url=$(github_asset_url "astral-sh/uv" "/uv-${arch}-unknown-linux-gnu[.]tar[.]gz$") || return 1
  _install_tar_binaries "$url" uv uvx
}

upstream_atuin() {
  local arch url
  arch=$(gh_arch) || return 1
  url=$(github_asset_url "atuinsh/atuin" "/atuin-${arch}-unknown-linux-gnu[.]tar[.]gz$") || return 1
  _install_tar_binaries "$url" atuin
}

install_upstream_tool() {
  local tool=$1
  ensure_dir "$DOTFILES_LOCAL_BIN"
  log_line "Installing upstream tool: $tool"
  case $tool in
    starship) upstream_starship ;;
    gum) upstream_gum ;;
    fastfetch) upstream_fastfetch ;;
    lazygit) upstream_lazygit ;;
    lazydocker) upstream_lazydocker ;;
    mise) upstream_mise ;;
    uv) upstream_uv ;;
    atuin) upstream_atuin ;;
    *) echo "No upstream installer for '$tool'." >&2; return 1 ;;
  esac || return 1

  hash -r 2>/dev/null || true
  if tool_installed "$tool"; then
    echo "$tool installed at $(command -v "$(printf '%s' "${TOOL_CHECK[$tool]%% *}")" 2>/dev/null || true)"
    return 0
  fi
  echo "$tool was installed but cannot be found on PATH." >&2
  return 1
}

# Install one tool by name (public helper for `dotfiles _install-tool`).
install_upstream_by_name() {
  local tool=$1
  if [[ -z ${TOOL_UPSTREAM[$tool]:-} ]]; then
    echo "Tool '$tool' has no upstream installer." >&2
    return 1
  fi
  install_upstream_tool "$tool"
}

# ── Planning ────────────────────────────────────────────────────────────────
print_package_plan() {
  local profile=$1 tool pkg
  local -a tools=()
  mapfile -t tools < <(tools_for_profile "$profile")

  ui_header "Package plan (${profile})"
  if [[ $PKG_MANAGER == apt ]]; then
    ui_info "apt packages: ca-certificates, tar"
  elif [[ $PKG_MANAGER == pacman ]]; then
    ui_info "pacman packages: ca-certificates, tar"
  fi

  for tool in "${tools[@]}"; do
    if tool_installed "$tool"; then
      continue
    fi
    if [[ $PKG_MANAGER == apt ]]; then
      pkg=${TOOL_APT[$tool]:-}
    else
      pkg=${TOOL_PACMAN[$tool]:-}
    fi
    if [[ -n $pkg ]]; then
      ui_info "$tool → ${PKG_MANAGER} package '${pkg}'"
    elif [[ -n ${TOOL_UPSTREAM[$tool]:-} ]]; then
      ui_info "$tool → upstream release binary"
    else
      ui_warn "$tool → no known installation source"
    fi
  done
}

# ── apt / pacman installation ───────────────────────────────────────────────
_apt_install_packages() {
  local -a packages=("$@")
  local failed=0

  if run_spin "Installing ${#packages[@]} system packages" \
    "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y "${packages[@]}"; then
    return 0
  fi

  ui_warn "Batch install failed; retrying packages individually."
  local pkg
  for pkg in "${packages[@]}"; do
    refresh_sudo
    if ! run_spin "Installing $pkg" \
      "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y "$pkg"; then
      failed=1
    fi
  done
  return "$failed"
}

_pacman_install_packages() {
  local -a packages=("$@")
  [[ ${#packages[@]} -gt 0 ]] || return 0
  run_spin "Upgrading Arch and installing ${#packages[@]} packages" \
    "${SUDO[@]}" pacman -Syu --needed --noconfirm "${packages[@]}"
}

# Install all missing tools for a profile. Returns non-zero if any failed.
install_packages_for_profile() {
  local profile=$1
  local -a tools=() missing=() upstream_tools=()
  local tool pkg base_missing=0 failed=0

  require_supported_system
  mapfile -t tools < <(tools_for_profile "$profile")

  if [[ ${DOTFILES_DRY_RUN:-0} == 1 ]]; then
    print_package_plan "$profile"
    return 0
  fi

  for tool in "${tools[@]}"; do
    if ! tool_installed "$tool"; then
      missing+=("$tool")
    fi
  done
  if base_packages_missing; then
    base_missing=1
  fi

  if [[ ${#missing[@]} -eq 0 && $base_missing -eq 0 ]]; then
    ensure_shims
    ui_ok "All ${profile} packages are already installed"
    return 0
  fi

  if ! ensure_sudo; then
    ui_fail "Package installation skipped: administrator privileges unavailable."
    record_failure "sudo: authentication failed"
    return 1
  fi

  if [[ $PKG_MANAGER == apt ]]; then
    if ! run_spin "Refreshing apt package index" \
      "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get update -qq; then
      ui_warn "apt-get update failed; trying with the existing package index."
    fi

    local -a apt_queue=()
    declare -A seen_pkg=()
    if (( base_missing )); then
      for pkg in "${BASE_PACKAGES_APT[@]}"; do
        if [[ -z ${seen_pkg[$pkg]:-} ]]; then
          apt_queue+=("$pkg")
          seen_pkg[$pkg]=1
        fi
      done
    fi

    for tool in "${missing[@]}"; do
      pkg=${TOOL_APT[$tool]:-}
      if [[ -n $pkg ]] && apt_cache_has "$pkg"; then
        if [[ -z ${seen_pkg[$pkg]:-} ]]; then
          apt_queue+=("$pkg")
          seen_pkg[$pkg]=1
        fi
      elif [[ -n ${TOOL_UPSTREAM[$tool]:-} ]]; then
        upstream_tools+=("$tool")
      else
        ui_fail "No install source for $tool"
        record_failure "package: $tool has no installation source"
        failed=1
      fi
    done

    if [[ ${#apt_queue[@]} -gt 0 ]]; then
      if ! _apt_install_packages "${apt_queue[@]}"; then
        ui_warn "Some apt packages failed; verifying each tool."
      fi
    fi

  elif [[ $PKG_MANAGER == pacman ]]; then
    local -a pac_queue=()
    declare -A seen_pkg=()
    if (( base_missing )); then
      for pkg in "${BASE_PACKAGES_PACMAN[@]}"; do
        if [[ -z ${seen_pkg[$pkg]:-} ]]; then
          pac_queue+=("$pkg")
          seen_pkg[$pkg]=1
        fi
      done
    fi

    for tool in "${missing[@]}"; do
      pkg=${TOOL_PACMAN[$tool]:-}
      if [[ -n $pkg ]]; then
        if [[ -z ${seen_pkg[$pkg]:-} ]]; then
          pac_queue+=("$pkg")
          seen_pkg[$pkg]=1
        fi
      elif [[ -n ${TOOL_UPSTREAM[$tool]:-} ]]; then
        upstream_tools+=("$tool")
      else
        ui_fail "No install source for $tool"
        record_failure "package: $tool has no installation source"
        failed=1
      fi
    done

    if [[ ${#pac_queue[@]} -gt 0 ]]; then
      if ! _pacman_install_packages "${pac_queue[@]}"; then
        ui_warn "pacman reported an error; checking which tools are available and falling back to upstream binaries where possible."
      fi
    fi
  fi

  hash -r 2>/dev/null || true
  ensure_shims

  # Install upstream tools that are not provided by the distro.
  declare -A attempted_upstream=()
  for tool in "${upstream_tools[@]}"; do
    attempted_upstream[$tool]=1
    if tool_installed "$tool"; then
      continue
    fi
    if ! run_spin "Installing $tool" bash "$DOTFILES_SELF" _install-tool "$tool"; then
      record_failure "package: $tool (upstream install failed)"
      failed=1
    fi
  done

  # A failed package-manager run may leave tools missing; try upstream fallbacks
  # once for tools with a release binary.
  hash -r 2>/dev/null || true
  for tool in "${missing[@]}"; do
    if tool_installed "$tool"; then
      continue
    fi
    if [[ -n ${attempted_upstream[$tool]:-} ]]; then
      # Already attempted above and already recorded as a failure.
      continue
    elif [[ -n ${TOOL_UPSTREAM[$tool]:-} ]]; then
      if ! run_spin "Installing $tool (fallback)" bash "$DOTFILES_SELF" _install-tool "$tool"; then
        record_failure "package: $tool (upstream fallback failed)"
        failed=1
      fi
    else
      ui_fail "$tool is still missing"
      record_failure "package: $tool is not installed"
      failed=1
    fi
  done

  ensure_shims
  hash -r 2>/dev/null || true

  if base_packages_missing; then
    ui_fail "Base packages are incomplete (ca-certificates/tar)"
    record_failure "package: base packages are incomplete"
    failed=1
  fi

  return "$failed"
}

# Bootstrap prerequisites for the TUI/installer (curl, ca-certificates).
ensure_bootstrap_prereqs() {
  local -a packages=()
  local failed=0

  require_supported_system
  if [[ ${DOTFILES_DRY_RUN:-0} == 1 ]]; then
    return 0
  fi

  if ! have curl && ! have wget; then
    if [[ $PKG_MANAGER == apt ]]; then
      packages+=(curl ca-certificates)
    else
      packages+=(curl ca-certificates)
    fi
  fi
  if [[ ! -f /etc/ssl/certs/ca-certificates.crt ]]; then
    packages+=(ca-certificates)
  fi

  [[ ${#packages[@]} -gt 0 ]] || return 0
  if ! ensure_sudo; then
    ui_fail "Could not obtain administrator privileges for bootstrap packages."
    return 1
  fi
  if [[ $PKG_MANAGER == apt ]]; then
    run_spin "Installing bootstrap prerequisites" \
      "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get update -qq || true
    if ! _apt_install_packages "${packages[@]}"; then
      failed=1
    fi
  else
    if ! _pacman_install_packages "${packages[@]}"; then
      failed=1
    fi
  fi
  hash -r 2>/dev/null || true
  return "$failed"
}
