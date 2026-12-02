#!/usr/bin/env python3
"""Save the local-only git state of every repo under --root into OUT, for git-state-restore.py."""
import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

MAX_UNTRACKED_BYTES = 50 * 1024 * 1024
TMP_REFS = "refs/git-state-export"
PRUNE_DIRS = {"node_modules", ".venv", "venv"}


def git(cwd, *args, check=True):
    r = subprocess.run(["git", "-C", str(cwd), *args], capture_output=True)
    if check and r.returncode:
        raise RuntimeError(f"git {' '.join(args)} ({cwd}): {r.stderr.decode(errors='replace').strip()}")
    return r.stdout


def text(cwd, *args, check=True):
    return git(cwd, *args, check=check).decode().strip()


def local_only(repo, sha):
    return int(text(repo, "rev-list", "--count", sha, "--not", "--remotes")) > 0


def find_repos(root):
    for dirpath, dirnames, _ in os.walk(root):
        if os.path.isdir(os.path.join(dirpath, ".git")):
            dirnames[:] = []
            yield Path(dirpath)
        else:
            dirnames[:] = [d for d in dirnames if d not in PRUNE_DIRS]


def worktrees(repo):
    """Main checkout first, as in `git worktree list`."""
    entries, cur = [], {}
    for line in text(repo, "worktree", "list", "--porcelain").splitlines() + [""]:
        if not line:
            if cur:
                entries.append(cur)
            cur = {}
            continue
        key, _, val = line.partition(" ")
        cur[key] = val
    return [
        {"path": e["worktree"], "head": e.get("HEAD"), "branch": e.get("branch", "").removeprefix("refs/heads/") or None}
        for e in entries
        if "prunable" not in e and "bare" not in e and os.path.isdir(e["worktree"])
    ]


def save_changes(checkout, out, skipped):
    """Staged, unstaged and untracked changes as three patches."""
    out.mkdir(parents=True, exist_ok=True)
    (out / "staged.patch").write_bytes(git(checkout, "diff", "--cached", "--binary"))
    (out / "unstaged.patch").write_bytes(git(checkout, "diff", "--binary"))
    untracked = b""
    for f in git(checkout, "ls-files", "--others", "--exclude-standard", "-z").decode().split("\0"):
        # A trailing slash is a nested repo or worktree, saved on its own.
        if not f or f.endswith("/"):
            continue
        if os.lstat(os.path.join(checkout, f)).st_size > MAX_UNTRACKED_BYTES:
            skipped.append(os.path.join(checkout, f))
            continue
        untracked += git(checkout, "diff", "--no-index", "--binary", "--", "/dev/null", f, check=False)
    (out / "untracked.patch").write_bytes(untracked)
    for p in out.iterdir():
        if p.stat().st_size == 0:
            p.unlink()


def export_repo(repo, out, skipped):
    branches = []
    for line in text(repo, "for-each-ref", "--format=%(refname:short)%00%(objectname)%00%(upstream:short)", "refs/heads").splitlines():
        name, sha, upstream = line.split("\0")
        branches.append({"name": name, "sha": sha, "upstream": upstream or None})
    stashes = []
    for line in text(repo, "stash", "list", "--format=%H%x00%gs").splitlines():
        sha, message = line.split("\0", 1)
        stashes.append({"sha": sha, "message": message})
    checkouts = []
    for i, wt in enumerate(worktrees(repo)):
        save_changes(wt["path"], out / "checkouts" / str(i), skipped)
        checkouts.append({"path": os.path.relpath(wt["path"], repo), "head": wt["head"], "branch": wt["branch"]})

    tmp = {f"{TMP_REFS}/stash/{i}": s["sha"] for i, s in enumerate(stashes)}
    tmp.update({f"{TMP_REFS}/checkout/{i}": c["head"] for i, c in enumerate(checkouts) if c["head"]})
    try:
        for ref, sha in tmp.items():
            git(repo, "update-ref", ref, sha)
        refs = [f"refs/heads/{b['name']}" for b in branches] + list(tmp)
        refs = [r for r in refs if local_only(repo, r)]
        if refs:
            git(repo, "bundle", "create", "-q", str(out / "local.bundle"), *refs, "--not", "--remotes")
    finally:
        for ref in tmp:
            git(repo, "update-ref", "-d", ref, check=False)

    exclude = repo / ".git" / "info" / "exclude"
    if exclude.is_file():
        shutil.copy2(exclude, out / "exclude")

    claude = repo / ".claude"
    if (claude / "plans").is_dir():
        shutil.copytree(claude / "plans", out / "claude" / "plans")
    if (claude / "settings.local.json").is_file():
        (out / "claude").mkdir(exist_ok=True)
        shutil.copy2(claude / "settings.local.json", out / "claude")

    ignored = git(repo, "ls-files", "--others", "--ignored", "--exclude-standard", "--directory", "-z").decode().split("\0")
    info = {
        "remote": text(repo, "remote", "get-url", "origin", check=False) or None,
        "branches": branches,
        "stashes": stashes,
        "checkouts": checkouts,
        "env_files": sorted(f for f in ignored if os.path.basename(f).startswith(".env")),
    }
    (out / "info.json").write_text(json.dumps(info, indent=2) + "\n")
    return info


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("out", type=Path)
    ap.add_argument("--root", type=Path, default=Path.home() / "Documents" / "git")
    args = ap.parse_args()
    root, out = args.root.resolve(), args.out.resolve()
    if out.is_relative_to(root):
        sys.exit("OUT must be outside --root")
    if out.exists() and any(out.iterdir()):
        sys.exit("OUT must be empty")

    repos, skipped, env_files = [], [], []
    for repo in sorted(find_repos(root)):
        rel = str(repo.relative_to(root))
        info = export_repo(repo, out / "repos" / rel, skipped)
        repos.append(rel)
        env_files += [f"{rel}/{f}" for f in info["env_files"]]
        print(f"{rel}: {len(info['branches'])} branches, {len(info['stashes'])} stashes, {len(info['checkouts']) - 1} worktrees")
    (out / "manifest.json").write_text(json.dumps({"repos": repos}, indent=2) + "\n")
    for f in skipped:
        print(f"not saved, over {MAX_UNTRACKED_BYTES >> 20} MB: {f}")
    for f in env_files:
        print(f"not saved, copy it yourself: {f}")


if __name__ == "__main__":
    main()
