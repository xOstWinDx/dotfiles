#!/usr/bin/env bash
# Command line interface.

PROFILE=""
OPT_YES=0
OPT_DRY_RUN=0
OPT_SKIP_PACKAGES=0
OPT_SKIP_CONFIGS=0
OPT_NO_CHSH=0
OPT_VERBOSE=0
OPT_PLAIN=0
RUN_INTERACTIVE=0

usage() {
  cat <<EOF
dotfiles ${VERSION} — modern Linux workstation bootstrap

Usage:
  dotfiles [install] [options]     Open the TUI and bootstrap this machine
  dotfiles update [options]        Pull the repo and re-apply the saved profile
  dotfiles deploy [options]        Deploy configs and shell integration only
  dotfiles doctor                  Check the installation and report gaps
  dotfiles restore [backup-dir]    Restore a previous config backup
  dotfiles version                 Print the version
  dotfiles help                    Show this help

Options:
  -p, --profile <name>   minimal | server | desktop
  -y, --yes              Non-interactive; accept safe defaults
      --dry-run          Show what would happen without changing anything
      --skip-packages    Do not install packages (or fonts)
      --skip-configs     Do not deploy configs or change the login shell
      --no-chsh          Leave the login shell unchanged
  -v, --verbose          Stream command output instead of hiding it
      --plain            Use the plain ANSI UI instead of gum
  -h, --help             Show this help

One-command install on a fresh machine:
  curl -fsSL https://raw.githubusercontent.com/xOstWinDx/dotfiles/main/install.sh | bash
EOF
}

usage_error() {
  printf '%serror:%s %s\n' "$C_RED" "$C_RESET" "$*" >&2
  printf 'Run "dotfiles help" for usage.\n' >&2
  exit 2
}

parse_install_opts() {
  while (($#)); do
    case $1 in
      -y|--yes) OPT_YES=1 ;;
      -p|--profile)
        shift
        [[ $# -gt 0 ]] || usage_error "--profile requires a value"
        PROFILE=$1
        ;;
      --profile=*) PROFILE=${1#*=} ;;
      --dry-run) OPT_DRY_RUN=1 ;;
      --skip-packages) OPT_SKIP_PACKAGES=1 ;;
      --skip-configs) OPT_SKIP_CONFIGS=1 ;;
      --no-chsh) OPT_NO_CHSH=1 ;;
      -v|--verbose) OPT_VERBOSE=1 ;;
      --plain) OPT_PLAIN=1 ;;
      -h|--help) usage; exit 0 ;;
      *) usage_error "Unknown option: $1" ;;
    esac
    shift
  done

  if [[ -n $PROFILE ]] && ! is_known_profile "$PROFILE"; then
    usage_error "Unknown profile '$PROFILE' (expected minimal, server or desktop)"
  fi

  export DOTFILES_DRY_RUN=$OPT_DRY_RUN
  export VERBOSE=$OPT_VERBOSE
  export DOTFILES_PLAIN=$OPT_PLAIN

  RUN_INTERACTIVE=0
  if is_tty && [[ $OPT_YES != 1 ]]; then
    RUN_INTERACTIVE=1
  fi
}

cmd_install() {
  parse_install_opts "$@"
  detect_system
  require_supported_system
  init_runtime
  ui_init
  ui_bootstrap_gum
  ui_init
  ui_banner

  choose_profile_for_install || return $?
  ui_info "Profile: ${PROFILE}"

  if [[ ${RUN_INTERACTIVE:-0} == 1 && ${OPT_DRY_RUN:-0} != 1 ]]; then
    if ! ui_confirm "Proceed with the ${PROFILE} profile?" yes; then
      ui_warn "Cancelled."
      return 130
    fi
  fi

  run_install_steps "$PROFILE"
}

cmd_update() {
  parse_install_opts "$@"
  detect_system
  require_supported_system
  init_runtime
  ui_init
  ui_bootstrap_gum
  ui_init
  ui_banner

  if git -C "$REPO_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if [[ ${OPT_DRY_RUN:-0} == 1 ]]; then
      ui_info "[dry-run] would run: git pull --ff-only"
    elif ! run_spin "Updating repository" git -C "$REPO_ROOT" pull --ff-only; then
      record_failure "git: pull failed (continuing with the current checkout)"
    fi
  else
    ui_warn "Repository is not a git checkout; skipping git pull."
  fi

  if [[ -z $PROFILE ]]; then
    PROFILE=$(current_profile)
  fi
  ui_info "Profile: ${PROFILE}"

  if [[ ${RUN_INTERACTIVE:-0} == 1 && ${OPT_DRY_RUN:-0} != 1 ]]; then
    if ! ui_confirm "Apply ${PROFILE} profile now?" yes; then
      ui_warn "Cancelled."
      return 130
    fi
  fi

  run_install_steps "$PROFILE"
}

cmd_deploy() {
  parse_install_opts "$@"
  detect_system
  init_runtime
  ui_init
  ui_banner

  if [[ -z $PROFILE ]]; then
    PROFILE=$(current_profile)
  fi
  ui_info "Profile: ${PROFILE}"

  local replace=1
  if [[ ${RUN_INTERACTIVE:-0} == 1 && ${OPT_DRY_RUN:-0} != 1 ]]; then
    if ! ui_confirm "Back up and replace existing config files that differ?" yes; then
      replace=0
    fi
  fi

  ui_step "Dotfiles"
  if deploy_configs "$PROFILE" "$replace"; then
    return 0
  fi
  record_failure "configs: some files failed to deploy"
  return 1
}

cmd_doctor() {
  while (($#)); do
    case $1 in
      -h|--help) usage; return 0 ;;
      --plain) export DOTFILES_PLAIN=1 ;;
      -v|--verbose) export VERBOSE=1 ;;
      *) usage_error "Unknown option for doctor: $1" ;;
    esac
    shift
  done

  detect_system
  ui_init

  local profile issues=0 missing=() tool
  profile=$(current_profile)

  printf '\n%s◆ dotfiles doctor%s\n\n' "$C_ACCENT$C_BOLD" "$C_RESET" >&2
  ui_info "System:        $(os_label)"
  ui_info "Package mgr:   ${PKG_MANAGER:-unknown} (${PKG_MANAGER_BIN:-not found})"
  ui_info "Architecture:  ${RAW_ARCH:-unknown}"
  ui_info "Profile:       ${profile}"
  ui_info "Bash:          ${BASH_VERSION:-unknown}"

  # Config root link
  if _symlink_matches "$DOTFILES_CONFIG_LINK" "$CONFIGS_DIR"; then
    ui_ok "Config link:   ${DOTFILES_CONFIG_LINK} → $(readlink -- "$DOTFILES_CONFIG_LINK")"
  else
    ui_fail "Config link:   ${DOTFILES_CONFIG_LINK} is missing or points elsewhere"
    issues=$((issues + 1))
  fi

  # Shell integration
  if [[ -r $DOTFILES_CONFIG_LINK/bash/bashrc ]]; then
    ui_ok "Bash config:   reachable via ${DOTFILES_CONFIG_LINK}/bash/bashrc"
  else
    ui_fail "Bash config:   not reachable"
    issues=$((issues + 1))
  fi
  if block_present "$HOME/.bashrc" "# >>> dotfiles >>>"; then
    ui_ok "Shell block:   present in ~/.bashrc"
  else
    ui_fail "Shell block:   missing from ~/.bashrc"
    issues=$((issues + 1))
  fi

  # CLI launcher
  if [[ -x $DOTFILES_LOCAL_BIN/dotfiles && ! -L $DOTFILES_LOCAL_BIN/dotfiles ]] \
    && [[ $(<"$DOTFILES_LOCAL_BIN/dotfiles") == "$(_cli_launcher_content)" ]]; then
    ui_ok "CLI launcher:  ${DOTFILES_LOCAL_BIN}/dotfiles"
  else
    ui_warn "CLI launcher:  ${DOTFILES_LOCAL_BIN}/dotfiles is missing or stale"
    issues=$((issues + 1))
  fi

  # Login shell
  local current_shell
  current_shell=$(login_shell_path)
  if login_shell_is_bash "$current_shell"; then
    ui_ok "Login shell:   ${current_shell}"
  else
    ui_warn "Login shell:   ${current_shell:-unknown} (bash recommended)"
    issues=$((issues + 1))
  fi

  # Tools for the profile
  local -a tools=()
  mapfile -t tools < <(tools_for_profile "$profile")
  for tool in "${tools[@]}"; do
    if ! tool_installed "$tool"; then
      missing+=("$tool")
    fi
  done
  if ((${#missing[@]} == 0)); then
    ui_ok "Tools:         all ${#tools[@]} profile tools are available"
  else
    ui_warn "Tools:         missing ${#missing[@]}: ${missing[*]}"
    issues=$((issues + 1))
  fi

  if [[ $profile == desktop ]]; then
    if fonts_installed; then
      ui_ok "Fonts:         JetBrainsMono Nerd Font"
    else
      ui_warn "Fonts:         JetBrainsMono Nerd Font is not installed"
      issues=$((issues + 1))
    fi
  fi

  ui_info "Backups:       ${DOTFILES_BACKUP_ROOT}"
  ui_info "Logs:          ${DOTFILES_LOG_DIR}"
  printf '\n' >&2
  if (( issues == 0 )); then
    ui_ok "No issues found"
    return 0
  fi
  ui_warn "${issues} issue(s) found. Run: dotfiles install"
  return 1
}

cmd_restore() {
  local yes=0 dir=""
  while (($#)); do
    case $1 in
      -y|--yes) yes=1 ;;
      -h|--help) usage; return 0 ;;
      --plain) OPT_PLAIN=1 ;;
      --*) usage_error "Unknown option: $1" ;;
      *)
        [[ -z $dir ]] || usage_error "Too many arguments"
        dir=$1
        ;;
    esac
    shift
  done

  init_runtime
  if [[ -z $dir ]]; then
    dir=$(latest_backup_dir || true)
  fi
  if [[ -z $dir || ! -d $dir/files || ! -f $dir/manifest.tsv ]]; then
    ui_fail "No valid backup directory found${dir:+: $dir}"
    return 1
  fi

  local count=0 target _backup
  while IFS=$'\t' read -r target _backup; do
    [[ -n $target ]] && count=$((count + 1))
  done <"$dir/manifest.tsv"
  if (( count == 0 )); then
    ui_warn "Backup manifest is empty: $dir"
    return 1
  fi

  ui_info "Backup: $dir (${count} path(s))"
  if (( yes != 1 )); then
    if ! is_tty; then
      ui_fail "Confirmation required; re-run with --yes."
      return 1
    fi
    if ! ui_confirm "Restore these paths and displace the current files?" no; then
      ui_warn "Cancelled."
      return 0
    fi
  fi

  if restore_backup "$dir"; then
    ui_ok "Backup restored from $dir"
    ui_hint "Displaced files were saved under $dir/displaced"
    ui_hint "Run 'dotfiles deploy' if you want the dotfiles configs applied again."
    return 0
  fi
  ui_fail "Restore failed; inspect $dir"
  return 1
}

cmd_internal_tool() {
  local tool=${1:-}
  [[ -n $tool ]] || { printf 'Usage: dotfiles _install-tool <tool>\n' >&2; return 2; }
  detect_system
  if [[ -z ${DOTFILES_LOG_FILE:-} ]]; then
    init_runtime
  fi
  install_upstream_by_name "$tool"
}

cmd_internal_fonts() {
  if [[ -z ${DOTFILES_LOG_FILE:-} ]]; then
    init_runtime
  fi
  install_fonts
}

main() {
  local cmd=${1:-}
  case $cmd in
    install) shift; cmd_install "$@" ;;
    update) shift; cmd_update "$@" ;;
    deploy) shift; cmd_deploy "$@" ;;
    doctor) shift; cmd_doctor "$@" ;;
    restore) shift; cmd_restore "$@" ;;
    version|-V|--version)
      printf 'dotfiles %s\n' "$VERSION"
      ;;
    help|-h|--help)
      usage
      ;;
    _install-tool) shift; cmd_internal_tool "$@" ;;
    _install-fonts) shift; cmd_internal_fonts "$@" ;;
    '')
      if is_tty; then
        cmd_install
      else
        usage
        exit 2
      fi
      ;;
    *)
      usage_error "Unknown command: $cmd"
      ;;
  esac
}
