#!/usr/bin/env bash
# Config deployment: safe symlinks, copies, backups and managed shell blocks.

CONFIG_UPDATED=0
CONFIG_SKIPPED=0
CONFIG_BACKUPS=0
CONFIG_FAILED=0

_reset_config_counters() {
  CONFIG_UPDATED=0
  CONFIG_SKIPPED=0
  CONFIG_BACKUPS=0
  CONFIG_FAILED=0
}

_home_rel() {
  local target=$1
  if [[ $target == "$HOME"/* ]]; then
    printf '%s' "${target#"$HOME"/}"
  else
    printf '%s' "${target#/}"
  fi
}

# True when target is a symlink resolving to source.
_symlink_matches() {
  local target=$1 source=$2
  [[ -L $target ]] || return 1
  local resolved
  resolved=$(readlink -f -- "$target" 2>/dev/null) || return 1
  [[ $resolved == "$(readlink -f -- "$source")" ]]
}

# Move a conflicting path into the backup tree. Result is stored in
# _LAST_BACKUP; no command substitution, so counters survive.
_LAST_BACKUP=""
_backup_conflict() {
  local target=$1
  _LAST_BACKUP=""
  BACKUP_RESULT=""
  backup_path "$target" || return 1
  _LAST_BACKUP=$BACKUP_RESULT
  CONFIG_BACKUPS=$((CONFIG_BACKUPS + 1))
  return 0
}

# Restore a target after a failed replacement attempt.
_restore_failed_backup() {
  local target=$1 backup=$2
  [[ -n $backup && ( -e $backup || -L $backup ) ]] || return 0
  mkdir -p "$(dirname -- "$target")"
  if [[ -e $target || -L $target ]]; then
    rm -rf -- "$target" 2>/dev/null || true
  fi
  cp -a -- "$backup" "$target" 2>/dev/null || true
}

_link_one() {
  local source=$1 target=$2 logical=$3 replace=$4

  if [[ ! -e $source ]]; then
    ui_fail "Missing config source: $( _home_rel "$source" )"
    CONFIG_FAILED=$((CONFIG_FAILED + 1))
    return 1
  fi

  if _symlink_matches "$target" "$source"; then
    CONFIG_SKIPPED=$((CONFIG_SKIPPED + 1))
    return 0
  fi

  local backup=""
  if [[ -e $target || -L $target ]]; then
    if [[ $replace != 1 ]]; then
      CONFIG_SKIPPED=$((CONFIG_SKIPPED + 1))
      log_line "config: skipped conflict $target"
      return 0
    fi
    if [[ ${DOTFILES_DRY_RUN:-0} == 1 ]]; then
      ui_info "[dry-run] would back up and link ${target#"$HOME"/} → ${logical#"$HOME"/}"
      CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
      return 0
    fi
    if ! _backup_conflict "$target"; then
      ui_fail "Could not back up $target"
      CONFIG_FAILED=$((CONFIG_FAILED + 1))
      return 1
    fi
    backup=$_LAST_BACKUP
  elif [[ ${DOTFILES_DRY_RUN:-0} == 1 ]]; then
    ui_info "[dry-run] would link ${target#"$HOME"/} → ${logical#"$HOME"/}"
    CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
    return 0
  fi

  mkdir -p "$(dirname -- "$target")" || {
    _restore_failed_backup "$target" "$backup"
    ui_fail "Could not create directory for $target"
    CONFIG_FAILED=$((CONFIG_FAILED + 1))
    return 1
  }
  if ! ln -s -- "$logical" "$target"; then
    _restore_failed_backup "$target" "$backup"
    ui_fail "Could not create symlink: $target"
    CONFIG_FAILED=$((CONFIG_FAILED + 1))
    return 1
  fi
  CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
  log_line "linked $target -> $logical"
  return 0
}

_cli_launcher_content() {
  local quoted
  printf -v quoted '%q' "$REPO_ROOT/bin/dotfiles"
  printf '#!/usr/bin/env bash\n# Managed by dotfiles. Re-run '\''dotfiles deploy'\'' if the repository moves.\nexec bash %s "$@"\n' "$quoted"
}

# Install an executable launcher at ~/.local/bin/dotfiles. A wrapper avoids
# depending on the executable bit of bin/dotfiles after a Windows checkout.
_install_cli_launcher() {
  local replace=$1
  local target="$DOTFILES_LOCAL_BIN/dotfiles"
  local content tmp backup=""

  content=$(_cli_launcher_content)

  if [[ ${DOTFILES_DRY_RUN:-0} == 1 ]]; then
    if [[ -f $target && ! -L $target ]] && [[ $(<"$target") == "$content" ]]; then
      CONFIG_SKIPPED=$((CONFIG_SKIPPED + 1))
    else
      ui_info "[dry-run] would install launcher ${target#"$HOME"/}"
      CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
    fi
    return 0
  fi

  mkdir -p "$DOTFILES_LOCAL_BIN" || {
    ui_fail "Could not create $DOTFILES_LOCAL_BIN"
    CONFIG_FAILED=$((CONFIG_FAILED + 1))
    return 1
  }
  tmp=$(mktemp "$target.XXXXXX") || {
    ui_fail "Could not create launcher temp file"
    CONFIG_FAILED=$((CONFIG_FAILED + 1))
    return 1
  }
  printf '%s\n' "$content" >"$tmp"
  chmod 0755 "$tmp"

  if [[ -f $target && ! -L $target ]] && cmp -s -- "$tmp" "$target"; then
    rm -f "$tmp"
    CONFIG_SKIPPED=$((CONFIG_SKIPPED + 1))
    return 0
  fi

  if [[ -e $target || -L $target ]]; then
    if [[ $replace != 1 ]]; then
      rm -f "$tmp"
      CONFIG_SKIPPED=$((CONFIG_SKIPPED + 1))
      log_line "config: skipped conflict $target"
      return 0
    fi
    if ! _backup_conflict "$target"; then
      rm -f "$tmp"
      ui_fail "Could not back up $target"
      CONFIG_FAILED=$((CONFIG_FAILED + 1))
      return 1
    fi
    backup=$_LAST_BACKUP
  fi

  if ! mv -- "$tmp" "$target"; then
    rm -f "$tmp"
    _restore_failed_backup "$target" "$backup"
    ui_fail "Could not install launcher $target"
    CONFIG_FAILED=$((CONFIG_FAILED + 1))
    return 1
  fi
  CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
  log_line "installed launcher $target"
  return 0
}

_copy_one() {
  local source=$1 target=$2 replace=$3

  if [[ ! -f $source ]]; then
    ui_fail "Missing config source: $source"
    CONFIG_FAILED=$((CONFIG_FAILED + 1))
    return 1
  fi

  if [[ -f $target && ! -L $target ]] && cmp -s -- "$source" "$target"; then
    CONFIG_SKIPPED=$((CONFIG_SKIPPED + 1))
    return 0
  fi

  local backup=""
  if [[ -e $target || -L $target ]]; then
    if [[ $replace != 1 ]]; then
      CONFIG_SKIPPED=$((CONFIG_SKIPPED + 1))
      log_line "config: skipped conflict $target"
      return 0
    fi
    if [[ ${DOTFILES_DRY_RUN:-0} == 1 ]]; then
      ui_info "[dry-run] would back up and copy ${target#"$HOME"/}"
      CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
      return 0
    fi
    if ! _backup_conflict "$target"; then
      ui_fail "Could not back up $target"
      CONFIG_FAILED=$((CONFIG_FAILED + 1))
      return 1
    fi
    backup=$_LAST_BACKUP
  elif [[ ${DOTFILES_DRY_RUN:-0} == 1 ]]; then
    ui_info "[dry-run] would copy ${target#"$HOME"/}"
    CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
    return 0
  fi

  if ! mkdir -p "$(dirname -- "$target")" || ! install -m 0644 -- "$source" "$target"; then
    _restore_failed_backup "$target" "$backup"
    ui_fail "Could not copy config to $target"
    CONFIG_FAILED=$((CONFIG_FAILED + 1))
    return 1
  fi
  CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
  log_line "copied $source -> $target"
  return 0
}

# Manifest entries: source_relative_to_configs|target_relative_to_HOME|strategy
_CONFIG_ENTRIES=(
  "starship.toml|.config/starship.toml|symlink"
  "bat/config|.config/bat/config|symlink"
  "btop/btop.conf|.config/btop/btop.conf|copy"
  "btop/themes/tokyonight.theme|.config/btop/themes/tokyonight.theme|symlink"
  "micro/settings.json|.config/micro/settings.json|symlink"
  "micro/colorschemes/tokyonight.micro|.config/micro/colorschemes/tokyonight.micro|symlink"
  "tmux/tmux.conf|.tmux.conf|symlink"
  "fastfetch/config.jsonc|.config/fastfetch/config.jsonc|symlink"
)

_deploy_managed_blocks() {
  local replace=$1
  : "$replace"
  local bashrc="$HOME/.bashrc"
  local bash_block login_block login_file first_login
  local bash_start="# >>> dotfiles >>>"
  local bash_end="# <<< dotfiles <<<"
  local login_start="# >>> dotfiles login >>>"
  local login_end="# <<< dotfiles login <<<"

  login_block="${login_start}
if [ -n \"\${BASH_VERSION:-}\" ] && [ -r \"\$HOME/.bashrc\" ]; then
  . \"\$HOME/.bashrc\"
fi
${login_end}"

  bash_block="${bash_start}
if [ -n \"\${BASH_VERSION:-}\" ] && [ -r \"\${XDG_CONFIG_HOME:-\$HOME/.config}/dotfiles/bash/bashrc\" ]; then
  . \"\${XDG_CONFIG_HOME:-\$HOME/.config}/dotfiles/bash/bashrc\"
fi
${bash_end}"

  local had_bash_block=0
  block_present "$bashrc" "$bash_start" && had_bash_block=1

  if [[ ${DOTFILES_DRY_RUN:-0} == 1 ]]; then
    ui_info "[dry-run] would ensure managed block in ~/.bashrc"
    if (( had_bash_block )); then
      CONFIG_SKIPPED=$((CONFIG_SKIPPED + 1))
    else
      CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
    fi
  else
    if [[ ! -e $bashrc ]]; then
      cat >"$bashrc" <<'EOF'
# ~/.bashrc
# Distributed defaults are preserved below; dotfiles config is loaded by the
# managed block at the end of this file.
EOF
      CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
    elif (( ! had_bash_block )); then
      if ! backup_copy "$bashrc"; then
        ui_warn "Could not back up ~/.bashrc before editing it"
      else
        CONFIG_BACKUPS=$((CONFIG_BACKUPS + 1))
      fi
    fi
    if ! upsert_block "$bashrc" "$bash_start" "$bash_end" "$bash_block"; then
      ui_fail "Could not update ~/.bashrc"
      CONFIG_FAILED=$((CONFIG_FAILED + 1))
    elif (( ! had_bash_block )); then
      CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
    else
      CONFIG_SKIPPED=$((CONFIG_SKIPPED + 1))
    fi
  fi

  # Ensure login shells load ~/.bashrc. Bash reads the first of these files.
  login_file=""
  for first_login in .bash_profile .bash_login .profile; do
    if [[ -e $HOME/$first_login ]]; then
      login_file="$HOME/$first_login"
      break
    fi
  done
  if [[ -z $login_file ]]; then
    login_file="$HOME/.bash_profile"
  fi

  if [[ ${DOTFILES_DRY_RUN:-0} == 1 ]]; then
    if ! grep -q '\.bashrc' "$login_file" 2>/dev/null; then
      ui_info "[dry-run] would ensure ~/$( _home_rel "$login_file" ) sources ~/.bashrc"
    fi
    return 0
  fi

  local had_login_block=0
  if [[ -e $login_file ]]; then
    block_present "$login_file" "$login_start" && had_login_block=1
  fi

  if [[ ! -e $login_file ]]; then
    cat >"$login_file" <<'EOF'
# ~/.bash_profile
EOF
    CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
  fi

  if ! grep -q '\.bashrc' "$login_file" 2>/dev/null; then
    if (( ! had_login_block )); then
      if ! backup_copy "$login_file"; then
        ui_warn "Could not back up $login_file before editing it"
      else
        CONFIG_BACKUPS=$((CONFIG_BACKUPS + 1))
      fi
    fi
    if ! upsert_block "$login_file" "$login_start" "$login_end" "$login_block"; then
      ui_fail "Could not update $login_file"
      CONFIG_FAILED=$((CONFIG_FAILED + 1))
    elif (( ! had_login_block )); then
      CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
    fi
  fi
  return 0
}

deploy_configs() {
  local profile=$1 replace=${2:-1}
  local entry source_rel target_rel strategy source target logical
  local -a extra_entries=()

  _reset_config_counters
  export DOTFILES_DRY_RUN=${DOTFILES_DRY_RUN:-0}

  # ~/.config/dotfiles -> repository configs/
  _link_one "$CONFIGS_DIR" "$DOTFILES_CONFIG_LINK" "$CONFIGS_DIR" "$replace" || true

  # ~/.local/bin/dotfiles -> executable launcher for this checkout
  _install_cli_launcher "$replace" || true

  if [[ $profile == desktop ]]; then
    extra_entries=("kitty|.config/kitty|symlink")
  fi

  for entry in "${_CONFIG_ENTRIES[@]}" "${extra_entries[@]}"; do
    IFS='|' read -r source_rel target_rel strategy <<<"$entry"
    source="$CONFIGS_DIR/$source_rel"
    if [[ $target_rel == .config/* ]]; then
      target="$DOTFILES_CONFIG_HOME/${target_rel#.config/}"
    else
      target="$HOME/$target_rel"
    fi
    logical="$DOTFILES_CONFIG_LINK/$source_rel"
    case $strategy in
      symlink) _link_one "$source" "$target" "$logical" "$replace" ;;
      copy) _copy_one "$source" "$target" "$replace" ;;
      *) ui_fail "Unknown config strategy: $strategy"; CONFIG_FAILED=$((CONFIG_FAILED + 1)) ;;
    esac
  done

  _deploy_managed_blocks "$replace"

  if [[ ${DOTFILES_DRY_RUN:-0} != 1 ]]; then
    if (( CONFIG_FAILED > 0 )); then
      ui_warn "Config deploy finished with ${CONFIG_FAILED} error(s)"
    else
      ui_ok "Configs: ${CONFIG_UPDATED} updated, ${CONFIG_SKIPPED} already current"
    fi
    if (( CONFIG_BACKUPS > 0 )); then
      ui_info "Backups saved to $(current_backup_dir)"
    fi
  fi
  (( CONFIG_FAILED == 0 ))
}
