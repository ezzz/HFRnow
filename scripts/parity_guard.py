#!/usr/bin/env python3
"""Parity guard: what the parity reset removed stays removed (#1897, umbrella #1911).

The parity reset brings SwiftHFR back to the legacy app 1:1 (ezzz, 2026-12-13): every UI/UX gap is removed by PR,
history is not rewritten, and this check is what keeps removed code from coming back. `scripts/parity_guard.json`
lists, per removal, the paths (globs) that must not exist and the source patterns that must not appear, with the
issue that removed them. A PR that adds an entry removes the code at the same time; an entry is only
dropped on ezzz's decision, written on the issue it names.

Globs use fnmatch, case-sensitive: `*` also crosses `/`, so `App/SwiftHFR/Experimental/*` covers the whole folder.
Limits: code brought back under another name or path, in a file type no pattern lists, or split across lines is
not caught; the removal PRs choose patterns wide enough, and reviewers cover the rest.
Exit 0 clean, 1 something removed is back, 2 the manifest is invalid. Standard library only.
CI runs it through scripts/tests/test_parity_guard.py; by hand: python3 scripts/parity_guard.py
"""
from __future__ import annotations

import argparse
import fnmatch
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SELF = {"scripts/parity_guard.py", "scripts/parity_guard.json", "scripts/tests/test_parity_guard.py"}


ENTRY_KEYS = {"issue", "reason", "paths", "patterns"}
PATTERN_KEYS = {"regex", "files"}


def _strings(value) -> bool:
    return isinstance(value, list) and all(isinstance(item, str) and item for item in value)


def _problems(entries) -> list[str]:
    if not isinstance(entries, list):
        return ["`entries` must be a list"]
    problems = []
    for index, item in enumerate(entries):
        where = f"entry {index}"
        if not isinstance(item, dict):
            problems.append(f"{where}: must be an object")
            continue
        unknown = set(item) - ENTRY_KEYS
        if unknown:
            problems.append(f"{where}: unknown key(s) {sorted(unknown)}")
        if not isinstance(item.get("reason"), str) or not item.get("reason"):
            problems.append(f"{where}: missing reason")
        issue = item.get("issue")
        if not isinstance(issue, int) or isinstance(issue, bool) or issue < 1:
            problems.append(f"{where}: missing issue (a positive number)")
        paths, patterns = item.get("paths", []), item.get("patterns", [])
        if not _strings(paths) and paths != []:
            problems.append(f"{where}: paths must be a list of globs")
        if not isinstance(patterns, list):
            problems.append(f"{where}: patterns must be a list")
            patterns = []
        if not paths and not patterns:
            problems.append(f"{where}: forbids nothing (no paths, no patterns)")
        for number, pattern in enumerate(patterns):
            at = f"{where}, pattern {number}"
            if not isinstance(pattern, dict):
                problems.append(f"{at}: must be an object")
                continue
            unknown = set(pattern) - PATTERN_KEYS
            if unknown:
                problems.append(f"{at}: unknown key(s) {sorted(unknown)}")
            if not _strings(pattern.get("files")) or not pattern.get("files"):
                problems.append(f"{at}: files must be a non-empty list of globs")
            regex = pattern.get("regex")
            if not isinstance(regex, str) or not regex:
                problems.append(f"{at}: missing regex")
                continue
            try:
                re.compile(regex)
            except re.error as error:
                problems.append(f"{at}: regex {regex!r} does not compile ({error})")
    return problems


def load(manifest: Path) -> list[dict]:
    try:
        data = json.loads(manifest.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        print(f"parity guard: invalid manifest {manifest}: {error}")
        raise SystemExit(2) from None
    entries = data.get("entries") if isinstance(data, dict) else None
    problems = ["`entries` is missing"] if entries is None else _problems(entries)
    if problems:
        print("\n".join(f"parity guard: {p}" for p in problems))
        raise SystemExit(2)
    return entries


def files_of(root: Path) -> list[str]:
    """Tracked and untracked (not ignored) files of a git checkout, else every file under root."""
    if (root / ".git").exists():
        try:
            out = subprocess.run(
                ["git", "-C", str(root), "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                capture_output=True, check=True,
            ).stdout
            names = {name.decode("utf-8", "surrogateescape") for name in out.split(b"\0") if name}
            return sorted(name for name in names if (root / name).is_file())
        except (OSError, subprocess.CalledProcessError):
            pass
    found = []
    for directory, _, names in os.walk(root):
        for name in names:
            found.append((Path(directory) / name).relative_to(root).as_posix())
    return sorted(found)


def matches(path: str, globs: list[str]) -> bool:
    return any(fnmatch.fnmatchcase(path, glob) for glob in globs)


def check(root: Path, entries: list[dict]) -> list[str]:
    files = [f for f in files_of(root) if f not in SELF]
    violations = []
    for item in entries:
        tag = f"#{item['issue']} ({item['reason']})"
        for path in files:
            if matches(path, item.get("paths", [])):
                violations.append(f"{path}: removed by {tag}")
        for pattern in item.get("patterns", []):
            regex = re.compile(pattern["regex"])
            for path in files:
                if not matches(path, pattern["files"]):
                    continue
                try:
                    text = (root / path).read_text(encoding="utf-8", errors="replace")
                except OSError:
                    continue
                for number, line in enumerate(text.splitlines(), 1):
                    if regex.search(line):
                        violations.append(f"{path}:{number}: `{pattern['regex']}` removed by {tag}")
    return violations


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--manifest", type=Path, default=ROOT / "scripts" / "parity_guard.json")
    args = parser.parse_args()
    entries = load(args.manifest)
    violations = check(args.root, entries)
    for violation in violations:
        print(violation)
    print(f"parity guard: {len(entries)} entr{'y' if len(entries) == 1 else 'ies'}, {len(violations)} violation(s)")
    return 1 if violations else 0


if __name__ == "__main__":
    sys.exit(main())
