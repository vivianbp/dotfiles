# Ephemeral Claude sessions: `haiku|sonnet|opus [prompt...]` opens claude in ~/projects/purge (scratch dir).
# Runs in a subshell (caller's cwd unchanged); no tmux, no claude-tmux registry, independent of `cc`.
# To remove: delete this file and the `source` line in ~/.zshrc (optionally ~/projects/purge too).
_ce_run() {
  local model=$1; shift
  if [[ $1 == -h || $1 == --help ]]; then
    echo "$model [prompt...]  Open a throwaway claude --model $model session in ~/projects/purge (nothing kept)."
    return 0
  fi
  ( mkdir -p ~/projects/purge && cd ~/projects/purge && claude --model "$model" "$@" )
}
haiku()  { _ce_run haiku  "$@"; }
sonnet() { _ce_run sonnet "$@"; }
opus()   { _ce_run opus   "$@"; }
