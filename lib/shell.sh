#!/usr/bin/env bash
# Login shell management.

login_shell_path() {
  local path=""
  if have getent; then
    path=$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7 || true)
  fi
  if [[ -z $path ]]; then
    path=${SHELL:-}
  fi
  printf '%s' "$path"
}

login_shell_is_bash() {
  [[ ${1##*/} == bash ]]
}

# Ensure the user's login shell is bash.
# Globals: OPT_YES, OPT_NO_CHSH
ensure_login_shell() {
  local bash_path current
  bash_path=$(command -v bash || true)
  if [[ -z $bash_path ]]; then
    ui_fail "bash is not installed"
    record_failure "shell: bash not found"
    return 1
  fi

  current=$(login_shell_path)
  if login_shell_is_bash "$current"; then
    ui_ok "Login shell is already bash"
    return 0
  fi

  if [[ ${OPT_NO_CHSH:-0} == 1 ]]; then
    ui_info "Login shell left unchanged (--no-chsh). Current: ${current:-unknown}"
    return 0
  fi

  if [[ ${DOTFILES_DRY_RUN:-0} == 1 ]]; then
    ui_info "[dry-run] would set login shell to $bash_path (currently ${current:-unknown})"
    return 0
  fi

  if ! have chsh; then
    ui_warn "chsh is not installed; set the login shell manually: chsh -s $bash_path"
    return 0
  fi

  if ! is_tty; then
    ui_warn "Skipping login shell change (no terminal). Run: chsh -s $bash_path"
    return 0
  fi

  if [[ ${OPT_YES:-0} != 1 ]]; then
    if ! ui_confirm "Make bash your login shell? (currently ${current:-unknown})" yes; then
      ui_info "Login shell left unchanged"
      return 0
    fi
  fi

  if [[ -r /etc/shells ]] && ! grep -Fqx -- "$bash_path" /etc/shells; then
    # /bin and /usr/bin are merged on modern systems; prefer an entry that
    # chsh will actually accept.
    if [[ $bash_path == /usr/bin/bash ]] && grep -Fqx /bin/bash /etc/shells; then
      bash_path=/bin/bash
    elif [[ $bash_path == /bin/bash ]] && grep -Fqx /usr/bin/bash /etc/shells; then
      bash_path=/usr/bin/bash
    else
      ui_warn "$bash_path is not listed in /etc/shells; chsh may refuse it."
    fi
  fi

  log_cmd "chsh -s $bash_path (current: $current)"
  local rc=0
  if is_root; then
    chsh -s "$bash_path" "$(id -un)" || rc=$?
  else
    chsh -s "$bash_path" || rc=$?
  fi

  if (( rc != 0 )); then
    ui_fail "Could not change the login shell"
    ui_hint "Run manually: chsh -s $bash_path"
    record_failure "shell: chsh failed"
    return 1
  fi

  ui_ok "Login shell set to bash (re-open your terminal to use it)"
  ui_hint "The current session keeps its old shell until you log out or start a new terminal."
  return 0
}
