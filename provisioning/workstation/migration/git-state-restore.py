#!/usr/bin/env python3
"""Restore what git-state-export.py saved: clone missing repos, then recreate branches, stashes, worktrees and
uncommitted changes."""
import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path

IMPORT_REFS = "refs/git-state-import"


def git(cwd, *args, check=True):
    r = subprocess.run(["git", "-C", str(cwd), *args], capture_output=True, text=True)
    if check and r.returncode:
        raise RuntimeError(f"git {' '.join(args)} ({cwd}): {r.stderr.strip()}")
    return r


def has(repo, rev):
    return git(repo, "rev-parse", "-q", "--verify", f"{rev}^{{commit}}", check=False).returncode == 0


def ensure(repo, sha, remote):
    """GitHub still serves commits that left every branch (force-push, deleted branch) by SHA."""
    if not has(repo, sha) and remote:
        git(repo, "fetch", "-q", "origin", sha, check=False)
    return has(repo, sha)


def is_ancestor(repo, a, b):
    return git(repo, "merge-base", "--is-ancestor", a, b, check=False).returncode == 0


def tip(repo, branch):
    r = git(repo, "rev-parse", "-q", "--verify", f"refs/heads/{branch}", check=False)
    return r.stdout.strip() if r.returncode == 0 else None


def apply_changes(checkout, patches, notes):
    for name, args in (("staged", ["--index"]), ("unstaged", []), ("untracked", [])):
        p = patches / f"{name}.patch"
        if not p.exists():
            continue
        if git(checkout, "apply", *args, str(p), check=False).returncode == 0:
            continue
        if git(checkout, "apply", "--3way", str(p), check=False).returncode == 0:
            notes.append(f"{checkout}: {name} changes applied with conflicts to resolve")
        else:
            notes.append(f"{checkout}: {name} changes not applied, patch kept at {p}")


def place(repo, branch, head, notes, where):
    """The ref to check out so a checkout sits exactly at `head`, as it did when exported."""
    if branch and tip(repo, branch) == head:
        return branch
    if branch and tip(repo, f"restored/{branch}") == head:
        return f"restored/{branch}"
    if branch:
        notes.append(f"{where}: {branch} has moved on, checked out its exported commit detached")
    return head


def restore_repo(src, dest, notes):
    info = json.loads((src / "info.json").read_text())
    remote = info["remote"]
    cloned = not dest.exists()
    if cloned:
        if not remote:
            notes.append(f"{dest}: no remote to clone from, skipped")
            return
        dest.parent.mkdir(parents=True, exist_ok=True)
        git(dest.parent, "clone", "-q", remote, dest.name)
    elif git(dest, "status", "--porcelain").stdout.strip():
        notes.append(f"{dest}: has uncommitted changes, skipped")
        return
    elif remote:
        git(dest, "fetch", "-q", "--prune", "origin")

    bundle = src / "local.bundle"
    if bundle.exists():
        with bundle.open("rb") as f:
            prereqs = []
            f.readline()
            for line in iter(f.readline, b"\n"):
                if line.startswith(b"-"):
                    prereqs.append(line[1:].split()[0].decode())
        missing = [s for s in prereqs if not ensure(dest, s, remote)]
        if missing:
            notes.append(f"{dest}: bundle needs commits that are gone: {missing}")
        else:
            git(dest, "fetch", "-q", str(bundle),
                f"+refs/heads/*:{IMPORT_REFS}/heads/*", f"+refs/git-state-export/*:{IMPORT_REFS}/*")

    current = git(dest, "branch", "--show-current").stdout.strip()
    for b in info["branches"]:
        name, sha = b["name"], b["sha"]
        if not ensure(dest, sha, remote):
            notes.append(f"{dest}: branch {name} lost (commit {sha[:8]} is gone)")
            continue
        old = tip(dest, name)
        # A fresh clone has no local work: its branches take the exported tips, even behind upstream.
        if old != sha and (old is None or cloned or is_ancestor(dest, old, sha)):
            if name == current:
                git(dest, "reset", "-q", "--hard", sha)
            elif git(dest, "branch", "-q", "-f", name, sha, check=False).returncode:
                notes.append(f"{dest}: {name} is checked out in a worktree, left at {old[:8]}")
        elif old != sha and not is_ancestor(dest, sha, old):
            git(dest, "branch", "-q", "-f", f"restored/{name}", sha)
            notes.append(f"{dest}: {name} diverged from the export, exported tip kept as restored/{name}")
        if b["upstream"] and has(dest, f"refs/remotes/{b['upstream']}"):
            git(dest, "branch", "-q", "--set-upstream-to", b["upstream"], name, check=False)

    for i, s in reversed(list(enumerate(info["stashes"]))):
        if has(dest, s["sha"]):
            git(dest, "stash", "store", "-m", s["message"], s["sha"])
        else:
            notes.append(f"{dest}: stash@{{{i}}} lost ({s['message']})")

    main_checkout, *worktrees = info["checkouts"]
    for i, wt in enumerate(worktrees, start=1):
        path = (dest / wt["path"]).resolve()
        if path.exists():
            notes.append(f"{path}: exists, skipped")
            continue
        if not wt["head"] or not ensure(dest, wt["head"], remote):
            notes.append(f"{path}: commit {wt['head']} is gone, worktree skipped")
            continue
        ref = place(dest, wt["branch"], wt["head"], notes, path)
        if ref == wt["branch"] and git(dest, "worktree", "add", "-q", str(path), ref, check=False).returncode == 0:
            pass
        else:
            git(dest, "worktree", "add", "-q", "--detach", str(path), wt["head"])
        apply_changes(path, src / "checkouts" / str(i), notes)

    if main_checkout["head"] and ensure(dest, main_checkout["head"], remote):
        git(dest, "checkout", "-q", place(dest, main_checkout["branch"], main_checkout["head"], notes, dest))
        apply_changes(dest, src / "checkouts" / "0", notes)

    if (src / "exclude").is_file():
        exclude = dest / ".git" / "info" / "exclude"
        exclude.parent.mkdir(exist_ok=True)
        have = set(exclude.read_text().splitlines()) if exclude.exists() else set()
        new = [l for l in (src / "exclude").read_text().splitlines() if l.strip() and not l.startswith("#") and l not in have]
        if new:
            with exclude.open("a") as f:
                f.write("\n".join(new) + "\n")

    if (src / "claude" / "plans").is_dir():
        shutil.copytree(src / "claude" / "plans", dest / ".claude" / "plans", dirs_exist_ok=True)
    if (src / "claude" / "settings.local.json").is_file() and not (dest / ".claude" / "settings.local.json").exists():
        shutil.copy2(src / "claude" / "settings.local.json", dest / ".claude" / "settings.local.json")

    for ref in git(dest, "for-each-ref", "--format=%(refname)", IMPORT_REFS).stdout.split():
        git(dest, "update-ref", "-d", ref)
    for f in info["env_files"]:
        notes.append(f"{dest / f}: recreate it")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("export", type=Path)
    ap.add_argument("--root", type=Path, default=Path.home() / "Documents" / "git")
    args = ap.parse_args()
    repos = json.loads((args.export / "manifest.json").read_text())["repos"]
    notes = []
    for rel in repos:
        try:
            restore_repo(args.export / "repos" / rel, args.root / rel, notes)
            print(f"{rel}: done")
        except RuntimeError as e:
            notes.append(f"{rel}: failed: {e}")
            print(f"{rel}: failed", file=sys.stderr)
    for n in notes:
        print(n)


if __name__ == "__main__":
    main()
