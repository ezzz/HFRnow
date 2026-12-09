# Agentic FinOps: orchestrator, model routing, quotas, drift

How to spend tokens and CI minutes where they produce value. Complements
[ORCHESTRATION](ORCHESTRATION.md) (who does what) and [CI-BUDGET](CI-BUDGET.md) (CI minutes). Dashboard:
`flow-metrics.py` / `flow-report.yml` (§4).

## 1. Topology: one long-lived agent, disposable agents

```mermaid
flowchart LR
  OP([Operator]) <--> ORC["Orchestrator (SPOC)<br/>only long-lived agent<br/>compressed context"]
  ORC -->|ready issue| W1["Lot session<br/>(model from the label)"]
  ORC -->|ready issue| W2["Lot session"]
  ORC -.->|on demand| IS["Issue steward<br/>(fast)"]
  ORC -.->|on demand| DS["Doc steward<br/>(solid)"]
  ORC -.->|scheduled| FM["Flow monitor<br/>(fast)"]
  W1 -->|diff + spec| R1["Adversarial reviewer<br/>(other model, tier ≥)"]
  W1 -->|if the diff touches| C1["Compliance reviewers<br/>(COMPLIANCE.md)"]
  W1 & W2 & IS & DS & FM <-->|shared state| REPO[("Repository: issues, PRs,<br/>docs, ADRs, LESSONS")]
```

- **The orchestrator is the operator's single point of contact (SPOC)** and the **only** long-lived agent.
  It does not code: it routes, tracks, restarts, reports. Its context is **compressed** (summaries, links to state) and
  it runs on a solid model, not necessarily the most expensive: routing takes judgement, not generation.
- **Context lives in the repository, not in the agent.** What an agent must know to resume (plan, decisions,
  progress, blockers) is in an issue, a PR, an ADR, `LESSONS.md` or a lot spec. An agent you kill therefore
  loses nothing; an agent you start reads the state and carries on. Corollary: any knowledge gained in a session that
  is worth more than the session is written down **before** the session ends (otherwise it is lost and paid for again).
- **Stewards and reviewers are disposable**: started for one task, killed after, restarted when needed
  ([STEWARDS](STEWARDS.md)). A fresh context costs less than a long one that drags its old turns along and drifts.
- **Avoid cold context**: a restarted agent does not reread the whole repository. Its prompt gives it exactly the
  useful files and issues (the brief, ORCHESTRATION §4); docs stay short and structured so they read fast
  (ESSENTIALS.md first, detail on demand).
- **The cache, not the length, sets the price of a long session.** Most of a session's tokens are its context
  re-read at every turn; while the prompt cache is warm that re-read is cheap, and the cost jumps when the cache has
  expired and the whole history is written again. Cache lifetime: 5 minutes on an API key, 1 hour on a subscription
  within its limits, 5 minutes for subagents ([prompt caching](https://code.claude.com/docs/en/prompt-caching), read
  2026-11-19).
  - **Measured here** ([#146](https://github.com/francoisgn/belayline-agentic-harness/issues/146), 2026-11-18 and
    2026-11-19, three measures: a cloud orchestrator, a Mac orchestrator and another Mac project; local analyser of §4
    at commit `e9451a4`). Usage is the analyser's weighting by API price (input 1, cache write 1.25 for 5 minutes and
    2 for 1 hour, read 0.05, output 5); how it maps to a subscription's quota is not in the logs. Reads are 96–98 % of
    tokens but only 40–50 % of usage. Rebuilds after a wait longer than the cache are **30–34 % of usage** for the
    cloud orchestrator (79 waits over 1 hour in 14 days, median 103 minutes, each rewriting a ~400k-token context;
    its own container only, its child sessions are not counted), and **0.3–5.4 %** for the Mac orchestrator, whose
    waits mostly end before its 1-hour cache does (1 miss in 324 waits of 5 to 60 minutes). On the Mac,
    **subagents are 73 % of usage** for the orchestrator and 81 % for the other project, the larger line (#147).
  - **Measured at API prices** (a pay-per-token account the operator uses, billing anonymised; one intensive day of
    Claude Code in November 2026, Opus 5.5, a long session with subagents, billed per token outside a subscription,
    with Claude Code's 5-minute cache): cache writes **45 %** of the cost (22.5 M tokens), cache reads **43 %** (531 M tokens), output
    12 % (1.46 M), uncached input under 1 %; about **$250 for the day**. 95 % of the tokens were re-reads: each turn
    re-reads the context, and with a 5-minute cache each longer pause (a CI run, a background task) rewrites it at
    the write price. How much of the 45 % came from pauses was not measured (the billing has no timestamps). The
    unit prices billed were Anthropic's list prices: the gap with a subscription is paying per token, not the
    channel.
  - **The same split in both regimes**, so the lever is the same: cache writes 45 % and reads 43 % per token
    (5-minute cache), against 41 % and 44 % on the Mac orchestrator's subscription (1-hour main cache, same API-price
    weights). What differs is who writes: on the subscription, mostly subagents' first writes; per token, an
    unknown share of rebuilds after pauses.
  - **Would a 1-hour cache pay off per token?** *Estimate.* A 1-hour cache write costs 2 times the input price,
    against 1.25 times for 5 minutes ($8 against $5 per million on Opus 5.5). It saves money only if more than
    about **37.5 to 40 %** of the writes are rebuilds after a pause of 5 to 60 minutes (break-even 1 − 1.25/2 on writes
    alone, a little higher once the reads that follow a rebuild are counted). On that day,
    from no such rebuild to 80 % of them, the day would cost from about 27 % more to about 31 % less. For scale, the
    Mac orchestrator had 324 pauses of 5 to 60 minutes in 14 days (#146), about 8 M tokens a day of rewrites at a
    ~360k context, roughly 36 % of that day's 22.5 M writes: close to break-even. Shorter sessions and resuming from
    a written state remain the safe lever.
  - **Not measured here**, cited from [inevolin/claude-code-usage-analysis](https://github.com/inevolin/claude-code-usage-analysis)
    (read 2026-11-18; Opus 5.5, API key with a 5-minute cache, a ~97k-token session, n=2 to 5 per arm): the same
    small fix cost about 1.5 times a fresh session with the cache warm and about 10 times after it expired; a fresh
    session given three lines (goal, done, next) about 1 time; compacting before the break about 2.5 times; a 750-
    to 5,000-token log left in the chat +15 % to +64 % over the next six turns (preliminary). Use these ratios as
    orders of magnitude, not as figures for a 400k-token context on a subscription.

  Hence:
  - a **scheduled wake-up lands inside the cache lifetime** (about 55 minutes on a 1-hour cache) when the
    orchestrator has work to look at. When the next pass is further away, it writes its State comment and
    **resumes from it in a fresh context**: `/clear` then the resuming procedure of
    [ORCHESTRATION](ORCHESTRATION.md) §8, or a scheduled task that starts a new session; otherwise it compacts
    **before** the wait;
  - **tool output stays short**: the failing tests and the last lines of a log, not the whole log; everything that
    enters the chat is re-read at every later turn;
  - the effect of a change of cadence is checked with the analyser (§4), before and after, not taken from the
    study's ratios.

## 2. Model routing: neither over- nor under-assignment

| Work | Tier | Why |
|---|---|---|
| Issue triage, labels, docs hygiene, status report, conventions check | fast (Haiku) | Explicit rules, verifiable output |
| Well-specified lot, several files, CI, tests | solid (Sonnet) | The bulk of the volume: the best quality / cost ratio |
| Engine, security, regulatory, architecture, flows that write | frontier (Opus) | A mistake costs more than a token |
| **Review** of a solid or frontier lot | tier ≥ author, **other model** | Reviewing costs far less than coding: putting the best model there is the best-paying investment |
| Structural decision, hard ADR | Fable / frontier + review | Rare, high leverage |

Rules:
1. **The value of the `difficulty:` label is authoritative** (ORCHESTRATION §2). Under-assigning (Haiku on a financial
   rule) costs review rounds and bugs; over-assigning (Opus on a rename) costs tokens with no measurable gain.
2. **Delegate early**: as soon as a task can be split (including initial planning, research, reading a
   large file), a subagent of the right tier takes it; the main agent keeps the conclusion, not the files read.
   Do not delegate what fits in a few tool calls (the brief would cost more than the work).
3. **A stronger model reviews, a fitting model writes.** Measure: if a fast tier needs more than two review
   rounds on a type of task, raise the label for that type; if a frontier tier never finds anything to fix
   in a solid author's work, the review can go down one notch for that type.
   **This moves with the models.** The working hypothesis, which §5 lets each project check, is that as models
   improve the adversarial review finds fewer real defects and a lower tier can take it over. Lowering the reviewer
   tier is the operator's decision, never an automatic rule, and it reads two signals together over the same period:
   few `[fixed]` findings **and** few defects `Introduced by` a PR the review approved (few findings alone is also
   what a weak reviewer produces). The floor stays: another model, a tier at least that of the author, the highest
   tier for security, authentication and flows that write (ORCHESTRATION §2). Raise it back when escaped defects
   come back.

## 3. Quotas, parallelism and resuming

- **Parallelism is bounded by the system, not by the calendar**: concurrent CI runners, open PRs per
  contributor, allowed sessions, shared files (serialise what touches the same files), the operator's review
  capacity. Within these bounds, start everything that is ready.
- **No holding back out of quota bias**: delaying a delivery to "use up the quota" on the last day before the
  reset, or spreading work out to "keep some quota", is a human bias, not efficiency. The quota is
  a scheduling constraint: deliver as soon as it is ready, prioritise (security, `priority: high`, critical path)
  when it runs low.
- **Quota reached (tokens or minutes)**: the orchestrator writes the state on every issue in progress ("Handoff: …"),
  schedules its resumption at the reset time (e.g. Claude Code: `send_later`; or a scheduled task, never a wait loop)
  and stops cleanly. On resuming: reread the repository state (L18, L19), not its memory. A reset usually comes after
  the cache has expired: resume in a fresh context from the State comment (§1), not in the long session.
- **Subagents keep their cache 5 minutes** unless `CLAUDE_CODE_SUBAGENT_PROMPT_CACHE_TTL=1h` (Claude Code). A child or
  reviewer that waits on CI for longer pays the rebuild of its context; one that only waits should end and be started
  again with its brief (§1).
- **CI minutes exhausted**: local checks before every merge (`local-check.sh`, which says "INCOMPLETE" when a tool is
  missing), CI-BUDGET §2.
- **Bounded loops** (after the repair loop of OpenHarness, [`autopilot/service.py`](https://github.com/HKUDS/OpenHarness/blob/main/src/openharness/autopilot/service.py), `repair max_rounds`, read on 2026-11-07):
  at most **3 review rounds** and **6 CI-tested pushes** per PR; beyond that, the orchestrator stops the author, writes
  the diagnosis on the issue and reassigns (model above, spec to clarify, or a human). A round is one fix commit,
  whatever reviewer triggered it; minor bot findings after the bound go to the next needed push or a follow-up issue,
  a 4th round for a real defect needs the operator, asked once on the PR; the stop-and-reassign above applies if
  they decline or the work is blocked ([REVIEW-ROUNDS](REVIEW-ROUNDS.md) §Convergence).

### Code Mode: an option for local terminal sessions, not a rule

Claude Code's **Code Mode** (experimental) lets Claude write JavaScript that makes several tool calls in one step and
returns only the part of the output it needs, which can cut the context a many-call task consumes
([doc](https://code.claude.com/docs/en/code-mode), read 2026-12-02). The doc suggests it for a change repeated across
many files, a search whose results need filtering, and independent commands that can run together. The only figure
the operator has seen is one public anecdote (one task run twice, $3.41 and 31 % of context without it, $1.48 and 10 %
with it, same answer); it proves nothing for our projects, so the harness sets **no rule** and does not turn it on.
What the doc says, which decides where it can serve:

- **Opt-in, by the user**: `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE=1` in the shell or in `~/.claude/settings.json`; a
  project's settings files are ignored for it, so a cloned repository cannot enable it. Off by default, "may change or
  be removed in any release".
- **Where**: an interactive `claude` session in a terminal. Not the VS Code panel, the Desktop app or **cloud
  sessions**: the harness's cloud orchestrators and lot agents cannot use it. Not through a gateway. A session started
  with it resumes only with it on. Version, model and account requirements: the doc's *Requirements*.
- **Telemetry**: OpenTelemetry events and metrics need v2.1.329 or later, tracing v2.1.333 or later; the doc lists
  what to leave unset to keep tool output out of the backend.
- **Controls**: `deny` and `ask` rules and `PreToolUse` hooks apply to each tool call under its usual name (`Bash`). In
  auto mode the classifier reviews the code, not each call, and does not see values computed at run time, so what must
  never happen stays in rules and hooks. A hook sees a command such as `cd 'app' && git push`; the doc says to check
  each part of a compound command. A hook that does not finish refuses the call; one that fails another way goes on to
  the permission checks (v2.1.329 or later, with rare exceptions) unless `"onFailure": "block"` is set. `guard-git`
  splits compound commands and follows a quoted `cd`:
  `scripts/tests/test_guard_git.py::test_code_mode_command_forms` pins it.

**Measurement protocol** (to run from a local terminal, before any recommendation). Take 2 or 3 lots of similar size
and the same model, each run twice from the same commit: Code Mode off, then on. Record, per run: cost (the provider's
console or `/cost`), the share of context used at the end, the result (tests, diff size, same behaviour or not),
review rounds to approval, and wall-clock time. One row per run in the table below; a single pair is an anecdote, so
the page draws no conclusion before the rows are filled.

| Lot | Code Mode | Cost | Context | Result | Review rounds | Date |
|---|---|---|---|---|---|---|
| _none run yet_ | | | | | | |

## 4. Watching for drift

The dashboard (`flow-report.yml`, script `flow-metrics.py`) computes every day, from the GitHub API:

| Signal | Default threshold | Reading | Action |
|---|---|---|---|
| Claimed issue (`/claim`, label `status: claimed`) with no activity | 24 h | Session dead or silently blocked | Watchdog: stop, note the state, release the issue |
| Ready PR with no activity / draft | 24 h / 120 h | Review or author stalled | Nudge the right actor |
| CI-tested pushes on a PR (distinct SHAs, skipped or cancelled runs excluded) | > 6 | Trial-push loop | Stop, local diagnosis, one commit per round |
| Reviews on a PR (every GitHub review counts, clean bot reviews too; the round rule counts fix commits) | > 3 | Review loop (fixes to the instance, not the class) | Cross-check, REVIEW-ROUNDS §3 |
| `status: blocked`, `status: needs-decision` | any | External bottleneck or product decision | Escalate to the operator, with the exact question |
| Median time from open to merge | trend | Flow | Compare week over week |
| Merged PRs, agents / humans | trend | Agentic volume | Calibrate CI and review (CI-BUDGET §5) |
| Billed minutes, CI failure rate | trend | Overconsumption | A rise without a rise in volume = drift |
| **Problem PRs** (≥ 1 review finding: adversarial, AI, compliance, CodeRabbit, human), agents / humans | > 50 % from 3 PRs | Insufficient initial quality | Tighten `/lessons-check`, the spec (intent), or raise the `difficulty:` label |
| Fix effort: commits after the 1st finding, time from 1st finding to merge | trend | Cost of the second pass | Compare by source and by model tier |
| Merged PRs with no traced verdict | any | Blind measurement | Apply REVIEW-ROUNDS §Traceability |
| **Passed only on re-run**: a job (by name) red then green on the same commit (`run_attempt` > 1, or another run of the same workflow, event and `head_sha`); cancelled or skipped is not red, a re-run after a cancel is not a flake | any (🟠) | Flaky test or job, hidden by re-runs | One `type: bug` issue per job name; never re-run until green ([REVIEW-ROUNDS](REVIEW-ROUNDS.md), CI playbook) |
| **Red rate on the integration branch**: per job name, red / (red + green) executions of the push runs | > 20 % (🟠) | The base is red: every PR on that job inherits it | Fix the base first; no re-run of red PRs on the same job meanwhile (CI playbook) |
| **Long job**: a job `in_progress` for longer than the threshold (its `timeout-minutes` is not in the API) | 60 min (🟠; 🔴 on the integration branch) | Hung step, missing `timeout-minutes` | Cancel by hand, then fix the step or the timeout ([CI-BASELINE](CI-BASELINE.md) §2) |
| **Run queued with no job**: status `queued` and zero jobs for longer than the threshold (`pending` waits for its concurrency group and is left out) | 30 min (🟠) | GitHub-side stuck run | CI playbook: a real new event, report the run ids to GitHub Support |

Overall status: 🔴 a loop, a stalled `priority: high` issue, or a job stuck beyond its threshold on the integration
branch (it blocks every PR behind it); 🟠 a stall, a bottleneck, too many problem PRs, or any other CI health signal;
🟢 otherwise.

**CI health** reads the Actions REST API only (workflow runs, `GET /actions/runs/{id}/jobs?filter=all`, workflows):
no project artifact. Thresholds in `.harness/config.json` › `ci_health`, whole numbers, every key optional:
`long_job_minutes` (60), `queued_no_job_minutes` (30), `red_rate_percent` (20), `max_job_requests` (50); the
integration branch is `integration_branch`, else the default branch. An unknown key or a bad value is reported, not
replaced by a default. The extra requests per report are bounded: at most 3 + `max_job_requests` (workflows, runs
count, default branch, one job list per candidate run, stuck runs first, then re-runs, then the newest integration
pushes); a candidate beyond the budget is counted as "could not check". No token, no network, an API error, a run list
cut short (a filtered list stops at 1,000 runs) or an unreadable config: the signal says "could not check", never
"nothing". Runs of a deleted workflow or without `head_sha` are counted in a "not classified" line. The dashboard
never cancels, re-runs or deletes anything, and it does not open issues: it names the job and the action. (Opening the
`type: bug` issue itself would be an opt-in input of `flow-report.yml`, one open issue per job name found by a marker
`<!-- flaky: <workflow> / <job> -->` in its body; not built, the list is the default.)
Per-test durations (`.xcresult`, JUnit) belong to the project: its own CI step can parse them and fail, or post them
to the job summary; the dashboard does not read artifacts.
The problem-PR ratio also feeds routing (§2 rule 3): a model tier whose PRs often come back with
findings is under-assigned for that type of task. What the script does not
see (tokens consumed per session) is read by hand in the provider's console and carried into the
orchestrator's weekly report.

**Native telemetry, with no proxy:** Claude Code can export tokens, cost and sessions as OpenTelemetry metrics, and
GitHub Actions has usage and performance metrics; both, with the id/issue/lot tagging convention, are in
[agent telemetry](factory/agent-telemetry.md). The cost figure is an approximation, not billing data. The harness still collects nothing itself.

**Token usage stays outside the dashboard** ([.out-of-scope](../.out-of-scope/token-cost-accounting.md)). An operator who
wants their own figures for Claude Code can run [inevolin/claude-code-usage-analysis](https://github.com/inevolin/claude-code-usage-analysis) (used at
commit `e9451a4` for #146) on
`~/.claude/projects`: it works locally, needs no API key and reads token counts and timestamps, not the text of the
chats. Optional, not vendored.

### Friction KPIs per PR (opt-in)

For a project whose merges are the bottleneck (#102, #208). **Off by default** (`.harness/config.json` ›
`pr_kpis.enabled`, [ADOPTION](ADOPTION.md)): no block is asked, no check reads it, the PR template only carries a
commented example. On, each PR body carries one block, written by the author at `/lot-finish` with what GitHub
cannot infer; everything GitHub records is derived, never typed:

````text
```kpis
review_rounds: 2      # adversarial review rounds, the confirmation round included
relaunches: 0         # agent sessions restarted on this lot (crash, stall, context reset)
tokens: 1800000       # optional: only when the tool reports it
cost_usd: 6.40        # optional: the tool's estimate, not billing data
```
````

| KPI | Source |
|---|---|
| Review rounds | the block; without one, the adversarial verdicts traced on the PR (`flow-metrics.py`, REVIEW-ROUNDS §Traceability) |
| CI-tested pushes | Actions runs: distinct SHAs of the PR's `pull_request` runs, the rule of the dashboard (`flow-metrics.py`) |
| Re-runs | Actions runs: `run_attempt` − 1 of the PR's `pull_request` runs |
| Ready → merge (waiting for review and merge) | PR events: the last `ready_for_review` before the merge, else the PR's creation |
| Agent relaunches | the block only (the orchestrator knows; GitHub does not) |
| Tokens, cost | the block only, copied from what the tool reports (OpenTelemetry, [agent telemetry](factory/agent-telemetry.md); `/cost`); left out otherwise. The harness calls no provider API and holds no secret ([.out-of-scope](../.out-of-scope/token-cost-accounting.md)) |

Format: one fenced block with the info string `kpis`, one `key: value` per line, `#` starts a comment;
`review_rounds` and `relaunches` required, whole numbers; `tokens` a whole number; `cost_usd` a decimal. An unknown or
doubled key, a second block or a block not closed is an error, never a silent default. A block inside an HTML
comment does not count. Check one body: `python3 .harness/scripts/pr-kpis.py --check <file>` (1 if invalid;
`--require` also fails without a block).

**Periodic analysis** (the orchestrator, weekly or before its report to the operator; read-only, nothing posted by a
bot): `python3 .harness/scripts/pr-kpis.py --repo <owner/name> [--window-days 14] [--json-out kpis.json]`. It reads
the PRs merged in the window (3 GET requests each, plus 2 lists), prints the median and max of each KPI with its
source, the totals of tokens and cost, the share of tokens spent on relaunched PRs, and ranks the bottlenecks:

| Signal | Default threshold | Reading | Action |
|---|---|---|---|
| No valid block (only with the option on) | any | The report is blind on rounds, relaunches, spend | Fill the block at `/lot-finish` |
| Review rounds | > 3 (`--max-review-rounds`) | Review loop | Cross-check, REVIEW-ROUNDS §Convergence |
| CI-tested pushes | > 6 (`--max-ci-runs`) | Trial-push loop | Local diagnosis, one commit per round |
| Re-runs | any | Flaky job hidden by re-runs | The dashboard's CI health above |
| Agent relaunches | > 1 (`--max-relaunches`) | Spend on restarts and watching | Smaller lot, earlier checkpoint, higher tier (§2) |
| Ready → merge | > 24 h (`--wait-hours`) | The merger is the bottleneck | Batch, delegate, or lower the review cost |

Status: 🔴 when one signal covers half the merged PRs or more (from 3 PRs), 🟠 for any signal, 🟢 otherwise. The
orchestrator may hand the JSON to a fresh small-model subagent for the write-up; it carries the top signals and their
PR numbers into its report (`/status-report`, cost section) and asks the operator for one decision per signal, never
for a process. What it does not know: the time an agent waited on a human outside GitHub.

## 5. What reviews are worth: the data, not a metric

Does the adversarial review prevent real defects, or does it cost tokens and rounds for little? The harness does not
compute an answer: it keeps the data readable, and the operator draws the conclusion for their own project.

The data, written as part of the normal flow:
- **Outcome of each finding**: the settled findings listed in the PR start with `[fixed]`,
  `[declined: false positive]`, `[declined: not worth it]` or `[deferred: #n]` ([REVIEW-ROUNDS](REVIEW-ROUNDS.md), convergence).
- **Defects that got through**: a `type: bug` or `type: security` issue found after a merge carries the line
  `Introduced by #NNN` (the PR that brought it, when known; [METHODOLOGY](METHODOLOGY.md) §6).
- **Context**: the verdict line names the reviewer's model, the PR's model line names the author's
  ([REVIEW-ROUNDS](REVIEW-ROUNDS.md), traceability).

Reading it (GitHub CLI; replace `OWNER/REPO`, `N` and the model name). Search only shortlists: it drops brackets and
colons, so `[fixed]` cannot be searched on its own, and `gh search` re-quotes phrases. Use the search API directly,
then read the tags in each PR:

```bash
q() { gh api -X GET search/issues -f q="repo:OWNER/REPO $1" --paginate --jq '.items[] | "#\(.number) \(.title)"'; }
q 'is:pr is:merged "declined false positive"'      # shortlist: PRs with a finding declined as a false positive
q 'is:pr is:merged "declined not worth it"'        # shortlist: PRs with a finding declined as not worth it
q 'is:issue "Introduced by"'                       # defects that got through (then check the type: label)
q 'is:pr is:merged "Adversarial review (fable)"'   # PRs reviewed by a model: write the name the verdicts use
# The settled findings of one PR (body and comments): a tag counts only at the start of a line
{ gh api repos/OWNER/REPO/pulls/N --jq .body; gh api repos/OWNER/REPO/issues/N/comments --paginate --jq '.[].body'; } |
  grep -oE '^[[:space:]]*([-*] )?\[(fixed|declined: false positive|declined: not worth it|deferred: #[0-9]+)\]' |
  sed 's/^[-* ]*//' | sort | uniq -c
```

Compare periods (before and after a model change) rather than reading one number. The trend feeds §2 rule 3.
