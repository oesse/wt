# wt

A minimal, opinionated command-line wrapper around git's worktree feature.

- `wt` lists the current project's worktrees.
- `wt <name>` creates a worktree for that branch when needed and takes you there.
- `wt --init` re-runs the project's init script in the current worktree.
- `wt rm` removes the worktree you are in (or one you name).

Every linked worktree lives at `$HOME/.worktrees/<project>/<name>`, where `<project>` is the basename of the main worktree's directory. Git remains the only record of which worktrees exist; `wt` keeps no registry. The only optional configuration is a per-project init script, described below.

## Install

```sh
make install
```

This symlinks the executable into `~/.local/bin` and the shell wrappers into `~/.config/wt/`, then prints the lines to add to your shell configuration. It does not edit your rc files.

For zsh, add:

```sh
path+=("$HOME/.local/bin")
source "$HOME/.config/wt/wt.zsh"
```

Source `wt.zsh` after `compinit` has run so tab completion registers.

For bash, add:

```sh
export PATH="$HOME/.local/bin:$PATH"
source "$HOME/.config/wt/wt.bash"
```

Use `make uninstall` to remove the links. `make test` runs the test suite against both zsh and bash.

## Usage

```sh
wt                    # list this project's worktrees, current one marked
wt ls                 # same
wt feature/login      # create or select the worktree, then go there
wt feature/login --base main
wt --init             # re-run the init script in the current worktree
wt rm                 # remove the worktree you are in, then go to the main worktree
wt rm feature/login   # remove by name
wt rm /path/to/tree   # remove by path inside this project
wt rm -f feature/login
```

Outside a repository, `wt` and `wt ls` error; `wt rm` accepts a path so it can target any project's worktree. Inside a repository, a removal path must belong to the current project.

## Init script

A new worktree only contains tracked files. To set up gitignored files (for example `.env`) or any other per-worktree state, create an executable at `$HOME/.worktrees/<project>/.init`:

```sh
mkdir -p "$HOME/.worktrees/myproject"
cat >"$HOME/.worktrees/myproject/.init" <<'EOF'
#!/bin/sh
cp "$WT_MAIN_WORKTREE/.env" "$WT_WORKTREE/.env"
EOF
chmod +x "$HOME/.worktrees/myproject/.init"
```

`wt` runs the script automatically after creating any linked worktree. It does not run when `wt <name>` selects a worktree that already exists. Run it again with `wt --init` in the worktree, including the main worktree.

The script runs as you, so only use an init script you trust.

The script runs with its working directory at the worktree root, stdin from `/dev/null`, and stdout redirected to stderr so it cannot interfere with the path `wt` prints for the shell wrapper. It receives:

- `WT_WORKTREE` — the worktree being initialized
- `WT_MAIN_WORKTREE` — the main worktree
- `WT_PROJECT` — the project name
- `WT_NAME` — the worktree name, when it has one (unset for the main worktree or a worktree outside the target layout)

The script is not distributed with the repository; each user creates and maintains their own. It is never read from the repository or the branch, so it can stay private and outside version control.

If the script fails during creation, the worktree is left in place and `wt` still takes you there. The failure is reported on stderr and `wt` exits 3; fix the script and run `wt --init`. A failed `wt --init` exits 1.

Around the init script, `wt` uses these statuses:

- `0` — success, including creation when no script exists
- `1` — a failed `wt --init`, or a missing or non-executable script for `wt --init`
- `2` — usage error
- `3` — the worktree was created but the init script failed; the wrapper still moves there

## Completion

Sourcing the wrapper also enables completion:

- `wt <TAB>` completes existing branch names, the `wt` subcommands, and `--init`.
- `wt rm <TAB>` completes the Names of this project's linked worktrees.

`init` remains an ordinary branch name; completion offers it alongside the `--init` flag.

For zsh, source `wt.zsh` after `compinit` has run. Bash needs no extra setup.

## Behavior

- A new branch starts from the default branch: `origin/HEAD`, else `main`, else `master`, else the current `HEAD`. `--base` overrides this. No fetching.
- An existing local branch is attached. A branch that exists only as `origin/<name>` becomes a tracking branch.
- `wt <name>` is idempotent: if the branch is already checked out anywhere, you are taken there.
- `wt rm` refuses a dirty worktree unless `-f` is given. It deletes the branch when merged into the default branch, and keeps an unmerged branch unless `-f` is given.
- The main worktree is never removed. A stale registration whose directory vanished is pruned when removing it by name from inside its project; from outside a project there is no repository to infer from a missing path.
- Slashes in a name create nested targets: `feature/x` → `~/.worktrees/<project>/feature/x`.
- After creating a linked worktree, `wt` runs `$HOME/.worktrees/<project>/.init` if it exists. A missing script is skipped silently.
- If the init script fails during creation, the worktree is kept, `wt` exits 3, and the shell wrapper still takes you there. `wt --init` re-runs it.
- `rm`, `ls`, and `help` are reserved names.

The executable alone cannot change your shell's directory; it prints the chosen directory on stdout. The shell wrappers `cd` when that path is a directory and the executable exits 0 or 3, then return the same status. Scripts that do not want to move can use `command wt`.

## Design

`GLOSSARY.md` defines the project vocabulary, `docs/adr/` records load-bearing decisions, `.scratch/wt-cli/spec.md` holds the local spec, `.scratch/completion/spec.md` covers completion, and `.scratch/init-hook/spec.md` covers the init script.
