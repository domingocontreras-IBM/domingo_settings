# nv: one nvim per tmux session.
#
#   nv              open nvim (or jump to the one already running in this session)
#   nv file ...     open the files in this session's nvim and jump to its pane
#   nv .            same, with the file explorer
#
# Outside tmux, nv behaves exactly like nvim.
# Sourced from ~/.zshrc (added by ~/Github/v2/install.sh).

_nv_socket() {
  local session dir sock
  session=$(tmux display-message -p '#S' 2>/dev/null) || return 1
  session=${session//[^A-Za-z0-9_-]/_}
  dir=${NV_SOCKET_DIR:-${TMPDIR:-/tmp}}
  sock="${dir%/}/nvim-v2-${session[1,24]}.sock"
  # macOS limits socket paths to 104 characters
  (( ${#sock} > 100 )) && sock="/tmp/nvim-v2-${USER}-${session[1,24]}.sock"
  print -r -- "$sock"
}

nv() {
  if [[ -z $TMUX ]]; then
    command nvim "$@"
    return
  fi

  local sock
  sock=$(_nv_socket) || { command nvim "$@"; return; }

  if [[ -S $sock ]] && command nvim --headless --server "$sock" --remote-expr '1' >/dev/null 2>&1; then
    if (( $# > 0 )); then
      local -a files
      local f
      for f in "$@"; do files+=("${f:a}"); done # absolute paths
      command nvim --headless --server "$sock" --remote "${files[@]}"
    fi
    local pane
    pane=$(command nvim --headless --server "$sock" --remote-expr 'get(g:, "nv_tmux_pane", "")' 2>/dev/null)
    if [[ -n $pane ]]; then
      tmux select-window -t "$pane" 2>/dev/null
      tmux select-pane -t "$pane" 2>/dev/null
    fi
    return 0
  fi

  [[ -e $sock ]] && rm -f "$sock" # left over from an nvim that exited
  command nvim --listen "$sock" "$@"
}
