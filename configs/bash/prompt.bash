# shellcheck shell=bash
# Prompt: Starship when available, otherwise a clean Tokyo Night fallback.

if command -v starship >/dev/null 2>&1 && [[ ${TERM:-dumb} != dumb && ${TERM:-} != linux ]]; then
  eval "$(starship init bash)"
else
  if [[ ${TERM:-} == linux ]]; then
    __df_char='>'
  else
    __df_char='❯'
  fi
  PS1='\[\e[38;2;122;162;247m\]\u@\h\[\e[0m\] \[\e[38;2;125;207;255m\]\w\[\e[0m\]\n\[\e[38;2;158;206;106m\]'"$__df_char"'\[\e[0m\] '
  unset __df_char
fi
