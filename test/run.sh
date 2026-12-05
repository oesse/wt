#!/bin/sh
# Black-box tests for wt at the shell seam: source the real wrapper in a
# fresh zsh/bash, run against a temporary HOME and temporary repositories,
# and assert only observable behavior.

set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
BIN_DIR="$ROOT/bin"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/wt-test.XXXXXX")
cleanup() { rm -rf "$TMP_ROOT"; }
trap cleanup EXIT HUP INT TERM

SHELLS=${WT_TEST_SHELLS:-"zsh bash"}
WANT="$*"

PASS=0
FAIL=0
CURRENT=""
TEST_TEST_FAILED=0

should_run() {
  [ -z "$WANT" ] && return 0
  for w in $WANT; do [ "$w" = "$1" ] && return 0; done
  return 1
}

test_fail() {
  TEST_FAILED=1
  printf '# FAIL %s [%s]: %s\n' "$CURRENT" "${TEST_SHELL:-?}" "$1" >&2
  if [ "$#" -ge 3 ]; then
    printf '#   expected: %s\n#   actual:   %s\n' "$2" "$3" >&2
  fi
}

assert_status() {
  [ "$STATUS" = "$1" ] || test_fail "exit status" "$1" "$STATUS"
}

assert_eq() {
  [ "$2" = "$3" ] || test_fail "$1" "$2" "$3"
}

assert_file_eq() {
  actual=$(cat "$2" 2>/dev/null || true)
  [ "$actual" = "$1" ] || test_fail "$3" "$1" "$actual"
}

assert_file_contains() {
  grep -Fq -- "$1" "$2" 2>/dev/null || test_fail "$3" "contains: $1" "$(cat "$2" 2>/dev/null)"
}

assert_file_empty() {
  [ ! -s "$2" ] || test_fail "$3" "empty" "$(cat "$2" 2>/dev/null)"
}

assert_file_exists() {
  { [ -e "$1" ] || [ -L "$1" ]; } || test_fail "$2" "exists: $1" "missing"
}

assert_file_missing() {
  if [ -e "$1" ] || [ -L "$1" ]; then
    test_fail "$2" "missing: $1" "exists"
  fi
}

assert_line() {
  grep -Fqx -- "$1" "$2" 2>/dev/null || test_fail "$3" "line: $1" "missing"
}

assert_no_line() {
  grep -Fqx -- "$1" "$2" 2>/dev/null && test_fail "$3" "no line: $1" "present"
}

assert_line_count() {
  actual=$(grep -Fxc -- "$1" "$2" 2>/dev/null || true)
  [ "$actual" = "$3" ] || test_fail "$4" "$1 x$3" "$1 x$actual"
}

assert_branch_exists() {
  git -C "$1" show-ref --verify --quiet "refs/heads/$2" \
    || test_fail "${3:-branch $2 exists}" "branch $2 exists" "missing"
}

assert_branch_missing() {
  git -C "$1" show-ref --verify --quiet "refs/heads/$2" \
    && test_fail "${3:-branch $2 missing}" "branch $2 missing" "exists"
}

assert_registered() {
  git -C "$1" worktree list --porcelain | grep -Fqx "worktree $2" \
    || test_fail "${3:-registered: $2}" "registered: $2" "$(git -C "$1" worktree list --porcelain)"
}

assert_not_registered() {
  git -C "$1" worktree list --porcelain | grep -Fqx "worktree $2" \
    && test_fail "${3:-not registered: $2}" "not registered: $2" "registered"
}

real() {
  (cd "$1" 2>/dev/null && pwd -P) || printf '%s\n' "$1"
}

stdout_line() {
  sed -n "$1p" "$STDOUT"
}

make_repo() {
  d=$1
  branch=${2:-main}
  mkdir -p "$d"
  git -C "$d" init -q -b "$branch"
  git -C "$d" config user.name Test
  git -C "$d" config user.email test@example.com
  printf 'initial\n' >"$d/file.txt"
  git -C "$d" add file.txt
  git -C "$d" commit -q -m initial
}

add_origin() {
  repo=$1
  git init -q --bare "$WORK/origin.git"
  git -C "$repo" remote add origin "$WORK/origin.git"
  git -C "$repo" push -q -u origin "$(git -C "$repo" symbolic-ref --short HEAD)"
}

run_wt() {
  dir=$1
  shift
  STDOUT="$WORK/stdout"
  STDERR="$WORK/stderr"
  STATUS_FILE="$WORK/status"
  CWD_FILE="$WORK/cwd"
  : >"$STDOUT"
  : >"$STDERR"
  : >"$STATUS_FILE"
  : >"$CWD_FILE"

  if [ "$TEST_SHELL" = "zsh" ]; then
    wrapper=${WT_WRAPPER_OVERRIDE:-"$ROOT/shell/wt.zsh"}
    (
      cd -P "$dir" || exit 99
      PATH="$BIN_DIR:$PATH" \
      HOME="${HOME_OVERRIDE:-$HOME_DIR}" \
      XDG_CONFIG_HOME="$HOME_DIR/.config" \
      GIT_CONFIG_GLOBAL="$HOME_DIR/.gitconfig" \
      GIT_CONFIG_SYSTEM=/dev/null \
      GIT_CONFIG_NOSYSTEM=1 \
      GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com \
      GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com \
      WT_CWD_FILE="$CWD_FILE" \
        zsh -f -c 'source "$1" || exit 98; shift; wt "$@"; st=$?; pwd -P >"$WT_CWD_FILE"; exit $st' \
        wt "$wrapper" "$@"
    ) >"$STDOUT" 2>"$STDERR"
  else
    wrapper=${WT_WRAPPER_OVERRIDE:-"$ROOT/shell/wt.bash"}
    (
      cd -P "$dir" || exit 99
      PATH="$BIN_DIR:$PATH" \
      HOME="${HOME_OVERRIDE:-$HOME_DIR}" \
      XDG_CONFIG_HOME="$HOME_DIR/.config" \
      GIT_CONFIG_GLOBAL="$HOME_DIR/.gitconfig" \
      GIT_CONFIG_SYSTEM=/dev/null \
      GIT_CONFIG_NOSYSTEM=1 \
      GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com \
      GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com \
      WT_CWD_FILE="$CWD_FILE" \
        bash --noprofile --norc -c 'source "$1" || exit 98; shift; wt "$@"; st=$?; pwd -P >"$WT_CWD_FILE"; exit $st' \
        wt "$wrapper" "$@"
    ) >"$STDOUT" 2>"$STDERR"
  fi
  STATUS=$?
  CWD=$(cat "$CWD_FILE" 2>/dev/null || true)
}

run_shell_script() {
  shell=$1
  dir=$2
  script=$3
  SHELL_OUT="$WORK/shell-out"
  SHELL_ERR="$WORK/shell-err"
  (
    cd -P "$dir" || exit 99
    export PATH="$BIN_DIR:$PATH"
    export HOME="${HOME_OVERRIDE:-$HOME_DIR}"
    export XDG_CONFIG_HOME="$HOME_DIR/.config"
    export GIT_CONFIG_GLOBAL="$HOME_DIR/.gitconfig"
    export GIT_CONFIG_SYSTEM=/dev/null
    export GIT_CONFIG_NOSYSTEM=1
    export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
    export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com
    export WT_WRAPPER="$ROOT/shell/wt.$shell"
    if [ "$shell" = "zsh" ]; then
      zsh -f -c 'eval "$1"' wt "$script"
    else
      bash --noprofile --norc -c 'eval "$1"' wt "$script"
    fi
  ) >"$SHELL_OUT" 2>"$SHELL_ERR"
  SHELL_STATUS=$?
  SHELL_OUTPUT=$(cat "$SHELL_OUT" 2>/dev/null || true)
  SHELL_ERROR=$(cat "$SHELL_ERR" 2>/dev/null || true)
}

run_test() {
  name=$1
  CURRENT=$name
  TEST_FAILED=0
  WORK="$TMP_ROOT/$name-$TEST_SHELL"
  HOME_DIR="$WORK/home"
  mkdir -p "$WORK" "$HOME_DIR"
  HOME_DIR=$(cd "$HOME_DIR" && pwd -P)
  BIN_DIR="$ROOT/bin"
  WT_WRAPPER_OVERRIDE=""
  HOME_OVERRIDE=""
  export HOME_DIR
  "test_$name"
  if [ "$TEST_FAILED" -eq 0 ]; then
    PASS=$((PASS + 1))
    printf 'ok %d - %s [%s]\n' "$PASS" "$name" "$TEST_SHELL"
  else
    FAIL=$((FAIL + 1))
    printf 'not ok - %s [%s]\n' "$name" "$TEST_SHELL"
  fi
}

# --- Listing -------------------------------------------------------------

test_list_outside_repo_errors() {
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside"
  assert_status 1
  assert_file_contains "not inside a git repository" "$STDERR" "error mentions repository"
  assert_file_empty "$STDOUT" "stdout is empty"
}

test_list_marks_current_worktree() {
  repo="$WORK/repo"
  make_repo "$repo"
  run_wt "$repo"
  assert_status 0
  assert_file_contains "* main" "$STDOUT" "current worktree is marked"
  assert_file_contains "$(real "$repo")" "$STDOUT" "main path is shown"
}

test_list_orders_main_first_then_names() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" worktree add -q -b feat/one "$WORK/extra/one" main
  run_wt "$repo"
  assert_status 0
  case "$(stdout_line 1)" in
    *main*) : ;;
    *) test_fail "main is first" "line starting with main" "$(stdout_line 1)" ;;
  esac
  case "$(stdout_line 2)" in
    *feat/one*) : ;;
    *) test_fail "named worktree second" "line containing feat/one" "$(stdout_line 2)" ;;
  esac
  assert_file_contains "$(real "$WORK/extra/one")" "$STDOUT" "plain-git worktree is listed"
}

test_list_abbreviates_home() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" worktree add -q -b x "$HOME_DIR/.worktrees/repo/x" main
  run_wt "$repo"
  assert_status 0
  assert_file_contains "~/.worktrees/repo/x" "$STDOUT" "home is abbreviated"
  if grep -Fq "$HOME_DIR/.worktrees" "$STDOUT" 2>/dev/null; then
    test_fail "full home is not shown" "no $HOME_DIR" "$(cat "$STDOUT")"
  fi
}

test_list_abbreviates_symlinked_home() {
  real_home="$WORK/real-home"
  link_home="$WORK/link-home"
  mkdir -p "$real_home"
  ln -s "$real_home" "$link_home"
  HOME_OVERRIDE="$link_home"
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" worktree add -q -b x "$link_home/.worktrees/repo/x" main
  run_wt "$repo"
  assert_status 0
  assert_file_contains "~/.worktrees/repo/x" "$STDOUT" "physical home is abbreviated"
  if grep -Fq "$(real "$link_home")/.worktrees" "$STDOUT" 2>/dev/null; then
    test_fail "physical home is not shown" "no $(real "$link_home")" "$(cat "$STDOUT")"
  fi
}

test_list_labels_detached_worktrees() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" worktree add -q --detach "$WORK/detached" main
  run_wt "$repo"
  assert_status 0
  assert_file_contains "(detached " "$STDOUT" "detached worktree has a label"
}

test_list_ls_alias() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" worktree add -q -b feat "$WORK/extra/feat" main
  run_wt "$repo"
  bare=$(cat "$STDOUT")
  run_wt "$repo" ls
  assert_status 0
  assert_eq "ls matches bare listing" "$bare" "$(cat "$STDOUT")"
}

test_list_from_subdirectory_marks_current() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" worktree add -q -b feat "$WORK/extra/feat" main
  mkdir -p "$WORK/extra/feat/sub"
  run_wt "$WORK/extra/feat/sub"
  assert_status 0
  assert_file_contains "* feat" "$STDOUT" "linked worktree is marked"
  assert_file_contains "  main" "$STDOUT" "main is not marked"
}

TEST_NAMES="list_outside_repo_errors list_marks_current_worktree list_orders_main_first_then_names list_abbreviates_home list_abbreviates_symlinked_home list_labels_detached_worktrees list_ls_alias list_from_subdirectory_marks_current"

# --- Creation ------------------------------------------------------------

test_create_new_branch_from_default() {
  repo="$WORK/repo"
  make_repo "$repo"
  target="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  assert_status 0
  assert_eq "cwd is the target" "$(real "$target")" "$CWD"
  assert_branch_exists "$repo" feat
  assert_registered "$repo" "$(real "$target")"
  assert_file_exists "$target/file.txt" "target is populated"
  assert_eq "branch starts at default branch" \
    "$(git -C "$repo" rev-parse main)" "$(git -C "$repo" rev-parse feat)"
  assert_file_contains "created branch" "$STDERR" "creation is reported"
}

test_create_is_idempotent() {
  repo="$WORK/repo"
  make_repo "$repo"
  target="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  assert_status 0
  run_wt "$repo" feat
  assert_status 0
  assert_eq "cwd is the existing target" "$(real "$target")" "$CWD"
  count=$(git -C "$repo" worktree list --porcelain | grep -c '^worktree ')
  assert_eq "only one worktree was added" 2 "$count"
}

test_create_attaches_existing_branch() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" branch existing main
  target="$HOME_DIR/.worktrees/repo/existing"
  run_wt "$repo" existing
  assert_status 0
  assert_eq "cwd is the target" "$(real "$target")" "$CWD"
  assert_branch_exists "$repo" existing
  assert_file_contains "attached" "$STDERR" "attachment is reported"
}

test_create_tracks_remote_only_branch() {
  repo="$WORK/repo"
  make_repo "$repo"
  add_origin "$repo"
  git -C "$repo" push -q origin main:remote-only
  git -C "$repo" branch -D remote-only >/dev/null 2>&1 || true
  target="$HOME_DIR/.worktrees/repo/remote-only"
  run_wt "$repo" remote-only
  assert_status 0
  assert_eq "cwd is the target" "$(real "$target")" "$CWD"
  assert_branch_exists "$repo" remote-only
  assert_eq "branch tracks origin" "origin/remote-only" \
    "$(git -C "$repo" rev-parse --abbrev-ref 'remote-only@{upstream}' 2>/dev/null)"
}

test_create_uses_default_branch_not_head() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" checkout -q -b work
  printf 'more\n' >>"$repo/file.txt"
  git -C "$repo" add file.txt
  git -C "$repo" commit -q -m more
  main_sha=$(git -C "$repo" rev-parse main)
  target="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  assert_status 0
  assert_eq "new branch starts at main, not HEAD" "$main_sha" "$(git -C "$target" rev-parse HEAD)"
}

test_create_respects_base_override() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" checkout -q -b work
  printf 'more\n' >>"$repo/file.txt"
  git -C "$repo" add file.txt
  git -C "$repo" commit -q -m more
  work_sha=$(git -C "$repo" rev-parse work)
  target="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat --base work
  assert_status 0
  assert_eq "new branch starts at the requested base" "$work_sha" "$(git -C "$target" rev-parse HEAD)"
}

test_create_uses_origin_head_before_local_main() {
  repo="$WORK/repo"
  make_repo "$repo"
  add_origin "$repo"
  git -C "$repo" remote set-head origin -a >/dev/null
  first=$(git -C "$repo" rev-parse main)
  printf 'ahead\n' >>"$repo/file.txt"
  git -C "$repo" add file.txt
  git -C "$repo" commit -q -m ahead
  git -C "$repo" push -q origin main
  git -C "$repo" reset -q --hard "$first"
  origin_sha=$(git -C "$repo" rev-parse origin/main)
  target="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  assert_status 0
  assert_eq "new branch starts at origin/HEAD" "$origin_sha" "$(git -C "$target" rev-parse HEAD)"
  if git -C "$repo" rev-parse --abbrev-ref 'feat@{upstream}' >/dev/null 2>&1; then
    test_fail "new branch has no upstream" "none" "an upstream was set"
  fi
}

test_create_slashed_name_creates_nested_target() {
  repo="$WORK/repo"
  make_repo "$repo"
  target="$HOME_DIR/.worktrees/repo/feat/x"
  run_wt "$repo" feat/x
  assert_status 0
  assert_eq "cwd is the nested target" "$(real "$target")" "$CWD"
  assert_branch_exists "$repo" feat/x
  assert_file_exists "$target/file.txt" "nested target is populated"
}

test_create_goes_to_branch_checked_out_elsewhere() {
  repo="$WORK/repo"
  make_repo "$repo"
  elsewhere="$WORK/elsewhere"
  git -C "$repo" worktree add -q -b manual "$elsewhere" main
  run_wt "$repo" manual
  assert_status 0
  assert_eq "cwd is the existing worktree" "$(real "$elsewhere")" "$CWD"
  assert_file_missing "$HOME_DIR/.worktrees/repo/manual" "no duplicate target"
}

test_create_refuses_unregistered_target() {
  repo="$WORK/repo"
  make_repo "$repo"
  target="$HOME_DIR/.worktrees/repo/taken"
  mkdir -p "$target"
  printf 'keep\n' >"$target/file.txt"
  run_wt "$repo" taken
  assert_status 1
  assert_file_contains "already exists" "$STDERR" "refusal is explained"
  assert_file_contains "keep" "$target/file.txt" "existing file is untouched"
  assert_branch_missing "$repo" taken
}

test_create_reports_target_registered_on_another_branch() {
  repo="$WORK/repo"
  make_repo "$repo"
  target="$HOME_DIR/.worktrees/repo/feat"
  git -C "$repo" worktree add -q -b other "$target" main
  run_wt "$repo" feat
  assert_status 1
  assert_file_contains "worktree for 'other'" "$STDERR" "collision names the occupying branch"
  assert_registered "$repo" "$(real "$target")" "existing worktree is untouched"
}

test_create_does_not_fetch() {
  repo="$WORK/repo"
  make_repo "$repo"
  add_origin "$repo"
  git -C "$repo" push -q origin main:remote-only
  git -C "$repo" branch -D remote-only >/dev/null 2>&1 || true
  git -C "$repo" remote set-url origin "$WORK/no-such-remote.git"
  target="$HOME_DIR/.worktrees/repo/remote-only"
  run_wt "$repo" remote-only
  assert_status 0
  assert_file_exists "$target/file.txt" "remote branch created without fetching"
}

test_create_outside_repo_errors() {
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside" feat
  assert_status 1
  assert_file_contains "not inside a git repository" "$STDERR" "error mentions repository"
  assert_file_missing "$HOME_DIR/.worktrees" "nothing is created"
}

test_create_from_linked_worktree_resolves_project() {
  repo="$WORK/repo"
  make_repo "$repo"
  feat="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  mkdir -p "$feat/sub"
  other="$HOME_DIR/.worktrees/repo/other"
  run_wt "$feat/sub" other
  assert_status 0
  assert_eq "cwd is the new target" "$(real "$other")" "$CWD"
  assert_branch_exists "$repo" other
}

test_create_rejects_invalid_name() {
  repo="$WORK/repo"
  make_repo "$repo"
  run_wt "$repo" "bad name"
  assert_status 1
  assert_file_contains "not a valid branch name" "$STDERR" "git's validation explains the failure"
  assert_branch_missing "$repo" "bad name"
}

TEST_NAMES="$TEST_NAMES create_new_branch_from_default create_is_idempotent create_attaches_existing_branch create_tracks_remote_only_branch create_uses_default_branch_not_head create_respects_base_override create_uses_origin_head_before_local_main create_slashed_name_creates_nested_target create_goes_to_branch_checked_out_elsewhere create_refuses_unregistered_target create_reports_target_registered_on_another_branch create_does_not_fetch create_outside_repo_errors create_from_linked_worktree_resolves_project create_rejects_invalid_name"

# --- Init script ---------------------------------------------------------

init_script() {
  repo=$1
  dir="$HOME_DIR/.worktrees/$(basename "$repo")"
  mkdir -p "$dir"
  cat >"$dir/.init"
  chmod +x "$dir/.init"
}

test_init_runs_on_create() {
  repo="$WORK/repo"
  make_repo "$repo"
  init_script "$repo" <<'SH'
#!/bin/sh
{
  printf 'cwd=%s\n' "$PWD"
  printf 'worktree=%s\n' "$WT_WORKTREE"
  printf 'main=%s\n' "$WT_MAIN_WORKTREE"
  printf 'project=%s\n' "$WT_PROJECT"
  printf 'name=%s\n' "${WT_NAME-<unset>}"
  printf 'target=%s\n' "${WT_TARGET-<unset>}"
} >"$WT_WORKTREE/init-env"
printf 'hook stdout\n'
printf 'hook stderr\n' >&2
SH
  target="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  assert_status 0
  assert_eq "cwd is the target" "$(real "$target")" "$CWD"
  assert_file_exists "$target/init-env" "init script ran in the new worktree"
  assert_file_contains "cwd=$(real "$target")" "$target/init-env" "cwd is the worktree root"
  assert_file_contains "worktree=$(real "$target")" "$target/init-env" "WT_WORKTREE is set"
  assert_file_contains "main=$(real "$repo")" "$target/init-env" "WT_MAIN_WORKTREE is set"
  assert_file_contains "project=repo" "$target/init-env" "WT_PROJECT is set"
  assert_file_contains "name=feat" "$target/init-env" "WT_NAME is set"
  assert_file_contains "target=<unset>" "$target/init-env" "WT_TARGET is not set"
  assert_file_contains "running init script" "$STDERR" "automatic run is reported"
  assert_file_empty "$STDOUT" "the wrapper consumes the target path"
  assert_file_contains "hook stdout" "$STDERR" "hook stdout goes to stderr"
  assert_file_contains "hook stderr" "$STDERR" "hook stderr is visible"
}

test_init_missing_is_skipped() {
  repo="$WORK/repo"
  make_repo "$repo"
  run_wt "$repo" feat
  assert_status 0
  if grep -Fq "init script" "$STDERR" 2>/dev/null; then
    test_fail "missing init script is not mentioned" "no init message" "$(cat "$STDERR")"
  fi
}

test_init_failure_keeps_worktree_and_goes() {
  repo="$WORK/repo"
  make_repo "$repo"
  init_script "$repo" <<'SH'
#!/bin/sh
printf 'partial\n' >"$WT_WORKTREE/partial"
exit 7
SH
  target="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  assert_status 3
  assert_eq "cwd is the target" "$(real "$target")" "$CWD"
  assert_file_exists "$target/partial" "partial work is kept"
  assert_registered "$repo" "$(real "$target")" "worktree is still registered"
  assert_branch_exists "$repo" feat "branch is kept"
  assert_file_contains "init script failed" "$STDERR" "failure is reported"
  assert_file_contains "exit 7" "$STDERR" "script status is reported"
  assert_file_contains "$(real "$target")" "$STDERR" "left worktree is named"
  assert_file_contains "wt --init" "$STDERR" "recovery is suggested"
  assert_file_empty "$STDOUT" "the wrapper consumes the target path"
}

test_init_not_executable_fails_create() {
  repo="$WORK/repo"
  make_repo "$repo"
  dir="$HOME_DIR/.worktrees/repo"
  mkdir -p "$dir"
  printf '#!/bin/sh\n' >"$dir/.init"
  target="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  assert_status 3
  assert_eq "cwd is the target" "$(real "$target")" "$CWD"
  assert_file_contains "not executable" "$STDERR" "invalid script is explained"
  assert_registered "$repo" "$(real "$target")" "worktree is still registered"
}

test_init_flag_reruns_in_linked_worktree() {
  repo="$WORK/repo"
  make_repo "$repo"
  init_script "$repo" <<'SH'
#!/bin/sh
printf 'cwd=%s name=%s\n' "$PWD" "${WT_NAME-<unset>}" >>"$HOME/init-runs"
SH
  target="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  assert_status 0
  mkdir -p "$target/sub"
  run_wt "$target/sub" --init
  assert_status 0
  assert_eq "cwd is unchanged" "$(real "$target/sub")" "$CWD"
  assert_file_empty "$STDOUT" "--init writes nothing to stdout"
  assert_eq "script ran twice" 2 "$(grep -c . "$HOME_DIR/init-runs")"
  assert_eq "second run is in the worktree root" \
    "cwd=$(real "$target") name=feat" "$(sed -n '2p' "$HOME_DIR/init-runs")"
}

test_init_flag_works_in_main() {
  repo="$WORK/repo"
  make_repo "$repo"
  init_script "$repo" <<'SH'
#!/bin/sh
printf 'cwd=%s name=%s\n' "$PWD" "${WT_NAME-<unset>}" >"$HOME/init-main"
SH
  run_wt "$repo" --init
  assert_status 0
  assert_eq "cwd is unchanged" "$(real "$repo")" "$CWD"
  assert_file_eq "cwd=$(real "$repo") name=<unset>" "$HOME_DIR/init-main" \
    "main worktree has no Name"
}

test_init_flag_works_in_manual_worktree() {
  repo="$WORK/repo"
  make_repo "$repo"
  manual="$WORK/manual"
  git -C "$repo" worktree add -q -b manual "$manual" main
  init_script "$repo" <<'SH'
#!/bin/sh
printf 'cwd=%s name=%s\n' "$PWD" "${WT_NAME-<unset>}" >"$HOME/init-manual"
SH
  run_wt "$manual" --init
  assert_status 0
  assert_eq "cwd is unchanged" "$(real "$manual")" "$CWD"
  assert_file_eq "cwd=$(real "$manual") name=<unset>" "$HOME_DIR/init-manual" \
    "manual worktree has no Name"
}

test_init_flag_detached_has_no_name() {
  repo="$WORK/repo"
  make_repo "$repo"
  detached="$WORK/detached"
  git -C "$repo" worktree add -q --detach "$detached" main
  init_script "$repo" <<'SH'
#!/bin/sh
printf '%s\n' "${WT_NAME-<unset>}" >"$WT_WORKTREE/init-name"
SH
  run_wt "$detached" --init
  assert_status 0
  assert_file_eq "<unset>" "$detached/init-name" "detached worktree has no Name"
}

test_init_flag_missing_errors() {
  repo="$WORK/repo"
  make_repo "$repo"
  run_wt "$repo" --init
  assert_status 1
  assert_file_contains "no init script" "$STDERR" "missing script is reported"
  assert_file_contains ".worktrees/repo/.init" "$STDERR" "expected path is named"
}

test_init_flag_not_executable_errors() {
  repo="$WORK/repo"
  make_repo "$repo"
  dir="$HOME_DIR/.worktrees/repo"
  mkdir -p "$dir"
  printf '#!/bin/sh\n' >"$dir/.init"
  run_wt "$repo" --init
  assert_status 1
  assert_file_contains "not executable" "$STDERR" "invalid script is explained"
}

test_init_flag_rejects_arguments() {
  repo="$WORK/repo"
  make_repo "$repo"
  run_wt "$repo" --init extra
  assert_status 2
  assert_file_contains "takes no arguments" "$STDERR" "extra arguments are rejected"
}

test_init_flag_outside_repo_errors() {
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside" --init
  assert_status 1
  assert_file_contains "not inside a git repository" "$STDERR" "repository is required"
}

test_init_flag_failure_exits_one() {
  repo="$WORK/repo"
  make_repo "$repo"
  init_script "$repo" <<'SH'
#!/bin/sh
printf 'nope\n' >&2
exit 4
SH
  run_wt "$repo" --init
  assert_status 1
  assert_eq "cwd is unchanged" "$(real "$repo")" "$CWD"
  assert_file_empty "$STDOUT" "--init writes nothing to stdout"
  assert_file_contains "init script failed" "$STDERR" "failure is reported"
  assert_file_contains "exit 4" "$STDERR" "script status is reported"
  assert_file_contains "nope" "$STDERR" "script stderr is visible"
}

test_init_flag_retries_after_creation_failure() {
  repo="$WORK/repo"
  make_repo "$repo"
  init_script "$repo" <<'SH'
#!/bin/sh
[ -f "$WT_WORKTREE/fixed" ] || exit 5
printf 'retried\n' >"$WT_WORKTREE/retried"
SH
  target="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  assert_status 3
  printf 'ok\n' >"$target/fixed"
  run_wt "$target" --init
  assert_status 0
  assert_file_exists "$target/retried" "retry completes the setup"
}

test_init_runs_on_attached_branch() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" branch existing main
  init_script "$repo" <<'SH'
#!/bin/sh
printf '%s\n' "${WT_NAME-<unset>}" >"$WT_WORKTREE/init-name"
SH
  target="$HOME_DIR/.worktrees/repo/existing"
  run_wt "$repo" existing
  assert_status 0
  assert_file_eq "existing" "$target/init-name" "attached branch is initialized"
}

test_init_runs_on_remote_branch() {
  repo="$WORK/repo"
  make_repo "$repo"
  add_origin "$repo"
  git -C "$repo" push -q origin main:remote-only
  git -C "$repo" branch -D remote-only >/dev/null 2>&1 || true
  init_script "$repo" <<'SH'
#!/bin/sh
printf '%s\n' "${WT_NAME-<unset>}" >"$WT_WORKTREE/init-name"
SH
  target="$HOME_DIR/.worktrees/repo/remote-only"
  run_wt "$repo" remote-only
  assert_status 0
  assert_file_eq "remote-only" "$target/init-name" "remote branch is initialized"
}

test_init_no_run_on_existing_selection() {
  repo="$WORK/repo"
  make_repo "$repo"
  init_script "$repo" <<'SH'
#!/bin/sh
printf 'run\n' >>"$HOME/init-runs"
SH
  run_wt "$repo" feat
  assert_status 0
  run_wt "$repo" feat
  assert_status 0
  assert_eq "init runs once" 1 "$(grep -c . "$HOME_DIR/init-runs")"
}

test_init_output_protocol() {
  repo="$WORK/repo"
  make_repo "$repo"
  init_script "$repo" <<'SH'
#!/bin/sh
printf 'hook stdout\n'
printf 'hook stderr\n' >&2
SH
  target="$HOME_DIR/.worktrees/repo/feat"
  run_shell_script "$TEST_SHELL" "$repo" 'command wt feat'
  assert_eq "direct command exits 0" 0 "$SHELL_STATUS"
  assert_eq "stdout is only the target" "$(real "$target")" "$SHELL_OUTPUT"
  assert_file_contains "hook stdout" "$SHELL_ERR" "hook stdout is on stderr"
  assert_file_contains "hook stderr" "$SHELL_ERR" "hook stderr is visible"
  if printf '%s' "$SHELL_OUTPUT" | grep -Fq "hook"; then
    test_fail "hook output never reaches stdout" "only $target" "$SHELL_OUTPUT"
  fi
}

test_init_branch_named_init_still_works() {
  repo="$WORK/repo"
  make_repo "$repo"
  target="$HOME_DIR/.worktrees/repo/init"
  run_wt "$repo" init
  assert_status 0
  assert_eq "cwd is the init worktree" "$(real "$target")" "$CWD"
  assert_branch_exists "$repo" init "init is a normal Name"
  assert_registered "$repo" "$(real "$target")"
}

test_init_rm_keeps_script() {
  repo="$WORK/repo"
  make_repo "$repo"
  init_script "$repo" <<'SH'
#!/bin/sh
exit 0
SH
  run_wt "$repo" feat
  assert_status 0
  run_wt "$repo" rm feat
  assert_status 0
  assert_file_exists "$HOME_DIR/.worktrees/repo/.init" "init script survives rm"
}

test_init_completion_includes_flag_and_branch() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" branch init main
  run_wt "$repo" --complete name
  assert_status 0
  assert_line "--init" "$STDOUT" "--init is offered"
  assert_line "init" "$STDOUT" "init is still offered as a Name"
  assert_line_count "init" "$STDOUT" 1 "init is not duplicated"
}

test_init_help_mentions_flag() {
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside" --help
  assert_status 0
  assert_file_contains "--init" "$STDOUT" "help mentions --init"
}

test_init_runs_with_stdin_closed() {
  repo="$WORK/repo"
  make_repo "$repo"
  init_script "$repo" <<'SH'
#!/bin/sh
if read line; then
  printf 'input\n' >"$WT_WORKTREE/stdin-state"
else
  printf 'eof\n' >"$WT_WORKTREE/stdin-state"
fi
SH
  target="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  assert_status 0
  assert_file_eq "eof" "$target/stdin-state" "stdin is /dev/null"
}

TEST_NAMES="$TEST_NAMES init_runs_on_create init_missing_is_skipped init_failure_keeps_worktree_and_goes init_not_executable_fails_create init_flag_reruns_in_linked_worktree init_flag_works_in_main init_flag_works_in_manual_worktree init_flag_detached_has_no_name init_flag_missing_errors init_flag_not_executable_errors init_flag_rejects_arguments init_flag_outside_repo_errors init_flag_failure_exits_one init_flag_retries_after_creation_failure init_runs_on_attached_branch init_runs_on_remote_branch init_no_run_on_existing_selection init_output_protocol init_branch_named_init_still_works init_rm_keeps_script init_completion_includes_flag_and_branch init_help_mentions_flag init_runs_with_stdin_closed"

# --- Completion ----------------------------------------------------------

test_complete_name_lists_branches_and_commands() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" branch feat/x main
  git -C "$repo" branch existing main
  git -C "$repo" branch ls main
  run_wt "$repo" --complete name
  assert_status 0
  assert_file_empty "$STDERR" "completion writes nothing to stderr"
  assert_line "main" "$STDOUT" "default branch is offered"
  assert_line "feat/x" "$STDOUT" "slashed branch is offered"
  assert_line "existing" "$STDOUT" "existing branch is offered"
  assert_line "ls" "$STDOUT" "subcommand is offered"
  assert_line_count "ls" "$STDOUT" 1 "reserved branch is not duplicated"
  assert_line "rm" "$STDOUT" "rm is offered"
  assert_line "help" "$STDOUT" "help is offered"
  assert_line "--base" "$STDOUT" "--base is offered"
  assert_no_line "--complete" "$STDOUT" "internal query is not offered"
  assert_eq "cwd is unchanged" "$(real "$repo")" "$CWD"
}

test_complete_name_dedupes_origin_branches() {
  repo="$WORK/repo"
  make_repo "$repo"
  add_origin "$repo"
  git -C "$repo" push -q origin main:remote-only
  git -C "$repo" branch duplicate main
  git -C "$repo" push -q origin duplicate
  git -C "$repo" remote set-head origin -a >/dev/null
  run_wt "$repo" --complete name
  assert_status 0
  assert_file_empty "$STDERR" "completion writes nothing to stderr"
  assert_line "remote-only" "$STDOUT" "origin-only branch is offered"
  assert_line_count "remote-only" "$STDOUT" 1 "origin-only branch appears once"
  assert_no_line "origin/remote-only" "$STDOUT" "origin prefix is stripped"
  assert_line_count "duplicate" "$STDOUT" 1 "local and origin duplicate appears once"
  assert_line_count "main" "$STDOUT" 1 "main and origin/main appear once"
  assert_no_line "origin/main" "$STDOUT" "origin/main does not replace main"
  assert_no_line "origin/HEAD" "$STDOUT" "origin/HEAD is not offered"
  assert_no_line "HEAD" "$STDOUT" "origin/HEAD is not shortened to HEAD"
}

test_complete_name_outside_repo_lists_commands_only() {
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside" --complete name
  assert_status 0
  assert_file_empty "$STDERR" "completion writes nothing to stderr"
  assert_line "ls" "$STDOUT" "ls is offered"
  assert_line "rm" "$STDOUT" "rm is offered"
  assert_line "help" "$STDOUT" "help is offered"
  assert_line "--base" "$STDOUT" "--base is offered"
  assert_no_line "main" "$STDOUT" "no branch is offered outside a repository"
}

test_complete_rm_lists_linked_worktree_names() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" branch unworked main
  run_wt "$repo" feat
  run_wt "$repo" other
  run_wt "$repo" nested/name
  detached="$WORK/detached"
  git -C "$repo" worktree add -q --detach "$detached" main
  run_wt "$repo" --complete rm
  assert_status 0
  assert_file_empty "$STDERR" "completion writes nothing to stderr"
  assert_line "feat" "$STDOUT" "linked worktree is offered"
  assert_line "other" "$STDOUT" "second linked worktree is offered"
  assert_line "nested/name" "$STDOUT" "slashed worktree name is offered"
  assert_no_line "main" "$STDOUT" "main worktree is not offered"
  assert_no_line "unworked" "$STDOUT" "branch without a worktree is not offered"
  assert_no_line "(detached" "$STDOUT" "detached worktree is not offered"
  assert_line "-f" "$STDOUT" "force flag is offered"
  assert_line "-h" "$STDOUT" "help flag is offered"
  assert_line "--help" "$STDOUT" "long help flag is offered"
}

test_complete_rm_includes_current_worktree() {
  repo="$WORK/repo"
  make_repo "$repo"
  feat="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  run_wt "$feat" --complete rm
  assert_status 0
  assert_line "feat" "$STDOUT" "current worktree is offered"
  assert_no_line "main" "$STDOUT" "main worktree is not offered"
}

test_complete_rm_outside_repo_lists_flags_only() {
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside" --complete rm
  assert_status 0
  assert_file_empty "$STDERR" "completion writes nothing to stderr"
  assert_line "-f" "$STDOUT" "force flag is offered"
  assert_line "-h" "$STDOUT" "help flag is offered"
  assert_line "--help" "$STDOUT" "long help flag is offered"
  assert_eq "only flags are offered" 3 "$(grep -c . "$STDOUT")"
}

test_complete_unknown_kind_is_usage_error() {
  repo="$WORK/repo"
  make_repo "$repo"
  run_wt "$repo" --complete nope
  assert_status 2
  assert_file_contains "unknown completion kind" "$STDERR" "unknown kind is explained"
}

test_complete_wiring() {
  repo="$WORK/repo"
  make_repo "$repo"
  git -C "$repo" branch feat main
  git -C "$repo" worktree add -q -b linked "$WORK/linked" main

  if [ "$TEST_SHELL" = "zsh" ]; then
    run_shell_script zsh "$repo" '
source "$WT_WRAPPER" || exit 98
compadd() { shift; print -rl -- "$@" }
words=(wt "")
CURRENT=2
_wt
'
    assert_eq "zsh completion exits 0" 0 "$SHELL_STATUS"
    assert_file_empty "$SHELL_ERR" "zsh completion writes nothing to stderr"
    assert_line "feat" "$SHELL_OUT" "zsh completes a branch"
    assert_line "rm" "$SHELL_OUT" "zsh completes a subcommand"

    run_shell_script zsh "$repo" '
source "$WT_WRAPPER" || exit 98
compadd() { shift; print -rl -- "$@" }
words=(wt rm "")
CURRENT=3
_wt
'
    assert_eq "zsh rm completion exits 0" 0 "$SHELL_STATUS"
    assert_line "linked" "$SHELL_OUT" "zsh completes a linked worktree"
    assert_no_line "main" "$SHELL_OUT" "zsh omits the main worktree"

    run_shell_script zsh "$repo" '
source "$WT_WRAPPER" || exit 98
compadd() { shift; print -rl -- "$@" }
words=(wt feat --base "")
CURRENT=4
_wt
'
    assert_eq "zsh --base completion produces nothing" "" "$SHELL_OUTPUT"

    run_shell_script zsh "$WORK" '
compdef() { print -r -- "$*" }
source "$WT_WRAPPER" || exit 98
'
    assert_eq "zsh registers completion" "_wt wt" "$SHELL_OUTPUT"
  else
    run_shell_script bash "$repo" '
source "$WT_WRAPPER" || exit 98
COMP_WORDS=(wt "")
COMP_CWORD=1
_wt
if [ "${#COMPREPLY[@]}" -gt 0 ]; then printf "%s\n" "${COMPREPLY[@]}"; fi
'
    assert_eq "bash completion exits 0" 0 "$SHELL_STATUS"
    assert_file_empty "$SHELL_ERR" "bash completion writes nothing to stderr"
    assert_line "feat" "$SHELL_OUT" "bash completes a branch"
    assert_line "rm" "$SHELL_OUT" "bash completes a subcommand"

    run_shell_script bash "$repo" '
source "$WT_WRAPPER" || exit 98
COMP_WORDS=(wt rm "")
COMP_CWORD=2
_wt
if [ "${#COMPREPLY[@]}" -gt 0 ]; then printf "%s\n" "${COMPREPLY[@]}"; fi
'
    assert_eq "bash rm completion exits 0" 0 "$SHELL_STATUS"
    assert_line "linked" "$SHELL_OUT" "bash completes a linked worktree"
    assert_no_line "main" "$SHELL_OUT" "bash omits the main worktree"

    run_shell_script bash "$repo" '
source "$WT_WRAPPER" || exit 98
COMP_WORDS=(wt feat --base "")
COMP_CWORD=3
_wt
if [ "${#COMPREPLY[@]}" -gt 0 ]; then printf "%s\n" "${COMPREPLY[@]}"; fi
'
    assert_eq "bash --base completion produces nothing" "" "$SHELL_OUTPUT"

    run_shell_script bash "$WORK" '
source "$WT_WRAPPER" || exit 98
complete -p wt
'
    assert_eq "bash registers completion" "complete -F _wt wt" "$SHELL_OUTPUT"
  fi
}

TEST_NAMES="$TEST_NAMES complete_name_lists_branches_and_commands complete_name_dedupes_origin_branches complete_name_outside_repo_lists_commands_only complete_rm_lists_linked_worktree_names complete_rm_includes_current_worktree complete_rm_outside_repo_lists_flags_only complete_unknown_kind_is_usage_error complete_wiring"

# --- Removal -------------------------------------------------------------

test_rm_current_goes_to_main() {
  repo="$WORK/repo"
  make_repo "$repo"
  feat="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  mkdir -p "$feat/sub"
  run_wt "$feat/sub" rm
  assert_status 0
  assert_eq "cwd is the main worktree" "$(real "$repo")" "$CWD"
  assert_file_missing "$feat" "worktree directory removed"
  assert_branch_missing "$repo" feat
  assert_not_registered "$repo" "$(real "$feat")" "registration removed"
}

test_rm_named_preserves_subdirectory_cwd() {
  repo="$WORK/repo"
  make_repo "$repo"
  feat="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  mkdir -p "$repo/sub"
  run_wt "$repo/sub" rm feat
  assert_status 0
  assert_eq "cwd is unchanged" "$(real "$repo/sub")" "$CWD"
  assert_file_missing "$feat" "worktree directory removed"
  assert_branch_missing "$repo" feat
}

test_rm_path_inside_project() {
  repo="$WORK/repo"
  make_repo "$repo"
  feat="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  mkdir -p "$feat/sub"
  run_wt "$repo" rm "$feat/sub"
  assert_status 0
  assert_file_missing "$feat" "worktree removed by subdirectory path"
  assert_branch_missing "$repo" feat
}

test_rm_name_beats_path() {
  repo="$WORK/repo"
  make_repo "$repo"
  feat="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  mkdir -p "$repo/feat"
  printf 'keep\n' >"$repo/feat/file.txt"
  run_wt "$repo" rm feat
  assert_status 0
  assert_file_missing "$feat" "the branch-named worktree was removed"
  assert_file_contains "keep" "$repo/feat/file.txt" "the same-named directory was left alone"
}

test_rm_other_project_path_refused_inside_project() {
  repo="$WORK/repo"
  other_repo="$WORK/other-repo"
  make_repo "$repo"
  make_repo "$other_repo"
  other="$WORK/other-work"
  git -C "$other_repo" worktree add -q -b bwork "$other" main
  run_wt "$repo" rm "$other"
  assert_status 1
  assert_file_contains "another project" "$STDERR" "cross-project refusal is explained"
  assert_file_exists "$other" "other project's worktree is untouched"
  assert_branch_exists "$other_repo" bwork
}

test_rm_other_project_path_allowed_outside_project() {
  other_repo="$WORK/other-repo"
  make_repo "$other_repo"
  other="$WORK/other-work"
  git -C "$other_repo" worktree add -q -b bwork "$other" main
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside" rm "$other"
  assert_status 0
  assert_eq "cwd is unchanged" "$(real "$WORK/outside")" "$CWD"
  assert_file_missing "$other" "other project's worktree removed"
  assert_branch_missing "$other_repo" bwork
}

test_rm_name_outside_project_errors() {
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside" rm some-name
  assert_status 1
  assert_file_contains "path" "$STDERR" "guidance mentions a path"
}

test_rm_no_args_outside_project_errors() {
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside" rm
  assert_status 1
  assert_file_contains "path" "$STDERR" "guidance mentions a path"
}

test_rm_refuses_main() {
  repo="$WORK/repo"
  make_repo "$repo"
  run_wt "$repo" rm
  assert_status 1
  assert_file_contains "main worktree" "$STDERR" "refusal is explained"
  run_wt "$repo" rm main
  assert_status 1
  assert_file_contains "main worktree" "$STDERR" "named refusal is explained"
  assert_file_exists "$repo/file.txt" "main worktree still exists"
}

test_rm_refuses_dirty_and_force_removes() {
  repo="$WORK/repo"
  make_repo "$repo"
  feat="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  printf 'dirty\n' >>"$feat/file.txt"
  printf 'untracked\n' >"$feat/new.txt"
  run_wt "$repo" rm feat
  assert_status 1
  assert_file_contains "dirty" "$STDERR" "dirtiness is explained"
  assert_file_exists "$feat/file.txt" "worktree is untouched"
  run_wt "$repo" rm -f feat
  assert_status 0
  assert_file_missing "$feat" "forced removal succeeds"
  assert_branch_missing "$repo" feat
}

test_rm_keeps_unmerged_branch_then_force_deletes() {
  repo="$WORK/repo"
  make_repo "$repo"
  feat="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  printf 'work\n' >>"$feat/file.txt"
  git -C "$feat" add file.txt
  git -C "$feat" commit -q -m work
  run_wt "$repo" rm feat
  assert_status 0
  assert_file_missing "$feat" "worktree removed"
  assert_branch_exists "$repo" feat
  assert_file_contains "unmerged" "$STDERR" "kept branch is explained"
  run_wt "$repo" feat
  assert_status 0
  run_wt "$repo" rm -f feat
  assert_status 0
  assert_branch_missing "$repo" feat
}

test_rm_prunes_stale_registration() {
  repo="$WORK/repo"
  make_repo "$repo"
  feat="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  rm -rf "$feat"
  run_wt "$repo" rm feat
  assert_status 0
  assert_not_registered "$repo" "$(real "$feat")" "stale registration pruned"
  assert_branch_missing "$repo" feat
}

test_rm_unknown_target_lists_candidates() {
  repo="$WORK/repo"
  make_repo "$repo"
  feat="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  run_wt "$repo" rm nope
  assert_status 1
  assert_file_contains "feat" "$STDERR" "candidates are listed"
  assert_file_exists "$feat/file.txt" "nothing was removed"
}

test_rm_detached_by_path() {
  repo="$WORK/repo"
  make_repo "$repo"
  detached="$WORK/detached"
  git -C "$repo" worktree add -q --detach "$detached" main
  run_wt "$repo" rm "$detached"
  assert_status 0
  assert_file_missing "$detached" "detached worktree removed"
}

TEST_NAMES="$TEST_NAMES rm_current_goes_to_main rm_named_preserves_subdirectory_cwd rm_path_inside_project rm_name_beats_path rm_other_project_path_refused_inside_project rm_other_project_path_allowed_outside_project rm_name_outside_project_errors rm_no_args_outside_project_errors rm_refuses_main rm_refuses_dirty_and_force_removes rm_keeps_unmerged_branch_then_force_deletes rm_prunes_stale_registration rm_unknown_target_lists_candidates rm_detached_by_path"

# --- Surface and wrappers ------------------------------------------------

test_surface_help_and_version() {
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside" --help
  assert_status 0
  assert_file_contains "usage: wt" "$STDOUT" "help is printed"
  assert_file_empty "$STDERR" "help writes nothing to stderr"
  assert_eq "cwd unchanged after help" "$(real "$WORK/outside")" "$CWD"

  run_wt "$WORK/outside" -h
  assert_status 0
  assert_file_contains "usage: wt" "$STDOUT" "-h prints help"

  run_wt "$WORK/outside" help
  assert_status 0
  assert_file_contains "usage: wt" "$STDOUT" "help subcommand prints help"

  run_wt "$WORK/outside" rm -h
  assert_status 0
  assert_file_contains "usage: wt rm" "$STDOUT" "rm help is printed"

  run_wt "$WORK/outside" --version
  assert_status 0
  assert_file_eq "wt 0.3.0" "$STDOUT" "version is printed"
  assert_eq "cwd unchanged after version" "$(real "$WORK/outside")" "$CWD"
}

test_surface_usage_errors_exit_2() {
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside" --nope
  assert_status 2
  assert_file_contains "unknown option" "$STDERR" "unknown option is explained"

  run_wt "$WORK/outside" ls extra
  assert_status 2
  assert_file_contains "takes no arguments" "$STDERR" "ls rejects arguments"

  run_wt "$WORK/outside" rm --nope
  assert_status 2
  assert_file_contains "unknown option" "$STDERR" "rm rejects unknown options"

  run_wt "$WORK/outside" rm one two
  assert_status 2
  assert_file_contains "unexpected argument" "$STDERR" "rm rejects extra targets"
}

test_surface_reserved_names_are_not_worktrees() {
  repo="$WORK/repo"
  make_repo "$repo"
  run_wt "$repo" ls
  assert_status 0
  assert_branch_missing "$repo" ls
  run_wt "$repo" help
  assert_status 0
  assert_branch_missing "$repo" help
}

test_surface_ls_outside_repo_errors() {
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside" ls
  assert_status 1
  assert_file_contains "not inside a git repository" "$STDERR" "error mentions repository"
}

test_wrapper_listing_does_not_move() {
  repo="$WORK/repo"
  make_repo "$repo"
  mkdir -p "$repo/sub"
  run_wt "$repo/sub" ls
  assert_status 0
  assert_eq "cwd is unchanged" "$(real "$repo/sub")" "$CWD"
}

test_wrapper_failure_keeps_status_and_cwd() {
  mkdir -p "$WORK/outside"
  run_wt "$WORK/outside" rm
  assert_status 1
  assert_eq "cwd is unchanged" "$(real "$WORK/outside")" "$CWD"
}

TEST_NAMES="$TEST_NAMES surface_help_and_version surface_usage_errors_exit_2 surface_reserved_names_are_not_worktrees surface_ls_outside_repo_errors wrapper_listing_does_not_move wrapper_failure_keeps_status_and_cwd"

# --- Install -------------------------------------------------------------

run_make() {
  MAKE_OUT="$WORK/make-out"
  MAKE_ERR="$WORK/make-err"
  ( cd "$ROOT" && HOME="$HOME_DIR" make -s "$@" ) >"$MAKE_OUT" 2>"$MAKE_ERR"
  MAKE_STATUS=$?
}

test_install_links_and_prints_instructions() {
  run_make install
  assert_eq "install exits 0" 0 "$MAKE_STATUS"
  bin_link="$HOME_DIR/.local/bin/wt"
  zsh_link="$HOME_DIR/.config/wt/wt.zsh"
  bash_link="$HOME_DIR/.config/wt/wt.bash"
  assert_file_exists "$bin_link" "executable is linked"
  assert_file_exists "$zsh_link" "zsh wrapper is linked"
  assert_file_exists "$bash_link" "bash wrapper is linked"
  assert_eq "executable link target" "$(real "$ROOT")/bin/wt" "$(readlink "$bin_link")"
  assert_file_contains 'path+=("$HOME/.local/bin")' "$MAKE_OUT" "zsh PATH line is printed"
  assert_file_contains 'source "$HOME/.config/wt/wt.zsh"' "$MAKE_OUT" "zsh source line is printed"
  assert_file_contains 'source "$HOME/.config/wt/wt.bash"' "$MAKE_OUT" "bash source line is printed"
  assert_file_missing "$HOME_DIR/.zshrc" "rc file is not edited"
}

test_uninstall_removes_only_own_links() {
  run_make install
  run_make uninstall
  assert_eq "uninstall exits 0" 0 "$MAKE_STATUS"
  assert_file_missing "$HOME_DIR/.local/bin/wt" "executable link removed"
  assert_file_missing "$HOME_DIR/.config/wt/wt.zsh" "zsh wrapper link removed"
  assert_file_missing "$HOME_DIR/.config/wt/wt.bash" "bash wrapper link removed"

  mkdir -p "$HOME_DIR/.local/bin"
  ln -s /nonexistent/foreign "$HOME_DIR/.local/bin/wt"
  run_make uninstall
  assert_file_exists "$HOME_DIR/.local/bin/wt" "foreign link is preserved"
}

test_install_refuses_foreign_files() {
  mkdir -p "$HOME_DIR/.local/bin"
  printf 'old\n' >"$HOME_DIR/.local/bin/wt"
  run_make install
  if [ "$MAKE_STATUS" -eq 0 ]; then
    test_fail "install refuses a foreign file" "nonzero status" "0"
  fi
  assert_file_contains "old" "$HOME_DIR/.local/bin/wt" "foreign file is untouched"
  assert_file_contains "refusing" "$MAKE_ERR" "refusal is explained"
}

test_installed_wt_works() {
  repo="$WORK/repo"
  make_repo "$repo"
  run_make install
  assert_eq "install exits 0" 0 "$MAKE_STATUS"
  BIN_DIR="$HOME_DIR/.local/bin"
  if [ "$TEST_SHELL" = "zsh" ]; then
    WT_WRAPPER_OVERRIDE="$HOME_DIR/.config/wt/wt.zsh"
  else
    WT_WRAPPER_OVERRIDE="$HOME_DIR/.config/wt/wt.bash"
  fi
  target="$HOME_DIR/.worktrees/repo/feat"
  run_wt "$repo" feat
  assert_status 0
  assert_eq "installed command goes to the target" "$(real "$target")" "$CWD"
}

TEST_NAMES="$TEST_NAMES install_links_and_prints_instructions uninstall_removes_only_own_links install_refuses_foreign_files installed_wt_works"

for TEST_SHELL in $SHELLS; do
  for name in $TEST_NAMES; do
    should_run "$name" || continue
    run_test "$name"
  done
done

printf '%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
