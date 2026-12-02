# Inline history stepping backed by zhist (sourced by misc/zhist.nix).
#   Up / Down            step through commands run in the current directory
#   Ctrl-Up / Ctrl-Down  step through commands from every directory
# Whatever is typed before the first press is used as a prefix filter.
# Down past the newest entry restores the original line. Ctrl-R = fzf picker.

typeset -ga _zh_ids _zh_cmds
typeset -g _zh_mode="" _zh_orig="" _zh_pos=0

# Build the (deduplicated, newest-first) match list for the given mode.
_zh_load() {
  local mode=$1 line
  local -a args rows
  [[ $mode == dir ]] && args=(-dir "$PWD")
  # zhist list: id \t duration \t age \t command (ANSI-colored, newest first).
  # awk strips colors, prefix-filters and dedupes; prefix via ENVIRON so
  # backslashes stay literal.
  rows=("${(@f)$(zhist list $args | ZH_PREFIX=$2 awk -F'\t' '
    { gsub(/\033\[[0-9;]*m/, "")
      c = $4; for (i = 5; i <= NF; i++) c = c "\t" $i
      if (index(c, ENVIRON["ZH_PREFIX"]) == 1 && !seen[c]++) print $1 "\t" c }')}")
  _zh_mode=$mode _zh_pos=0 _zh_ids=() _zh_cmds=()
  for line in $rows; do
    [[ -n $line ]] || continue
    _zh_ids+=${line%%$'\t'*}
    _zh_cmds+=${line#*$'\t'}
  done
}

_zh_show() {
  if (( _zh_pos == 0 )); then
    BUFFER=$_zh_orig
  elif [[ ${_zh_cmds[_zh_pos]} == *' ⏎' ]]; then
    BUFFER=$(zhist get -id ${_zh_ids[_zh_pos]})   # multi-line: fetch full text
  else
    BUFFER=${_zh_cmds[_zh_pos]}
  fi
  CURSOR=${#BUFFER}
  # Hide any autosuggestion. zsh-autosuggestions ignores widgets whose names
  # start with "_", so it never wraps (or clears for) these widgets itself.
  POSTDISPLAY=
}

_zh_up() {
  local mode=dir
  [[ $WIDGET == *global ]] && mode=global
  # Inside a multi-line buffer, plain Up moves between lines as usual.
  if [[ $mode == dir && $LBUFFER == *$'\n'* ]]; then
    zle up-line
    return
  fi
  if [[ $LASTWIDGET != _zh_(up|down)_* ]]; then
    _zh_orig=$BUFFER
    _zh_load $mode "$_zh_orig"
  elif [[ $_zh_mode != $mode ]]; then
    _zh_load $mode "$_zh_orig"   # switched dir<->global mid-browse
  fi
  if (( _zh_pos >= ${#_zh_ids} )); then
    zle beep
    return
  fi
  (( _zh_pos++ ))
  _zh_show
}

_zh_down() {
  if [[ $LASTWIDGET != _zh_(up|down)_* ]] || (( _zh_pos == 0 )); then
    if [[ $RBUFFER == *$'\n'* ]]; then zle down-line; else zle beep; fi
    return
  fi
  (( _zh_pos-- ))
  _zh_show
}

zle -N _zh_up_dir _zh_up
zle -N _zh_up_global _zh_up
zle -N _zh_down_dir _zh_down
zle -N _zh_down_global _zh_down

bindkey '^[[A' _zh_up_dir;          bindkey '^[OA' _zh_up_dir
bindkey '^[[B' _zh_down_dir;        bindkey '^[OB' _zh_down_dir
bindkey '^[[1;5A' _zh_up_global;    bindkey '^[[1;5B' _zh_down_global
