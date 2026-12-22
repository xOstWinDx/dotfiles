# shellcheck shell=bash
# Modern CLI aliases. Every tool alias is guarded; missing tools never break
# the shell.

if command -v eza >/dev/null 2>&1; then
  alias ls='eza --icons --group-directories-first'
  alias l='eza -l --icons --group-directories-first'
  alias la='eza -la --icons --group-directories-first'
  alias ll='eza -la --icons --group-directories-first --git'
  alias lt='eza --tree --level=2 --icons --group-directories-first'
  alias tree='eza --tree --icons --group-directories-first'
fi

if command -v bat >/dev/null 2>&1; then
  alias cat='bat --style=plain --paging=never'
  alias bathelp='bat --plain --language=help'
fi

if command -v micro >/dev/null 2>&1; then
  alias m='micro'
fi

# Git shortcuts.
alias g='git'
alias gs='git status --short --branch'
alias ga='git add'
alias gc='git commit'
alias gp='git push'
alias gl='git log --oneline --graph --decorate -20'
alias gd='git diff'
alias gst='git stash'
alias gco='git checkout'
alias gcb='git switch -c'
alias gb='git branch'
alias gpl='git pull --ff-only'

if command -v lazygit >/dev/null 2>&1; then
  alias lg='lazygit'
fi
if command -v lazydocker >/dev/null 2>&1; then
  alias ld='lazydocker'
fi

# Navigation.
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias .....='cd ../../../..'

# System maintenance.
if command -v apt-get >/dev/null 2>&1; then
  alias up='sudo apt update && sudo apt full-upgrade -y && sudo apt autoremove -y'
elif command -v pacman >/dev/null 2>&1; then
  alias up='sudo pacman -Syu'
fi

alias reload='exec bash -l'

if command -v dotfiles >/dev/null 2>&1; then
  alias dots='dotfiles'
fi

# Transparent SSH from Kitty (clipboard, images, etc.).
if [[ ${TERM:-} == xterm-kitty ]] && command -v kitten >/dev/null 2>&1; then
  alias ssh='kitten ssh'
fi
