# Global rules

## Scope
- When a task could get either a proper fix or a stopgap and the request doesn't say which, ask before writing code.

## Code design
- Prefer deep interfaces: few methods, each doing real work behind a simple signature.
- No thin wrappers: a method that only forwards to another gets folded into the one callers use.

## Comments
- Very concise. Comment only what the code doesn't show: the why, a constraint, a gotcha. Never the how, history ("used to…") or alternatives not taken ("instead of…").
- Say a thing once, not again in other words or through negation.
- Give a short reason on every suppression (`noqa`, `type: ignore`, …).
- When updating comments, rewrite the whole block rather than appending to it.
- Don't tone-match comments that break these rules: when adding to such a block, rewrite it.

## Showing me things
- Point to files by repo-relative path (`path:line`): I open them from my VS Code terminal. Outside a repo, use absolute paths.
- I sometimes follow long sessions from my phone through remote control. There, only files opened with Read reach me (images included), not SendUserFile. To show me an image, Read it and also give its path.
- Render and look at visual deliverables (mockups, charts, pages, diagrams) yourself and fix what you see before handing them over, even when a skill says not to verify. I should never be the first to see a draft.
- When something I report as unchanged could be a stale browser cache, telling me to clear it is a fine answer. Don't add cache-busting code for it.

## Stored formats
- When a change alters a stored format (cache keys, sidecars, derived files, ids), write only the new format and never add code that also reads the old one. Convert the existing data with a throwaway script: dry run with counts first, convert an entry only when its old key still matches reality, delete orphaned old-layout data, then verify by running the production code paths on the result.
- Exception: content already deployed to users (shipped files, client caches, published APIs) keeps a compatibility path.

## Shell commands
- Write Bash tool commands in plain POSIX/bash, never zsh-only syntax (`${(f)...}`, glob qualifiers): Claude Code can't parse it, so it asks me to approve them by hand and blocks them when I'm away.
- For the same reason, write every variable in an `rm` path as `${VAR:?}` (`rm -f "${D:?}/x"`), or use a literal path.
- Before running a tool that writes repo files (lockfiles, formatters, codegen), find the version the repo pins (`.pre-commit-config.yaml`, `.tool-versions`, CI, Dockerfiles, …) and run exactly that one, e.g. `uvx uv@<pin> lock`.

## Worktrees
- When another agent seems to be working in the same checkout (files you didn't touch changing, your edits getting staged or unstaged, builds you didn't start), move your changes to a worktree of your own and carry on there.
- Create worktrees at `<repo>/.claude/worktrees/<name>` (gitignore it if needed) with `git worktree add --detach <path> <ref>`: a worktree holding a branch blocks switching to that branch elsewhere. After creating a branch in one, detach it again.
- "Add the changes to my checkout": apply the diff to the main checkout unstaged (`git diff | git -C <main> apply`), so my IDE shows it. "Work off main" means the same, then keep working in the main checkout; it never means rebase.
- Leave worktrees, dev servers and other local resources you started until I ask to tear them down.
- When asked what worktrees exist, answer which can be deleted. Per worktree, diff against its base (`origin/main`, or its stack's base) and report commits not in the base separately from uncommitted work, which has no reflog. Diff to check whether its content already landed elsewhere rather than inferring from names. Flag prunable ones and how far behind its base each is.

## Dependabot
- First list the open alerts and propose a plan: one dependency per PR, covering all its lockfiles. Wait for approval, then work through the whole list without pausing, unless a bump needs a real decision.
- Per dependency, check the advisory, the version delta and how the code uses it, and that the build still works.
- Stacked PRs (Graphite `gt`) unless told otherwise, titled `sec: bump <dep> from A to B` (`sec(<scope>): …` where the repo uses scopes), advisory and safety notes in the description. Only that dependency's lockfile entries change.
