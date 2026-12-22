#!/usr/bin/env bash
# Installation flows and summary output.

ui_bootstrap_gum() {
  [[ ${OPT_PLAIN:-0} == 1 || ${OPT_YES:-0} == 1 || ${OPT_DRY_RUN:-0} == 1 || ${OPT_SKIP_PACKAGES:-0} == 1 ]] && return 0
  is_tty || return 0
  have gum && return 0

  if ! ensure_bootstrap_prereqs; then
    ui_warn "Could not prepare UI prerequisites; continuing with plain UI."
    return 0
  fi

  ui_info "Preparing terminal UI…"
  if install_upstream_tool gum >>"$DOTFILES_LOG_FILE" 2>&1; then
    hash -r 2>/dev/null || true
  else
    ui_warn "Could not install gum; continuing with plain UI."
  fi
  return 0
}

choose_profile_for_install() {
  if [[ -n ${PROFILE:-} ]]; then
    return 0
  fi
  local auto
  auto=$(auto_profile)
  if [[ ${RUN_INTERACTIVE:-0} == 1 ]]; then
    if ! PROFILE=$(ui_choose_profile "$auto"); then
      ui_warn "Cancelled."
      return 130
    fi
  else
    PROFILE=$auto
  fi
}

run_install_steps() {
  local profile=$1
  local failed=0
  local body title replace=1

  if [[ ${OPT_DRY_RUN:-0} != 1 ]]; then
    save_profile "$profile"
  fi

  # ── Packages ──────────────────────────────────────────────────────────────
  if [[ ${OPT_SKIP_PACKAGES:-0} != 1 ]]; then
    ui_step "Packages"
    if ! install_packages_for_profile "$profile"; then
      failed=1
    fi
  else
    ui_info "Packages skipped (--skip-packages)"
  fi

  # ── Fonts (desktop only) ──────────────────────────────────────────────────
  if [[ $profile == desktop && ${OPT_SKIP_PACKAGES:-0} != 1 ]]; then
    ui_step "Fonts"
    if [[ ${OPT_DRY_RUN:-0} == 1 ]]; then
      ui_info "[dry-run] would install JetBrainsMono Nerd Font"
    elif fonts_installed; then
      if have fc-cache; then fc-cache -f "$FONT_DIR" >/dev/null 2>&1 || true; fi
      ui_ok "JetBrainsMono Nerd Font is already installed"
    else
      if run_spin "Installing JetBrainsMono Nerd Font" bash "$DOTFILES_SELF" _install-fonts; then
        if ! fonts_installed; then
          ui_fail "Font files are missing after installation"
          record_failure "fonts: files not found after install"
          failed=1
        fi
      else
        record_failure "fonts: JetBrainsMono Nerd Font install failed"
        failed=1
      fi
    fi
  fi

  # ── Dotfiles / shell ──────────────────────────────────────────────────────
  if [[ ${OPT_SKIP_CONFIGS:-0} != 1 ]]; then
    ui_step "Dotfiles"
    if [[ ${RUN_INTERACTIVE:-0} == 1 && ${OPT_DRY_RUN:-0} != 1 ]]; then
      if ! ui_confirm "Back up and replace existing config files that differ?" yes; then
        replace=0
      fi
    fi
    if ! deploy_configs "$profile" "$replace"; then
      record_failure "configs: some files failed to deploy"
      failed=1
    fi

    ui_step "Shell"
    if ! ensure_login_shell; then
      failed=1
    fi
  else
    ui_info "Dotfiles skipped (--skip-configs)"
  fi

  # ── Summary ───────────────────────────────────────────────────────────────
  local fail_count=${#FAILURES[@]} note_color=$C_ACCENT
  if [[ ${OPT_DRY_RUN:-0} == 1 ]]; then
    title="Dry run complete"
    note_color=$C_CYAN
  elif (( fail_count > 0 )); then
    title="Finished with ${fail_count} issue(s)"
    note_color=$C_RED
  else
    title="Setup complete"
    note_color=$C_GREEN
  fi

  if [[ ${OPT_DRY_RUN:-0} == 1 ]]; then
    body="Profile: ${profile}
System:  $(os_label) · ${PKG_MANAGER} · ${RAW_ARCH}
No system or config files were changed."
  else
    body="Profile: ${profile}
System:  $(os_label) · ${PKG_MANAGER} · ${RAW_ARCH}
Configs: ${CONFIG_UPDATED} updated, ${CONFIG_SKIPPED} already current"
    if [[ -n $(current_backup_dir) && -d $(current_backup_dir) ]]; then
      body+="
Backup:  $(current_backup_dir)"
    fi
    body+="
Log:     ${DOTFILES_LOG_FILE}"
  fi

  if (( fail_count > 0 )); then
    body+="

Issues:"
    local issue
    for issue in "${FAILURES[@]}"; do
      body+="
  • ${issue}"
    done
    body+="

Re-run the command after fixing the issue; completed steps are kept."
  elif [[ ${OPT_DRY_RUN:-0} != 1 ]]; then
    body+="

Next: open a new terminal, or run:  exec bash -l
Then verify with:  dotfiles doctor"
  fi

  ui_note "$title" "$body" "$note_color"

  if (( fail_count > 0 )); then
    return 1
  fi
  return 0
}
