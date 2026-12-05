# wt wrapper for zsh. Source this file, then use `wt` as usual.
wt() {
  local out rc
  out=$(command wt "$@")
  rc=$?
  if [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; then
    if [ -n "$out" ] && [ -d "$out" ]; then
      builtin cd -- "$out" || return $?
      return "$rc"
    fi
  fi
  if [ -n "$out" ]; then
    print -r -- "$out"
  fi
  return "$rc"
}

# Complete the first argument of wt and the target of wt rm. `command wt`
# keeps the wrapper's directory-changing behavior out of completion.
_wt() {
  if (( CURRENT >= 2 )) && [[ ${words[CURRENT-1]} == --base ]]; then
    return 0
  fi

  local kind=name output
  if (( CURRENT >= 3 )) && [[ ${words[2]} == rm ]]; then
    kind=rm
  fi

  output=$(command wt --complete "$kind" 2>/dev/null)
  [[ -n $output ]] || return 0

  local -a candidates
  candidates=("${(@f)output}")
  compadd -- "${candidates[@]}"
}

if (( $+functions[compdef] )); then
  compdef _wt wt
fi
