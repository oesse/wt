# Worktrees live at `$HOME/.worktrees/<project>/<name>`

`wt` places every linked worktree at `$HOME/.worktrees/<project>/<name>`, where the project is the basename of the main worktree's directory. We chose a local, deterministic identity over deriving it from the remote (`owner/repo`) because it works without a remote, needs no network, and keeps paths short and readable. The trade-off is that two clones whose directories share a basename share a namespace and can collide on a name, and renaming or moving the main worktree changes the project name without moving existing worktrees; git's worktree list remains authoritative, so existing worktrees are never lost, only filed under the old project name.

## Considered Options

- `$XDG_DATA_HOME/wt/...`: more conventional, but less legible and not what we reach for in a shell.
- Remote-derived `owner-repo`: survives renaming a clone, but breaks without a remote and lengthens every path.
- A flat `$HOME/.worktrees/<name>`: simplest, but parallel branches of different projects collide immediately.
