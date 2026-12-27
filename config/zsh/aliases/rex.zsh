# Rex session manager. Keep r (Zsh history replay) and rex itself available.
_rx_session() {
  emulate -L zsh
  setopt pipefail
  local rows
  rows=$(command rex ls --json | jq -r '.sessions[]? | [.session_id, .label] | @tsv') || return 1
  [[ -n $rows ]] || { print -u2 "No Rex sessions."; return 1; }
  print -r -- "$rows" | fzf --no-preview --no-multi --height=20 --layout=reverse --border \
    --delimiter=$'\t' --with-nth=2,1 --prompt="$1 › " | cut -f1
}

_rx_action() {
  emulate -L zsh
  local action=$1 name=$2 dir=${3:-$PWD} id reply repo
  local base=${REX_REPO_ROOT:-${TMUX_REPO_ROOT:-$HOME/Apex}}
  case $action in
    new|repo)
      if [[ $action == repo ]]; then
        [[ -d $base ]] || { print -u2 "Missing repository directory: $base"; return 1; }
        repo=$(find -H "$base" -maxdepth 4 -name .git -prune -printf '%h\n' |
          fzf --height=20 --layout=reverse --border --no-preview --no-multi --prompt='Repository › ') || return 1
        dir=$repo
      fi
      [[ -d $dir ]] || { print -u2 "Missing directory: $dir"; return 1; }
      if [[ -z $name ]]; then
        read -r "name?Session name [${dir:t}]: " || return 1
        name=${name:-${dir:t}}
      fi
      [[ $name != -* ]] || { print -u2 'Choose a name without a leading dash.'; return 1; }
      command rex new "$name" --cwd "${dir:A}" ;;
    ls|list) command rex ls ;;
    inspect|rename|kill)
      id=$name
      [[ -n $id ]] || id=$(_rx_session "${(C)action} session") || return 1
      case $action in
        inspect)
          command rex session inspect -- "$id" || return 1
          if [[ -n $(command rex window ls --session "$id" -q) ]]; then
            command rex capture --session "$id" --trim | tail -25
          fi ;;
        rename)
          reply=$3
          [[ -n $reply ]] || read -r 'reply?New session name: ' || return 1
          [[ -n $reply ]] && command rex session rename -- "$id" "$reply" ;;
        kill)
          id=$(command rex session inspect --json -- "$id" | jq -er '.session_id') || return 1
          command rex session inspect "$id" || return 1
          read -r 'reply?End this session and all its programs? [y/N] ' || return 1
          if [[ $reply == [yY] ]]; then command rex kill "$id"; fi ;;
      esac ;;
    *) print 'rx [new [name [dir]] | repo | ls | inspect [session] | rename [session [name]] | kill [session]]' ;;
  esac
}

rx() {
  emulate -L zsh
  if (( $# )); then _rx_action "$@"; return $?; fi
  local -a actions=(new inspect ls repo rename kill quit)
  local -a labels=('New Session' 'Inspect Session' 'List Sessions' 'New Session for Repo' 'Rename Session' 'Kill Session' 'Quit')
  local -a icons=(󰐕 󰆍 󰒓 󰉋 󰏫 󰗼 󰅙)
  local -a colors=(80 114 221 75 221 203 208)
  local i choice pause
  while true; do
    choice=$(for i in {1..7}; do
      printf '%s\t\033[38;5;%sm%s\033[0m \033[38;5;141m%s\033[0m\n' "$actions[i]" "$colors[i]" "$icons[i]" "$labels[i]"
    done | fzf --no-preview --ansi --no-multi --height=20 --layout=reverse --border \
      --delimiter=$'\t' --with-nth=2 --prompt='REX › ') || return 0
    choice=${choice%%$'\t'*}
    [[ $choice != quit && -n $choice ]] || return 0
    _rx_action "$choice"
    read -k 1 -r 'pause?Press Enter to continue or q to quit...' || return 0
    print
    [[ $pause != [qQ] ]] || return 0
  done
}
