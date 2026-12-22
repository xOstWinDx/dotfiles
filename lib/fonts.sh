#!/usr/bin/env bash
# Nerd Font installation (desktop profile).

FONT_DIR="$HOME/.local/share/fonts/JetBrainsMono"
FONT_URL="https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip"

fonts_installed() {
  [[ -d $FONT_DIR ]] && find "$FONT_DIR" -maxdepth 1 -type f \( -name '*.ttf' -o -name '*.otf' \) -print -quit 2>/dev/null | grep -q .
}

install_fonts() {
  if fonts_installed; then
    if have fc-cache; then
      fc-cache -f "$FONT_DIR" >/dev/null 2>&1 || true
    fi
    echo "JetBrainsMono Nerd Font is already installed."
    return 0
  fi

  if ! have fc-cache; then
    echo "fontconfig (fc-cache) is required to install fonts." >&2
    return 1
  fi
  if ! have unzip; then
    echo "unzip is required to install fonts." >&2
    return 1
  fi

  (
    set -Eeuo pipefail
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT

    download_to "$FONT_URL" "$tmp/JetBrainsMono.zip"
    mkdir -p "$tmp/extract"
    unzip -q -o "$tmp/JetBrainsMono.zip" -d "$tmp/extract"
    mkdir -p "$FONT_DIR"

    local copied=0 file
    while IFS= read -r -d '' file; do
      install -m 0644 "$file" "$FONT_DIR/$(basename -- "$file")"
      copied=$((copied + 1))
    done < <(find "$tmp/extract" -type f \( -name '*.ttf' -o -name '*.otf' \) -print0)

    if (( copied == 0 )); then
      echo "No font files found in the JetBrainsMono archive." >&2
      exit 1
    fi

    fc-cache -f "$FONT_DIR" >/dev/null 2>&1 || true
    echo "Installed ${copied} JetBrainsMono Nerd Font files."
  )
}
