#!/usr/bin/env bash
# Runtime state, backup and managed-block helpers.

_backup_run_dir=""
BACKUP_RESULT=""

# Create the current run's backup directory lazily. Sets _backup_run_dir in the
# calling shell; never call this in a command substitution if state matters.
backup_run_dir() {
  if [[ -z $_backup_run_dir ]]; then
    local base dir n=2
    base="$DOTFILES_BACKUP_ROOT/${DOTFILES_RUN_ID:-$(date '+%Y%m%d-%H%M%S')}"
    dir=$base
    while [[ -e $dir ]]; do
      dir="${base}-${n}"
      n=$((n + 1))
    done
    mkdir -p "$dir/files"
    printf 'created=%s\n' "$(timestamp)" >"$dir/info"
    _backup_run_dir=$dir
  fi
}

current_backup_dir() {
  printf '%s' "$_backup_run_dir"
}

# Copy an existing file into the backup tree without removing it (used for
# files we edit in place, such as ~/.bashrc).
backup_copy() {
  local target=$1 run_dir rel dest
  [[ -e $target || -L $target ]] || return 0
  backup_run_dir
  run_dir=$_backup_run_dir
  if [[ $target == "$HOME"/* ]]; then
    rel=${target#"$HOME"/}
  else
    rel=${target#/}
  fi
  dest="$run_dir/files/$rel"
  if [[ -e $dest || -L $dest ]]; then
    return 0
  fi
  mkdir -p "$(dirname -- "$dest")"
  cp -a -- "$target" "$dest" || return 1
  printf '%s\t%s\n' "$target" "$dest" >>"$run_dir/manifest.tsv"
}

# Move an existing path into the backup tree (preserving structure under $HOME).
backup_path() {
  local target=$1
  local run_dir rel dest
  backup_run_dir
  run_dir=$_backup_run_dir
  if [[ $target == "$HOME"/* ]]; then
    rel=${target#"$HOME"/}
  else
    rel=${target#/}
  fi
  dest="$run_dir/files/$rel"
  mkdir -p "$(dirname -- "$dest")"
  mv -- "$target" "$dest" || return 1
  printf '%s\t%s\n' "$target" "$dest" >>"$run_dir/manifest.tsv"
  BACKUP_RESULT=$dest
  return 0
}

# Restore a backup directory. Keeps the current state safe by moving it aside
# into the same backup run under displaced/ before copying files back.
restore_backup() {
  local run_dir=$1
  [[ -d $run_dir/files && -f $run_dir/manifest.tsv ]] || return 1
  local target backup rel displaced
  while IFS=$'\t' read -r target backup; do
    [[ -n $target && -n $backup ]] || continue
    if [[ $target == "$HOME"/* ]]; then
      rel=${target#"$HOME"/}
    else
      rel=${target#/}
    fi
    if [[ -e $target || -L $target ]]; then
      displaced="$run_dir/displaced/$rel"
      mkdir -p "$(dirname -- "$displaced")"
      mv -- "$target" "$displaced" || return 1
    fi
    mkdir -p "$(dirname -- "$target")"
    cp -a -- "$backup" "$target" || return 1
  done <"$run_dir/manifest.tsv"
  return 0
}

latest_backup_dir() {
  [[ -d $DOTFILES_BACKUP_ROOT ]] || return 1
  local latest
  latest=$(find "$DOTFILES_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | sort | tail -n 1 || true)
  [[ -n $latest ]] || return 1
  printf '%s' "$DOTFILES_BACKUP_ROOT/$latest"
}

# Replace a marker-delimited block in a file, or append it if absent.
# Usage: upsert_block FILE START_MARKER END_MARKER CONTENT
upsert_block() {
  local file=$1 start=$2 end=$3 content=$4
  local tmp mode
  tmp=$(mktemp "${file}.dotfiles.XXXXXX") || return 1
  mode=$(stat -c '%a' "$file" 2>/dev/null || printf '644')

  awk -v start="$start" -v end="$end" -v block="$content" '
    BEGIN { done = 0; skip = 0 }
    $0 == start { if (!done) { print block; done = 1 }; skip = 1; next }
    $0 == end { skip = 0; next }
    !skip { print }
    END {
      if (!done) {
        if (NR > 0) print ""
        print block
      }
    }
  ' "$file" >"$tmp" || { rm -f "$tmp"; return 1; }

  chmod "$mode" "$tmp" 2>/dev/null || true
  mv -- "$tmp" "$file"
}

block_present() {
  local file=$1 start=$2
  [[ -r $file ]] && grep -Fqx -- "$start" "$file" 2>/dev/null
}
