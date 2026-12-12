
# ── Environment ───────────────────────────────────────────────────────────────
export EDITOR="nano"
export VISUAL="code --wait"

# RVM (keep last so it wins over system ruby)
export PATH="$PATH:$HOME/.rvm/bin"

# ── History ───────────────────────────────────────────────────────────────────
setopt HIST_IGNORE_SPACE      # commands prefixed with a space are not saved
setopt HIST_REDUCE_BLANKS     # strip extra whitespace before saving
setopt HIST_VERIFY            # expand history substitution before executing
setopt EXTENDED_HISTORY       # save timestamp + duration in history file
setopt INC_APPEND_HISTORY     # append immediately, not on shell exit
setopt NO_SHARE_HISTORY       # don't merge history across sessions (required for folder-scoped history)

# ── Completion ────────────────────────────────────────────────────────────────
zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path "${XDG_CACHE_HOME:-$HOME/.cache}/zsh/compcache"

# ── Shell behaviour ───────────────────────────────────────────────────────────
setopt AUTO_CD                # type a directory name to cd into it
setopt PUSHD_IGNORE_DUPS      # no duplicate entries in the dir stack
setopt NO_NOMATCH             # don't error on unmatched globs, pass them through
setopt INTERACTIVE_COMMENTS   # allow # comments in interactive shells

# Bracketed paste — remove this line if you see literal escape sequences on paste
unset zle_bracketed_paste

# ── Aliases: system ───────────────────────────────────────────────────────────
alias df='df -h'
alias jour='journalctl -ef'
alias feh='feh -F -. -Z'


# ── Script: move file with date ───────────────────────────────────────────────
cpd() {
  local src="${1%/}" dest="${2:-.}"
  local stamp=$(date +%F_%H%M%S)            # date and time
  local name="${src##*/}"
  local base="${name%.*}" ext=""
  [[ "$name" == *.* && "$name" != .* ]] && ext=".${name##*.}"
  [[ "$name" != *.* || "$name" == .* ]] && base="$name"
  mkdir -p "$dest" && cp -a "$src" "$dest/${base}.${stamp}.bak${ext}"
}

# ── Aliases: NixOS ────────────────────────────────────────────────────────────
alias nixswitch='sudo nixos-rebuild --flake /home/vboysepe/.config/nixos switch'
alias nixtest='sudo nixos-rebuild --flake /home/vboysepe/.config/nixos test'
alias nixupdate='cpd /home/vboysepe/.config/nixos/flake.lock /home/vboysepe/.config/nixos/lockfiles/ && sudo nix flake update --flake /home/vboysepe/.config/nixos'
alias nixupgrade='nixupdate && nixswitch && uptime'
alias nixpurge='sudo nix-collect-garbage --delete-older-than 3d'
alias nixgens='sudo nix-env -p /nix/var/nix/profiles/system --list-generations'

# ── Aliases: dotfile config ───────────────────────────────────────────────────
# Bare-repo git wrapper for dotfiles tracked in ~/.cfg
alias config='/run/current-system/sw/bin/git --git-dir=$HOME/.cfg/ --work-tree=$HOME'

# Fast completion for config: set git dir env vars so _git doesn't scan $HOME for files
_config_complete() {
  local -x GIT_DIR="$HOME/.cfg"
  local -x GIT_WORK_TREE="$HOME"
  _git
}
compdef _config_complete config

# Convenience shortcuts for opening NixOS configs in editors
alias chpkg='${EDITOR:-nano} ~/.config/nixos/programs.nix'
alias chcfg='${EDITOR:-nano} ~/.config/nixos/configuration.nix'
alias confignix='GIT_WORK_TREE=$HOME GIT_DIR=$HOME/.cfg code ~/.config/nixos'
alias configcode='GIT_WORK_TREE=$HOME GIT_DIR=$HOME/.cfg code ~/.config'

# ── Functions ─────────────────────────────────────────────────────────────────

# Create a directory and cd into it
mkcd() { mkdir -p "$1" && cd "$1" }

# Quick nix shell with a package (e.g. nixrun cowsay)
nixrun() { nix shell "nixpkgs#$1" --command "${@:2:-${1}}" }

# Show which nix package provides a binary
nixfind() { nix-locate --whole-name --top-level "bin/$1" }

# Turn off mouse tracking before each prompt (recovers from failed ssh sessions)
precmd() { printf '\e[?1000l\e[?1002l\e[?1003l\e[?1006l' }

# ── Folder-specific history ───────────────────────────────────────────────────
# Directories that get their own isolated history file
FOLDER_HISTORY_DIRS=(
  "/home/vboysepe/baseball-tracker"
  "/home/vboysepe/.config/nixos"
  "/home/vboysepe/.config"
)

chpwd() {
  # Save and pop the current history stack entry before switching
  fc -P 2>/dev/null

  for dir in $FOLDER_HISTORY_DIRS; do
    if [[ "$PWD" == "$dir" || "$PWD" == "$dir/"* ]]; then
      HISTFILE="$dir/.zsh_history"
      fc -p "$HISTFILE"
      return
    fi
  done

  # Default history when outside all watched folders
  HISTFILE="$HOME/.zsh_history"
  fc -p "$HISTFILE"
}

# ── Claude + tmux ─────────────────────────────────────────────────────────────
# One tmux session ("claude"), one window (tab) per project dir. Dirs with a live
# Claude are recorded in a registry so `ccall` can bring them all back after a
# reboot / tmux kill-server. Run `cchelp` (or any command with --help) for docs.
_CC_REG="${XDG_STATE_HOME:-$HOME/.local/state}/claude-tmux/dirs"
_CC_SESSION=claude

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

ccr() {
  [[ $1 == -h || $1 == --help ]] && { _cc_usage ccr; return 0; }
  cc --resume "$@"
}

ccall() {
  [[ $1 == -h || $1 == --help ]] && { _cc_usage ccall; return 0; }
  [[ -s $_CC_REG ]] || { echo "ccall: nothing registered (no Claude windows were running)"; return 0; }
  local d n=0
  for d in "${(@f)$(<$_CC_REG)}"; do
    [[ -d $d ]] || { echo "skip (missing): $d"; continue; }
    [[ -n $(_cc_find "$d") ]] && continue
    _cc_open "$d" 0 "$(_cc_cmd "$d" "claude --continue || claude")"
    (( n++ ))
  done
  echo "ccall: restored $n window(s)"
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
alias tka='tmux kill-server'

_tm_sessions() { compadd -- ${(f)"$(tmux list-sessions -F '#S' 2>/dev/null)"} }
compdef _tm_sessions tm tk

export PATH=/home/vboysepe/.local/bin:$PATH



if [ "$PWD" = "$HOME/.config/nixos" ]; then
    export GIT_DIR="$HOME/.cfg"
    export GIT_WORK_TREE="$HOME"
fi
export ZSHRC=yes
# echo "Welcome to $(hostname)!"
