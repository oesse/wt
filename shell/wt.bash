# wt wrapper for bash. Source this file, then use `wt` as usual.
wt() {
  local out rc
  out=$(command wt "$@")
  rc=$?
  if [ "$rc" -eq 0 ] && [ -n "$out" ] && [ -d "$out" ]; then
    builtin cd -- "$out" || return $?
    return 0
  fi
  if [ -n "$out" ]; then
    printf '%s\n' "$out"
  fi
  return "$rc"
}
