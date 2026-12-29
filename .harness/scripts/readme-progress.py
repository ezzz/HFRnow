#!/usr/bin/env python3
"""README progress table generated from the issues (README-STANDARD.md §3): it cannot lie, it is read from GitHub.

One row per lot (`type: epic` issue, open or closed): title, state, closed/total sub-issues, links to the issue and
to its PRs. A project without epics gets one row per GitHub milestone (closed/total issues). Only the text between
`<!-- harness:begin progress -->` and `<!-- harness:end progress -->` is rewritten; without markers, nothing is.

Lot state, first rule that applies (open issues with zero or several `status:` labels are flagged ⚠ and ignored):
  🟢 shipped      every sub-issue closed
  🟠 in review    a linked PR is open and not a draft
  🔵 in progress  `status: claimed` on the epic or an open sub-issue
  🔴 blocked      `status: blocked` or `status: needs-decision` on the epic itself, or on open sub-issues while none
                  is `status: ready` (or claimed): work cannot move. With one ready or claimed, the blocked ones are
                  only counted: "⚪ to do (2 waiting)", "🔵 in progress (2 waiting)"
  ⏸ on hold      `status: on-hold` (held by a decision, not a dependency), when none of the above applies
  ⚪ to do        otherwise
An epic with no sub-issue is a leaf lot (a project that tracks each lot as one issue): its state comes from the issue
itself by the same rules, its progress is 1/1 (closed = 🟢 shipped) or 0/1, and there is no ⚠ for the missing sub-issues.
A leaf epic closed as not planned or duplicate is not a row (it never shipped). An umbrella epic, whose sub-issues are all `type: epic` themselves, is not a row: its lots are.
Lots column: the `LOT-…` ids found at the start of the sub-issues' titles, so the block names every lot a milestone-like
epic holds (readme-check.py requires each id of docs/LOTS.md in the block); the column is absent when none has one.
A PR belongs to a lot when its body names the epic or one of its sub-issues on an issue line (Closes/Fixes/Resolves/Refs
`#n`, read by pr-issue-line.py); a PR closed without merge is not linked.
Milestone state: 🟢 closed or all issues closed · 🔵 some closed · ⚪ none closed · ⚠ no issue.

Usage: readme-progress.py [--repo owner/name] [--readme README.md] [--check]
  --check  writes nothing; exits 1 if the committed block differs from the generated one (the diff is printed).
Exit codes: 0 written or up to date; 1 drift (--check); 2 nothing done: no token, no network, API error, no markers.
Token: GH_TOKEN (or GITHUB_TOKEN), read access to issues and pull requests. Repository: --repo or GITHUB_REPOSITORY.
API (REST, 2022-11-28): GET /repos/{o}/{r}/issues, /issues/{n}/sub_issues, /pulls, /milestones
(docs.github.com/en/rest/issues/sub-issues, /rest/issues/milestones, /rest/pulls/pulls). Standard library only.
"""
import argparse
import difflib
import importlib.util
import json
import os
import pathlib
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.github.com"
BEGIN, END = "<!-- harness:begin progress -->", "<!-- harness:end progress -->"
EPIC_LABEL = "type: epic"
STATUS_PREFIX = "status: "
CLAIMED = "status: claimed"
BLOCKED = ("status: blocked", "status: needs-decision")
READY = "status: ready"
ON_HOLD = "status: on-hold"
PER_PAGE = 100
MAX_PAGES = 50   # 5,000 items per list: a bound, so a misbehaving API cannot loop forever
LOT_ID = re.compile(r"LOT-[A-Za-z0-9]+\b")   # id of readme-check.py, read here at the start of a sub-issue title
# A PR's linked issues: its Closes/Fixes/Resolves/Refs #n lines, read by the one parser vendored next to this script
_spec = importlib.util.spec_from_file_location("pr_issue_line",
                                               pathlib.Path(__file__).resolve().with_name("pr-issue-line.py"))
_issue_line = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_issue_line)
linked_issues = _issue_line.linked


class FetchError(Exception):
    """The API could not be read (network, HTTP error, invalid JSON): nothing is written."""


def github(token):
    """HTTP function `http(path) -> JSON` on the GitHub REST API (the tests inject their own)."""
    def http(path):
        req = urllib.request.Request(API + path, headers={"Authorization": f"Bearer {token}",
                                                          "Accept": "application/vnd.github+json",
                                                          "X-GitHub-Api-Version": "2022-11-28",
                                                          "User-Agent": "belayline-readme-progress"})
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                return json.loads(resp.read() or b"null")
        except urllib.error.HTTPError as e:
            raise FetchError(f"GET {path}: HTTP {e.code} {e.read().decode(errors='replace')[:300]}") from None
        except (urllib.error.URLError, OSError, ValueError) as e:
            raise FetchError(f"GET {path}: {e}") from None
    return http


def paged(http, path):
    """Every item of a paginated list (`per_page` already in `path`)."""
    items = []
    for page in range(1, MAX_PAGES + 1):
        batch = http(f"{path}&page={page}")
        if not isinstance(batch, list):
            raise FetchError(f"GET {path}: a list was expected")
        items += batch
        if len(batch) < PER_PAGE:
            break
    return items


def _labels(item):
    return [lb["name"] if isinstance(lb, dict) else lb for lb in item.get("labels", [])]


def _statuses(item):
    return [lb for lb in _labels(item) if lb.startswith(STATUS_PREFIX)]


def lot_row(epic, subs, pulls):
    """Row of one lot (pure function): {issue, title, url, state, done, total, lots, pulls}."""
    numbers = {epic["number"]} | {s["number"] for s in subs}
    linked = [p for p in pulls if p.get("state") == "open" or p.get("merged_at")]
    linked = [p for p in linked if numbers & linked_issues(p.get("body"))]
    linked.sort(key=lambda p: p["number"])
    done = sum(1 for s in subs if s["state"] == "closed")
    lots = []
    for s in subs:
        m = LOT_ID.match(s["title"].strip())
        if m and m.group() not in lots:
            lots.append(m.group())
    leaf = not subs   # a lot tracked as one issue: its own state is the lot's state
    if leaf:
        done = 1 if epic["state"] == "closed" else 0
    row = {"issue": epic["number"], "title": epic["title"], "url": epic["html_url"], "done": done,
           "total": len(subs) or 1, "lots": lots, "pulls": [(p["number"], p["html_url"]) for p in linked]}
    open_items = [i for i in [epic, *subs] if i["state"] == "open"]
    warnings, statuses, sub_statuses = [], set(), []
    for item in open_items:
        found = _statuses(item)
        if len(found) == 1:
            statuses.add(found[0])
            if item is not epic:
                sub_statuses.append(found[0])
        else:   # zero or several: shown as such, never used to pick a state
            warnings.append(f"#{item['number']}: " + ("no status label" if not found else f"{len(found)} status labels"))
    epic_status = _statuses(epic)[0] if epic["state"] == "open" and len(_statuses(epic)) == 1 else None
    sub_blocked = sum(1 for st in sub_statuses if st in BLOCKED)
    waiting = f" ({sub_blocked} waiting)" if sub_blocked else ""
    if done == (len(subs) or 1):
        state = "🟢 shipped"
    elif any(p["state"] == "open" and not p.get("draft") for p in linked):
        state = "🟠 in review"
    elif CLAIMED in statuses:
        state = "🔵 in progress" + waiting
    elif epic_status in BLOCKED:
        state = "🔴 blocked"
    elif sub_blocked and READY not in sub_statuses:
        state = "🔴 blocked"
    elif ON_HOLD in statuses:
        state = "⏸ on hold"
    elif sub_blocked:
        state = "⚪ to do" + waiting
    else:
        state = "⚪ to do"
    row["state"] = state + (" ⚠ " + "; ".join(warnings) if warnings and state != "🟢 shipped" else "")
    return row


def milestone_row(m):
    done, total = m["closed_issues"], m["closed_issues"] + m["open_issues"]
    if total == 0:
        state = "⚠ no issue"
    elif m["state"] == "closed" or done == total:
        state = "🟢 shipped"
    elif done:
        state = "🔵 in progress"
    else:
        state = "⚪ to do"
    return {"issue": m["number"], "title": m["title"], "url": m["html_url"], "state": state, "done": done,
            "total": total, "pulls": []}


def collect(repo, http):
    """(kind, rows): one row per epic ("lot"), otherwise one per milestone ("milestone"). Raises FetchError."""
    label = urllib.parse.quote(EPIC_LABEL)
    epics = [i for i in paged(http, f"/repos/{repo}/issues?labels={label}&state=all&per_page={PER_PAGE}")
             if "pull_request" not in i]
    if not epics:
        milestones = paged(http, f"/repos/{repo}/milestones?state=all&sort=due_on&direction=asc&per_page={PER_PAGE}")
        return "milestone", [milestone_row(m) for m in milestones]
    pulls = paged(http, f"/repos/{repo}/pulls?state=all&per_page={PER_PAGE}")
    rows = []
    for epic in sorted(epics, key=lambda i: i["number"]):
        subs = paged(http, f"/repos/{repo}/issues/{epic['number']}/sub_issues?per_page={PER_PAGE}")
        if subs and all(EPIC_LABEL in _labels(s) for s in subs):
            continue   # umbrella epic: its sub-issues are lots, listed on their own
        if not subs and epic["state"] == "closed" and epic.get("state_reason") in ("not_planned", "duplicate"):
            continue   # abandoned, never shipped: neither 🟢 nor a lot to do
        rows.append(lot_row(epic, subs, pulls))
    return "lot", rows


def _cell(text):
    return str(text).replace("|", "\\|").replace("\n", " ").strip()


def render(rows, kind):
    """Markdown table: kind "lot" or "milestone"."""
    if kind == "lot":
        with_lots = any(r.get("lots") for r in rows)
        lines = ["| Lot | State | Done | " + ("Lots | " if with_lots else "") + "Issue / PR |",
                 "|---|---|---|" + ("---|" if with_lots else "") + "---|"]
        for r in rows:
            links = [f"[#{r['issue']}]({r['url']})"] + [f"[#{n}]({url})" for n, url in r["pulls"]]
            lots = f" {' · '.join(r['lots'])} |" if with_lots else ""
            lines.append(f"| {_cell(r['title'])} | {r['state']} | {r['done']}/{r['total']} |{lots} {' · '.join(links)} |")
    else:
        lines = ["| Milestone | State | Closed | Link |", "|---|---|---|---|"]
        lines += [f"| {_cell(r['title'])} | {r['state']} | {r['done']}/{r['total']} | [milestone]({r['url']}) |"
                  for r in rows]
        if not rows:
            lines.append("| ⚠ no `type: epic` issue and no milestone | | | |")
    return "\n".join(lines) + "\n"


def block_bounds(text):
    """(start, end) of the text between the markers, or None."""
    start = text.find(BEGIN)
    end = text.find(END, start + len(BEGIN)) if start >= 0 else -1
    return (start + len(BEGIN), end) if start >= 0 and end >= 0 else None


def run(argv=None, http=None, env=None, out=sys.stdout):
    env = os.environ if env is None else env
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--repo", default=env.get("GITHUB_REPOSITORY"))
    ap.add_argument("--readme", default="README.md")
    ap.add_argument("--check", action="store_true")
    a = ap.parse_args(argv)
    fail = "⚠ could not check" if a.check else f"✘ {a.readme} unchanged"

    def say(line):
        print(line, file=out)

    try:
        with open(a.readme, encoding="utf-8") as f:
            text = f.read()
    except OSError as e:
        say(f"{fail}: {e}")
        return 2
    bounds = block_bounds(text)
    if bounds is None:
        say(f"{fail}: markers {BEGIN} … {END} missing; add them where the table goes (README-STANDARD.md §3)")
        return 2
    token = env.get("GH_TOKEN") or env.get("GITHUB_TOKEN")
    if not token:
        say(f"{fail}: no token (GH_TOKEN or GITHUB_TOKEN, read access to issues and pull requests)")
        return 2
    if not a.repo:
        say(f"{fail}: no repository (--repo owner/name or GITHUB_REPOSITORY)")
        return 2
    try:
        kind, rows = collect(a.repo, http or github(token))
    except FetchError as e:
        say(f"{fail}: {e}")
        return 2
    new = "\n" + render(rows, kind)
    old = text[bounds[0]:bounds[1]]
    if old == new:
        say(f"🟢 progress block of {a.readme} up to date ({len(rows)} rows)")
        return 0
    if a.check:
        say(f"🟠 progress block of {a.readme} differs from the issues; run readme-progress.py to rewrite it:")
        out.writelines(difflib.unified_diff(old.splitlines(True), new.splitlines(True), "committed", "generated"))
        return 1
    with open(a.readme, "w", encoding="utf-8") as f:
        f.write(text[:bounds[0]] + new + text[bounds[1]:])
    say(f"🟢 progress block of {a.readme} rewritten ({len(rows)} rows)")
    return 0


if __name__ == "__main__":
    sys.exit(run())
