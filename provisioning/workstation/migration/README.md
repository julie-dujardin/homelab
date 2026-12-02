## Machine migration

Saves what no remote has: unpushed branches, stashes, worktrees, staged/unstaged/untracked changes, `.git/info/exclude`, `.claude/plans`, `.claude/settings.local.json`. Lists `.env*` files to copy by hand.

Old machine (repos under `~/Documents/git`, `--root` to change, e.g. `~/code/git` on the desktop):

    python3 git-state-export.py ~/git-state

Copy `~/git-state` over (`croc send`), then on the new one:

    python3 git-state-restore.py ~/git-state
