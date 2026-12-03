#!/usr/bin/env python3
"""Scope of a PR that touches the Mac CI flag (#1639): `.github/mac-ci-workaround` changes alone, never with another file.

The flag is read from the PR's own commit, so a PR carrying it and other changes could switch the workaround on for itself.
Reads the PR's changed paths (one per line) on stdin; exits 1 when the flag is among them with any other path.
Used by the `mac-ci-flag` job of ci.yml; docs/agents/ORCHESTRATION.md, "Local App run on the Mac".

  git diff --no-renames --name-only origin/<base>...HEAD | scripts/mac_ci_flag_scope.py
"""
import sys

FLAG = ".github/mac-ci-workaround"


def check(paths):
    """Return (ok, message) for the changed paths of a PR."""
    changed = {p.strip() for p in paths if p.strip()}
    others = sorted(changed - {FLAG})
    if FLAG in changed and others:
        return False, f"{FLAG} must be the only file of its PR; also changed: {', '.join(others)}"
    return True, "ok"


def main(stdin=None):
    ok, message = check((stdin or sys.stdin).read().splitlines())
    if ok:
        return 0
    print(f"::error title=Mac CI flag::{message}")
    return 1


if __name__ == "__main__":
    sys.exit(main())
