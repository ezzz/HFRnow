#!/usr/bin/env python3
"""Flow dashboard of a repository: progress, bottlenecks, stalled work, loops, CI cost (docs/FINOPS.md §4).

Reads the issues, PRs and CI runs of a GitHub repository (through `gh api`, workflow or session token) or a JSON file
(`--input`, for tests and replay), then writes a Markdown report a non-technical reader can follow, or JSON.
Read-only; publishing the report (issue "Project dashboard") is the job of the flow-report.yml workflow.

Usage:
  flow-metrics.py --repo owner/name [--format md|json] [--stall-hours 24] [--draft-stall-hours 120]
                  [--max-ci-runs 6] [--max-review-rounds 3] [--window-days 14] [--json-out f]
                  [--config .harness/config.json]
  flow-metrics.py --input data.json --now 2026-11-07T12:00:00Z
Standard library only (Python >= 3.9).

CI health (FINOPS.md §4): jobs that passed only on a re-run, the red rate per job on the integration branch, jobs
running too long and runs queued with zero jobs. Thresholds: `.harness/config.json` › `ci_health` (CI_DEFAULTS).
Extra GET requests per report: at most 3 + `max_job_requests` (workflows, runs count, default branch when no
`integration_branch` is set, one job list per candidate run). Never cancels, re-runs or deletes anything.
API (REST 2022-11-28, read 2026-11-12): docs.github.com/en/rest/actions/workflow-runs (`run_attempt`, `head_sha`,
`status`, `conclusion`; a filtered list returns "up to 1,000 results for each search"),
docs.github.com/en/rest/actions/workflow-jobs (`filter=all` "returns all jobs for a workflow run, including from old
executions of the workflow run"; `per_page` max 100), docs.github.com/en/rest/actions/workflows (`state`).
"""
import argparse
import calendar
import json
import math
import re
import statistics
import subprocess
import sys
import time

# Agent PR: `Claim: <id>` of an agent (a human claims with `human/<login>`, CONVENTIONS.md §PR), generation footer,
# or old `claude/...` branch (convention before 0.3.0, kept for history).
AGENT_PREFIXES = ("claude/",)
AGENT_BODY_RE = re.compile(r"^Claim:[ \t]*(?!human/)\S+|Generated with \[Claude Code\]", re.M)
LABEL_CLAIMED = "status: claimed"
CLAIM_RE = re.compile(r"^/claim[ \t]+(\S+)")
RELEASE_RE = re.compile(r"^/(?:release|unclaim)(?:[ \t]+(\S+))?[ \t]*$")
MEMBERS = ("OWNER", "MEMBER", "COLLABORATOR")   # only their claims count (CONVENTIONS.md §GitHub comments)
BOTTLENECK_LABELS = ("status: blocked", "status: needs-decision")
HIGH_PRIORITY_LABELS = ("priority: critical", "priority: high")
ON_HOLD_LABEL = "status: on-hold"   # held by a decision: listed apart, neither a bottleneck nor ready
STATUS_PREFIX = "status: "


VERDICT_RE = re.compile(r"\*\*(Adversarial|AI|Compliance) review[^*\n]*?:\s*"
                        r"(APPROVED|CHANGES REQUESTED|COMPLIANT|GAPS|OUT OF SCOPE|UNREADABLE)")
# Two-part form (#243): a heading `**Adversarial review (<model>, <id>, round <n>)**` alone on its line, then a final
# line `APPROVED — head <sha>` (or another verdict word); a heading without one is UNREADABLE, which blocks.
HEADING_RE = re.compile(r"\*\*((?:Adversarial|AI|Compliance) review[^*:()\n]*\([^*:\n]*\))\*\*\s*$")
# Any other heading alone on its line (`**Adversarial review — round 2**`, a colon in the parenthesis, text after it,
# a bare `**Adversarial review**` label) counts only when a line of the block starts with a verdict word (#280): read
# when the final line is, UNREADABLE when it is not (fail-closed); with no such line it is a label, not a verdict.
LOOSE_HEADING_RE = re.compile(r"\*\*((?:Adversarial|AI|Compliance) review[^*\n]*)\*\*\s*$")
VERDICT_WORD_RE = re.compile(r"\**(?:APPROVED|CHANGES REQUESTED|COMPLIANT|GAPS|OUT OF SCOPE)\b")
# `APPROVED — head <sha>`, `APPROVED, with nits — head <sha>`; `head` in any case; a dash other than — – - (or none)
# is not read: the block is UNREADABLE (fail-closed).
FINAL_RE = re.compile(r"\**(APPROVED|CHANGES REQUESTED|COMPLIANT|GAPS|OUT OF SCOPE)\**"
                      r"((?:,[ \t]*with nits?)?(?=\s*[—–-]*\s*(?i:head)\s).*)$")
# A fence opens with 3+ backticks or tildes and closes only on a line of the same character, at least as long, and
# nothing else (CommonMark): `~~~` inside a backtick block does not close it. Indent (#280, CommonMark): at top level a
# fence is indented at most 3 spaces (4 or more is an indented code block, whose lines are read like any other); inside
# a list item (a `- `, `* `, `+ `, `1. ` or `1) ` line, then blank or indented lines) a deeper fence counts, and its
# closing fence is indented at most 3 spaces more than the opening one.
FENCE_RE = re.compile(r"^\s*(`{3,}|~{3,})(.*)$")
LIST_ITEM_RE = re.compile(r"^\s*(?:[-*+]|\d+[.)])\s")
VERDICT_SOURCE = {"Adversarial": "adversarial", "AI": "ai", "Compliance": "compliance"}
VERDICT_PROBLEMS = ("CHANGES REQUESTED", "GAPS", "UNREADABLE")
VERDICT_IGNORED = "OUT OF SCOPE"
# "· unverified: N" at the end of a verdict line: points the reviewer could not check (REVIEW-ROUNDS §Traceability)
UNVERIFIED_RE = re.compile(r"·\s*unverified:\s*(\d+)\W*$", re.I)
# "— head <sha>" on a verdict line: the commit the verdict was given on (REVIEW-ROUNDS §Traceability; merge-gate.py)
HEAD_RE = re.compile(r"\bhead\s+`?([0-9a-f]{7,40})\b", re.I)
ACTIONABLE_RE = re.compile(r"Actionable comments posted:\s*(\d+)")
# Merge gate (#233): an operator override (first line, with a reason) and the record of a merge made without the gate
# Same grammar as merge-gate.py (the head's sha, with a digit, then a reason). The permission of the author is not checked
# here: the dashboard counts what was written, the gate decides what counted.
OVERRIDE_RE = re.compile(r"^/merge-override[ \t]+(?=[0-9a-f]*[0-9])[0-9a-f]{7,40}[ \t]+\S", re.I)
MERGED_WITHOUT_GATE = "<!-- harness:merged-without-gate -->"
BYPASS_LABEL = "review: bypass"   # doc-only PR merged without an adversarial review (#234), counted apart
MIN_QUALITY_SAMPLE = 3


def verdict_matches(body):
    """Harness verdicts of a comment or review body, in order: one VERDICT_RE match each.

    Two forms, at the start of a line only (possibly a `- ` bullet or a `1. ` item); a quote (`>`), a table row (`|`)
    or a line inside a code fence (``` or ~~~) does not count; one body can carry several (consolidation by
    /compliance-review):
    - one line, `**Adversarial review (<model>): APPROVED** — head <sha>`;
    - a heading alone on its line, `**Adversarial review (<model>, <id>, round <n>)**`, then a final line
      `APPROVED — head <sha>` before the next heading (the last one wins); without it the verdict is UNREADABLE (#243).
    The final line may say `APPROVED, with nits — head <sha>` and `head` in any case; `head:` or another dash than
    — – - leaves the block UNREADABLE (fail-closed). A heading of another shape (no parenthesis, a colon in it, text
    after it) counts only when a line of its block starts with a verdict word, LOOSE_HEADING_RE (#280). A fence closes
    only on a matching fence (same character, at least as long); at top level it is indented at most 3 spaces
    (CommonMark). Known gap: a verdict in an indented code block (4 spaces, no fence) still counts.
    The two-part form is matched as the one line it stands for, so for both `m.string` is a verdict line that
    UNVERIFIED_RE and HEAD_RE apply to. Shared with merge-gate.py and orch-state.py: the format is parsed in one place.
    """
    lines, fence, limit, in_list = [], None, 3, False
    for line in body.splitlines():
        f = FENCE_RE.match(line)
        indent = len(line.expandtabs(4)) - len(line.expandtabs(4).lstrip())
        if fence is None:
            if LIST_ITEM_RE.match(line):
                in_list = True
            elif line.strip() and not indent:
                in_list = False
            if f and not (f.group(1)[0] == "`" and "`" in f.group(2)) and (indent <= 3 or in_list):
                fence, limit = f.group(1), indent + 3 if in_list else 3
                continue
        if fence is not None:
            if (f and f.group(1)[0] == fence[0] and len(f.group(1)) >= len(fence) and not f.group(2).strip()
                    and indent <= limit):
                fence = None
            continue
        if not line.lstrip().startswith((">", "|")):
            lines.append(re.sub(r"^(?:[-*]|\d+[.)])\s+", "", line.strip()))
    found, heading, final, strict, worded = [], None, None, False, False

    def close():
        if heading is not None and (strict or worded):
            verdict, rest = (final.group(1), final.group(2)) if final else ("UNREADABLE", "")
            found.append(VERDICT_RE.match(f"**{heading}: {verdict}**{rest}"))
    for line in lines:
        one = VERDICT_RE.match(line)
        head = None if one else HEADING_RE.match(line) or LOOSE_HEADING_RE.match(line)
        if one or head:
            close()
            heading, final, worded = (head.group(1).rstrip(), None, False) if head else (None, None, False)
            strict = bool(head) and head.re is HEADING_RE
            if one:
                found.append(one)
        elif heading is not None:
            final = FINAL_RE.match(line) or final
            worded = worded or bool(VERDICT_WORD_RE.match(line))
    close()
    return found


def review_events(pull):
    """Verdicts traced on a PR, in order (GitHub reviews, then comments): [{source, problem, at[, unverified]}].

    Sources: harness verdicts ("**Adversarial review|AI review|Compliance review (...): VERDICT**", REVIEW-ROUNDS.md,
    traceability section), CodeRabbit ("Actionable comments posted: N"), humans (APPROVED / CHANGES_REQUESTED).
    Everything else is ignored.
    """
    events = []
    items = [(rv.get("body") or "", rv.get("state"), (rv.get("user") or {}).get("login", ""), rv.get("submitted_at"))
             for rv in pull.get("reviews", [])]
    items += [(c.get("body") or "", None, (c.get("user") or {}).get("login", ""), c.get("created_at"))
              for c in pull.get("comments", [])]
    for body, state, login, at in items:
        verdicts = verdict_matches(body)
        if verdicts:
            events += [{"source": VERDICT_SOURCE[m.group(1)], "at": at,
                        "problem": m.group(2) in VERDICT_PROBLEMS,
                        "unverified": int(u.group(1)) if (u := UNVERIFIED_RE.search(m.string)) else 0}
                       for m in verdicts if m.group(2) != VERDICT_IGNORED]
            continue
        if login.startswith("coderabbitai"):
            n = ACTIONABLE_RE.search(body)
            if n:
                events.append({"source": "coderabbit", "at": at, "problem": int(n.group(1)) > 0})
            elif state == "CHANGES_REQUESTED":
                events.append({"source": "coderabbit", "at": at, "problem": True})
        elif state in ("APPROVED", "CHANGES_REQUESTED"):
            events.append({"source": "bot" if login.endswith("[bot]") else "human", "at": at,
                           "problem": state == "CHANGES_REQUESTED"})
    return events


def quality(merged):
    """First-pass quality and fix effort on merged PRs (FINOPS.md §4)."""
    q = {"reviewed": 0, "problem": 0, "untraced": 0, "unverified": 0, "overridden": 0, "merged_without_gate": 0,
         "bypassed": 0,
         "by_source": {},
         "agent": {"reviewed": 0, "problem": 0}, "human": {"reviewed": 0, "problem": 0}}
    fix_commits, fix_hours = [], []
    for p in merged:
        bodies = [c.get("body") or "" for c in p.get("comments", [])]
        if any(OVERRIDE_RE.match((b.strip().splitlines() or [""])[0].strip()) for b in bodies):
            q["overridden"] += 1
        if any(MERGED_WITHOUT_GATE in b for b in bodies):
            q["merged_without_gate"] += 1
        if BYPASS_LABEL in _labels(p) and not any(e["source"] == "adversarial" for e in review_events(p)):
            q["bypassed"] += 1   # the label decided only when no adversarial verdict exists
        merged_at = parse_time(p["merged_at"])
        # A verdict posted after the merge says nothing about first-pass quality
        events = [e for e in review_events(p) if not e.get("at") or parse_time(e["at"]) <= merged_at]
        if not events:
            q["untraced"] += 1
            continue
        side = q["agent"] if is_agent(p) else q["human"]
        q["reviewed"] += 1
        # Last harness verdict of each source, in time order: does any still list unverified points?
        last = {}
        for e in sorted((e for e in events if "unverified" in e), key=lambda e: e.get("at") or ""):
            last[e["source"]] = e["unverified"]
        if any(last.values()):
            q["unverified"] += 1
        side["reviewed"] += 1
        problems = [e for e in events if e["problem"]]
        if not problems:
            continue
        q["problem"] += 1
        side["problem"] += 1
        for src in sorted({e["source"] for e in problems}):
            q["by_source"][src] = q["by_source"].get(src, 0) + 1
        dated = [parse_time(e["at"]) for e in problems if e.get("at")]
        if not dated:
            continue
        first = min(dated)
        commits = [c["commit"]["committer"]["date"] for c in p.get("commits", [])]
        fix_commits.append(sum(1 for d in commits if parse_time(d) > first))
        fix_hours.append(_hours(parse_time(p["merged_at"]) - first))
    q["by_source"] = dict(sorted(q["by_source"].items()))
    q["problem_ratio"] = round(100 * q["problem"] / q["reviewed"]) if q["reviewed"] else None
    q["fix_commits_mean"] = round(sum(fix_commits) / len(fix_commits), 1) if fix_commits else None
    q["fix_hours_median"] = round(statistics.median(fix_hours), 1) if fix_hours else None
    return q


def is_agent(pull):
    """PR written by an agent (AGENT_BODY_RE), rather than by a human."""
    return pull["head"]["ref"].startswith(AGENT_PREFIXES) or bool(AGENT_BODY_RE.search(pull.get("body") or ""))


def parse_time(value):
    """ISO 8601 UTC (`2026-11-07T12:00:00Z`) → epoch seconds."""
    return calendar.timegm(time.strptime(value.replace("Z", "")[:19], "%Y-%m-%dT%H:%M:%S"))


def format_time(seconds):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(seconds))


RUN_TIME_RE = re.compile(r"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(\.\d+)?Z")
RUN_SKIPPED = ("skipped", "neutral")


def _run_time(value):
    """Epoch seconds of a check run's `started_at` or `completed_at` (`2026-12-11T04:10:00Z`), None when it is missing
    or in any other form: an instant the run order cannot trust."""
    m = RUN_TIME_RE.fullmatch(value) if isinstance(value, str) else None
    if not m:
        return None
    try:
        return calendar.timegm(time.strptime(m.group(1), "%Y-%m-%dT%H:%M:%S")) + float(m.group(2) or 0)
    except ValueError:
        return None


def latest_runs(runs):
    """The check runs that decide CI on one head (#249, #280); merge-gate.py and orch-state.py judge only these.

    A check is the pair (app id, name): two apps reporting the same name are judged apart. Among its runs:
    - a run that is not completed (queued, in progress) is always judged: CI is not finished;
    - a `skipped` or `neutral` run never supersedes a run that ran (any other conclusion): a later event whose job
      `if:` is false does not hide an earlier failure; only when every run was skipped or neutral does one decide;
    - a run that ran is judged unless a later run that ran supersedes it: in the same check suite (a re-run), the later
      `started_at`, then the higher id; in another check suite (another workflow run: a draft run that failed, then
      the run of "Ready"), only a run that started strictly after this one's `started_at` and its `completed_at` (GitHub
      reports some runs with `completed_at` before `started_at`). Two runs that overlap in time are both judged: they
      may be two workflows with a job of the same name, which the check run cannot tell apart (it does not name its
      workflow), so a project gives each PR job a unique name (CONVENTIONS.md §Pull requests);
    - when one run that ran has no readable `started_at`, the order is unknown: all the runs that ran are judged;
      a run without a readable `completed_at` is never superseded by another suite; a run without a check suite is
      judged as of another suite than every other run (the time rule).
    Fail-closed: data that does not settle the order keeps every run that ran, so a red one stays red."""
    groups = {}
    for r in runs:
        groups.setdefault(((r.get("app") or {}).get("id"), r.get("name") or "?"), []).append(r)

    def suite(r):
        return (r.get("check_suite") or {}).get("id")

    def supersedes(later, run):
        started, began = _run_time(later.get("started_at")), _run_time(run.get("started_at"))
        ended = _run_time(run.get("completed_at"))
        if suite(later) is not None and suite(later) == suite(run):
            return (started, later.get("id") or 0) > (began, run.get("id") or 0)
        return None not in (started, began, ended) and started > ended and started > began

    chosen = []
    for items in groups.values():
        running = [r for r in items if r.get("status") != "completed"]
        ran = [r for r in items if r.get("conclusion") not in RUN_SKIPPED]
        if running:
            chosen.append(running[0])   # one is enough: CI is not finished
        elif not ran:
            chosen.append(items[-1])
        elif any(_run_time(r.get("started_at")) is None for r in ran):
            chosen += ran
        else:
            chosen += [r for r in ran if not any(supersedes(o, r) for o in ran if o is not r)]
    return chosen


def _labels(item):
    return [label["name"] if isinstance(label, dict) else label for label in item.get("labels", [])]


def _hours(seconds):
    return seconds / 3600


# --- CI health (FINOPS.md §4): passed only on re-run, integration branch red rate, long or stuck ---------------------
# `.harness/config.json` › `ci_health`, whole numbers >= 0. A run's `timeout-minutes` is not in the API, hence a
# threshold of our own for a long job. `max_job_requests` bounds the job lists read per report.
CI_DEFAULTS = {"long_job_minutes": 60, "queued_no_job_minutes": 30, "red_rate_percent": 20, "max_job_requests": 50}
RED = ("failure", "timed_out")   # a job that ran and did not pass; cancelled, skipped and neutral say nothing
GREEN = ("success",)
JOBS_PER_PAGE = 100
# Runs created between the paginated listing and the count request are not a list cut short
RUNS_RACE_SLACK = 5


def load_ci_config(path):
    """(ci_health thresholds, integration branch or None) from `.harness/config.json`.

    A missing file means the defaults. An unreadable file, an unknown `ci_health` key, or a value that is not a whole
    number >= 0 (`red_rate_percent` <= 100) raises ValueError: a typo never silently falls back to a default.
    """
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        return dict(CI_DEFAULTS), None
    except (OSError, ValueError) as e:
        raise ValueError(f"{path}: {e}") from None
    if not isinstance(data, dict):
        raise ValueError(f"{path}: a JSON object was expected")
    section = data.get("ci_health", {})
    if not isinstance(section, dict):
        raise ValueError(f"{path}: `ci_health` must be an object")
    unknown = sorted(set(section) - set(CI_DEFAULTS))
    if unknown:
        raise ValueError(f"{path}: unknown `ci_health` key(s) {', '.join(unknown)} (known: {', '.join(CI_DEFAULTS)})")
    cfg = dict(CI_DEFAULTS)
    for key, value in section.items():
        if isinstance(value, bool) or not isinstance(value, int) or value < 0 or \
                (key == "red_rate_percent" and value > 100):
            raise ValueError(f"{path}: `ci_health.{key}` must be a whole number >= 0"
                             + (" and <= 100" if key == "red_rate_percent" else ""))
        cfg[key] = value
    branch = data.get("integration_branch")
    return cfg, branch if isinstance(branch, str) and branch else None


def _minutes(now, stamp):
    return (now - parse_time(stamp)) / 60 if stamp else 0.0


def _classified(runs, workflows):
    """(runs that can be classified, count of the others): a run of a deleted or unknown workflow, or without
    `head_sha`, is left out of every CI health signal."""
    known = {w.get("id") for w in workflows if w.get("state") != "deleted"}
    kept = [r for r in runs if r.get("head_sha") and r.get("workflow_id") in known and r.get("id") is not None]
    return kept, len(runs) - len(kept)


def ci_candidates(runs, now, cfg, branch):
    """Ids of the runs whose job list each signal needs, by priority: {"stuck", "flaky", "red"}.

    stuck: `queued` older than `queued_no_job_minutes` (a `pending` run waits for its concurrency group, a `waiting`
    one for an approval: neither is stuck), or `in_progress` since longer than `long_job_minutes`.
    flaky: completed runs re-run (`run_attempt` > 1), and completed runs sharing workflow, event and commit with a red
    one (a `pull_request` run tests the merge with the base, a `push` run the commit alone: not the same code).
    red: completed push runs on the integration branch (cancelled or skipped left out), newest first.
    """
    stuck, flaky, red, groups = [], [], [], {}
    for r in runs:
        status = r.get("status")
        if status == "queued" and _minutes(now, r.get("created_at")) > cfg["queued_no_job_minutes"]:
            stuck.append(r["id"])
        elif status == "in_progress" and \
                _minutes(now, r.get("run_started_at") or r.get("created_at")) > cfg["long_job_minutes"]:
            stuck.append(r["id"])
        if status != "completed":
            continue
        if (r.get("run_attempt") or 1) > 1:
            flaky.append(r["id"])
        groups.setdefault((r["workflow_id"], r.get("event"), r["head_sha"]), []).append(r)
        if branch and r.get("head_branch") == branch and r.get("event") == "push" and \
                r.get("conclusion") not in ("cancelled", "skipped"):
            red.append(r)
    for group in groups.values():
        if len(group) > 1 and any(g.get("conclusion") in RED for g in group):
            flaky += [g["id"] for g in group if g["id"] not in flaky]
    red.sort(key=lambda r: r.get("created_at") or "", reverse=True)
    return {"stuck": stuck, "flaky": flaky, "red": [r["id"] for r in red]}


def _gh_get(path):
    """One GET through `gh api` (no pagination): the JSON answer."""
    out = subprocess.run(["gh", "api", path], capture_output=True, text=True, check=True).stdout
    return json.loads(out)


def _describe(error):
    if isinstance(error, subprocess.CalledProcessError):
        return f"gh api: {(error.stderr or '').strip() or error}"
    return f"{type(error).__name__}: {error}"


def collect_ci_health(repo, runs, now, cfg, branch, window_days, runs_query, get=None):
    """Job lists the CI health signals need, read with at most 3 + `max_job_requests` GET requests.

    `get(path) -> JSON` is injected by the tests (default: `gh api`). Read-only: nothing is cancelled, re-run or
    deleted. Any error stops the reading and is recorded (`error`): the signals then say "could not check".
    `window_days` is the window the runs were listed over (kept in the result for the reader).
    """
    get = get or _gh_get
    out = {"integration_branch": branch, "workflows": [], "jobs": {}, "unfetched": {}, "error": None,
           "runs_cut": None, "requests": 0, "thresholds": dict(cfg), "window_days": window_days}

    def call(path):
        out["requests"] += 1
        answer = get(path)
        if not isinstance(answer, dict):
            raise ValueError(f"{path}: a JSON object was expected")
        return answer

    try:
        listed = call(f"repos/{repo}/actions/workflows?per_page=100").get("workflows") or []
        out["workflows"] = [{"id": w.get("id"), "name": w.get("name"), "state": w.get("state")} for w in listed]
        # A filtered run list stops at 1,000 results (REST docs): compare with the count GitHub gives
        total = call(re.sub(r"per_page=\d+", "per_page=1", runs_query)).get("total_count")
        if isinstance(total, int) and total > len(runs) + RUNS_RACE_SLACK:
            out["runs_cut"] = f"{len(runs)} of {total} runs listed"
        if not branch:
            out["integration_branch"] = call(f"repos/{repo}").get("default_branch")
        kept, _ = _classified(runs, out["workflows"])
        cand = ci_candidates(kept, now, cfg, out["integration_branch"])
        wanted = list(dict.fromkeys(cand["stuck"] + cand["flaky"] + cand["red"]))
        for k, rid in enumerate(wanted):
            if k >= cfg["max_job_requests"]:
                out["unfetched"][str(rid)] = "budget"
                continue
            page = call(f"repos/{repo}/actions/runs/{rid}/jobs?filter=all&per_page={JOBS_PER_PAGE}")
            jobs = page.get("jobs")
            if not isinstance(jobs, list):
                raise ValueError(f"run {rid}: no job list in the answer")
            count = page.get("total_count", len(jobs))
            if isinstance(count, int) and count > len(jobs):
                out["unfetched"][str(rid)] = f"{len(jobs)} of {count} jobs listed"
                continue
            out["jobs"][str(rid)] = [{key: j.get(key) for key in
                                      ("name", "status", "conclusion", "run_attempt", "started_at", "html_url")}
                                     for j in jobs]
    except (subprocess.CalledProcessError, OSError, ValueError, AttributeError, TypeError) as e:
        out["error"] = _describe(e)
    return out


def _red_then_green(events):
    """True if a red execution is followed by a green one (events sorted in time order)."""
    seen_red = False
    for *_, conclusion in events:
        if conclusion in RED:
            seen_red = True
        elif conclusion in GREEN and seen_red:
            return True
    return False


def ci_health(data, now):
    """The three CI health signals from `data["ci_health"]` (collect_ci_health) and `data["runs"]`."""
    ci = data.get("ci_health")
    if not isinstance(ci, dict):
        ci = {"error": "no job data (the input has no `ci_health`)"}
    cfg = {**CI_DEFAULTS, **(ci.get("thresholds") or {})}
    branch = ci.get("integration_branch")
    jobs = ci.get("jobs") or {}
    workflows = ci.get("workflows") or []
    errors = [e for e in (ci.get("error"),
                          ci.get("runs_cut") and f"run list cut short ({ci['runs_cut']})") if e]
    error = "; ".join(errors) or None
    runs, not_classified = _classified(data.get("runs", []), workflows)
    if not workflows:
        not_classified = 0   # nothing could be classified: the error says why
    cand = ci_candidates(runs, now, cfg, branch)
    by_id = {str(r["id"]): r for r in runs}
    names = {w.get("id"): w.get("name") for w in workflows}

    def unchecked(ids):
        return sum(1 for rid in ids if str(rid) not in jobs)

    # Passed only on re-run: per (workflow, job name), the commits where a red execution was followed by a green one
    seq = {}
    for rid in cand["flaky"]:
        r = by_id[str(rid)]
        for j in jobs.get(str(rid), []):
            seq.setdefault((r["workflow_id"], j.get("name")), {}).setdefault((r.get("event"), r["head_sha"]), []).append(
                (r.get("created_at") or "", j.get("run_attempt") or 1, r.get("html_url"), j.get("conclusion")))
    flaky = []
    for (wf, job), by_sha in seq.items():
        hits = [sorted(ev) for ev in by_sha.values() if _red_then_green(sorted(ev))]
        if hits:
            flaky.append({"workflow": names.get(wf) or str(wf), "job": job, "commits": len(hits),
                          "url": hits[-1][-1][2]})
    flaky.sort(key=lambda i: (-i["commits"], i["workflow"], i["job"] or ""))

    # Integration branch red rate: per (workflow, job name), red / (red + green) executions over the push runs
    counts, checked = {}, 0
    for rid in cand["red"]:
        if str(rid) not in jobs:
            continue
        checked += 1
        r = by_id[str(rid)]
        for j in jobs[str(rid)]:
            c = j.get("conclusion")
            if c in RED or c in GREEN:
                t = counts.setdefault((names.get(r["workflow_id"]) or str(r["workflow_id"]), j.get("name")), [0, 0])
                t[0] += c in RED
                t[1] += 1
    red = [{"workflow": wf, "job": job, "failures": f, "total": t, "percent": round(100 * f / t)}
           for (wf, job), (f, t) in counts.items() if 100 * f > cfg["red_rate_percent"] * t]
    red.sort(key=lambda i: (-i["percent"], i["workflow"], i["job"] or ""))

    # Long or stuck: a job in progress over the threshold; a queued run with zero jobs over the threshold
    queued, long_jobs = [], []
    for rid in cand["stuck"]:
        r, js = by_id[str(rid)], jobs.get(str(rid))
        if js is None:
            continue
        common = {"run_id": r["id"], "workflow": names.get(r["workflow_id"]) or str(r["workflow_id"]),
                  "branch": r.get("head_branch"), "url": r.get("html_url"),
                  "integration": bool(branch) and r.get("head_branch") == branch and r.get("event") != "pull_request"}
        if r.get("status") == "queued":
            if not js:
                queued.append({**common, "minutes": round(_minutes(now, r.get("created_at")))})
            continue
        for j in js:
            if j.get("status") == "in_progress" and _minutes(now, j.get("started_at")) > cfg["long_job_minutes"]:
                long_jobs.append({**common, "job": j.get("name"), "url": j.get("html_url") or r.get("html_url"),
                                  "minutes": round(_minutes(now, j.get("started_at")))})

    return {"integration_branch": branch, "not_classified": not_classified, "requests": ci.get("requests", 0),
            "thresholds": cfg,
            "flaky": {"items": flaky, "error": error, "unchecked": unchecked(cand["flaky"])},
            "red": {"items": red, "error": error, "unchecked": unchecked(cand["red"]), "checked": checked,
                    "candidates": len(cand["red"])},
            "stuck": {"queued": queued, "long": long_jobs, "error": error, "unchecked": unchecked(cand["stuck"])}}


def tested_pushes(runs):
    """{head branch: set of SHAs}: one CI run = one tested push on the PR, i.e. the distinct SHAs of the
    `pull_request` runs of its branch. Neither the number of workflows per push nor the push/schedule runs of a
    promotion branch (develop) count, nor do runs that were entirely skipped or cancelled: pushing often on a draft
    costs nothing and is not a loop (CI-BUDGET §2). Shared with pr-kpis.py."""
    pushes = {}
    for r in runs:
        if r.get("event") == "pull_request" and r.get("conclusion") not in ("skipped", "cancelled"):
            pushes.setdefault(r.get("head_branch"), set()).add(r.get("head_sha"))
    return pushes


def claim_holder(comments):
    """Id of the active `/claim` after replaying the issue comments in order (members only, first claim wins,
    `/release` or `/unclaim` hands it back), or None. Same rule as orch-state.py."""
    holder = None
    for c in comments if isinstance(comments, list) else []:
        if c.get("author_association") not in MEMBERS:
            continue
        line = ((c.get("body") or "").replace("\r", "").split("\n", 1)[0]).strip()
        claim, release = CLAIM_RE.match(line), RELEASE_RE.match(line)
        if claim and holder is None:
            holder = claim.group(1)
        elif release and holder and release.group(1) in (None, holder):
            holder = None
    return holder


def analyse(data, now, stall_hours=24, draft_stall_hours=120, max_ci_runs=6, max_review_rounds=3, window_days=14,
            max_problem_ratio=50):
    """Compute the report from {"issues", "pulls", "runs"} (shapes of the GitHub REST API)."""
    issues = [i for i in data.get("issues", []) if "pull_request" not in i]
    pulls = data.get("pulls", [])
    runs = data.get("runs", [])
    open_issues = [i for i in issues if i["state"] == "open"]
    open_pulls = [p for p in pulls if p["state"] == "open"]

    stalled = []
    for i in open_issues:
        idle = _hours(now - parse_time(i["updated_at"]))
        if LABEL_CLAIMED in _labels(i) and idle > stall_hours:
            stalled.append({"kind": "issue", "number": i["number"], "title": i["title"], "idle_hours": round(idle),
                            "high_priority": any(lb in HIGH_PRIORITY_LABELS for lb in _labels(i)),
                            "agent": claim_holder(i.get("claim_comments")), "url": i.get("html_url")})
    for p in open_pulls:
        idle = _hours(now - parse_time(p["updated_at"]))
        if idle > (draft_stall_hours if p.get("draft") else stall_hours):
            stalled.append({"kind": "PR", "number": p["number"], "title": p["title"], "idle_hours": round(idle),
                            "high_priority": False, "agent": None, "url": p.get("html_url")})

    pushes_by_branch = tested_pushes(runs)
    loops = []
    for p in open_pulls:
        n_runs = len(pushes_by_branch.get(p["head"]["ref"], ()))
        if n_runs > max_ci_runs:
            loops.append({"kind": "ci", "number": p["number"], "title": p["title"], "count": n_runs,
                          "url": p.get("html_url")})
        if p.get("review_count", 0) > max_review_rounds:
            loops.append({"kind": "review", "number": p["number"], "title": p["title"], "count": p["review_count"],
                          "url": p.get("html_url")})

    bottlenecks = {}
    bottleneck_items = [{"number": i["number"], "title": i["title"],
                         "labels": [lb for lb in _labels(i) if lb in BOTTLENECK_LABELS]}
                        for i in sorted(open_issues, key=lambda i: i["number"])
                        if any(lb in BOTTLENECK_LABELS for lb in _labels(i))]
    for label in BOTTLENECK_LABELS:
        numbers = sorted(i["number"] for i in open_issues if label in _labels(i))
        if numbers:
            bottlenecks[label] = numbers

    on_hold = [{"number": i["number"], "title": i["title"]}
               for i in sorted(open_issues, key=lambda i: i["number"]) if ON_HOLD_LABEL in _labels(i)]

    # An open issue carries exactly one `status:` label: count them per value, list the issues with none or several.
    status_counts, status_anomalies = {}, []
    for i in sorted(open_issues, key=lambda i: i["number"]):
        statuses = [lb for lb in _labels(i) if lb.startswith(STATUS_PREFIX)]
        for lb in statuses:
            status_counts[lb] = status_counts.get(lb, 0) + 1
        if len(statuses) != 1:
            status_anomalies.append({"number": i["number"], "title": i["title"], "statuses": statuses,
                                     "url": i.get("html_url")})

    milestones = {}
    for i in ([] if data.get("milestones") else issues):
        if i.get("milestone"):
            m = milestones.setdefault(i["milestone"]["title"], {"closed": 0, "total": 0})
            m["total"] += 1
            m["closed"] += i["state"] == "closed"
    milestone_list = [{"title": t, "closed": m["closed"], "total": m["total"],
                       "percent": round(100 * m["closed"] / m["total"])} for t, m in sorted(milestones.items())]
    if data.get("milestones"):  # exact source: API counters, old issues included
        milestone_list = []
        for m in sorted(data["milestones"], key=lambda m: m["title"]):
            total = m["open_issues"] + m["closed_issues"]
            if total:
                milestone_list.append({"title": m["title"], "closed": m["closed_issues"], "total": total,
                                       "percent": round(100 * m["closed_issues"] / total),
                                       "due_on": (m.get("due_on") or "")[:10] or None})

    window_start = now - window_days * 86400
    merged = [p for p in pulls if p.get("merged_at") and parse_time(p["merged_at"]) >= window_start]
    agent = [p for p in merged if is_agent(p)]
    leads = [_hours(parse_time(p["merged_at"]) - parse_time(p["created_at"])) for p in merged]

    durations = []
    for r in runs:
        start = r.get("run_started_at") or r.get("created_at")
        if start and r.get("updated_at") and r.get("conclusion") != "skipped":  # a skipped run bills nothing
            durations.append(max(0.0, (parse_time(r["updated_at"]) - parse_time(start)) / 60))
    # Cancelled (cancel-in-progress) and skipped (draft) say nothing about quality: left out of the denominator.
    finished = [r for r in runs if r.get("conclusion") in ("success", "failure")]
    failures = [r for r in finished if r["conclusion"] == "failure"]

    by_type = {}
    for i in open_issues:
        for lb in _labels(i):
            by_type[lb] = by_type.get(lb, 0) + 1

    q = quality(merged)
    high_problem = (q["problem_ratio"] is not None and q["reviewed"] >= MIN_QUALITY_SAMPLE
                    and q["problem_ratio"] > max_problem_ratio)

    health = ci_health(data, now)
    ci_amber = bool(health["flaky"]["items"] or health["red"]["items"] or health["stuck"]["queued"]
                    or health["stuck"]["long"])
    # A job stuck on the integration branch blocks every PR behind it: red. The rest is a signal to look at: amber.
    ci_red = any(i["integration"] for i in health["stuck"]["long"])

    if any(s["high_priority"] for s in stalled) or loops or ci_red:
        status = "🔴"
    elif stalled or bottlenecks or high_problem or status_anomalies or ci_amber:
        status = "🟠"
    else:
        status = "🟢"

    return {
        "status": status,
        "generated_at": format_time(now),
        "open": {"issues": len(open_issues), "pulls": len(open_pulls),
                 "drafts": sum(1 for p in open_pulls if p.get("draft"))},
        "labels": dict(sorted(by_type.items(), key=lambda kv: (-kv[1], kv[0]))),
        "milestones": milestone_list,
        "stalled": sorted(stalled, key=lambda s: -s["idle_hours"]),
        "loops": loops,
        "bottlenecks": bottlenecks,
        "bottleneck_items": bottleneck_items,
        "on_hold": on_hold,
        "status_counts": dict(sorted(status_counts.items())),
        "status_anomalies": status_anomalies,
        "merged": {"total": len(merged), "agent": len(agent), "human": len(merged) - len(agent),
                   "median_lead_hours": round(statistics.median(leads), 1) if leads else None},
        "quality": q,
        "ci": {"runs": len(runs),
               # Every job is rounded up to the minute (CI-BUDGET.md §1): without the job details, lower bound per run.
               "billed_minutes_min": sum(max(1, math.ceil(d)) for d in durations),
               "failure_rate": round(100 * len(failures) / len(finished)) if finished else 0},
        "ci_health": health,
        "thresholds": {"stall_hours": stall_hours, "draft_stall_hours": draft_stall_hours,
                       "max_ci_runs": max_ci_runs, "max_review_rounds": max_review_rounds, "window_days": window_days,
                       "max_problem_ratio": max_problem_ratio},
    }


def _cell(text):
    return str(text).replace("|", "\\|").replace("\n", " ")


def render_markdown(r, repo):
    verdict = {"🟢": "OK: the flow is moving", "🟠": "Watch: items are waiting",
               "🔴": "Critical: a stall or a loop to handle"}[r["status"]]
    out = [f"# Project dashboard: {repo}", "",
           f"**{r['status']} {verdict}** · generated on {r['generated_at']} (UTC)", "",
           "| Indicator | Value |", "|---|---|",
           f"| Open issues | {r['open']['issues']} |",
           f"| Open PRs (of which drafts) | {r['open']['pulls']} ({r['open']['drafts']}) |",
           f"| PRs merged over {r['thresholds']['window_days']} d (agents / humans) | "
           f"{r['merged']['total']} ({r['merged']['agent']} / {r['merged']['human']}) |",
           f"| Median time from opening to merge | "
           f"{'—' if r['merged']['median_lead_hours'] is None else str(r['merged']['median_lead_hours']) + ' h'} |",
           f"| CI runs (billed minutes, lower bound) | {r['ci']['runs']} ({r['ci']['billed_minutes_min']} min) |",
           f"| CI failure rate | {r['ci']['failure_rate']}% |", ""]
    if r["milestones"]:
        out += ["## Milestones", "", "| Milestone | Progress | Closed / total | Due date |", "|---|---|---|---|"]
        for m in r["milestones"]:
            bar = "█" * (m["percent"] // 10) + "░" * (10 - m["percent"] // 10)
            out.append(f"| {_cell(m['title'])} | `{bar}` {m['percent']}% | {m['closed']} / {m['total']} | "
                       f"{m.get('due_on') or '—'} |")
        out.append("")
    out += ["## Open issues by status", ""]
    if r["status_counts"]:
        out += ["| Status | Count |", "|---|---|"]
        out += [f"| `{_cell(k)}` | {v} |" for k, v in r["status_counts"].items()]
    else:
        out.append("- No open issue carries a `status:` label.")
    if r["status_anomalies"]:
        out += ["", f"🟠 {len(r['status_anomalies'])} open issue(s) without exactly one `status:` label:", "",
                "| Issue | Title | `status:` labels |", "|---|---|---|"]
        out += [f"| #{a['number']} | {_cell(a['title'])} | {_cell(', '.join(a['statuses'])) or 'none'} |"
                for a in r["status_anomalies"]]
    out += ["", "## Bottlenecks", ""]
    if r["bottleneck_items"]:
        out += ["| Issue | Title | Status |", "|---|---|---|"]
        out += [f"| #{b['number']} | {_cell(b['title'])} | {', '.join(b['labels'])} |" for b in r["bottleneck_items"]]
    else:
        out.append("- No `status: blocked` or `status: needs-decision` item.")
    if r["on_hold"]:
        out += ["", "## On hold", "", "Held by a decision, not by a dependency (`status: on-hold`).", "",
                "| Issue | Title |", "|---|---|"]
        out += [f"| #{h['number']} | {_cell(h['title'])} |" for h in r["on_hold"]]
    out += ["", "## Stalled (no activity)", ""]
    if r["stalled"]:
        out += ["| Item | Title | Agent | Idle for |", "|---|---|---|---|"]
        out += [f"| {s['kind']} #{s['number']}{' 🔴' if s['high_priority'] else ''} | {_cell(s['title'])} | "
                f"{_cell(s['agent']) if s.get('agent') else '—'} | {s['idle_hours']} h |" for s in r["stalled"]]
    else:
        out.append("- Nothing.")
    out += ["", "## Loops (CI or review going round in circles)", ""]
    if r["loops"]:
        out += ["| PR | Title | Kind | Count |", "|---|---|---|---|"]
        out += [f"| #{lp['number']} | {_cell(lp['title'])} | {lp['kind']} | {lp['count']} |" for lp in r["loops"]]
    else:
        out.append("- Nothing.")
    out += render_ci_health(r["ci_health"])
    q = r["quality"]
    out += ["", "## First-pass quality", ""]
    if q["reviewed"]:
        def ratio(side):
            return f"{round(100 * side['problem'] / side['reviewed'])}% ({side['problem']}/{side['reviewed']})" \
                if side["reviewed"] else "—"
        out += ["| Indicator | Value |", "|---|---|",
                f"| PRs with a problem (at least one review finding) | {q['problem_ratio']}% "
                f"({q['problem']}/{q['reviewed']}) |",
                f"| … written by agents / by humans | {ratio(q['agent'])} / {ratio(q['human'])} |",
                "| Findings by source (PRs concerned) | "
                + (", ".join(f"{k} {v}" for k, v in q["by_source"].items()) or "—") + " |",
                f"| Fix effort: commits after the first finding (mean) | "
                f"{'—' if q['fix_commits_mean'] is None else q['fix_commits_mean']} |",
                f"| Time from first finding to merge (median) | "
                f"{'—' if q['fix_hours_median'] is None else str(q['fix_hours_median']) + ' h'} |"]
    else:
        out.append("- No merged PR with a traced review over the period.")
    if q["untraced"]:
        out.append(f"\n🟠 {q['untraced']} merged PR(s) without any traced verdict: the measure ignores them "
                   "(REVIEW-ROUNDS.md, traceability section).")
    if q.get("unverified"):
        out.append(f"\n🟠 {q['unverified']} merged PR(s) approved with unverified points: the last verdict of a "
                   "review still lists them; check that each was verified or accepted on the PR "
                   "(REVIEW-ROUNDS.md, traceability section).")
    if q.get("overridden"):
        out.append(f"\n🟠 {q['overridden']} merged PR(s) overridden by the operator (`/merge-override <sha> <reason>`): the "
                   "reason is on each PR (CONVENTIONS.md, merge procedure).")
    if q.get("bypassed"):
        out.append(f"\nℹ️ {q['bypassed']} merged PR(s) with `review: bypass` (doc-only, no adversarial review).")
    if q.get("merged_without_gate"):
        out.append(f"\n🔴 {q['merged_without_gate']} PR(s) merged without the merge gate and without an override: "
                   "the operator writes the reason on each PR (CONVENTIONS.md, merge procedure).")
    if r["labels"]:
        out += ["", "## Open issues by label", "", "| Label | Count |", "|---|---|"]
        out += [f"| {_cell(k)} | {v} |" for k, v in r["labels"].items()]
    t = r["thresholds"]
    out += ["", f"_Thresholds: idle {t['stall_hours']} h (draft {t['draft_stall_hours']} h), "
                f"CI loop > {t['max_ci_runs']} tested pushes, review loop > {t['max_review_rounds']} reviews, "
                f"PRs with a problem > {t['max_problem_ratio']}% (from {MIN_QUALITY_SAMPLE} reviewed PRs), "
                f"CI health: `.harness/config.json` › `ci_health` ({r['ci_health']['requests']} extra API requests). "
                "How to read it: FINOPS.md §4 of Belayline._", ""]
    return "\n".join(out)


def _signal_tail(signal, found):
    """"Nothing" only when everything was checked; otherwise say what could not be checked, never "none"."""
    lines = []
    if signal["error"]:
        lines.append(f"- could not check: {_cell(signal['error'])}.")
    if signal["unchecked"]:
        lines.append(f"- could not check {signal['unchecked']} run(s): request budget reached or job list cut short "
                     "(`ci_health.max_job_requests`).")
    if not found and not lines:
        lines.append("- Nothing.")
    return lines


def render_ci_health(h):
    """The "CI health" section: read-only signals, each with the playbook action (REVIEW-ROUNDS.md §CI playbook)."""
    t = h["thresholds"]
    branch = f"`{h['integration_branch']}`" if h["integration_branch"] else "the integration branch"
    out = ["", "## CI health", "", "Read from the Actions API; the dashboard never cancels, re-runs or deletes "
           "anything. What to do: REVIEW-ROUNDS.md, CI playbook.", "",
           "### Passed only on re-run", ""]
    flaky = h["flaky"]
    if flaky["items"]:
        out += ["| Job | Commits red then green | Last run |", "|---|---|---|"]
        out += [f"| {_cell(i['workflow'])} / {_cell(i['job'])} | {i['commits']} | "
                + (f"[run]({i['url']})" if i["url"] else "—") + " |" for i in flaky["items"]]
        out += ["", "Flaky, not fixed: open one `type: bug` issue per job (search for an open one with the job name "
                "first), never re-run until green."]
    out += _signal_tail(flaky, flaky["items"])
    red = h["red"]
    out += ["", f"### Red rate on {branch} (push runs, above {t['red_rate_percent']}%)", ""]
    if red["items"]:
        out += ["| Job | Red (failures / runs) |", "|---|---|"]
        out += [f"| {_cell(i['workflow'])} / {_cell(i['job'])} | {i['percent']}% ({i['failures']}/{i['total']}) |"
                for i in red["items"]]
        out += ["", "Base red: fix it first; do not re-run PRs that fail on the same job meanwhile."]
    if red["candidates"]:
        out.append(f"- Over {red['checked']} of {red['candidates']} push run(s).")
    out += _signal_tail(red, red["items"])
    stuck = h["stuck"]
    out += ["", f"### Long or stuck (job over {t['long_job_minutes']} min, run queued with no job over "
                f"{t['queued_no_job_minutes']} min)", ""]
    if stuck["long"]:
        out += ["| Job | Branch | Running for |", "|---|---|---|"]
        out += [f"| {_cell(i['workflow'])} / {_cell(i['job'])}{' 🔴' if i['integration'] else ''} | "
                f"{_cell(i['branch'] or '—')} | {i['minutes']} min |" for i in stuck["long"]]
    if stuck["queued"]:
        out += ["", f"{len(stuck['queued'])} run(s) queued with no job (cancel may answer 409: report the run ids "
                "to GitHub Support; the PR moves on with a new event, see the playbook):", "",
                "| Run | Workflow | Branch | Queued for |", "|---|---|---|---|"]
        out += [f"| [{i['run_id']}]({i['url']}) | {_cell(i['workflow'])} | {_cell(i['branch'] or '—')} | "
                f"{i['minutes']} min |" for i in stuck["queued"]]
    out += _signal_tail(stuck, stuck["long"] or stuck["queued"])
    if h["not_classified"]:
        out += ["", f"- {h['not_classified']} run(s) not classified (deleted workflow or no commit sha)."]
    return out


def _gh(path):
    out = subprocess.run(["gh", "api", "--paginate", "--slurp", path], capture_output=True, text=True, check=True).stdout
    pages = json.loads(out)
    items = []
    for page in pages:
        items.extend(page.get("workflow_runs", []) if isinstance(page, dict) else page)
    return items


def collect(repo, window_days, stall_hours=24):
    since = format_time(time.time() - max(window_days, 30) * 86400)
    # Open: all of them, without `since` (a claim idle for a long time is the worst stall);
    # closed: the window only. Milestones: API counters, exact however old the issues are.
    issues = _gh(f"repos/{repo}/issues?state=open&per_page=100")
    issues += _gh(f"repos/{repo}/issues?state=closed&per_page=100&since={since}")
    stall_cut = time.time() - stall_hours * 3600
    for i in issues:   # the agent id of a stalled claim: one extra call per idle claimed open issue
        if (i["state"] == "open" and "pull_request" not in i and LABEL_CLAIMED in _labels(i)
                and parse_time(i["updated_at"]) < stall_cut):
            i["claim_comments"] = _gh(f"repos/{repo}/issues/{i['number']}/comments?per_page=100")
    milestones = _gh(f"repos/{repo}/milestones?state=open&per_page=100")
    pulls = _gh(f"repos/{repo}/pulls?state=all&per_page=100&sort=updated&direction=desc")
    pulls = [p for p in pulls if p["state"] == "open" or (p.get("updated_at") or "") >= since]
    for p in pulls:
        if p["state"] == "open":
            p["review_count"] = len(_gh(f"repos/{repo}/pulls/{p['number']}/reviews?per_page=100"))
        elif p.get("merged_at") and p["merged_at"] >= since:
            # First-pass quality: verdicts (reviews, comments) and fix commits
            p["reviews"] = _gh(f"repos/{repo}/pulls/{p['number']}/reviews?per_page=100")
            p["comments"] = _gh(f"repos/{repo}/issues/{p['number']}/comments?per_page=100")
            p["commits"] = _gh(f"repos/{repo}/pulls/{p['number']}/commits?per_page=100")
    runs_query = f"repos/{repo}/actions/runs?per_page=100&created=>={since[:10]}"
    runs = _gh(runs_query)
    return {"issues": issues, "pulls": pulls, "runs": runs, "milestones": milestones, "runs_query": runs_query}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    src = ap.add_mutually_exclusive_group(required=True)
    src.add_argument("--repo")
    src.add_argument("--input")
    ap.add_argument("--now", help="fixed clock (tests, replay)")
    ap.add_argument("--format", choices=("md", "json"), default="md")
    ap.add_argument("--json-out", help="also writes the JSON report to this file (a single collection)")
    ap.add_argument("--stall-hours", type=float, default=24)
    ap.add_argument("--draft-stall-hours", type=float, default=120)
    ap.add_argument("--max-ci-runs", type=int, default=6)
    ap.add_argument("--max-review-rounds", type=int, default=3)
    ap.add_argument("--window-days", type=int, default=14)
    ap.add_argument("--max-problem-ratio", type=int, default=50,
                    help="%% of PRs with a problem above which the status turns 🟠")
    ap.add_argument("--config", default=".harness/config.json",
                    help="project settings: `ci_health` thresholds and `integration_branch` (missing file: defaults)")
    a = ap.parse_args(argv)
    if a.input:
        with open(a.input, encoding="utf-8") as f:
            data = json.load(f)
    now = parse_time(a.now) if a.now else time.time()
    if not a.input:
        data = collect(a.repo, a.window_days, a.stall_hours)
        try:
            cfg, branch = load_ci_config(a.config)
        except ValueError as e:   # the rest of the dashboard still runs; the CI health says why it could not check
            data["ci_health"] = {"error": f"config unreadable ({e})", "thresholds": dict(CI_DEFAULTS)}
        else:
            data["ci_health"] = collect_ci_health(a.repo, data["runs"], now, cfg, branch, a.window_days,
                                                  runs_query=data["runs_query"])
    report = analyse(data, now, a.stall_hours, a.draft_stall_hours, a.max_ci_runs, a.max_review_rounds, a.window_days,
                     a.max_problem_ratio)
    if a.json_out:
        with open(a.json_out, "w", encoding="utf-8") as f:
            json.dump(report, f, ensure_ascii=False, indent=2)
    if a.format == "json":
        json.dump(report, sys.stdout, ensure_ascii=False, indent=2)
        sys.stdout.write("\n")
    else:
        sys.stdout.write(render_markdown(report, a.repo or a.input))
    return 0


if __name__ == "__main__":
    sys.exit(main())
