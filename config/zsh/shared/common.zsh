alias c=clear cl=clear v=nvim rel='exec zsh'
alias ..='cd ..' ...='cd ../..'
if (( $+commands[eza] )); then
  alias ls='eza --icons=auto' ll='eza -lh --icons=auto' la='eza -a --icons=auto'
else
  alias ll='ls -lh' la='ls -A'
fi
