# Adopting the harness in a project, updating it

Day-to-day use once adopted, with the SwiftHFR example: [USAGE](USAGE.md).

Why this mechanism (vendoring + plugin + reusable workflows) and its limits: [ADR 0001](adr/0001-distribution-mechanism.md).

## What the project receives

| Path in the project | Mode | Owner |
|---|---|---|
| `.harness/docs/*.md` | copy | Harness: replaced at each sync (a local modification is detected and refused) |
| `.harness/labels.json` | copy | Harness: canonical taxonomy |
| `.harness/LICENSE` | copy | Harness: its licence (MIT), which accompanies the copied files; says nothing about the project's licence |
| `.harness/hooks/guard-git.py`, `session-start.sh` | copy | Harness |
| `.harness/hooks/pre-commit-secrets.sh` | copy | Harness: optional git pre-commit secret scan (gitleaks when installed), never installed by the sync ([CI-BUDGET](CI-BUDGET.md#3-security-baseline) §3) |
| `.claude/skills/<skill>/SKILL.md` | copy | Harness (`/intent`, `/lot-start`, `/lot-finish`, `/review-round`, `/feedback-triage`, `/lessons-check`, `/lesson-propose`, `/compliance-review`, `/status-report`, `/harness-update`) |
| `.claude/agents/*.md` | copy | Harness: `adversarial-reviewer`, `issue-steward`, `doc-steward`, `flow-monitor`, `compliance-*` (only those `compliance` enables in `.harness/config.json`, [COMPLIANCE](COMPLIANCE.md) §2) |
| `.harness/scripts/flow-metrics.py` | copy | Harness: flow dashboard (`flow-report.yml`, `/status-report`) |
| `.harness/scripts/pr-kpis.py` | copy | Harness: friction KPIs of merged PRs and their bottlenecks, run on demand by the orchestrator ([FINOPS](FINOPS.md) §4); needs `flow-metrics.py` next to it; reads the `kpis` blocks only with `pr_kpis.enabled` |
| `.harness/scripts/merge-gate.py` | copy | Harness: merge gate, "may merge now" or why not (CONVENTIONS.md §Pull requests); needs `flow-metrics.py` and `pr-issue-line.py` next to it |
| `.harness/scripts/pr-issue-line.py` | copy | Harness: the one parser of a PR's issue line, `Closes/Refs #n` (CONVENTIONS.md §Pull requests); imported by `merge-gate.py` and `readme-progress.py` |
| `.harness/scripts/readme-progress.py` | copy | Harness: README progress table generated from the issues (`/readme-update`); needs `pr-issue-line.py` next to it |
| `.harness/scripts/issue-reconcile.py` | copy | Harness: `status:` labels brought in line with issues, PRs and claims, no workflow needed (session start, after a merge, `issue-reconcile.yml`); imports `readme-progress.py` (and so `pr-issue-line.py`) |
| `.harness/scripts/decisions-check.py` | copy | Harness: `docs/DECISIONS.md` has at most one decision in force per scope key (`docs-security.yml`, input `decisions`) |
| `.harness/scripts/toolchain-parity.py` | copy | Harness: the cloud setup script (default `scripts/cloud-setup.sh`) pins the toolchain versions the workflows pin (`docs-security.yml`, input `toolchain-parity`; patterns and exceptions in `.harness/config.json` › `toolchain_parity`) |
| `.harness/scripts/xcodebuild-signing.py` | copy | Harness: no `xcodebuild` call in a workflow or script signs (`-allowProvisioningUpdates`, or a build without `CODE_SIGNING_ALLOWED=NO`); nothing to check without Xcode (`docs-security.yml`, input `xcodebuild-signing`; a signed release build and the switch in `.harness/config.json` › `xcodebuild_signing`) |
| `.harness/scripts/ghas-check.py` | copy | Harness: a private or internal repository does not call `github/codeql-action` or `actions/dependency-review-action` without the licence (`docs-security.yml`, input `ghas`; `.harness/config.json` › `ghas.licensed: true` when it is bought; visibility from `github.event.repository.visibility`, else the API) |
| `.harness/scripts/job-timeout.py` | copy | Harness: every job of `.github/workflows/` that runs steps has `timeout-minutes` (`docs-security.yml`, input `job-timeout`; exceptions and ceiling in `.harness/config.json` › `job_timeout`) |
| `.harness/scripts/orch-state.py`, `.harness/templates/child-report.md` | copy | Harness: the orchestrator's State comment on its memory issue, and the report template a child posts on its PR ([ORCHESTRATION](ORCHESTRATION.md) §8); the script needs `decisions-check.py` and `flow-metrics.py` next to it |
| `.harness/scripts/doc-steward.py` | copy | Harness: doc steward's "anything to fold?" decision, the one-fold-at-a-time guard (`fold-guard`), the `note` helper, docs PR body and weekly audit issues (`doc-steward.yml`) |
| `.harness/scripts/compliance-plan.py` | copy | Harness: resolves the `compliance` key of `.harness/config.json` into the reviewers to run (`/compliance-review`, [COMPLIANCE](COMPLIANCE.md) §2) |
| `.harness/scripts/readme-check.py`, `.harness/scripts/diagrams-render.py` | copy | Harness: the README against the standard (`readme` key, [README-STANDARD](README-STANDARD.md) §6), and the README diagrams rendered from their Excalidraw source (`scripts/diagrams/render.py` upstream, [README-STANDARD](README-STANDARD.md) §4) |
| `.harness/scripts/doc-links.py`, `.harness/scripts/tests-ran.py` | copy | Harness: relative Markdown links and cross-file anchors resolve (`docs-security.yml`); a test command that ran zero tests fails (LESSONS L01, L72) |
| `.harness/scripts/repo-settings.py` | copy | Harness: repository settings as code, the `settings` job of `harness.yml` ([below](#repository-settings-as-code)) |
| `.harness/scripts/archive-artifact.py` | copy | Harness: binary delivery artefacts as a release asset plus off-git storage, and the end-of-lot check of `/lot-finish` ([BRANCHING-RELEASE](BRANCHING-RELEASE.md#binary-artefacts)) |
| `.harness/lanes/` (`labels.json`, `drift.yml`, `ROADMAP.md`) | copy | Harness: lanes, drift brief, milestone gates; inert until the project opts in ([below](#optional-lanes-drift-brief-milestone-gates)) |
| `.claude/settings.json` | merge | Project; the harness only **adds** its two hooks if they are missing |
| `CLAUDE.md`, `AGENTS.md` | marked block | Project, except the block `<!-- harness:begin harness -->…<!-- harness:end harness -->` |
| `.harness/config.json`, `.github/labels.local.json`, `.github/repo-settings.json`, `.github/pull_request_template.md`, `.github/ISSUE_TEMPLATE/config.yml`, `.github/ISSUE_TEMPLATE/feedback.yml`, `.github/ISSUE_TEMPLATE/bug.yml`, `.github/ISSUE_TEMPLATE/feature.yml`, `.github/ISSUE_TEMPLATE/task.yml`, `docs/lots/TEMPLATE.md`, `docs/compliance/TEMPLATE.md`, `docs/DECISIONS.md`, `.markdownlint-cli2.jsonc`, `.coderabbit.yaml`, `scripts/local-check.sh`, `README.md`, `CONTRIBUTING.md`, `docs/diagrams/architecture.json`, `docs/diagrams/architecture.svg`, `docs/diagrams/architecture.excalidraw`, `.github/workflows/harness.yml`, `.github/workflows/harness-pr.yml`, `.github/workflows/harness-sync.yml` | seed | Project: created if missing, never rewritten (except the `@vX.Y.Z` references of `harness.yml` and `harness-pr.yml`). The weekly `harness-sync.yml` passes `--skip-seed`, so it creates **none** of them: a seeded file added by a release is copied by hand ([above](#optional-automatic-update-pr)) |
| `.gitignore` | one line added | Project: the sync adds `**/.claude/settings.local.json` once at the end (created if missing); a tracked file or a `!` line is only reported |
| `.harness/VERSION`, `.harness/lock` | generated | Version, harness commit, checksums of the copied files |
| `.github/workflows/harness-relay.yml` | refbump only | Project, **on the default branch**, only when it is not the integration branch: never created by the sync, which only pins the references of a copy kept on the integration branch ([below](#integration-branch-that-is-not-the-default-branch)) |

A vendored file that starts with `#!` is made executable; in a clone with `core.fileMode=false` (the Windows default)
the sync also records the bit in git's index, for that file only (`--check` reports a script whose index mode is
100644). These entries are staged, so review with `git status` and `git diff HEAD`, not plain `git diff`. The sync
re-reads an entry just before writing it and leaves it alone if another git client changed it meanwhile (a window of
one git command remains: git has no compare-and-swap on the index). If writing the index fails (a locked index), the
conflict line gives the command to run once it is writable. An unmerged, skip-worktree, assume-unchanged or intent-to-add entry is left
alone, and so is a script left untracked by an earlier run (after a `git reset`, say): the sync does not stage it,
`--check` says "Up to date", and `git add` would record 100644, so run `git add --chmod=+x <file>` on it. A seed keeps
the mode the project gives it: never rewritten, it is neither repaired nor reported.

## Adoption (once, from the Mac or a cloud session)

Prerequisites: `bash`, `git`, `python3`; read access to `francoisgn/belayline-agentic-harness` (in a cloud session: attach it
to the session; on the Mac: `gh auth login && gh auth setup-git`).

1. **Branch** from the up-to-date integration branch:
   ```bash
   git fetch origin && git switch -c chore/adoption-harness origin/develop
   ```
2. **Fetch the harness** at a tag, next to the project:
   ```bash
   git clone --depth 1 --branch v1.1.0 https://github.com/francoisgn/belayline-agentic-harness.git ../belayline
   ```
3. **Look before writing**, then apply:
   ```bash
   ../belayline/scripts/harness-sync.sh --target . --dry-run
   ../belayline/scripts/harness-sync.sh --target .
   ```
   Exit code 3 = conflicts: a harness file already exists in the project (e.g. a skill with the same name). Rename
   the project's one, or rerun with `--force` if replacing it is intended.
   Exit code 4 = adoption stopped, nothing written: `integration_branch` of `.harness/config.json` is not the
   repository's default branch ([below](#integration-branch-that-is-not-the-default-branch)).
4. **Adapt** (project files):
   - `CLAUDE.md`: the harness block was added **at the end** of the file if it existed; move it to the top (markers
     included) and remove from the project part what now duplicates `ESSENTIALS.md` (generic workflow, comment
     footer, generic labels). Keep what is specific: build, design system, domain rules, branch model.
   - `AGENTS.md`: "Harness overrides" section (created by the template, otherwise add it): every harness rule that
     the project replaces, with its reason (branch convention, label taxonomy, merge policy…). This is where agents
     read where the project departs from the harness; the managed block points to it.
   - `.harness/config.json`: `protected_branches`, `integration_branch`, `branch_model` (A or B, BRANCHING-RELEASE.md).
   - `.github/labels.local.json`: the project's own labels (e.g. `area: …`, `calculation`, `regulatory`), in the same
     format as `.harness/labels.json` (`axis` optional, useful for issue hygiene). Remove the old labels file
     and its workflow if it duplicates the `labels` job of `harness.yml`.
   - `.github/workflows/harness.yml`: `push` branch, jobs `docs`, `security`, `review`; `.github/workflows/harness-pr.yml`: `flow` (model A or empty) on the `pr` job, and `steward`
     to enable only if the project does not already have the equivalent; the `flow` job (dashboard) is on by default.
   - `.harness/config.json` → `compliance`: compliance frameworks whose reviewers are run ([COMPLIANCE](COMPLIANCE.md)). Delete the workflows it replaces (e.g. `branch-flow.yml`).
   - **Repository identity** ([CONVENTIONS](CONVENTIONS.md) §Repository identity): in `.github/repo-settings.json`,
     replace the template's description with one sentence and fill `topics` (5 to 15 keywords); a banner
     `docs/assets/header.png` (or `banner.svg`) at the top of `README.md` and a social preview `docs/assets/social-preview.png`
     (1280×640). Images missing: an issue, they can follow the adoption.
5. **Verify**: `../belayline/scripts/harness-sync.sh --target . --check` exits with 0; `git status` and
   `git diff HEAD --stat` (staged entries included) show only what is expected; start a Claude session and see the "Belayline" message at startup.
   Secrets: check `/permissions` for approved commands that carry a key, and revoke any secret already pushed
   (`.claude/settings.local.json` in the history, [CI-BUDGET](CI-BUDGET.md#3-security-baseline) §3).
6. **Single commit**, then draft PR:
   `Belayline: adopt <tag>` (body: what was removed from `CLAUDE.md`, workflows replaced, labels
   moved; no `### Ledger`: tooling).
7. **After the merge** (operator): run the "Harness" workflow by hand (`workflow_dispatch`) to create the labels;
   upload the social preview (Settings → General → Social preview);
   create the secret `REPO_ADMIN_TOKEN` (fine-grained token, this repository only, "Administration: read and write",
   [§Repository settings](#repository-settings-as-code)), or set `require-token: false` on the `settings` job (harness 1.0.0 or later; on an older pin, `require_token: false`): the first push
   fails that job otherwise;
   if this harness repository is private, check Actions access ([ADR 0001](adr/0001-distribution-mechanism.md)).

### Integration branch that is not the default branch
GitHub starts `issues`, `issue_comment`, `pull_request_target` and `schedule` workflows only from the copy on the
**default branch** (LESSONS L50). When the project works on another branch, the `issue` and `flow` jobs of
`harness.yml`, the weekly jobs and any project workflow on those events never run, and every label transition becomes
manual. So on a **first adoption** (no `.harness/lock` yet) `harness-sync.sh` stops before writing anything (exit
code 4), names what would never run and gives two ways out; then run the sync again:

1. **Make the integration branch the default branch** (Settings → General → Default branch), then
   `git remote set-head origin -a`. The simplest: nothing else to maintain.
2. **Or install the relay** on the default branch, before the adoption PR:
   - copy `templates/.github/workflows/harness-relay.yml` of the harness, at the tag you sync, to
     `.github/workflows/harness-relay.yml` of the **default branch**, by a PR to that branch; set its
     `INTEGRATION_BRANCH`, and copy the inputs of the `issue` and `flow` jobs of your `harness.yml` if you changed
     them; pin its `@vX.Y.Z` references to that tag's commit (`@<sha> # vX.Y.Z`, as the sync does for `harness.yml`);
   - `git fetch origin`: the sync sees the relay on `origin/<default branch>` and goes on (one 🟢 line).

   The relay runs, from the default branch, issue hygiene (`issues`), the daily dashboard (`schedule`) and, if you
   enable its commented `reconcile` job, the status-label reconcile (`issue-reconcile.yml`: `schedule` and `workflow_dispatch`
   only, no claim comment triggers it; the `issue_comment` trigger stays idle). One job checks out the
   integration branch without a token and runs nothing from it: it fails with a message and changes nothing if the
   branch was deleted or renamed, or if its `.harness/config.json` names another branch. It never checks out a PR,
   and a comment on a PR runs nothing. It needs a harness version whose `issue-hygiene.yml` and `flow-report.yml`
   take the `ref` input (after 0.3.0). The day the integration branch becomes the default, it stops with a notice:
   delete it.
   **Updates**: the sync never writes to the default branch. Keep a copy of the relay on the integration branch too
   (inert there): the sync pins its references with those of `harness.yml`, and you carry the file to the default
   branch by a PR after each update.

Two branches kept on purpose, labels kept by hand: `"default_branch_check": false` in `.harness/config.json`
(created **before** the sync). The adoption then goes on and says once what will not run. On a project already
adopted, a later sync never stops: it prints a 🟠 line.

### Optional: automatic update PR
`harness-sync.yml` (created at adoption) looks at the latest tag every Monday and opens a draft PR. Settings:
- private harness: secret `HARNESS_TOKEN` (fine-grained token: *Contents: read* on `Belayline`; *Contents* and
  *Pull requests: write* on the project; *Workflows: write* if you also want the references of `harness.yml`, with the
  repository variable `HARNESS_SYNC_WORKFLOWS=true`);
- with `GITHUB_TOKEN` alone: Settings → Actions → General → "Allow GitHub Actions to create and approve pull requests".
- that sync never **creates** a file: it always runs `harness-sync.sh --skip-seed`, so a seeded file that a harness
  release adds (`harness-pr.yml` in 1.1.0, #313) is copied by hand, or by a local run of the script without that
  flag (which re-creates **every** seeded file you deleted or never took, unless you list them under `exclude` in
  `.harness/config.json`). `HARNESS_SYNC_WORKFLOWS=true` only lets it rewrite the `@vX.Y.Z` references of the files
  already there. Its PR body still names a missing `harness-pr.yml` whatever release your own `harness-sync.yml`
  comes from: the workflow clones the harness at the new tag, runs **that release's** `harness-sync.sh` and pastes
  its log into the body, and the script prints that 🟠 there. The notes **outside** the log — what the sync left
  alone, and a `harness.yml` whose `types:` still carries the metadata actions — are printed by your own copy, so
  they appear only once it comes from 1.1.0 or later. To get those too, replace the `Open the draft PR` step of
  your `harness-sync.yml` with the template's.

### Optional: lanes, drift brief, milestone gates
For a project with more PRs than its maintainers can read one by one ([CONVENTIONS](CONVENTIONS.md#lanes-drift-brief-milestone-gates-opt-in)).
Nothing changes for a project that skips this: the files under `.harness/lanes/` are inert, both inputs default to
`false`. To turn it on (an admin, once):
1. a roadmap document with ids (default `docs/ROADMAP.md`; format: `.harness/lanes/ROADMAP.md`), merged first;
2. in `harness-pr.yml`, job `pr`: `lanes: true` (and `roadmap-file: <path>` if not `docs/ROADMAP.md`);
3. optional: in the PR template, a `Lane:` line and the drift brief (commented example in the seeded template);
4. optional: `cp .harness/lanes/drift.yml .github/ISSUE_TEMPLATE/`; job `labels`: `lanes: true` to create the
   `lane:` labels (add `lane` to issue-hygiene's required axes only if every issue must carry one).

Once on, every ready PR already open fails the check until its body gets a `Lane:` line: announce it, or turn it
on right after a merge wave. Off again: remove `lanes: true`. The labels stay (the sync never deletes); remove them by hand if unwanted.

### Optional: batches by intent
For a project whose maintainers cannot review and merge PR by PR: one roadmap row is delivered as small slices into
a `batch/<key>` branch, then reviewed, tested and merged once ([CONVENTIONS](CONVENTIONS.md#batches-by-intent-opt-in)).
Nothing changes for a project that skips this: `batch-prefix` defaults to empty and `batches.enabled` to `false`.
To turn it on (an admin, once):
1. in `harness-pr.yml`, job `pr`: `batch-prefix: "batch/"` (with `lanes: true`, a batch is keyed by a roadmap id:
   `batch/<id>`, the id present in the roadmap; an epic without a row cannot have a batch);
2. in `.harness/config.json`: `"batches": { "enabled": true, "prefix": "batch/" }` (the merge gate);
3. the CI: the full suite on PRs into the integration branch (a `pull_request: branches: [<integration>]` filter
   already skips slices), the tests the project wants on pushes to `batch/**`, so a slice that breaks another shows;
4. optional: a ruleset on `batch/**` (PR required, no force-push).

Off again: remove both settings; open slices keep working as ordinary PRs into a branch.

### Optional: the plugin for local sessions
In a repository that has adopted the harness, the vendored skills and hooks are enough (and work in the cloud). The
plugin is useful on the Mac for repositories **not yet** adopted:
```bash
claude plugin marketplace add francoisgn/belayline-agentic-harness
claude plugin install belayline@belayline        # user scope
```
Its skills are then called `/belayline:lot-start`, etc. Automatic update: `/plugin` → Marketplaces →
Belayline → Enable auto-update. To declare it in a repository that has **not** adopted the harness (local sessions
only; a cloud session ignores it), add to `.claude/settings.json`, with `ref` set to a harness tag:
```json
{
  "extraKnownMarketplaces": {
    "belayline": { "source": { "source": "github", "repo": "francoisgn/belayline-agentic-harness", "ref": "vX.Y.Z" } }
  },
  "enabledPlugins": { "belayline@belayline": true }
}
```
The plugin is named `belayline` on `master` and in every tag after v0.3.0
([ADR 0004](adr/0004-plugin-named-belayline.md)). With `ref` v0.3.0 or earlier it is `belay@belayline`, with skills
`/belay:<skill>`. A marketplace added without `ref` follows `master`; refresh it with
`claude plugin marketplace update belayline`.
In an adopted repository, **do not enable it**: with the vendored `.claude/skills/` and `.claude/agents/` present, a
plugin installed at user scope lists every skill and every agent twice (`/lot-start` and `/belayline:lot-start`,
`doc-steward` and `belayline:doc-steward`), about 1,900 tokens of descriptions in every session for nothing.
Checked on 2026-12-02 with Claude Code 2.1.334, plugin installed at user scope, skills and agents vendored in a test
project: the `skills` and `agents` lists of the session `init` event (`claude -p … --output-format stream-json
--verbose`) held both names, and held only the bare ones once the plugin was disabled as below. This agrees with the
official docs: a plugin skill is namespaced `/plugin-name:skill-name`, so "both load" when a project skill has the same
name ([Skills › Resolve skills that share a name](https://code.claude.com/docs/en/skills)). To keep the user-scope
plugin out of one project, set it to `false` there; the local setting overrides the project one, which overrides the
user one ([Plugin loading › Find where a plugin is enabled](https://code.claude.com/docs/en/plugins/loading)):
```json
{ "enabledPlugins": { "belayline@belayline": false } }
```
in `.claude/settings.local.json` (yours alone; `harness-sync.sh` normally gitignores it) or in the committed
`.claude/settings.json` (everyone's), then `/reload-plugins` or a new session. (A managed policy or the `--settings` flag still wins over both files.)

## Updates
- Skill `/harness-update` (step-by-step guide), or by hand:
  ```bash
  git switch -c chore/harness-vX.Y.Z origin/develop
  ../belayline/scripts/harness-sync.sh --ref vX.Y.Z --target .     # or --source <clone at that tag>
  ```
  Read the harness's `CHANGELOG.md`, review `git status` and `git diff HEAD` (the sync may have staged scripts and
  mode repairs, which plain `git diff` leaves out), one commit `Belayline: update to <tag>`, draft PR.
- A modification of a harness file in the project is refused at the next sync: propose it to the harness (PR on
  `Belayline`), or keep it outside the harness (project file), never by editing the vendored copy.
- `--check` in CI (optional): reports a vendored copy that is modified or behind `.harness/VERSION`, and, when the
  harness clone is at hand, how many commits the harness is ahead of the vendored commit (the version number alone
  does not tell: `X.Y.Z-dev` moves before the release); the session-start hook says the same.

## Per-project settings: language and exclusions
`.harness/config.json` (created by the first sync; create it **before** the sync so that its settings apply from
the first time):
```json
{
  "language": "en",
  "exclude": [".claude/skills/feedback-triage/*", ".github/ISSUE_TEMPLATE/*", "docs/lots/TEMPLATE.md"],
  "protected_branches": ["master", "dev-swift"],
  "integration_branch": "dev-swift",
  "branch_model": "B",
  "labels": { "model_prefixes": [], "size_prefixes": ["difficulty:"] },
  "ledger": { "enabled": true, "label": "ledger", "fold_command": "python3 tooling/docs/ledger.py fold --apply --commit" }
}
```
- `language`: the project's writing language (default `"en"`): the language agents use for code comments, commits,
  issues, PRs and docs. It only sets that. The harness itself is in English and has no translated copies.
- `exclude`: glob patterns on the **destinations** (`*` crosses `/`). An excluded file is not vendored; if it
  already was and has not been modified, the next sync removes it. Excluding `CLAUDE.md` or `AGENTS.md` turns off
  the management of the corresponding block.

Other keys, read by the hooks and the skills (missing: default values):

| Key | Default | Effect |
|---|---|---|
| `protected_branches` | `["main", "master", "develop", "beta"]` | Branches that the `guard-git` hook protects |
| `branch_types` | `["lot", "fix", "feat", "chore", "docs"]` | Branch types `<type>/<short-name>` offered by `/lot-start` and the hook |
| `orchestration.memory_issue` | `null` | Number of the orchestrator's memory issue, where `orch-state.py` keeps the State comment ([ORCHESTRATION](ORCHESTRATION.md) §8); `null`: the script prints the State and writes nothing |
| `labels.model_prefixes` | `["difficulty:"]` | Prefixes of the model-tier labels; `[]` = no such axis (tier deduced from the text and the routing) |
| `labels.size_prefixes` | `[]` | Prefixes of the size labels when the project has a separate size axis (e.g. `["size:"]`); `[]` = no such axis |
| `default_branch_check` | `true` | When `integration_branch` is not the repository's default branch (GitHub runs `issues`, `issue_comment`, `pull_request_target` and `schedule` workflows from the default branch only), a first adoption stops and later syncs, the session start and `pr-hygiene.yml` print a 🟠 warning ([above](#integration-branch-that-is-not-the-default-branch)); `false` does neither (the adoption says once what will not run) |
| `merge_gate.required_labels`, `merge_gate.security_labels`, `merge_gate.body_lines` | `[]`, `["type: security"]`, `["issue", "claim", "docs", "models"]` | Merge gate (`merge-gate.py`, [CONVENTIONS](CONVENTIONS.md) §Pull requests): labels a PR needs before merge, labels that block until the operator decides, PR body lines checked (`models`: the `Author model: … · reviewer: …` line is present and the two models differ); `[]` leaves the line out |
| `merge_gate.merge_method` | unset | Merge gate: the project's merge method (`merge`, `squash` or `rebase`), printed in the REST merge call of "may merge" (sessions without GraphQL); unset, the call shows `MERGE_METHOD` to replace. Not seeded in the template's `config.json`: the method is the repository's choice (the merge methods it allows), `""` is refused, and a seeded method the repository does not allow would print a call GitHub refuses; set it when you adopt |
| `merge_gate.accept_base_merges`, `merge_gate.approval_survives_base_merges` | `true`, `false` | Merge gate ([REVIEW-ROUNDS](REVIEW-ROUNDS.md) §Convergence): a merge of the base branch keeps the approval when it brings no file of the approved diff; with the second key, any two-parent merge whose merged parent is on the base branch: nothing inside the merge commit is reviewed (a conflict resolution, a file added in it) |
| `merge_gate.accept_nits`, `merge_gate.nit_max_files`, `merge_gate.nit_max_lines` | `true`, `3`, `20` | Merge gate: a `nits: <what>` commit after an approval keeps it, within these bounds ([REVIEW-ROUNDS](REVIEW-ROUNDS.md) §Convergence); `accept_nits: false` re-reviews every change |
| `merge_gate.status_check` | `true` | The `merge-gate` commit status the gate's workflow sets (`merge-gate.yml`), the one the ruleset can require ([below](#repository-settings-as-code)); `false`: the job only prints a notice, and the ruleset must not require it |
| `merge_gate.override_permission`, `merge_gate.verdict_permission` | `"admin"`, `"write"` | Merge gate, least repository permission (`none`, `read`, `triage`, `write`, `maintain`, `admin`) of the author of a `/merge-override` and of a verdict or report that counts ([CONVENTIONS](CONVENTIONS.md) §Pull requests); an unknown `verdict_permission` means `write` |
| `merge_gate.bypass_label`, `merge_gate.no_review_paths`, `merge_gate.review_required_paths` | `"review: bypass"`, human docs (`README.md`, `docs/*.md`, images under `docs/`), agent and CI instruction files | Merge gate, human-docs-only PRs (#234, [CONVENTIONS](CONVENTIONS.md) §Pull requests): the label replaces the adversarial verdict when every changed file matches `no_review_paths` and none matches `review_required_paths` (fnmatch on the path, case-insensitive, `*` crosses `/`); `no_review_paths: []` switches it off |
| `ci_health.long_job_minutes`, `ci_health.queued_no_job_minutes`, `ci_health.red_rate_percent`, `ci_health.max_job_requests` | `60`, `30`, `20`, `50` | CI health of the dashboard (`flow-metrics.py`, [FINOPS](FINOPS.md) §4): thresholds, whole numbers; an unknown key or a bad value is reported, not defaulted; the branch watched is `integration_branch`, else the default branch |
| `readme.badges`, `readme.header`, `readme.image`, `readme.architecture`, `readme.progress`, `readme.quickstart`, `readme.contributing` | `true`, `true`, `true`, `"excalidraw"`, `true`, `true`, `true` | README check (`readme-check.py`, [README-STANDARD](README-STANDARD.md) §6): `false` switches one point off, `"readme": false` all of them; `header` also takes an object that switches its rules off one by one (`title`, `banner`, `licence`, `row`, `links`, `max`) |
| `compliance` | `[]` | Compliance reviewers to run, by framework id or by object ([COMPLIANCE](COMPLIANCE.md) §2, `compliance-plan.py`) |
| `ledger.enabled`, `ledger.label`, `ledger.fold_command` | `false`, `"ledger"`, `""` | Ledger ([CONVENTIONS](CONVENTIONS.md) §Ledger): `### Ledger` section of the PRs (the entry), label the steward marks `<label>: done`, the steward's fold command |
| `artifacts.items`, `artifacts.storage_root`, `artifacts.production_check` | `{}`, `""`, `""` | Binary delivery artefacts ([BRANCHING-RELEASE](BRANCHING-RELEASE.md#binary-artefacts)): each artefact `archive-artifact.py` may archive (`publishable`: may be attached in a public repository; `sensitive`: never in a release), the storage root (the variable `HARNESS_ARTIFACT_STORAGE` wins; keep a personal path out of the repository), the project's command that says whether the latest archived version matches production (`ARTIFACT_NAME` set; exit 0 yes, 1 no). `{}`: no artefact, the `/lot-finish` check is skipped |
| `post_merge_verification.enabled`, `post_merge_verification.max_checks` | `false`, `3` | Off: the merge closes the issue. `true` (teams with SLOs and metrics an agent can read): the PR says `Refs #n`, the agent checks the issue's "Success in production" after the merge, at most `max_checks` times, posts the evidence and closes the issue once verified, else hands it to a human; needs an `Observability:` line in `AGENTS.md` ([METHODOLOGY](METHODOLOGY.md) §2 bis). To keep it off: leave the key out or `false` |
| `pr_kpis.enabled` | `false` | Off: no `kpis` block is asked and `pr-kpis.py` does not report its absence (it still reports the KPIs it derives). `true` (projects whose merges are the bottleneck): `/lot-finish` writes one `kpis` block in each PR body (review rounds, agent relaunches, tokens and cost when the tool reports them); the orchestrator runs `pr-kpis.py` for the bottlenecks ([FINOPS](FINOPS.md) §4). No check fails on it. To keep it off: leave the key out or `false` |
| `batches.enabled`, `batches.prefix` | `false`, `"batch/"` | Off: no batch rule. `true` (with `batch-prefix` in `harness-pr.yml`): the merge gate accepts a slice (PR into `<prefix><key>`) with no adversarial verdict, the intent review being given once on the batch PR, and asks the batch PR for no open slice ([CONVENTIONS](CONVENTIONS.md#batches-by-intent-opt-in)). To keep it off: leave the key out or `false` |
| `coderabbit.agent_requests_review` | `false` | `true`: `/review-round` posts `@coderabbitai review` itself, once per ready head the bot has not reviewed, never on a draft ([REVIEW-SERVICE](REVIEW-SERVICE.md#5-coderabbit-in-a-harness-project) §5); `false`: it asks the operator |

`language` is read by prose and agents only. `branch_model` is read by prose and agents, by `harness-sync.sh` (on `B` the seeded
`harness-pr.yml` gets an empty `flow`, and a `flow` that contradicts the model is named at every run) and by the
`forbidden flow` message of `pr-hygiene.yml`. `integration_branch` is also read by
`merge-gate.yml` (the scope of the `merge-gate` status, #299),
`harness-sync.sh`, the session-start hook, `flow-metrics.py` (the branch the CI-health report watches),
`doc-steward.yml` and the relay's `config` job; the gate and other scripts ignore it.
The sections of the scripts that have their own settings are in their rows above or in their script's row of
[What the project receives](#what-the-project-receives): `ghas` (`licensed`), `job_timeout` (`exceptions`, `ceiling`),
`toolchain_parity` (`setup_script`, `tools`, `ignore`), `xcodebuild_signing` (`allow`); each script's docstring has the details.

`.harness/config.json` is a project file (created once): a key added by a new version of the harness does not add
itself to it; without it, the default applies.

### Example: ezzz/HFRnow (branch `dev-swift`, docs in English, its own lessons and lots)
1. Branch from `dev-swift` (never `master`, which is the legacy app); create `.harness/config.json` as above,
   excluding what HFRnow already has in a better form: its issue forms (`.github/ISSUE_TEMPLATE/*`), its PR template
   (`.github/pull_request_template.md`), its lot template (`docs/lots/TEMPLATE.md`), `.markdownlint-cli2.jsonc`, and
   the harness workflows (`.github/workflows/harness*.yml`): `ezzz/HFRnow` does not belong to `francoisgn`, it cannot
   call a reusable workflow of a private harness, and `issues` events only run from `master`. Add
   `"default_branch_check": false`: two branches are kept on purpose, otherwise the first sync stops.
2. Run the sync: `AGENTS.md` (HFRnow's entry point) receives the block at the end of the file, `CLAUDE.md` (which
   already imports `@AGENTS.md`) the block that imports `ESSENTIALS.md`; the harness's `.harness/docs/LESSONS.md`
   complements the project's `docs/agents/LESSONS.md`, which stays the reference (both are read at self-review;
   `/lessons-check` does it).
3. Keep HFRnow's label taxonomy (`type:`, `priority:`, `difficulty:`…): do not enable `apply-aliases`;
   `labels` above tells the harness that the size is read from `difficulty:` and that the model tier is deduced
   from the routing of `AGENTS.md` §6. Its branches `lot/`, `fix/`, `feat/`, `chore/`, `docs/` are the harness's;
   its ledger (#620) is the harness's "ledger" building block, with its own script.
4. Generic lessons born in HFRnow go up to the harness by PR on Belayline; lessons of the HFR domain
   stay in the project.

## Connecting your coding agent

The harness writes its rules once (`.harness/docs/`) and exposes them through two entry files: `CLAUDE.md` (marked
block) and `AGENTS.md` (marked block, [open format](https://agents.md)). Depending on the tool:

| Agent | How it loads the rules | State |
|---|---|---|
| Claude Code | `CLAUDE.md` (import of `ESSENTIALS.md`), vendored skills, agents and hooks; plugin locally | Adapter provided, tested |
| Codex CLI, Cursor, GitHub Copilot (agent) | `AGENTS.md` at the root, presented as read natively by these tools | 🟠 to verify in the tool's docs and the version used |
| Gemini CLI | Reads `GEMINI.md` by default; point the context file to `AGENTS.md` in `.gemini/settings.json` | 🟠 setting to confirm in the Gemini CLI docs |
| Aider | Load `AGENTS.md` as a conventions file (`read: AGENTS.md` in `.aider.conf.yml`) | 🟠 to confirm in the Aider docs |
| Other | Make it read `AGENTS.md`, or copy into it a pointer to `.harness/docs/ESSENTIALS.md` | — |

Sources consulted on 2026-11-07: the [agents.md](https://agents.md) format site and secondary articles (not the
official docs of each tool); hence the 🟠 state until a project has verified it. Skills, agents and hooks are
specific to Claude Code; for another agent, the method, labels, templates, CI and dashboard apply as they are, and
the skills read as procedures (`.claude/skills/<name>/SKILL.md`).

## Repository settings "as code"

A cloud session cannot change a repository's settings (LESSONS L56); it changes
`.github/repo-settings.json` by PR, and the `settings` job of `harness.yml` (reusable workflow `repo-settings.yml`,
script `.harness/scripts/repo-settings.py`) applies it at merge:

| Section | Effect |
|---|---|
| `repository` | Description (mandatory, [CONVENTIONS](CONVENTIONS.md) §Repository identity; the template's is never sent), website, features (wiki, discussions), merge policy, deletion of merged branches |
| `topics` | Full list of topics (5 to 15 expected; a warning if they are missing or malformed) |
| `rulesets` | Rulesets managed by name (created or updated, never deleted automatically): default branch protection, required checks |

- **Once, by the owner**: create a fine-grained token limited to the repository, "Administration: read and write",
  and store it as the repository secret `REPO_ADMIN_TOKEN`. Without it the job **fails** (on push, manual run and the Monday check) while
  `.github/repo-settings.json` exists, so the gap is visible; a project that applies settings by hand on purpose sets
  `require-token: false` on the `settings` job (harness 1.0.0 or later; on an older pin, `require_token: false`; the job then only warns, when the settings file exists). Part of the adoption checklist.
- **Drift**: every Monday the job compares the repository to the file and fails if a setting was changed by hand.
- Required checks: the name of a direct job of a workflow triggered by `pull_request` (the check of a reusable
  workflow's job is called `caller / called`). A wrong name would block every PR: `check-framework.py` verifies it
  for the harness, not for a project's template (verify by hand before adding one).
- **A workflow that owns a required check must not be started by a PR's text, labels or close** (#313). GitHub
  judges a required context against the **latest check suite of the workflow** that produces it, every run is a new
  check suite, and a `skipped` conclusion is successful ("Successful check statuses are `success`, `skipped`, and
  `neutral`", [Troubleshooting required status checks](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/collaborating-on-repositories-with-code-quality-features/troubleshooting-required-status-checks),
  read 2026-12-21). Measured on GitHub Actions, 2026-12-21, run `50803878670` of this repository:

  | shape | check runs on the head |
  |---|---|
  | caller runs, the **called** workflow skips its own job | `callerruns / Inner scan` — `skipped`, 0 s of runner |
  | the **caller** job is skipped | `callerskipped` only; no `callerskipped / Inner scan` |

  Put together, a workflow that both runs on `edited`, `labeled`, `unlabeled` or `closed` **and** produces a
  required context is unsafe whichever way it is written:

  - skip the caller on the action → the context has **no check run** on that head, reads "Expected — waiting for
    status to be reported", and the PR stays `blocked` with everything green (the #313 symptom);
  - let the caller run and have the reusable workflow skip its own job → the context is published **green** in a
    newer suite, **superseding a red or still-running scan on the same head**. Anyone who can add a label could
    clear a failed `security / …`. The harness refuses exactly this for its own gate (`flow-metrics.py`,
    `latest_runs`: a `skipped` run never supersedes a run that ran, #249/#280); GitHub's native required checks have
    no such rule, so this is fail-OPEN and not an option.

  So the fix is structural, and it is the shape the templates ship: **`harness.yml` lists code actions only**
  (`opened`, `reopened`, `synchronize`, `ready_for_review`) and owns the jobs that produce required contexts
  (`docs`, `security`, `rules`, `review`); **`harness-pr.yml`** takes the full `pull_request` list plus
  `issue_comment` and owns the jobs that must see a label, a body edit or a close (`pr`, `gate`, `steward`) — and
  owns **no** required check. No job key is in both files: two workflows must not publish the same check name
  ([CONVENTIONS](CONVENTIONS.md) §Pull requests). Write your own required jobs the same way: either keep the four
  metadata actions out of their workflow's `types:`, or give the job steps of its own and never a condition on
  `github.event.action`.
- **Requiring `pr / Flow, issue, changelog` or `gate / Merge gate` is not advised.** They live in `harness-pr.yml`,
  which every PR event starts on purpose, so the suite that decides them is the one of the last label or body edit,
  not the one of the last push. They are not green for nothing: `pr-hygiene.yml` really runs the hygiene on
  `edited`, `labeled` and `unlabeled`, and publishes `skipped` (successful) only on `closed` or on a PR that is no
  longer open; `merge-gate.yml` publishes `skipped` only on a `closed` PR that was not merged. What the merge gate
  offers as a required check is the commit **status** `merge-gate` (below), which the gate's script posts and which
  no skipped job can fake. If you **already** require `pr / Flow, issue, changelog`, the upgrade does not break it:
  the context keeps its name and its app, and is published from the workflow "Harness PR" instead.
  `scripts/tests/test_required_checks_metadata.py` checks the templates and the harness's own workflows for all of
  this: no required context produced by a metadata-started workflow, no caller job reading `github.event.action`
  (through `needs:` included) unless it runs only after the fact, and the two template files kept apart.
  **Upgrading from 1.0.0 or earlier**: your seeded `harness.yml` still carries the four metadata actions in its
  `types:` and the `pr`, `gate` and `steward` jobs. See the CHANGELOG entry for #313 for the two steps; until you
  take them, the bug stays exactly as it was (nothing new breaks). **No automatic sync creates
  `.github/workflows/harness-pr.yml` for you**: the weekly `harness-sync.yml` always calls `harness-sync.sh
  --skip-seed` (seed mode is all-or-nothing and would re-create every other project file you deleted), and
  `HARNESS_SYNC_WORKFLOWS` only lets it rewrite the `@vX.Y.Z` references of workflow files you already have. Your
  sync PR does say so even on a 1.0.0 `harness-sync.yml`: that workflow runs the new release's `harness-sync.sh`
  and pastes its log into the body, and the script names the missing file there.
  Copy the file from `templates/.github/workflows/harness-pr.yml`, enable its `workflow_run` trigger, with your
  CI workflow names, if your `harness.yml` has it active, then run `harness-sync.sh --skip-seed` from a clean clone of the harness so that its
  references are pinned to the commit (zizmor refuses a tag; check that they show a SHA), or run `harness-sync.sh` yourself without
  `--skip-seed` (it then re-creates every other seeded file you deleted, unless you list them under `exclude` in
  `.harness/config.json`), and only then cut `harness.yml` down — the two steps belong in one PR (in between, `pr` and `gate`
  run twice and one `gate` job is cancelled by the other's concurrency group). Immediate workaround on a PR already stuck:
  convert it to draft, then "Ready for review" again — a re-run of the metadata run does not help, it stays the
  latest.
- **A promotion PR, or any PR whose head is the default branch tip, is more exposed** (#313). The `issues`,
  `schedule`, `workflow_dispatch` and `push` runs of `harness.yml` are attached to the default branch's tip (a
  `workflow_dispatch` can be started on any branch, including a PR's head), so on a PR whose head **is**
  that tip (`develop → beta` in model A) they land on that PR's head. On those events the caller jobs are skipped by
  their own `github.event_name == 'pull_request'`, so such a run publishes **no** `docs / …` or `security / …` check
  run: if GitHub counted it as a newer run of the workflow, the contexts would go missing on that head. Two things
  limit it. GitHub evaluates only `push`, `pull_request`, `pull_request_review`, `pull_request_target`, `deployment`
  and `deployment_status` runs for a PR (same documentation page), which leaves out `issues`, `schedule` and
  `workflow_dispatch`; and
  `harness.yml`'s `push` trigger is filtered to the default branch *and* to the label and settings files, so it fires
  rarely. Unverified: whether a run from an event outside that list can supersede a `pull_request` suite on the same
  sha. If you promote often, the safe shape is to require `merge-gate` (below) rather than the nested contexts: the
  gate reads the check runs itself and never lets a `skipped` run supersede one that ran.
- **Merge gate as a required check** (opt-in, #236): once the `gate` job of `harness-pr.yml` sets the status
  `merge-gate` on your PRs ([CONVENTIONS](CONVENTIONS.md) §Pull requests, merge procedure), add this rule to the
  `rules` of the ruleset of the integration branch, or the entry to the `required_status_checks` it already has:

  ```json
  {
    "type": "required_status_checks",
    "parameters": {
      "strict_required_status_checks_policy": false,
      "required_status_checks": [{ "context": "merge-gate" }]
    }
  }
  ```

  The script sends the entry with its source pinned to GitHub Actions (`"integration_id": 15368`), because anyone
  with write access can post a status of that name; a ruleset where the pin was removed by hand is drift. An
  `integration_id` written in the file is kept as it is. Add the entry only when the status shows on every PR (the
  `gate` job in place, `merge_gate.status_check` not `false`): a required check nobody sets blocks every merge. The
  pin does not cover a PR that edits its own `harness-pr.yml`; the post-merge run of the gate records it. Off: leave
  the entry out (nothing is sent for it).
- No bypass (`bypass_actors`) is declared: in an emergency, an admin disables the ruleset in Settings, then
  restores it through the file.
- Without `--apply` (local): `GH_TOKEN=… python3 .harness/scripts/repo-settings.py --repo owner/name` prints the plan.

## Replacing or extending a building block

The harness is a **framework**: every building block has an extension point, none is imposed.

| Building block | Keep the harness's | Replace it with the company's | Extend it |
|---|---|---|---|
| Compliance reviewers | `compliance: ["gdpr"]` | `{"id": …, "agent": "<its agent>"}` | `{"id": …, "spec": "docs/compliance/<id>.md"}` ([COMPLIANCE](COMPLIANCE.md) §2) |
| Adversarial reviewer, stewards | vendored `.claude/agents/<name>.md` | Exclude the file (`exclude`) and put your own under the same name | A project agent under another name |
| Skills | vendored `.claude/skills/<name>/` | Exclude and put your own | Project skills under other names |
| Review service | `review` job (`ai-review.yml`) | CodeRabbit or another bot: do not enable `review` | `.harness/review-instructions.md` |
| Doc steward | `steward` job (`doc-steward.yml`) | Your own docs bot: do not enable `steward` | `.harness/steward-instructions.md`; inputs (`branch`, `since-days`, `audit-label`) |
| Security | `security.yml`, `docs-security.yml` | Company tools (GHAS, SonarQube, Snyk): do not enable these jobs | Inputs (`semgrep-configs`, `trivy-severity`, `trivy-ignorefile`) |
| Repository settings | `settings` job + `.github/repo-settings.json` | Company Terraform / Safe-settings: delete `settings` | Sections of the file |
| Dashboard | `flow` job | In-house steering tool: delete `flow` | Thresholds as inputs (`stall-hours`, `max-ci-runs`…) |
| Labels | `.harness/labels.json` | Keep your own taxonomy (`apply-aliases: false`) | `.github/labels.local.json` |
| Lessons, rules | `.harness/docs/` | — (the project's `CLAUDE.md` wins) | Project lessons and rules in its own files |

Rule: **never edit** a vendored copy (the sync refuses it); exclude and replace, or add alongside. A replacement
useful to everyone goes up to the harness by PR.

## Plugging a step before or after the loop

The loop starts at a ready issue and ends at a merged PR. Steps outside it stay the project's choice:

| Step | Where it plugs | Contract with the loop | Examples |
|---|---|---|---|
| Discovery (framing a fuzzy need) | before `/intent` | its output is an issue that meets [METHODOLOGY](METHODOLOGY.md) §2 bis; a missing answer becomes `status: needs-decision` | a PO workshop; Superpowers' brainstorming; Spec Kit's assessment extension |
| Rule checker (mechanical rules) | at each write (agent hooks) and in CI, before the reviews | a broken blocking rule fails the PR's check; the rules are the project's, in its own file; built-in regex rules only (no checker plugin, no shared rules from a private repository) | [stele](https://github.com/lictor-ai/stele): `stele.md` + the `rules` job of `harness.yml` (`rules-check.yml`, green with a notice while the project has no `stele.md`); its hooks via `stele init`, the project's choice |
| UI or end-to-end verification | after green tests, before the reviews | its result is a line under "Verified" or "Watch points / not tested" in the PR ([METHODOLOGY](METHODOLOGY.md) §2 ter.6) | a Playwright script, a simulator run, the Mac report ([MAC-HANDOFF](MAC-HANDOFF.md)) |

Each is a project skill, agent or CI job under its own name: nothing to exclude, nothing vendored to edit. Why the
harness ships neither: [SCOPE.md](../SCOPE.md) §Out of scope.

## Partial adoption
- **Rules only**: exclude `.github/*` and `docs/lots/*`.
- **Workflows and labels only**: do not run the sync; call the reusable workflows from the project's
  `harness.yml`, pointing `labels-file` to a copy of the taxonomy (repositories of `francoisgn` only if the harness
  stays private).

## Removal
Delete `.harness/`, the marked block of `CLAUDE.md`/`AGENTS.md`, the vendored skills (list in `.harness/lock`), the
two hooks of `.claude/settings.json` and `harness.yml` / `harness-sync.yml`.
