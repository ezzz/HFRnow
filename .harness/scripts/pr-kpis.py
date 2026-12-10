#!/usr/bin/env python3
"""Friction KPIs of merged PRs and their bottlenecks (FINOPS.md §4, opt-in: `.harness/config.json` › `pr_kpis`).

Each PR may carry one `kpis` fenced block with what GitHub cannot infer (review rounds, agent relaunches, tokens and
cost when the tool reports them); the rest is derived from the API with flow-metrics.py, vendored next to this script
(CI-tested pushes, verdicts). The report is a Markdown or JSON page the orchestrator reads on demand: nothing is
posted, labelled or re-run.

Usage:
  pr-kpis.py --check BODY_FILE [--require]       # validate a PR body's block (`-` = stdin); 1 if invalid
  pr-kpis.py --repo owner/name [--window-days 14] [--format md|json] [--json-out f] [--config .harness/config.json]
  pr-kpis.py --input data.json --now 2026-11-20T12:00:00Z
Block format (one per PR body, keys in any order, `#` lines are comments):
  ```kpis
  review_rounds: 2        # required: adversarial review rounds, the confirmation round included
  relaunches: 0           # required: agent sessions restarted on this lot (crash, stall, context reset)
  tokens: 1800000         # optional: as the tool reports it (OpenTelemetry `claude_code.token.usage`, /cost)
  cost_usd: 6.40          # optional: the tool's estimate, not billing data
  ```
Standard library only (Python >= 3.9). Extra GET requests per report: 2 lists + 3 per merged PR in the window.
"""
import argparse
import importlib.util
import json
import math
import pathlib
import re
import statistics
import sys
import time


def _load_flow():
    """flow-metrics.py, vendored in the same folder: the verdict parser and the tested-push rule (as merge-gate.py)."""
    path = pathlib.Path(__file__).resolve().with_name("flow-metrics.py")
    spec = importlib.util.spec_from_file_location("flow_metrics_shared", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


flow = _load_flow()

REQUIRED = ("review_rounds", "relaunches")
INTEGERS = REQUIRED + ("tokens",)
KEYS = INTEGERS + ("cost_usd",)
FENCE_OPEN = re.compile(r"^\s*```kpis\s*$")
FENCE_CLOSE = re.compile(r"^\s*```\s*$")
LINE_RE = re.compile(r"^\s*([a-z_]+)\s*:\s*(\S+)\s*(?:#.*)?$")
COMMENT_RE = re.compile(r"<!--.*?-->", re.S)
MIN_SAMPLE = 3   # below it, no signal turns the status 🔴
SIGNALS = {   # signal: (reading, action) — FINOPS.md §4
    "no_block": ("No valid `kpis` block: the report is blind on rounds, relaunches and spend",
                 "Fill the block at /lot-finish; `pr-kpis.py --check` on the body"),
    "review_rounds": ("Review loop: fixes to the instance, not the class", "Cross-check, REVIEW-ROUNDS §Convergence"),
    "ci_pushes": ("Trial-push loop", "Local diagnosis, one commit per round (CI-BUDGET §2)"),
    "reruns": ("A run was re-run: flaky job hidden by re-runs", "Read the dashboard's CI health; one issue per job"),
    "relaunches": ("Agent relaunched more than once: spend on restarts and watching",
                   "Smaller lot, earlier checkpoint, or a higher `difficulty:` tier (ORCHESTRATION §2)"),
    "ready_to_merge": ("Waiting for review or merge once ready", "The merger is the bottleneck: batch, delegate, or "
                       "lower the review cost"),
}


def parse_block(body):
    """The `kpis` block of a PR body as {key: number}, None without a block; ValueError if it is malformed.

    HTML comments are removed first: the commented example of the PR template never counts as a block.
    """
    lines = COMMENT_RE.sub("", (body or "").replace("\r\n", "\n")).split("\n")
    starts = [i for i, line in enumerate(lines) if FENCE_OPEN.match(line)]
    if not starts:
        return None
    if len(starts) > 1:
        raise ValueError("several `kpis` blocks: keep one")
    values = {}
    for line in lines[starts[0] + 1:]:
        if FENCE_CLOSE.match(line):
            break
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        m = LINE_RE.match(line)
        if not m:
            raise ValueError(f"unreadable line {line.strip()!r}: write `key: value`")
        key, raw = m.groups()
        if key not in KEYS:
            raise ValueError(f"unknown key `{key}` (known: {', '.join(KEYS)})")
        if key in values:
            raise ValueError(f"`{key}` written twice")
        if key in INTEGERS:
            if not raw.isdigit():
                raise ValueError(f"`{key}` must be a whole number >= 0, not {raw!r}")
            values[key] = int(raw)
        else:
            try:
                number = float(raw)
            except ValueError:
                number = -1.0
            if not re.fullmatch(r"\d+(\.\d+)?", raw) or not math.isfinite(number):
                raise ValueError(f"`{key}` must be a number >= 0 (e.g. 6.40), not {raw!r}")
            values[key] = number
    else:
        raise ValueError("`kpis` block not closed with ```")
    missing = [k for k in REQUIRED if k not in values]
    if missing:
        raise ValueError(f"missing key(s) {', '.join(missing)}")
    return values


def load_enabled(path):
    """`pr_kpis.enabled` of `.harness/config.json`: False when the file or the key is missing; ValueError on a typo."""
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        return False
    except (OSError, ValueError) as e:
        raise ValueError(f"{path}: {e}") from None
    section = data.get("pr_kpis", {}) if isinstance(data, dict) else None
    if not isinstance(section, dict) or set(section) - {"enabled"} or \
            not isinstance(section.get("enabled", False), bool):
        raise ValueError(f"{path}: `pr_kpis` must be {{\"enabled\": true|false}}")
    return section.get("enabled", False)


def _ready_at(pull):
    """When the PR last became ready before its merge: last `ready_for_review` event, else its creation."""
    merged = pull["merged_at"]
    ready = [e["created_at"] for e in pull.get("events", [])
             if e.get("event") == "ready_for_review" and e.get("created_at") and e["created_at"] <= merged]
    return max(ready) if ready else pull["created_at"]


def pr_row(pull, pushes, runs):
    """The KPIs of one merged PR, each with where it comes from."""
    try:
        block, error = parse_block(pull.get("body")), None
    except ValueError as e:
        block, error = None, str(e)
    ref = pull["head"]["ref"]
    adversarial = [e for e in flow.review_events(pull) if e["source"] == "adversarial"]
    if block:
        rounds = {"value": block["review_rounds"], "source": "block"}
    elif adversarial:
        rounds = {"value": len(adversarial), "source": "verdicts"}
    else:
        rounds = {"value": None, "source": "none"}
    return {"number": pull["number"], "title": pull.get("title", ""), "url": pull.get("html_url"),
            "agent": flow.is_agent(pull), "block": bool(block), "block_error": error,
            "review_rounds": rounds,
            "ci_pushes": len(pushes.get(ref, ())),
            "reruns": sum((r.get("run_attempt") or 1) - 1 for r in runs
                          if r.get("event") == "pull_request" and r.get("head_branch") == ref),
            "ready_to_merge_hours": round((flow.parse_time(pull["merged_at"]) - flow.parse_time(_ready_at(pull)))
                                          / 3600, 1),
            "relaunches": block["relaunches"] if block else None,
            "tokens": (block or {}).get("tokens"), "cost_usd": (block or {}).get("cost_usd")}


def _stats(values):
    values = [v for v in values if v is not None]
    if not values:
        return {"n": 0, "median": None, "max": None}
    return {"n": len(values), "median": round(statistics.median(values), 1), "max": max(values)}


def analyse(data, now, enabled, window_days=14, max_review_rounds=3, max_ci_runs=6, max_relaunches=1,
            wait_hours=24):
    """Report from {"pulls", "runs"} (REST shapes; each merged pull with `events`, `comments`, `reviews`)."""
    start = now - window_days * 86400
    merged = [p for p in data.get("pulls", []) if p.get("merged_at") and flow.parse_time(p["merged_at"]) >= start]
    runs = data.get("runs", [])
    pushes = flow.tested_pushes(runs)
    rows = sorted((pr_row(p, pushes, runs) for p in merged), key=lambda r: r["number"])

    over = {
        "no_block": [r for r in rows if not r["block"]] if enabled else [],
        "review_rounds": [r for r in rows if (r["review_rounds"]["value"] or 0) > max_review_rounds],
        "ci_pushes": [r for r in rows if r["ci_pushes"] > max_ci_runs],
        "reruns": [r for r in rows if r["reruns"] > 0],
        "relaunches": [r for r in rows if (r["relaunches"] or 0) > max_relaunches],
        "ready_to_merge": [r for r in rows if r["ready_to_merge_hours"] > wait_hours],
    }
    order = list(SIGNALS)
    bottlenecks = [{"signal": s, "prs": [r["number"] for r in hit], "reading": SIGNALS[s][0], "action": SIGNALS[s][1]}
                   for s, hit in sorted(over.items(), key=lambda kv: (-len(kv[1]), order.index(kv[0]))) if hit]
    systemic = len(rows) >= MIN_SAMPLE and any(2 * len(b["prs"]) >= len(rows) for b in bottlenecks)
    status = "🔴" if systemic else "🟠" if bottlenecks else "🟢"

    tokens = sum(r["tokens"] for r in rows if r["tokens"] is not None)
    relaunched_tokens = sum(r["tokens"] for r in rows if r["tokens"] is not None and (r["relaunches"] or 0) > 0)
    costs = [r["cost_usd"] for r in rows if r["cost_usd"] is not None]
    totals = {"prs": len(rows), "with_block": sum(r["block"] for r in rows),
              "relaunches": sum(r["relaunches"] or 0 for r in rows),
              "tokens": tokens, "tokens_prs": sum(r["tokens"] is not None for r in rows),
              "cost_usd": round(sum(costs), 2) if costs else None,
              "tokens_on_relaunched_percent": round(100 * relaunched_tokens / tokens) if tokens else None}
    kpis = {k: _stats([r[k]["value"] if k == "review_rounds" else r[k] for r in rows])
            for k in ("review_rounds", "ci_pushes", "reruns", "relaunches", "ready_to_merge_hours")}
    return {"status": status, "enabled": enabled, "generated_at": flow.format_time(now), "window_days": window_days,
            "totals": totals, "kpis": kpis, "bottlenecks": bottlenecks, "prs": rows,
            "errors": [{"number": r["number"], "error": r["block_error"]} for r in rows if r["block_error"]],
            "thresholds": {"max_review_rounds": max_review_rounds, "max_ci_runs": max_ci_runs,
                           "max_relaunches": max_relaunches, "wait_hours": wait_hours}}


SOURCES = [   # KPI, label, where it comes from
    ("review_rounds", "Review rounds", "`kpis` block; else the adversarial verdicts traced on the PR (flow-metrics.py)"),
    ("ci_pushes", "CI-tested pushes", "Actions runs: distinct SHAs of the PR's `pull_request` runs (flow-metrics.py)"),
    ("reruns", "Re-runs", "Actions runs: `run_attempt` − 1 of the PR's `pull_request` runs"),
    ("ready_to_merge_hours", "Ready → merge (h)", "PR events: last `ready_for_review` before the merge, else creation"),
    ("relaunches", "Agent relaunches", "`kpis` block only"),
]


def _cell(text):
    return str(text).replace("|", "\\|").replace("\n", " ")


def _v(value):
    return "—" if value is None else str(value)


def render_markdown(r, repo):
    verdict = {"🟢": "OK: no friction signal", "🟠": "Watch: friction on some PRs",
               "🔴": "Critical: a signal on half the PRs or more"}[r["status"]]
    t = r["totals"]
    out = [f"# Friction KPIs: {repo}", "",
           f"**{r['status']} {verdict}** · {t['prs']} PR(s) merged over {r['window_days']} d · "
           f"generated on {r['generated_at']} (UTC)", "",
           (f"`kpis` blocks: {t['with_block']} / {t['prs']} PRs." if r["enabled"] else
            "`pr_kpis` is off: blocks are not expected, only the derived KPIs are complete."), "",
           "| KPI | Median | Max | PRs | Source |", "|---|---|---|---|---|"]
    for key, label, source in SOURCES:
        s = r["kpis"][key]
        out.append(f"| {label} | {_v(s['median'])} | {_v(s['max'])} | {s['n']} | {source} |")
    out.append(f"| Tokens / cost (USD) | total {t['tokens'] or '—'} / {_v(t['cost_usd'])} | | {t['tokens_prs']} | "
               "`kpis` block only, as the tool reports it (agent-telemetry.md) |")
    if t["tokens_on_relaunched_percent"] is not None:
        out += ["", f"Tokens spent on PRs with at least one relaunch: {t['tokens_on_relaunched_percent']}%."]
    out += ["", "## Bottlenecks", ""]
    if r["bottlenecks"]:
        out += ["| Signal | PRs | Reading | Action |", "|---|---|---|---|"]
        out += [f"| {b['signal']} | {', '.join(f'#{n}' for n in b['prs'])} | {_cell(b['reading'])} | "
                f"{_cell(b['action'])} |" for b in r["bottlenecks"]]
    else:
        out.append("- Nothing.")
    if r["errors"]:
        out += ["", "🟠 Malformed blocks (counted as no block):", ""]
        out += [f"- #{e['number']}: {_cell(e['error'])}" for e in r["errors"]]
    out += ["", "## Per PR", "", "| PR | Rounds (source) | CI pushes | Re-runs | Relaunches | Ready → merge (h) | "
            "Tokens | Cost |", "|---|---|---|---|---|---|---|---|"]
    for p in r["prs"]:
        out.append(f"| [#{p['number']}]({p['url']}) | {_v(p['review_rounds']['value'])} "
                   f"({p['review_rounds']['source']}) | {p['ci_pushes']} | {p['reruns']} | {_v(p['relaunches'])} | "
                   f"{p['ready_to_merge_hours']} | {_v(p['tokens'])} | {_v(p['cost_usd'])} |")
    th = r["thresholds"]
    out += ["", f"_Thresholds: review rounds > {th['max_review_rounds']}, CI pushes > {th['max_ci_runs']}, relaunches "
                f"> {th['max_relaunches']}, ready → merge > {th['wait_hours']} h, any re-run; 🔴 when one signal "
                f"covers half the PRs (from {MIN_SAMPLE}). How to read it: FINOPS.md §4 of Belayline._", ""]
    return "\n".join(out)


def collect(repo, window_days, now, gh=None):
    """Merged PRs of the window (with events, comments, reviews) and the Actions runs since the oldest one opened."""
    gh = gh or flow._gh
    since = flow.format_time(now - window_days * 86400)
    pulls = [p for p in gh(f"repos/{repo}/pulls?state=closed&per_page=100&sort=updated&direction=desc")
             if p.get("merged_at") and p["merged_at"] >= since]
    for p in pulls:
        p["events"] = gh(f"repos/{repo}/issues/{p['number']}/events?per_page=100")
        p["comments"] = gh(f"repos/{repo}/issues/{p['number']}/comments?per_page=100")
        p["reviews"] = gh(f"repos/{repo}/pulls/{p['number']}/reviews?per_page=100")
    oldest = min((p["created_at"] for p in pulls), default=since)
    runs = gh(f"repos/{repo}/actions/runs?per_page=100&event=pull_request&created=>={oldest[:10]}")
    return {"pulls": pulls, "runs": runs}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    src = ap.add_mutually_exclusive_group(required=True)
    src.add_argument("--check", metavar="BODY_FILE", help="validate the `kpis` block of a PR body (`-`: stdin)")
    src.add_argument("--repo")
    src.add_argument("--input")
    ap.add_argument("--require", action="store_true", help="with --check: a body without a block fails")
    ap.add_argument("--now", help="fixed clock (tests, replay)")
    ap.add_argument("--format", choices=("md", "json"), default="md")
    ap.add_argument("--json-out")
    ap.add_argument("--window-days", type=int, default=14)
    ap.add_argument("--max-review-rounds", type=int, default=3)
    ap.add_argument("--max-ci-runs", type=int, default=6)
    ap.add_argument("--max-relaunches", type=int, default=1)
    ap.add_argument("--wait-hours", type=float, default=24)
    ap.add_argument("--config", default=".harness/config.json", help="`pr_kpis.enabled` (missing file: off)")
    a = ap.parse_args(argv)
    if a.check:
        text = sys.stdin.read() if a.check == "-" else pathlib.Path(a.check).read_text(encoding="utf-8")
        try:
            block = parse_block(text)
        except ValueError as e:
            print(f"kpis block invalid: {e}", file=sys.stderr)
            return 1
        if block is None:
            print("no kpis block", file=sys.stderr)
            return 1 if a.require else 0
        print(json.dumps(block))
        return 0
    try:
        enabled = load_enabled(a.config)
    except ValueError as e:
        print(f"config unreadable: {e}", file=sys.stderr)
        return 2
    now = flow.parse_time(a.now) if a.now else time.time()
    if a.input:
        with open(a.input, encoding="utf-8") as f:
            data = json.load(f)
    else:
        data = collect(a.repo, a.window_days, now)
    report = analyse(data, now, enabled, a.window_days, a.max_review_rounds, a.max_ci_runs, a.max_relaunches,
                     a.wait_hours)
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
