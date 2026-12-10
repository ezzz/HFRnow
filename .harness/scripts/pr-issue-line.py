#!/usr/bin/env python3
r"""The one parser of a PR's issue line (Belayline harness, CONVENTIONS.md §Pull requests).

Grammar, stated once here and in CONVENTIONS.md:
  - a closing keyword of GitHub (close, closes, closed, fix, fixes, fixed, resolve, resolves, resolved) or `ref`/`refs`,
    any case, as a whole word, optionally followed by `:`, then spaces or tabs, then `#<number>` of this repository;
  - anywhere in a line: `Closes #12`, `- Closes #12`, `**Closes #12**`, `LOT-012 · Closes #12` all count;
  - not inside an HTML comment (the PR template's hints); not `owner/repo#12` (another repository's issue);
  - the closing keywords put the number in `closes`, `ref`/`refs` in `refs`;
  - `Direct-PR: <reason>` at the start of a line stands for a PR without an issue (its own check, `direct_pr`);
  - `\b` and `\d` are ASCII (`Closes #12é` counts, `Closes #٣` does not), as in the JavaScript copy; text in a code
    fence or a `>` quote counts, an unterminated `<!--` hides nothing (both accepted, never seen in a PR body).

Readers: merge-gate.py (the `issue` body line), readme-progress.py and issue-reconcile.py (a PR's linked issues).
pr-hygiene.yml, in JavaScript, carries PATTERN, DIRECT_PR_PATTERN and COMMENT_PATTERN verbatim (checked by
scripts/tests/test_pr_issue_line.py). Standard library only; imported by path from its neighbours.
Usage: pr-issue-line.py < body   prints {"closes": [...], "refs": [...], "issue": n|null} as JSON.
"""
import json
import re
import sys

# Kept free of Python-only syntax: pr-hygiene.yml uses the same strings as JavaScript regular expressions
PATTERN = r"\b(close[sd]?|fix(?:e[sd])?|resolve[sd]?|refs?)\b:?[ \t]+#(\d+)\b"
DIRECT_PR_PATTERN = r"^Direct-PR:[ \t]*\S"
COMMENT_PATTERN = r"<!--[\s\S]*?-->"

# re.A: `\b` and `\d` match ASCII only, as in JavaScript, so both copies accept the same bodies
LINE_RE = re.compile(PATTERN, re.I | re.A)
DIRECT_PR_RE = re.compile(DIRECT_PR_PATTERN, re.I | re.M | re.A)
COMMENT_RE = re.compile(COMMENT_PATTERN)


def parse(body):
    """{"closes": [n, ...], "refs": [n, ...]} of a PR body, each in order of appearance, without repeats."""
    found = {"closes": [], "refs": []}
    for keyword, number in LINE_RE.findall(COMMENT_RE.sub("", body or "")):
        kind = found["refs" if keyword.lower().startswith("ref") else "closes"]
        if int(number) not in kind:
            kind.append(int(number))
    return found


def issue(body):
    """The PR's issue: the first `Closes`-like number, else the first `Refs` one, else None."""
    found = parse(body)
    return (found["closes"] or found["refs"] or [None])[0]


def linked(body):
    """Every issue of this repository the body names on an issue line, closing or not."""
    found = parse(body)
    return set(found["closes"]) | set(found["refs"])


def direct_pr(body):
    """True if the body declares a PR without an issue (`Direct-PR: <reason>` at the start of a line)."""
    return bool(DIRECT_PR_RE.search(COMMENT_RE.sub("", body or "")))


if __name__ == "__main__":
    text = sys.stdin.read()
    print(json.dumps({**parse(text), "issue": issue(text)}))
