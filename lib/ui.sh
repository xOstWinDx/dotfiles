#!/usr/bin/env bash
# Terminal UI: gum when available and interactive, ANSI/plain fallback otherwise.
# All functions are safe to call from non-interactive scripts.

UI_GUM=0
UI_PLAIN=${DOTFILES_PLAIN:-0}
UI_INTERACTIVE=0

ui_init() {
  UI_PLAIN=${DOTFILES_PLAIN:-0}
  if [[ $UI_PLAIN == 1 || ${NO_COLOR:-} != "" || -z ${TERM:-} || ${TERM:-dumb} == dumb ]]; then
    UI_GUM=0
  elif is_tty && have gum; then
    UI_GUM=1
  else
    UI_GUM=0
  fi
  if is_tty; then
    UI_INTERACTIVE=1
  else
    UI_INTERACTIVE=0
  fi
}

ui_info() {
  printf '%s  %s%s\n' "$C_ACCENT" "$C_FG" "$1" >&2
}

ui_header() {
  printf '\n%s%s%s\n' "$C_BOLD$C_ACCENT" "$1" "$C_RESET" >&2
}

ui_ok() {
  printf '%s  ✓%s %s%s%s\n' "$C_GREEN" "$C_RESET" "$C_FG" "$1" "$C_RESET" >&2
}

ui_warn() {
  printf '%s  !%s %s%s%s\n' "$C_YELLOW" "$C_RESET" "$C_YELLOW" "$1" "$C_RESET" >&2
}

ui_fail() {
  printf '%s  ✗%s %s%s%s\n' "$C_RED" "$C_RESET" "$C_RED" "$1" "$C_RESET" >&2
}

ui_hint() {
  printf '%s    %s%s\n' "$C_MUTED" "$1" "$C_RESET" >&2
}

ui_step() {
  printf '\n%s◆ %s%s\n' "$C_ACCENT" "$C_BOLD$1" "$C_RESET" >&2
}

ui_banner() {
  local title subtitle meta
  title="dotfiles ${VERSION}"
  subtitle="Modern Linux workstation bootstrap"
  meta="$(os_label) · ${PKG_MANAGER:-unknown} · ${RAW_ARCH:-unknown} · profile auto: $(auto_profile)"

  printf '\n%s╭─ %s◆ %s%s%s\n' "$C_BORDER" "$C_ACCENT" "$C_BOLD" "$title" "$C_RESET" >&2
  printf '%s│%s  %s%s%s\n' "$C_BORDER" "$C_RESET" "$C_FG" "$subtitle" "$C_RESET" >&2
  printf '%s│%s  %s%s%s\n' "$C_BORDER" "$C_RESET" "$C_MUTED" "$meta" "$C_RESET" >&2
  printf '%s╰──────────────────────────────────────────────────────────────────%s\n\n' "$C_BORDER" "$C_RESET" >&2
}

# Prompt for a profile. Echoes minimal|server|desktop on stdout.
ui_choose_profile() {
  local auto=$1 choice
  local -a options=(
    "desktop   Workstation — terminal, fonts, TUI and dev tools"
    "server    Headless / SSH — shell, CLI and TUI tools"
    "minimal   Lean — shell, prompt and core CLI"
  )

  if (( UI_GUM )); then
    choice=$(gum choose --header "Choose a profile (auto-detected: ${auto})" \
      --height 6 --cursor "› " \
      --cursor.foreground "$HEX_ACCENT" \
      --header.foreground "$HEX_MUTED" \
      --selected.foreground "$HEX_ACCENT" \
      "${options[@]}") || return 1
  else
    local reply i
    printf '\nChoose a profile (auto-detected: %s):\n' "$auto" >&2
    for i in "${!options[@]}"; do
      printf '  %d) %s\n' "$((i + 1))" "${options[$i]}" >&2
    done
    while true; do
      printf 'Selection [1-3]: ' >&2
      if ! IFS= read -r reply; then return 1; fi
      case $reply in
        1|desktop) printf 'desktop'; return 0 ;;
        2|server) printf 'server'; return 0 ;;
        3|minimal) printf 'minimal'; return 0 ;;
        *) printf 'Enter 1, 2 or 3.\n' >&2 ;;
      esac
    done
  fi

  choice=${choice%% *}
  case $choice in
    desktop|server|minimal) printf '%s' "$choice"; return 0 ;;
    *) return 1 ;;
  esac
}

# ui_confirm "Question?" [default: yes|no]
ui_confirm() {
  local prompt=$1 default=${2:-yes} reply

  if (( UI_GUM )); then
    local -a args=(--prompt.foreground "$HEX_ACCENT" --affirmative "Yes" --negative "No")
    if [[ $default == no ]]; then
      args+=(--default=false)
    else
      args+=(--default=true)
    fi
    if gum confirm "${args[@]}" "$prompt" >/dev/null; then
      return 0
    fi
    return 1
  fi

  while true; do
    if [[ $default == yes ]]; then
      printf '%s [Y/n] ' "$prompt" >&2
    else
      printf '%s [y/N] ' "$prompt" >&2
    fi
    if ! IFS= read -r reply; then return 1; fi
    reply=${reply,,}
    case $reply in
      '') [[ $default == yes ]]; return ;;
      y|yes) return 0 ;;
      n|no) return 1 ;;
      *) printf 'Please answer yes or no.\n' >&2 ;;
    esac
  done
}

# Run a command while logging its output, with a spinner when gum is active.
# Usage: run_spin "Title" command [args...]
run_spin() {
  local title=$1
  shift
  [[ $# -gt 0 ]] || { ui_fail "$title (empty command)"; return 1; }

  log_cmd "$(format_cmd "$@")"

  if [[ ${VERBOSE:-0} == 1 ]]; then
    ui_info "$title"
    if "$@" 2>&1 | tee -a "$DOTFILES_LOG_FILE"; then
      ui_ok "$title"
      return 0
    else
      local rc=${PIPESTATUS[0]}
      ui_fail "$title"
      return "$rc"
    fi
  fi

  if (( UI_GUM )); then
    # shellcheck disable=SC2016 # $@ and $0 must expand in the child shell.
    if gum spin --spinner dot --spinner.foreground "$HEX_ACCENT" --title "$title" -- \
      bash -c 'exec "$@" >>"$0" 2>&1' "$DOTFILES_LOG_FILE" "$@"; then
      ui_ok "$title"
      return 0
    else
      local rc=$?
      ui_fail "$title"
      if [[ ${VERBOSE:-0} == 1 ]]; then
        ui_hint "Last log lines:"
        tail -n 25 "$DOTFILES_LOG_FILE" >&2 || true
      else
        ui_hint "See $DOTFILES_LOG_FILE"
      fi
      return "$rc"
    fi
  fi

  if (( UI_INTERACTIVE )); then
    ui_info "$title"
    if "$@" 2>&1 | tee -a "$DOTFILES_LOG_FILE"; then
      return 0
    else
      local rc=${PIPESTATUS[0]}
      ui_fail "$title"
      [[ ${VERBOSE:-0} == 1 ]] || ui_hint "See $DOTFILES_LOG_FILE"
      return "$rc"
    fi
  fi

  if "$@" >>"$DOTFILES_LOG_FILE" 2>&1; then
    ui_ok "$title"
    return 0
  else
    local rc=$?
    ui_fail "$title"
    tail -n 25 "$DOTFILES_LOG_FILE" >&2 || true
    return "$rc"
  fi
}

# A bordered summary/final note: ui_note "Title" "body" [ansi_color]
ui_note() {
  local title=$1 body=$2 color=${3:-$C_ACCENT}
  local line
  printf '\n%s╭─ %s%s%s%s\n' "$C_BORDER" "$C_BOLD" "$color" "$title" "$C_RESET" >&2
  while IFS= read -r line || [[ -n $line ]]; do
    printf '%s│%s %s%s%s\n' "$C_BORDER" "$C_RESET" "$C_FG" "$line" "$C_RESET" >&2
  done <<<"$body"
  printf '%s╰──────────────────────────────────────────────────────────────────%s\n' "$C_BORDER" "$C_RESET" >&2
}
