# Init scripts live outside the repository

When `wt` creates a linked worktree, it looks for an executable at `$HOME/.worktrees/<project>/.init` instead of for a script committed in the repository. The init script is a user preference for a workflow rather than a capability every project must adopt: living outside the repository lets it be private and outside version control, gives every worktree of a project one canonical script, and avoids executing setup code supplied by the branch the new worktree carries. The cost is that the script does not travel with the repository, and two clones whose main worktree directories share a basename share a script, consistent with ADR-0001.

## Considered Options

- In-repository `.wt/init`: versioned with the branch and shared by the team, but requires project buy-in, cannot hold private or gitignored setup, and would execute code from the branch being checked out.
- User-global `$HOME/.config/wt/init`: no per-project customization.
- A declarative copy list: covers copying `.env` but not general one-time setup, and turns into a configuration language.
- Git's `post-checkout` hook: also fires on ordinary branch switches, and `wt` captures `git worktree add`'s output, swallowing the hook's stdout.

## Consequences

- The script is keyed by project name, not by clone or branch. Renaming or moving the main worktree orphans it under the old name, just as it orphans existing worktrees.
- The file is `.init`, not `init`, and re-running is the `--init` flag, so `init` remains a normal branch name.
- The script is not distributed with the repository; users manage it themselves, alongside their dotfiles.
