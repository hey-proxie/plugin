#!/usr/bin/env python3
"""List private memory notes with mechanical evidence, as JSON.

Reads only. Never writes, never deletes, never summarises a note. The model
that calls this does the judging; this script only gathers facts that a
person would otherwise grep for by hand. Needs git and Python 3.9 or newer.

Usage:
  scan_notes.py [--repo PATH ...] [--repos-root DIR] [--scope SCOPE]
                [--dir PATH ...] [--project TEXT ...] [--include-user]
                [--include-marked] [--since YYYY-MM-DD | --since-branch]

--repo      Repo the promotion would land in. Repeatable: the first one is the
            target, whose checkout-local agent memory is scanned. Stale-path
            checks run against `git ls-files` in every repo given. Default:
            the git root of the current folder.
--repos-root
            Also check paths against every git repo directly under this
            folder. Linked worktrees (a `.git` file) are skipped, because a
            stale one can hide a path that was deleted.
--scope     Which stores to scan. Default: all.
              auto     ~/.claude/projects/*/memory (every project folder)
              agent    ~/.claude/agent-memory/*
              local    .claude/agent-memory-local/* in the target repo and in
                       the current folder (agents write there when the
                       session starts outside a repo)
              tracked  .claude/agent-memory/* in the same two places. Claude
                       Code calls this the project scope.
--dir       Extra folder of notes to scan (repeatable). Scope is "dir".
--project   Keep only auto-memory folders whose name contains this text
            (repeatable). Project folder names are the launch folder with
            every non-alphanumeric character turned into "-", so they start
            with a dash. A value that starts with a dash works.
--include-user
            Keep `type: user` notes. They are skipped by default.
--include-marked
            Keep notes that carry `promoted:` or `triaged:`. They are skipped
            by default, because a person already decided about them.
--since     Keep notes modified on or after this date (UTC).
--since-branch
            Same, with the earlier of: when the current branch of the target
            repo was created here (reflog), and the oldest author date on the
            branch. A branch checked out from its own remote has no usable
            reflog date, so only the author dates count.

A note's modified time is the later of its `modified:` frontmatter and its file
time. Claude Code writes `modified:` when its Write and Edit tools save a note,
so an edit made another way can leave it stale, and the file time covers that.
A copied file shows the copy time.

Output (JSON on stdout):
  repo, checked_against, repos_failed, since, since_source, skipped_marked,
  skipped_before_since, count, notes.
Each note has: path, scope, folder, name, type, description, bytes, age_days,
  modified, modified_source, session, promoted, triaged, tickets, wikilinks,
  wikilinks_unresolved, same_name_elsewhere, paths_missing, paths_moved.

Exit codes: 0 done. 1 bad input, or the target repo cannot be read (message on
stderr). 2 an argument error.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, NamedTuple

HOME = Path.home()
# datetime.UTC needs Python 3.11, and this script runs on 3.9.
UTC = timezone.utc  # noqa: UP017
SECONDS_PER_DAY = 86400

# A team key and a number. Hint only: the model checks each hit against the tracker.
TICKET = re.compile(r"\b[A-Z][A-Z0-9]{1,6}-\d+\b")
NOT_TICKET_KEYS = frozenset({
    "AES",
    "CVE",
    "CWE",
    "ECMA",
    "ES",
    "GMT",
    "HTTP",
    "ISO",
    "MD",
    "RFC",
    "RSA",
    "SHA",
    "SSL",
    "TLS",
    "UTC",
    "UTF",
})
PATHISH = re.compile(
    r"`([\w@./-]+\.(?:tsx?|jsx?|mjs|cjs|json|md|ya?ml|css|sh|hbs|py)|[\w@.-]+/[\w@./-]+)`"
)
# Notes name their kind in the file name: feedback-x, reference-x, project-x.
TYPE_PREFIX = re.compile(r"^(?:feedback|reference|project|user)-")
GENERIC = frozenset({
    "index.ts",
    "index.tsx",
    "index.js",
    "index.test.ts",
    "index.test.tsx",
    "README.md",
    "package.json",
    "tsconfig.json",
    "AGENTS.md",
    "CLAUDE.md",
    "MEMORY.md",
    "main.tsx",
    "App.tsx",
    "index.types.ts",
})
DEFAULT_REF_FALLBACK = (
    "origin/HEAD is not set in {repo}. Run `git remote set-head origin -a`, or pass --since DATE."
)


class PathIndex(NamedTuple):
    """Every question check_paths asks about the tracked files, answered by a set lookup."""

    files: set[str]
    dirs: set[str]  # folder prefixes: a, a/b for a/b/c.ts
    suffixes: set[str]  # trailing parts after a slash: b/c.ts, c.ts


def unquote(value: str) -> str:
    """Strip one pair of YAML quotes and undo the escapes inside double quotes."""
    value = value.strip()
    if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
        inner = value[1:-1]
        if value[0] == '"':
            return re.sub(r'\\(["\\])', r"\1", inner)
        return inner.replace("''", "'")
    return value


def frontmatter(text: str) -> tuple[dict[str, Any], str]:
    """Return (dict, body). Handles one level of nesting (metadata: type: ...)."""
    if not text.startswith("---"):
        return {}, text
    end = text.find("\n---", 3)
    if end == -1:
        return {}, text
    block, body = text[3:end].strip("\n"), text[end + 4 :].lstrip("\n")
    data: dict[str, Any] = {}
    parent = None
    for line in block.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        m = re.match(r"^(\s*)([\w-]+):\s*(.*)$", line)
        if not m:
            continue
        indent, key, val = len(m.group(1)), m.group(2), unquote(m.group(3))
        if indent == 0:
            if val == "":
                parent = key
                data[key] = {}
            else:
                parent = None
                data[key] = val
        elif parent and isinstance(data.get(parent), dict):
            data[parent][key] = val
    return data, body


def metadata_of(fm: dict[str, Any]) -> dict[str, Any]:
    """The `metadata:` block of a note's frontmatter, or an empty dict."""
    block = fm.get("metadata")
    return block if isinstance(block, dict) else {}


def git_out(repo: str, *args: str) -> str:
    r = subprocess.run(
        ["git", "-C", repo, *args], capture_output=True, text=True, errors="replace", check=False
    )
    return r.stdout.strip() if r.returncode == 0 else ""


def git_files(repo: str) -> list[str] | None:
    """Tracked files of a repo, or None when git cannot list them."""
    r = subprocess.run(
        ["git", "-C", repo, "ls-files"],
        capture_output=True,
        text=True,
        errors="replace",
        check=False,
    )
    return r.stdout.splitlines() if r.returncode == 0 else None


def repo_files(repos: list[str]) -> tuple[PathIndex, dict[str, list[str]], list[str]]:
    """Index the tracked files of every repo. The first repo is the target: if git cannot read it, exit."""
    index = PathIndex(set(), set(), set())
    names: dict[str, list[str]] = {}
    failed: list[str] = []
    for n, repo in enumerate(repos):
        listing = git_files(repo)
        if listing is None:
            if n == 0:
                sys.exit(
                    f"{repo} is not a git repo, or git cannot list its files. Pass --repo PATH."
                )
            failed.append(repo)
            continue
        for f in listing:
            index.files.add(f)
            names.setdefault(f.rsplit("/", 1)[-1], []).append(f)
            parts = f.split("/")
            for i in range(1, len(parts)):
                index.dirs.add("/".join(parts[:i]))
                index.suffixes.add("/".join(parts[i:]))
    return index, names, failed


def has_extension(name: str) -> bool:
    """True for `a.ts` and `a.`, false for `.gitignore`. Same on every Python: pathlib's suffix changed in 3.14."""
    return "." in name.lstrip(".")


def check_paths(
    body: str, index: PathIndex, names: dict[str, list[str]]
) -> tuple[list[str], dict[str, list[str]]]:
    """Paths a note names that no scanned repo tracks (missing), or tracks under another folder (moved)."""
    missing: list[str] = []
    moved: dict[str, list[str]] = {}
    for raw in sorted(set(PATHISH.findall(body))):
        p = (
            raw[2:] if raw.startswith("./") else raw
        )  # keep a leading dot: .claude/ is a real folder
        if p.startswith(("http", "~", "/")) or "*" in p or "<" in p:
            continue
        if re.match(r"^@[\w.-]+/[\w.-]+(@[\w.^~-]+)?$", raw) and not raw.endswith((
            ".ts",
            ".tsx",
            ".md",
            ".json",
        )):
            continue  # npm package spec, not a file path
        if "node_modules/" in raw or raw.startswith("dist/") or "/dist/" in raw:
            continue  # build output and installed packages are not tracked
        if re.search(r"@\d", raw):
            continue  # package@version
        if not ("/" in p or "." in p):
            continue
        p = p.removeprefix("@/")  # the app's src alias
        if p in index.files or p.rstrip("/") in index.dirs or p in index.suffixes:
            continue
        base = p.rsplit("/", 1)[-1]
        if base in names and base not in GENERIC and len(names[base]) <= 3:
            moved[p] = names[base]
        elif "/" in p and has_extension(base):
            missing.append(p)
    return missing, moved


def known_notes() -> tuple[dict[str, list[str]], set[str]]:
    """Notes in auto memory and personal agent memory: by name without its kind prefix, and every exact name."""
    by_name: dict[str, list[str]] = {}
    stems: set[str] = set()
    folders = [
        *(HOME / ".claude" / "projects").glob("*/memory"),
        *(HOME / ".claude" / "agent-memory").glob("*"),
    ]
    for d in folders:
        for f in d.glob("*.md"):
            if f.name != "MEMORY.md":
                stems.add(f.stem)
                by_name.setdefault(TYPE_PREFIX.sub("", f.stem), []).append(str(f.resolve()))
    return by_name, stems


def stores(scope: str, extra: list[str], projects: list[str]) -> list[tuple[str, Path]]:
    out: list[tuple[str, Path]] = []
    if scope in ("auto", "all"):
        for d in sorted((HOME / ".claude" / "projects").glob("*/memory")):
            if not projects or any(text in d.parent.name for text in projects):
                out.append((f"auto:{d.parent.name}", d))
    if scope in ("agent", "all"):
        out.extend(
            (f"agent-personal:{d.name}", d)
            for d in sorted((HOME / ".claude" / "agent-memory").glob("*"))
        )
    out.extend((f"dir:{Path(d).name}", Path(d).resolve()) for d in extra)
    return out


def repo_stores(roots: list[Path], scope: str) -> list[tuple[str, Path]]:
    """Agent memory under each root: the target repo, and the folder the session started in."""
    out: list[tuple[str, Path]] = []
    seen: set[Path] = set()
    for root in roots:
        if root in seen:
            continue
        seen.add(root)
        if scope in ("local", "all"):
            out.extend(
                (f"agent-local:{d.name}", d)
                for d in sorted((root / ".claude" / "agent-memory-local").glob("*"))
            )
        if scope in ("tracked", "all"):
            out.extend(
                (f"repo-tracked:{d.name}", d)
                for d in sorted((root / ".claude" / "agent-memory").glob("*"))
            )
    return out


def parse_when(value: str | None) -> datetime | None:
    """An ISO date or datetime, with or without a zone, as an aware UTC datetime. None if it is not one."""
    if not value:
        return None
    try:
        when = datetime.fromisoformat(value.strip().replace("Z", "+00:00"))
    except ValueError:
        return None
    return when if when.tzinfo else when.replace(tzinfo=UTC)


def branch_start(repo: str) -> tuple[datetime, str]:
    """(datetime, source) for when the current branch of repo started. Exits with a message if unknown."""
    branch = git_out(repo, "rev-parse", "--abbrev-ref", "HEAD")
    if not branch or branch == "HEAD":
        sys.exit(f"--since-branch: {repo} is not on a branch. Pass --since DATE instead.")
    candidates: list[tuple[datetime, str]] = []
    # For a branch made on this machine the oldest reflog entry is "branch: Created from <base>".
    # A branch checked out from its own remote says "Created" at checkout time, which is too late.
    entries = git_out(
        repo, "reflog", "show", "--date=iso-strict", "--format=%gd\t%gs", branch
    ).splitlines()
    if entries:
        selector, _, subject = entries[-1].partition("\t")
        own_remote = re.fullmatch(
            rf"branch: Created from (?:refs/remotes/)?[^/ ]+/{re.escape(branch)}", subject
        )
        m = re.search(r"@\{(.+)\}", selector)
        when = parse_when(m.group(1)) if m else None
        if subject.startswith("branch: Created") and not own_remote and when:
            candidates.append((when, "branch created (reflog)"))
    # Author dates survive a rebase. Committer dates do not.
    default = git_out(repo, "symbolic-ref", "--short", "refs/remotes/origin/HEAD")
    if not default and not candidates:
        sys.exit(f"--since-branch: {DEFAULT_REF_FALLBACK.format(repo=repo)}")
    base = git_out(repo, "merge-base", "HEAD", default) if default else ""
    authored = (
        [parse_when(d) for d in git_out(repo, "log", "--format=%aI", f"{base}..HEAD").splitlines()]
        if base
        else []
    )
    dates = [d for d in authored if d]
    if dates:
        candidates.append((min(dates), "oldest author date on the branch"))
    if not candidates:
        sys.exit(
            "--since-branch: no usable reflog entry and no commits past the base. Pass --since DATE instead."
        )
    return min(candidates)


def modified_of(fm: dict[str, Any], meta: dict[str, Any], mtime: float) -> tuple[datetime, str]:
    """(datetime, source): the later of the `modified:` frontmatter and the file time."""
    from_file = datetime.fromtimestamp(mtime, tz=UTC)
    stamped = parse_when(meta.get("modified") or fm.get("modified"))
    if stamped and stamped >= from_file:
        return stamped, "frontmatter"
    return from_file, "file time"


def target_repos(args: argparse.Namespace) -> list[str]:
    repos: list[str] = [str(Path(r).resolve()) for r in args.repo]
    if not repos:
        top = git_out(str(Path.cwd()), "rev-parse", "--show-toplevel")
        if not top:
            sys.exit("The current folder is not in a git repo. Pass --repo PATH.")
        repos.append(top)
    if args.repos_root:
        for child in sorted(Path(args.repos_root).iterdir()):
            # A linked worktree has a `.git` file. A stale one can hide a deleted path.
            if (child / ".git").is_dir() and str(child.resolve()) not in repos:
                repos.append(str(child.resolve()))
    return repos


def join_project_value(argv: list[str]) -> list[str]:
    """Only for --project: turn `--project -Users-me-work` into `--project=-Users-me-work`.

    Auto-memory project folders are named after the launch folder with every non-alphanumeric
    character turned into "-", so they start with a dash, and argparse would read the value as a flag. A value that starts with "--"
    is left alone, so `--project --since X` is still an error.
    """
    out: list[str] = []
    args = iter(argv)
    for arg in args:
        if arg == "--project":
            value = next(args, None)
            if value is not None and value.startswith("-") and not value.startswith("--"):
                out.append(f"--project={value}")
            else:
                out.extend([arg] if value is None else [arg, value])
        else:
            out.append(arg)
    return out


def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(
        description="List private memory notes with mechanical evidence, as JSON."
    )
    ap.add_argument("--repo", action="append", default=[])
    ap.add_argument("--repos-root")
    ap.add_argument("--scope", default="all", choices=["auto", "agent", "local", "tracked", "all"])
    ap.add_argument("--dir", action="append", default=[])
    ap.add_argument("--project", action="append", default=[])
    ap.add_argument("--include-user", action="store_true")
    ap.add_argument("--include-marked", action="store_true")
    since = ap.add_mutually_exclusive_group()
    since.add_argument("--since")
    since.add_argument("--since-branch", action="store_true")
    return ap


def main() -> None:
    a = build_parser().parse_args(join_project_value(sys.argv[1:]))
    repos = target_repos(a)
    repo = repos[0]
    cutoff, cutoff_source = None, ""
    if a.since:
        cutoff = parse_when(a.since)
        if not cutoff:
            sys.exit(f'--since: "{a.since}" is not a date. Use YYYY-MM-DD.')
        cutoff_source = "given"
    elif a.since_branch:
        cutoff, cutoff_source = branch_start(repo)
    index, names, failed = repo_files(repos)
    roots = [Path(repo)]
    if Path.cwd().resolve() != roots[0]:
        roots.append(Path.cwd().resolve())
    auto_stores = stores(a.scope, a.dir, a.project)
    if (
        a.project
        and a.scope in ("auto", "all")
        and not any(s.startswith("auto:") for s, _ in auto_stores)
    ):
        sys.exit(f"--project: no auto-memory folder name contains {a.project}.")
    all_stores = auto_stores + repo_stores(roots, a.scope)
    now = datetime.now(tz=UTC).timestamp()
    by_name, stems = known_notes()
    skipped = {"marked": 0, "before_since": 0}
    ranked: list[tuple[tuple[bool, str, float], dict[str, Any]]] = []
    for scope, d in all_stores:
        if not d.is_dir():
            continue
        for p in sorted(d.rglob("*.md")):
            if p.name == "MEMORY.md":
                continue
            try:
                text = p.read_text(errors="replace")
                mtime = p.stat().st_mtime
            except OSError:
                continue
            fm, body = frontmatter(text)
            meta = metadata_of(fm)
            ntype = meta.get("type") or fm.get("type") or ""
            if ntype == "user" and not a.include_user:
                continue
            promoted = meta.get("promoted") or fm.get("promoted") or ""
            triaged = meta.get("triaged") or fm.get("triaged") or ""
            if (promoted or triaged) and not a.include_marked:
                skipped["marked"] += 1
                continue
            modified, modified_source = modified_of(fm, meta, mtime)
            if cutoff and modified < cutoff:
                skipped["before_since"] += 1
                continue
            missing, moved = check_paths(body, index, names)
            links = sorted(set(re.findall(r"\[\[([^\]]+)\]\]", text)))
            rel = p.relative_to(d).parts
            note = {
                "path": str(p),
                "scope": scope,
                "folder": rel[0] if len(rel) > 1 else "",
                "name": fm.get("name", p.stem),
                "type": ntype,
                "description": fm.get("description", ""),
                "bytes": len(text.encode()),
                "age_days": int(
                    (now - mtime) / SECONDS_PER_DAY
                ),  # a copied file shows the copy date
                "modified": modified.isoformat(),
                "modified_source": modified_source,
                "session": meta.get("originSessionId") or fm.get("originSessionId") or "",
                "promoted": promoted,
                "triaged": triaged,
                "tickets": sorted(
                    t for t in set(TICKET.findall(text)) if t.split("-")[0] not in NOT_TICKET_KEYS
                ),
                "wikilinks": links,
                "wikilinks_unresolved": [
                    w for w in links if w not in stems and not (p.parent / f"{w}.md").exists()
                ],
                "same_name_elsewhere": sorted({
                    q for q in by_name.get(TYPE_PREFIX.sub("", p.stem), []) if q != str(p.resolve())
                })[:3],
                "paths_missing": missing,
                "paths_moved": moved,
            }
            # Marked notes last, then by store, then the most recently changed first.
            ranked.append(((bool(promoted or triaged), scope, -modified.timestamp()), note))
    ranked.sort(key=lambda item: item[0])
    report = {
        "repo": repo,
        "checked_against": [r for r in repos if r not in failed],
        "repos_failed": failed,
        "since": cutoff.isoformat() if cutoff else "",
        "since_source": cutoff_source,
        "skipped_marked": skipped["marked"],
        "skipped_before_since": skipped["before_since"],
        "count": len(ranked),
        "notes": [note for _, note in ranked],
    }
    sys.stdout.write(json.dumps(report, indent=1) + "\n")


if __name__ == "__main__":
    main()
