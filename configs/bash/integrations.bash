# shellcheck shell=bash
# Shell tool integrations. Order matters: history hooks first, prompt last.

# bash-completion
if ! declare -F _init_completion >/dev/null 2>&1; then
  for _df_completion in /usr/share/bash-completion/bash_completion /etc/bash_completion; do
    if [[ -r $_df_completion ]]; then
      # shellcheck disable=SC1090
      . "$_df_completion"
      break
    fi
  done
  unset _df_completion
fi

# fzf: environment, colors and key bindings.
if command -v fzf >/dev/null 2>&1; then
  if command -v fd >/dev/null 2>&1; then
    export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git --strip-cwd-prefix'
    export FZF_ALT_C_COMMAND='fd --type d --hidden --follow --exclude .git --strip-cwd-prefix'
  elif command -v fdfind >/dev/null 2>&1; then
    export FZF_DEFAULT_COMMAND='fdfind --type f --hidden --follow --exclude .git --strip-cwd-prefix'
    export FZF_ALT_C_COMMAND='fdfind --type d --hidden --follow --exclude .git --strip-cwd-prefix'
  elif command -v rg >/dev/null 2>&1; then
    export FZF_DEFAULT_COMMAND='rg --files --hidden --glob !.git'
    export FZF_ALT_C_COMMAND=''
  fi
  export FZF_CTRL_T_COMMAND="${FZF_DEFAULT_COMMAND:-}"

  if command -v bat >/dev/null 2>&1; then
    export FZF_CTRL_T_OPTS="--preview 'bat --style=numbers --color=always --line-range :200 {}' --preview-window 'right,60%,border-left'"
  fi
  if command -v eza >/dev/null 2>&1; then
    export FZF_ALT_C_OPTS="--preview 'eza --icons --tree --level=2 --color=always {} | head -200' --preview-window 'right,60%,border-left'"
  fi

  export FZF_DEFAULT_OPTS='--height 60% --layout=reverse --border=rounded --info=inline --prompt="❯ " --pointer="›" --marker="✓" --color=bg+:#24283b,bg:#1a1b26,fg:#c0caf5,hl:#7aa2f7,fg+:#c0caf5,hl+:#bb9af7,info:#7dcfff,prompt:#7aa2f7,pointer:#f7768e,marker:#9ece6a,spinner:#e0af68,header:#565f89,border:#3b4261'

  _df_fzf_bash=""
  _df_fzf_bash=$(fzf --bash 2>/dev/null || true)
  if [[ -n $_df_fzf_bash ]]; then
    eval "$_df_fzf_bash"
    unset _df_fzf_bash
  else
    unset _df_fzf_bash
    for _df_fzf in \
      /usr/share/fzf/completion.bash \
      /usr/share/fzf/key-bindings.bash \
      /usr/share/doc/fzf/examples/completion.bash \
      /usr/share/doc/fzf/examples/key-bindings.bash; do
      if [[ -r $_df_fzf ]]; then
        # shellcheck disable=SC1090
        . "$_df_fzf"
      fi
    done
    unset _df_fzf
  fi
fi

# zoxide
if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init bash)"
fi

# direnv
if command -v direnv >/dev/null 2>&1; then
  eval "$(direnv hook bash)"
fi

# mise
if command -v mise >/dev/null 2>&1; then
  eval "$(mise activate bash)"
fi

# Atuin (history search and stats). Bash needs bash-preexec.
if command -v atuin >/dev/null 2>&1; then
  _df_integ_dir=${BASH_SOURCE[0]%/*}
  if [[ -r $_df_integ_dir/third_party/bash-preexec.sh ]]; then
    # shellcheck source=third_party/bash-preexec.sh
    . "$_df_integ_dir/third_party/bash-preexec.sh"
    eval "$(atuin init bash)"
  fi
  unset _df_integ_dir
fi
