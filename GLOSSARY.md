# wt

A minimal CLI over git's worktree feature. It adds conventions for where linked worktrees live and which branch they carry; git remains the record of what exists.

## Language

**Worktree**:
A working tree registered with a **Project**, including its main worktree.
_Avoid_: checkout, clone, sandbox, managed worktree

**Main worktree**:
The **Worktree** created by cloning or initializing a **Project**; it owns the shared git directory and can never be removed.
_Avoid_: root worktree, primary worktree

**Linked worktree**:
A **Worktree** added to a **Project** alongside its **Main worktree**.
_Avoid_: secondary worktree, extra worktree

**Project**:
A git repository as seen by `wt`, identified by the basename of its **Main worktree** directory.
_Avoid_: repo name, remote name

**Name**:
The short branch name that identifies a **Linked worktree** and is the last segment of its **Target**.
_Avoid_: slug, id, alias

**Target**:
The directory `$HOME/.worktrees/<project>/<name>` where a **Linked worktree** for a **Name** lives.
_Avoid_: path template, worktree root

**Init script**:
An executable at `$HOME/.worktrees/<project>/.init` that `wt` runs in each newly created **Linked worktree**, and on demand with `wt --init` in the current **Worktree**.
_Avoid_: init hook, setup script, bootstrap script

**Go**:
Leave the invoking shell inside a chosen **Worktree**.
_Avoid_: enter, switch, cd

**Dirty**:
A **Worktree** with modified or staged tracked files, or untracked files.
_Avoid_: unclean, modified worktree

**Merged**:
A branch whose tip is an ancestor of the **Default branch**.
_Avoid_: integrated, applied

**Default branch**:
The branch that `origin/HEAD` names, else `main`, else `master`, else the current `HEAD`.
_Avoid_: main branch (as a generic term)

**Base**:
The commit-ish a new branch is created from when its **Name** does not exist yet.
_Avoid_: start point, parent
