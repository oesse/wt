# wt

A minimal, opinionated command-line wrapper around git's worktree feature.

- `wt` lists the current project's worktrees.
- `wt <name>` creates a worktree for that branch when needed and takes you there.
- `wt rm` removes the worktree you are in (or one you name).

Every linked worktree lives at `$HOME/.worktrees/<project>/<name>`, where `<project>` is the basename of the main worktree's directory. Git remains the only record of which worktrees exist; `wt` keeps no registry and no configuration.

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
wt rm                 # remove the worktree you are in, then go to the main worktree
wt rm feature/login   # remove by name
wt rm /path/to/tree   # remove by path inside this project
wt rm -f feature/login
```

Outside a repository, `wt` and `wt ls` error; `wt rm` accepts a path so it can target any project's worktree. Inside a repository, a removal path must belong to the current project.

## Completion

Sourcing the wrapper also enables completion:

- `wt <TAB>` completes existing branch names and the `wt` subcommands.
- `wt rm <TAB>` completes the Names of this project's linked worktrees.

For zsh, source `wt.zsh` after `compinit` has run. Bash needs no extra setup.

## Behavior

- A new branch starts from the default branch: `origin/HEAD`, else `main`, else `master`, else the current `HEAD`. `--base` overrides this. No fetching.
- An existing local branch is attached. A branch that exists only as `origin/<name>` becomes a tracking branch.
- `wt <name>` is idempotent: if the branch is already checked out anywhere, you are taken there.
- `wt rm` refuses a dirty worktree unless `-f` is given. It deletes the branch when merged into the default branch, and keeps an unmerged branch unless `-f` is given.
- The main worktree is never removed. A stale registration whose directory vanished is pruned when removing it by name from inside its project; from outside a project there is no repository to infer from a missing path.
- Slashes in a name create nested targets: `feature/x` → `~/.worktrees/<project>/feature/x`.
- `rm`, `ls`, and `help` are reserved names.

The executable alone cannot change your shell's directory; it prints the chosen directory on stdout. The shell wrappers consume that and `cd` for you. Scripts that do not want to move can use `command wt`.

## Design

`GLOSSARY.md` defines the project vocabulary, `docs/adr/` records load-bearing decisions, `.scratch/wt-cli/spec.md` holds the local spec, and `.scratch/completion/spec.md` covers completion.
