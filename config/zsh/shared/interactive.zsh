[[ -o interactive ]] || return
# T3's Development launcher can start a PTY without a terminal type.
if [[ -t 0 && -t 1 && $TERM_PROGRAM == t3code && ( -z $TERM || $TERM == dumb ) ]]; then
  export TERM=xterm-256color
fi
typeset -g _shared_zsh=/usr/local/share/apex-zsh
if [[ -t 1 && $TERM != dumb && -z ${ZSH_EXECUTION_STRING:-} ]]; then
  figlet -d "$_shared_zsh" -f dosrebel "${(C)USERNAME}" | lolcat
fi
HISTFILE=$HOME/.zsh_history
HISTSIZE=50000
SAVEHIST=25000
setopt sharehistory histignorealldups histignorespace histreduceblanks autocd auto_pushd pushdignoredups interactivecomments
bindkey -e
autoload -Uz compinit
compinit -i -d "$HOME/.zcompdump"
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
[[ -o zle ]] && (( $+commands[fzf] )) && source <(fzf --zsh)
source "$_shared_zsh/zsh-autopair/autopair.plugin.zsh"
source "$_shared_zsh/zsh-autosuggestions/zsh-autosuggestions.zsh"
source "$_shared_zsh/zsh-history-substring-search/zsh-history-substring-search.zsh"
bindkey '^[[A' history-substring-search-up
bindkey '^[[B' history-substring-search-down
typeset -g GITSTATUS_CACHE_DIR="$_shared_zsh"
source "$_shared_zsh/powerlevel10k/powerlevel10k.zsh-theme"
source "$_shared_zsh/prompt.zsh"
if [[ $USERNAME == ai-dev ]]; then
  typeset -g POWERLEVEL9K_OS_ICON_CONTENT_EXPANSION='󰚩 %n'
  p10k reload
elif [[ $USERNAME == ai-bot ]]; then
  typeset -g POWERLEVEL9K_OS_ICON_CONTENT_EXPANSION=' %n'
  p10k reload
fi
[[ ! -r "$_shared_zsh/common.zsh" ]] || source "$_shared_zsh/common.zsh"
if [[ $USERNAME == ai-dev && -r "$_shared_zsh/development.zsh" ]]; then
  source "$_shared_zsh/development.zsh"
fi
source "$_shared_zsh/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
