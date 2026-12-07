#!/usr/bin/env python3
"""Gate of the CI's Mac-validated macOS jobs (#1632), used only while the operator's flag file .github/mac-ci-workaround is `on` (#1637).

The gate passes only if the newest commit status of CONTEXT on the exact head SHA, posted by an account of
ALLOWED_CREATORS, is `success`. A status on any other SHA, another context, another account (#1639) or an older status of
the same context never counts. Temporary workaround, never the norm:
docs/agents/ORCHESTRATION.md, "Local App run on the Mac".

  scripts/mac_validation_gate.py --repo ezzz/HFRnow --sha <40 hex> --context app-tests/mac [--pr N]
"""
import argparse
import json
import re
import subprocess
import sys

SHA = re.compile(r"[0-9a-f]{40}")
# The accounts the Mac posts its statuses with (scripts/mac-ci.sh uses the Mac's own `gh` login): the operator's, by the
# operator's answer on #1639 (2026-12-03). Anything else counts as no Mac validation. Exact match, kept in the repository.
# Validation runs only from the maintainer's Mac, `gh` logged in as francoisgn, through scripts/mac-ci.sh <PR> --post. The
# whole workaround is temporary (macOS runner shortage). `ezzz`, the repository owner, can override the rule (ruleset, or this
# tuple by PR), which is why that account is not listed.
ALLOWED_CREATORS = ("francoisgn",)
PAGE_SIZE = 100
MAX_PAGES = 10


def posted_by_mac(status):
    creator = status.get("creator")
    return isinstance(creator, dict) and creator.get("login") in ALLOWED_CREATORS


def newest_state(statuses, context):
    """State of the newest status of `context` by an allowed account, or None when there is none."""
    mine = [s for s in statuses if isinstance(s, dict) and s.get("context") == context and posted_by_mac(s)]
    if not mine:
        return None
    return max(mine, key=lambda s: (s.get("created_at") or "", s.get("id") or 0)).get("state")


def failure_message(sha, pr):
    how = f"scripts/mac-ci.sh {pr} --post" if pr else "scripts/mac-ci.sh <PR> --post"
    return f"no Mac validation for {sha}: run {how}"


def check(sha, context, fetch_page, pr=None):
    """Return (ok, message). `fetch_page(n)` returns the n-th page of the statuses of `sha` (a list)."""
    # A full SHA only: a branch or tag name given to the statuses endpoint would read another commit's statuses.
    if not SHA.fullmatch(sha or ""):
        return False, f"not a full commit sha: {sha!r}"
    statuses = []
    for page in range(1, MAX_PAGES + 1):
        rows = fetch_page(page)
        statuses.extend(rows)
        if len(rows) < PAGE_SIZE:
            break
    state = newest_state(statuses, context)
    if state == "success":
        return True, f"{context} is success on {sha}"
    if state is None:
        return False, failure_message(sha, pr)
    return False, f"{failure_message(sha, pr)} (newest {context} on this sha is {state})"


def gh_page(repo, sha):
    def fetch(page):
        out = subprocess.run(
            ["gh", "api", "-X", "GET", f"repos/{repo}/commits/{sha}/statuses",
             "-f", f"per_page={PAGE_SIZE}", "-f", f"page={page}"],
            check=True, capture_output=True, text=True).stdout
        return json.loads(out)
    return fetch


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("--repo", required=True)
    p.add_argument("--sha", required=True)
    p.add_argument("--context", required=True)
    p.add_argument("--pr")
    a = p.parse_args(argv)
    ok, message = check(a.sha, a.context, gh_page(a.repo, a.sha), a.pr)
    if ok:
        print(message)
        return 0
    print(f"::error title=Mac validation::{message}")
    return 1


if __name__ == "__main__":
    sys.exit(main())
