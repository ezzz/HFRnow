# Agent telemetry without building a proxy

Part 7 of [the software factory, rethought for agents](README.md). For tech leads, platform teams and whoever pays
for the agents.

> **Last checked: 2026-12-02.** Every vendor name below (metric, attribute, variable) comes from the pages cited,
> read on that date. A name the pages did not show is left out. Re-read the pages before you wire anything: Claude
> Code's list changes between versions.
> Sources, all read 2026-12-02: [Claude Code monitoring](https://code.claude.com/docs/en/monitoring-usage),
> [Claude Code settings](https://code.claude.com/docs/en/settings) and its
> [settings reference](https://code.claude.com/docs/en/settings-reference) (for where the variables can be set),
> [GitHub Actions metrics](https://docs.github.com/en/actions/concepts/metrics).

**TL;DR**

- Two vendor-native sources already answer "what did the fleet spend and how did the pipeline behave", with no
  proxy and no code of ours: **Claude Code's OpenTelemetry export** (tokens, cost, sessions, per agent and model) and
  **GitHub Actions metrics** (minutes, run time, queue time, failures).
- The harness adds one **convention**, not a collector: tag every agent's telemetry with its id, issue and lot
  ([ORCHESTRATION](../ORCHESTRATION.md) §7), so a cost line can be tied to a PR.
- Nothing here is shipped or run by the harness. It still does not collect token usage; the operator who wants the
  figures turns the export on and points it at a backend of their choice ([FINOPS](../FINOPS.md) §4,
  [out of scope](../../.out-of-scope/token-cost-accounting.md)). This page names no backend. A project that opts in
  to the friction KPIs copies the tokens and cost the tool reports into each PR's `kpis` block
  ([FINOPS §4](../FINOPS.md#friction-kpis-per-pr-opt-in)).

## 1. Claude Code: native OpenTelemetry

Off by default. `CLAUDE_CODE_ENABLE_TELEMETRY=1` turns it on; the exporters are chosen per signal.

| Variable | Role |
|---|---|
| `CLAUDE_CODE_ENABLE_TELEMETRY` | `1` enables collection (required) |
| `OTEL_METRICS_EXPORTER` | `console`, `otlp`, `prometheus`, or `none`; comma-separated |
| `OTEL_LOGS_EXPORTER` | `console`, `otlp`, or `none`, comma-separated: the events |
| `OTEL_EXPORTER_OTLP_PROTOCOL` | `grpc`, `http/json` or `http/protobuf` (default `http/protobuf` for `http(s)://` endpoints) |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | the collector, for all signals (per-signal `OTEL_EXPORTER_OTLP_METRICS_ENDPOINT` and `…_LOGS_ENDPOINT` override it) |
| `OTEL_EXPORTER_OTLP_HEADERS` | authentication headers (per-signal `…_METRICS_HEADERS`, `…_LOGS_HEADERS` are merged in) |
| `OTEL_METRIC_EXPORT_INTERVAL` | milliseconds, default 60000 |

Three shapes the page shows: `console` with `OTEL_METRIC_EXPORT_INTERVAL=1000` to see what is emitted; OTLP
(`OTEL_METRICS_EXPORTER=otlp`, protocol `grpc`, endpoint `http://localhost:4317`); and `prometheus`, which serves a
scrape endpoint at `http://localhost:9464/metrics`.

**Where to set them.** Claude Code ignores the telemetry export variables in an `env` block of a repository's
`.claude/settings.json` and `.claude/settings.local.json`, apart from a few off values (a project file can still
switch a signal off with `none`) ([settings](https://code.claude.com/docs/en/settings), "Troubleshoot a setting that
doesn't apply"; the list is in the settings reference, section "Variables Claude Code ignores in env"). They belong
in managed settings (`env` block), in each developer's user settings or shell, or in the environment that starts the
agent. For a cloud session, the settings page says to set an environment variable on the cloud environment. Read the
settings-reference list before you rely on a project file for `OTEL_RESOURCE_ATTRIBUTES`.

**Cloud caution** (monitoring page, "Telemetry from cloud sessions"): the variables of a cloud environment are
readable by anyone who uses the environment, so put no collector token there; a network secret is not applied to the
telemetry export either. A collector that needs a credential goes in server-managed settings. Allow the collector's
domain in the environment's network access.

### Metrics

| Metric | Counts | Unit |
|---|---|---|
| `claude_code.session.count` | sessions started | none |
| `claude_code.token.usage` | tokens used | tokens |
| `claude_code.cost.usage` | cost of the session (an approximation, not billing data: the vendor page points to its cost-management page for official figures) | USD |
| `claude_code.active_time.total` | active time | s |
| `claude_code.lines_of_code.count` | lines of code modified | none |
| `claude_code.commit.count` | git commits created | none |
| `claude_code.pull_request.count` | pull requests created | none |
| `claude_code.code_edit_tool.decision` | permission decisions on the edit tools | none |

What the harness's FinOps levers read in them ([FINOPS](../FINOPS.md) §1–§3):

- **`claude_code.token.usage`** carries `type` (`input`, `output`, `cacheRead`, `cacheCreation`): the cache split the
  [FINOPS §1](../FINOPS.md#1-topology-one-long-lived-agent-disposable-agents) measurements had to rebuild from local
  logs. It also carries `model`, `effort` (`low` to `max`) and `query_source` (`main`, `subagent`, `auxiliary`, plus
  two plugin values): spend by model tier and the subagent share are one `group by`.
- **`claude_code.cost.usage`** carries the same `model`, `query_source`, `effort` and `speed` attributes.
- **`claude_code.session.count`** carries `start_type` (`fresh`, `resume`, `continue`, `agents_view`): resumes against
  fresh starts.
- **`claude_code.code_edit_tool.decision`** carries `decision` (`accept`, `reject`) and `source`: how often a person
  or a hook, not the config, decided (a person's click is a tax on every spawn: [spawn economics](spawn-economics.md)).

On a Prometheus-only setup the page says the `USD`, `tokens` and `s` units are omitted.

### Attributes and events

Every metric and event carries `session.id` (and `ccr.session.id`), `user.id`, `organization.id` when available, and
`terminal.type`; `app.version` and `app.entrypoint` are opt-in. `ccr.session.id` appears in cloud sessions only, and
the page recommends it for telling cloud sessions apart; `session.id` is replaced by `/clear`. Events (for example
`claude_code.api_request`, `claude_code.api_error`, `claude_code.tool_result`) raised by a **subagent** additionally
carry `agent_id` and `parent_agent_id`. `agent_id` is absent on main-session and in-process teammate events;
`parent_agent_id` is absent when the parent is the main session. They need Claude Code v2.1.310 or later, and are never
attached to metrics. These two are the
vendor's own subagent identifiers, **not** the harness's agent id (§2).

Only in sessions started with `-p` or the Agent SDK does Claude Code read `TRACEPARENT` and `TRACESTATE` from its
environment (interactive sessions ignore them), so such a child's records can join the trace of the process that
started it, when that process passes them.

### Privacy and cardinality

- Content is **off by default**: prompts (`OTEL_LOG_USER_PROMPTS`), assistant text (`OTEL_LOG_ASSISTANT_RESPONSES`),
  tool parameters and Bash commands (`OTEL_LOG_TOOL_DETAILS`), full API bodies (`OTEL_LOG_RAW_API_BODIES`, which can
  include the whole conversation). Leave them off for a fleet: the metrics need none of them.
- `user.email` is included whenever available, and `user.id` always. Check what your backend retains.
- Each metric label multiplies the series. The `OTEL_METRICS_INCLUDE_*` switches trade detail for storage:
  `SESSION_ID` (default on), `ACCOUNT_UUID` (on), `VERSION` (off), `ENTRYPOINT` (off), `REPOSITORY` (off),
  `RESOURCE_ATTRIBUTES` (on). With a fleet, `session.id` is a new series per spawn: turn `SESSION_ID` off if you only
  need totals per issue or model. It also drops `ccr.session.id`, the cloud-session join key of §2.
- `agent.name`, `skill.name`, `plugin.name`, `mcp_server.name` and `mcp_tool.name` read `custom` or `third-party`
  unless `OTEL_LOG_TOOL_DETAILS=1`.

## 2. The harness convention: id, issue, lot as resource attributes

`OTEL_RESOURCE_ATTRIBUTES` takes comma-separated `key=value` pairs and tags the telemetry; custom keys appear on
datapoints and events and in the OTLP resource block, and never override the standard attributes (except `vcs.*`).
Where the launcher controls the child's environment (a launcher script, or `claude -p` with the variables inline in
its command), it sets the value from the id it already gives the child ([ORCHESTRATION](../ORCHESTRATION.md) §7):

```bash
export OTEL_RESOURCE_ATTRIBUTES="harness.agent_id=harness.orc-1202.lot.i207,harness.issue=207"
# a lot of the plan: add harness.lot=LOT-082
```

**Where it does not work per agent.**

- **Cloud child sessions**: the value is per environment (an environment variable of the cloud environment, or
  server-managed settings), not per session. Join on `ccr.session.id` instead, to the session link in the claim's
  `Context:` line and the session tags ([ORCHESTRATION](../ORCHESTRATION.md) §7).
- **Subagents** run inside their parent's process and share its resource attributes. Only the vendor's `agent_id` on
  their events tells them apart.
- **A local Claude Code orchestrator**: the vendor page says `OTEL_*` variables do not reach the Bash tool's
  subprocesses. A `claude -p` child still reads user and managed settings itself, so pass inline only what the
  orchestrator's shell exported. A per-child `OTEL_RESOURCE_ATTRIBUTES` works only if no settings `env` block sets
  that variable, because a settings value overrides a shell export; managed OTLP endpoints and credentials override
  inline ones.

| Key (harness convention) | Value | Why |
|---|---|---|
| `harness.agent_id` | the agent id of §7 | ties a record to its orchestrator, role and target |
| `harness.issue` | the issue number | cost and tokens per issue, hence per PR |
| `harness.lot` | the lot id, when there is one | cost per lot of the plan |

The key names are ours: the vendor page defines none. Rules from the page:

- **No spaces**, no commas, semicolons, double quotes or backslashes in a value; percent-encode anything else
  (`=` in a value is `%3D`). The §7 ids and issue numbers already fit.
- Written in a settings file's `env` block, the value is **not expanded** (`$(…)` arrives as those characters); in
  a shell `export`, the shell expands it first. Either way, write the literal id.
- **Cardinality**: each custom key becomes a metric label. `harness.issue` is bounded by the backlog; `harness.agent_id`
  is a new value per spawn and restart. `OTEL_METRICS_INCLUDE_RESOURCE_ATTRIBUTES=false` removes
  the custom keys from the attributes of metric datapoints and of event records alike; they stay only in the OTLP
  resource block, of metrics and events. Whether your backend can query resource attributes decides what you lose.
  Accept the series count if it copes, or give up the label. Decide once, per backend.

## 3. GitHub Actions: usage and performance metrics

GitHub's own page names two sets, with no setup in the workflows:

| Set | Tells you | Reads like |
|---|---|---|
| **Usage metrics** | minutes consumed and the volume of workflow runs | where the CI minutes go ([CI-BUDGET](../CI-BUDGET.md)) |
| **Performance metrics** | average run time, average queue time and job failures | efficiency and reliability of the pipeline |

Both can be broken down by workflow, job, repository, runtime OS and runner type (self-hosted or GitHub-hosted).
Organization owners can give someone access with a custom organization role carrying "View organization Actions
metrics". The page points to "Viewing GitHub Actions metrics" for where to find them at organization or repository
level, and does not cover filters, retention, limits or plan requirements: look for them in GitHub's documentation, not here.

How it fits next to the dashboard: `flow-metrics.py` ([FINOPS](../FINOPS.md) §4) reads the Actions REST API for the
harness's own signals (loops, stalls, flaky jobs, billed minutes). GitHub's metrics are an interface of the platform,
for trends by workflow or runner; the harness neither reads nor re-implements them.

## 4. What is not covered

- **A backend, a dashboard, a vendor comparison**: pick what your team already runs. OTLP and Prometheus are the two
  open formats the vendor page documents.
- **A proxy in front of the model API**: not needed for the figures above, and not provided.
- **Agents that are not Claude Code**: another product has its own telemetry; this page says nothing about it.
- **What a spend means for a subscription**: the vendor page does not map `claude_code.cost.usage` to a subscription's
  quota; see the measures of [FINOPS §1](../FINOPS.md#1-topology-one-long-lived-agent-disposable-agents).
