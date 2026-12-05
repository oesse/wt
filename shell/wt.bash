# wt wrapper for bash. Source this file, then use `wt` as usual.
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
    printf '%s\n' "$out"
  fi
  return "$rc"
}

# Complete the first argument of wt and the target of wt rm. `command wt`
# keeps the wrapper's directory-changing behavior out of completion.
_wt() {
  local cur prev kind output
  cur=${COMP_WORDS[COMP_CWORD]}
  prev=${COMP_WORDS[COMP_CWORD-1]}

  if [ "$prev" = "--base" ]; then
    COMPREPLY=()
    return 0
  fi

  kind=name
  if [ "${COMP_WORDS[1]:-}" = "rm" ] && [ "$COMP_CWORD" -ge 2 ]; then
    kind=rm
  fi

  output=$(command wt --complete "$kind" 2>/dev/null)
  COMPREPLY=( $(compgen -W "$output" -- "$cur") )
}

complete -F _wt wt
