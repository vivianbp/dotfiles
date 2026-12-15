# ── Claude + tmux ─────────────────────────────────────────────────────────────
# One tmux session ("claude"), one window (tab) per project dir. Dirs with a live
# Claude are recorded in a registry so `ccall` can bring them all back after a
# reboot / tmux kill-server. Run `cchelp` (or any command with --help) for docs.
_CC_REG="${XDG_STATE_HOME:-$HOME/.local/state}/claude-tmux/dirs"
_CC_SESSION=claude
_CC_LAST="${_CC_REG:h}/last"   # latest snapshot of live tabs (overwritten, no history)

_cc_usage() {
  case "$1" in
    tm) cat <<'EOT'
tm [name]        Attach to tmux session NAME (default: current dir name), creating
                 it if needed. Inside tmux it switches client instead of nesting.
  e.g. tm        tm work
EOT
    ;;
    tl) echo "tl               List tmux sessions." ;;
    tk) cat <<'EOT'
tk [name]        Kill tmux session NAME (default: current dir name).
EOT
    ;;
    cc) cat <<'EOT'
cc [claude args] Run claude in a new window of the shared 'claude' tmux session,
                 named after the current dir. If this dir already has a window,
                 jump to it. The dir is registered so `ccall` can restore it.
  e.g. cc        cc --model opus
EOT
    ;;
    ccr) cat <<'EOT'
ccr              Like cc, but starts `claude --resume` (conversation picker).
EOT
    ;;
    ccall) cat <<'EOT'
ccall            Restore every registered dir (live Claude at last shutdown) as a
                 window in the 'claude' session, each running `claude --continue`
                 (falls back to a fresh claude). Skips dirs that already have a
                 window or no longer exist, then attaches. Good after a reboot
                 or over ssh on kerrigan.
  ccall -d       restore but don't attach
EOT
    ;;
    ccfix) cat <<'EOT'
ccfix [-f] [-n]  Recover from broken tmux: snapshot live tabs, kill a hung server
                 and stale socket, then rebuild every tab via ccall.
                 -f restart even if tmux looks healthy; -n don't attach.
                 Must be run outside tmux (fresh terminal or ssh).
EOT
    ;;
    ccls) cat <<'EOT'
ccls             List registered dirs and whether each has a live window.
EOT
    ;;
    *) cat <<'EOT'
Claude + tmux commands (each also accepts -h/--help):
  cc [args]   claude in a tab of the shared 'claude' session (one tab per dir)
  ccr         same, with --resume picker
  ccall [-d]  restore all tabs that were running at last shutdown (--continue)
  ccls        list registered dirs / live status
  ccfix [-f]  recover from a hung/broken tmux and rebuild all tabs
  cc-snapshot save live tabs now (also runs hourly via systemd, latest only)
  tm [name]   attach/create a plain tmux session (default: dir name)
  tl          list tmux sessions
  tk [name]   kill a tmux session
  cchelp      this overview

tmux keys (prefix = Ctrl-b):  c new tab · n/p next/prev tab · 1-9 jump to tab
  | split right · - split down · d detach · r reload config · [ scroll/copy
  w tab/session tree · s session list · $ rename session · , rename tab
Registry: ~/.local/state/claude-tmux/dirs   Config: ~/.config/tmux/tmux.conf
EOT
    ;;
  esac
}
cchelp() { _cc_usage; }

# Print window id of the claude-session window registered for dir $1 (if any)
_cc_find() {
  tmux list-windows -t "$_CC_SESSION" -F '#{window_id} #{@ccdir}' 2>/dev/null \
    | awk -v d="$1" '{ id=$1; $1=""; sub(/^ /,""); if ($0==d) { print id; exit } }'
}

# _cc_open <dir> <attach:1|0> <command string>
_cc_open() {
  local dir="$1" attach="$2" cmd="$3" id
  id=$(_cc_find "$dir")
  if [[ -z $id ]]; then
    if tmux has-session -t "$_CC_SESSION" 2>/dev/null; then
      id=$(tmux new-window -d -P -F '#{window_id}' -t "$_CC_SESSION:" -c "$dir" -n "${dir:t}" "$cmd")
    else
      tmux new-session -d -s "$_CC_SESSION" -c "$dir" -n "${dir:t}" "$cmd"
      id=$(tmux list-windows -t "$_CC_SESSION" -F '#{window_id}' | head -n1)
    fi
    tmux set-option -w -t "$id" @ccdir "$dir"
  fi
  (( attach )) || return 0
  tmux select-window -t "$id"
  if [[ -n $TMUX ]]; then tmux switch-client -t "$id"
  else tmux attach-session -t "$_CC_SESSION"; fi
}

# Build the window command: register-aware wrapper around claude
_cc_cmd() {   # _cc_cmd <dir> <shell-snippet running claude>
  local f="$_CC_REG"
  print -r -- "$2; grep -vxF -- ${(q)1} ${(q)f} > ${(q)f}.tmp; mv ${(q)f}.tmp ${(q)f}"
}

_cc_register() {
  mkdir -p "${_CC_REG:h}"; touch "$_CC_REG"
  grep -qxF -- "$1" "$_CC_REG" || print -r -- "$1" >> "$_CC_REG"
}

cc() {
  [[ $1 == -h || $1 == --help ]] && { _cc_usage cc; return 0; }
  local dir="$PWD"
  _cc_register "$dir"
  _cc_open "$dir" 1 "$(_cc_cmd "$dir" "claude ${(j: :)${(q)@}}")"
}

ccd() {
  (cd "$1" && shift && cc "$@")
}

ccdd() {
  local dir="${1:a}"; shift
  [[ -d $dir ]] || { echo "ccdd: no such dir: $dir"; return 1; }
  _cc_register "$dir"
  _cc_open "$dir" 0 "$(_cc_cmd "$dir" "claude ${(j: :)${(q)@}}")"
  echo "ccdd: started $dir"
}

ccr() {
  [[ $1 == -h || $1 == --help ]] && { _cc_usage ccr; return 0; }
  cc --resume "$@"
}

ccall() {
  [[ $1 == -h || $1 == --help ]] && { _cc_usage ccall; return 0; }
  local d n=0
  typeset -aU want
  [[ -s $_CC_REG ]] && want+=("${(@f)$(<$_CC_REG)}")
  [[ -s $_CC_LAST ]] && want+=("${(@f)$(<$_CC_LAST)}")
  (( ${#want} )) || { echo "ccall: nothing registered (no Claude windows were running)"; return 0; }
  for d in $want; do
    [[ -d $d ]] || { echo "skip (missing): $d"; continue; }
    [[ -n $(_cc_find "$d") ]] && continue
    _cc_open "$d" 0 "$(_cc_cmd "$d" "claude --continue || claude")"
    (( n++ ))
  done
  echo "ccall: restored $n window(s)"
  command rm -f "$_CC_LAST"
  [[ $1 == -d ]] && return 0
  tmux has-session -t "$_CC_SESSION" 2>/dev/null || return 0
  if [[ -n $TMUX ]]; then tmux switch-client -t "$_CC_SESSION"
  else tmux attach-session -t "$_CC_SESSION"; fi
}

ccls() {
  [[ $1 == -h || $1 == --help ]] && { _cc_usage ccls; return 0; }
  [[ -s $_CC_REG ]] || { echo "(registry empty)"; return 0; }
  local d
  for d in "${(@f)$(<$_CC_REG)}"; do
    if [[ -n $(_cc_find "$d") ]]; then print -r -- "live     $d"; else print -r -- "stopped  $d"; fi
  done
}

tm() {
  [[ $1 == -h || $1 == --help ]] && { _cc_usage tm; return 0; }
  local name="${1:-${PWD:t}}"
  if [[ -n $TMUX ]]; then
    tmux has-session -t "=$name" 2>/dev/null || tmux new-session -d -s "$name" -c "$PWD"
    tmux switch-client -t "=$name"
  else
    tmux new-session -A -s "$name" -c "$PWD"
  fi
}
tl() { [[ $1 == -h || $1 == --help ]] && { _cc_usage tl; return 0; }; tmux list-sessions; }
tk() {
  [[ $1 == -h || $1 == --help ]] && { _cc_usage tk; return 0; }
  tmux kill-session -t "=${1:-${PWD:t}}"
}
# Snapshot the live Claude tabs to $_CC_LAST (overwrites the previous snapshot).
# Never overwrites with an empty list, so a dead tmux can't erase the last good one.
cc-snapshot() {
  local out; out=$(timeout 5 tmux list-windows -t "$_CC_SESSION" -F '#{@ccdir}' 2>/dev/null | awk 'NF') || return 0
  [[ -n $out ]] || return 0
  mkdir -p "${_CC_LAST:h}"
  print -r -- "$out" > "$_CC_LAST.tmp" && mv "$_CC_LAST.tmp" "$_CC_LAST"
}

# Recover from a broken tmux: snapshot, kill hung server/stale socket, rebuild tabs.
# pids of the tmux server listening on socket $1 (only that one, never other servers)
_cc_server_pids() {
  ss -xlpnH 2>/dev/null | awk -v s="$1" '$5==s && match($0,/pid=[0-9]+/) { print substr($0,RSTART+4,RLENGTH-4) }'
}

ccfix() {
  [[ $1 == -h || $1 == --help ]] && { _cc_usage ccfix; return 0; }
  local force=0 attach=1 a
  for a in "$@"; do case $a in -f) force=1;; -n) attach=0;; esac; done
  if [[ -n $TMUX ]]; then
    echo "ccfix: you're inside tmux; run this from a fresh terminal/ssh (it kills the server):"
    echo "  zsh -ic ccfix"; return 1
  fi
  local sock="${TMUX_TMPDIR:-/tmp}/tmux-$UID/default" pids
  pids=(${(f)"$(_cc_server_pids "$sock")"})
  if (( ${#pids} )); then
    if timeout 3 tmux list-sessions >/dev/null 2>&1; then
      echo "ccfix: tmux server is responsive"
      cc-snapshot && echo "ccfix: tab list snapshotted"
      (( force )) || { echo "ccfix: healthy; use 'ccfix -f' to restart it anyway"; return 0; }
    else
      echo "ccfix: tmux server (pid ${pids}) is not responding"
    fi
    timeout 3 tmux kill-server 2>/dev/null; sleep 0.5
    pids=(${(f)"$(_cc_server_pids "$sock")"})
    if (( ${#pids} )); then
      echo "ccfix: killing tmux server pid ${pids}"
      kill $pids 2>/dev/null; sleep 1
      pids=(${(f)"$(_cc_server_pids "$sock")"})
      (( ${#pids} )) && kill -9 $pids 2>/dev/null
      sleep 0.3
    fi
  else
    echo "ccfix: no tmux server listening on $sock"
  fi
  if [[ -S $sock ]] && ! (( ${#$(_cc_server_pids "$sock")} )); then
    echo "ccfix: removing stale socket $sock"; command rm -f "$sock"
  fi
  if (( attach )); then ccall; else ccall -d; fi
}

alias tka='tmux kill-server'

_tm_sessions() { compadd -- ${(f)"$(tmux list-sessions -F '#S' 2>/dev/null)"} }
(( $+functions[compdef] )) && compdef _tm_sessions tm tk
return 0   # sourced via `source file && fn` in systemd; the compdef test above returns 1 under zsh -c
