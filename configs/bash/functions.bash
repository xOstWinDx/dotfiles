# shellcheck shell=bash
# Small, dependency-free shell functions.

mkcd() {
  if (($# < 1)); then
    printf 'usage: mkcd <directory>\n' >&2
    return 1
  fi
  mkdir -p -- "$1" || return 1
  cd -- "$1" || return 1
}

take() {
  mkcd "$@"
}

bak() {
  if (($# < 1)); then
    printf 'usage: bak <path>\n' >&2
    return 1
  fi
  local ts
  ts=$(date '+%Y%m%d-%H%M%S')
  cp -a -- "$1" "${1%/}.${ts}.bak"
}

extract() {
  if (($# != 1)) || [[ ! -f $1 ]]; then
    printf 'usage: extract <archive>\n' >&2
    return 1
  fi
  case $1 in
    *.tar.bz2|*.tbz2) tar xjf "$1" ;;
    *.tar.gz|*.tgz) tar xzf "$1" ;;
    *.tar.xz|*.txz) tar xJf "$1" ;;
    *.tar.zst|*.tzst) tar --zstd -xf "$1" ;;
    *.tar) tar xf "$1" ;;
    *.zip) unzip "$1" ;;
    *.gz) gzip -dk "$1" ;;
    *.bz2) bzip2 -dk "$1" ;;
    *.xz) xz -dk "$1" ;;
    *.7z) 7z x "$1" ;;
    *.zst) zstd -d --keep "$1" ;;
    *)
      printf 'extract: unsupported archive type: %s\n' "$1" >&2
      return 1
      ;;
  esac
}

serve() {
  local port=${1:-8000}
  if command -v python3 >/dev/null 2>&1; then
    python3 -m http.server "$port"
  else
    printf 'serve: python3 is required\n' >&2
    return 1
  fi
}

# Clone a repository and enter it.
gclone() {
  if (($# < 1)); then
    printf 'usage: gclone <repository> [git clone args...]\n' >&2
    return 1
  fi
  local url=$1 dir
  shift
  dir=${url##*/}
  dir=${dir%.git}
  git clone "$@" "$url" || return 1
  cd -- "$dir" || return 1
}
