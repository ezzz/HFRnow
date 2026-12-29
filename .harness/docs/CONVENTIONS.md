# Conventions: commits, PRs, comments, persistence

Sources: `AGENTS.md` §5, §8 of HFRnow (PRs, merge, duplicates, claims, ledger #620); practice proven on other
projects (commit conventions, version and What's New, save compatibility).

## Language
Project language: write the interface, code comments and domain names, commits, issues, PRs and docs in the
project's language (`.harness/config.json` › `language`, default English). The harness itself is in English. A
project can decide otherwise: it writes it in its `CLAUDE.md`, which wins.

## Branches
`<type>/<short-name>` for everyone, agent or human: `lot/` (a lot of the plan, e.g. `lot/082-reader-links`),
`fix/`, `feat/`, `chore/`, `docs/`; `hotfix/<subject>` from the production branch (model A). The types are set in
`.harness/config.json` (`branch_types`). The name does not say who is working: the claim (`/claim`) and the PR's
`Claim:` line say it. A branch starts from the **up-to-date** integration branch.
Detail and promotions: [BRANCHING-RELEASE](BRANCHING-RELEASE.md).

## Commits
- One **atomic commit per issue** (or per logical step of an issue), message in the project's language, present
  tense, in the style of the existing commits (`git log`): `Tab: what changes (#n)` or `Area: what changes`. Say
  **why** when it is not obvious.
- Attribution at the end of the message as the session instructs, for example:
  ```
  Co-Authored-By: Claude <model> <noreply@anthropic.com>
  Claude-Session: https://claude.ai/code/session_…
  ```
- Never a generated artefact, `DerivedData`, `.build`, or a file ignored by `.gitignore`.
- Small commits, **pushed often** to the draft PR (a crash loses minutes, not hours); nothing costly runs on a
  draft ([CI-BUDGET](CI-BUDGET.md) §2). Once the PR is ready: one commit per review round.

## Pull requests
- Opened **as a draft** from the first push (nothing costly runs), moved to "Ready for review" when everything is
  finished, reviewed, compiled.
- **Title** in the style of the previous PRs: `Area: summary (#n)`, `Review 0.6.0 (3): …`, `LOT-012: …`.
- **Body**, short, in this order (template `templates/.github/pull_request_template.md`):
  1. `LOT-XXX` for a lot PR;
  2. `Closes #n`, **one line per issue** (`Refs #n` for partial work, saying what is left; `Direct-PR: <reason>`
     for a small fix without an issue, never for a lot);
     the grammar every check reads (pr-hygiene.yml, the merge gate, the README progress, the status sweep), one
     parser `.harness/scripts/pr-issue-line.py`: a closing keyword of GitHub (`Closes`, `Fixes`, `Resolves` and their forms)
     or `Refs`, any case, an optional `:`, then `#n` of this repository, anywhere in a line (`- Closes #12`,
     `**Closes #12**`, `LOT-012 · Closes #12` count), never inside an HTML comment; the PR's issue is the first
     `Closes`, else the first `Refs`;
  3. `Claim: <id>` on its own line, equal to the issue's active claim (§GitHub comments);
  4. the problem, the cause, what changes and why this wide and no wider;
  5. the tests: names, what they check, shown failing without the change; commands run; watch points / not tested
     (e.g. app not compiled in the Linux container, to validate on iPhone);
  6. the **doc impact**: a `Docs:` line naming the doc files the change makes untrue (updated in the PR, or by the
     steward from the ledger), or `Docs: none (<reason>)`; in the **`### Ledger`** section if the project keeps a
     ledger (§Ledger), otherwise in the body;
  7. with `pr_kpis.enabled` only, one `kpis` block ([FINOPS](FINOPS.md#friction-kpis-per-pr-opt-in) §4: review
     rounds, agent relaunches, tokens and cost when the tool reports them);
  8. author and reviewer models; the generation line last.
- Do not merge yourself unless the project's policy says otherwise (depending on the project: the maintainer merges,
  or the author merges a ready and approved PR, except for risky flows).
- **`blocked` with every check green = a required context is MISSING, not an approval** (#313). Read the PR's
  `mergeable_state` with the list of required checks, not with the reviews: GitHub shows the missing one as
  "Expected — waiting for status to be reported" (`gh api repos/<o>/<r>/commits/<sha>/check-runs` lists what the
  head actually has). The usual cause: the title, the body or a label was edited after "Ready for review", on a
  project whose `harness.yml` is still started by those actions; a skipped caller publishes no `caller / called`
  check run, and that run, being the latest check suite of the workflow, supersedes the green one. Re-running
  either run does not help (the metadata run stays the latest).
  **Workaround**: convert the PR to draft, then "Ready for review" again, which starts a full run. **Fix**: the
  workflow that owns a required check must not be started by `edited`, `labeled`, `unlabeled` or `closed` at all —
  the jobs that need those actions live in `harness-pr.yml`, which owns none
  ([ADOPTION](ADOPTION.md#repository-settings-as-code)). Letting the caller run and skipping the job *inside* the
  reusable workflow is **not** a fix: the nested context is then published `skipped`, which GitHub counts as
  successful, so a label would clear a red scan. Suspect approvals only once the required contexts are all
  present.
- **Merge procedure** (whoever merges): run the gate, `python3 .harness/scripts/merge-gate.py <pr>` (read-only; `ok`
  / `missing` per line: draft, mergeable, CI green on the head, adversarial APPROVED naming the head (only a verdict
  or a report whose author has `merge_gate.verdict_permission`, default write, counts), open threads,
  `Open questions` of the report, `merge_gate` labels, body lines; with batches on, a slice needs no adversarial
  verdict and a batch PR no open slice, §Batches). CI green judges the latest run of each check (app and job name, #249): **give
  each job that runs on PRs a unique name** across workflows; two runs of one name from different workflow runs that
  overlap in time are both judged, and otherwise the later one decides. Merge only on "may merge", **with the head sha it
  prints** as the expected head (`gh pr merge <pr> --match-head-commit <sha>`); "could not check" (exit 2) is never a
  go. After an APPROVED, a merge of the base and declared `nits:` commits keep the approval ([REVIEW-ROUNDS](REVIEW-ROUNDS.md),
  re-check after an approval). Without GraphQL (sandboxed cloud sessions), the gate reads the review threads from REST
  (answered when the PR's author opened it or replied in it, not resolved; a security thread stays open) and prints
  the REST merge call (`gh api -X PUT repos/<o>/<r>/pulls/<n>/merge -f merge_method=<method> -f sha=<head>`, the
  method from `merge_gate.merge_method`, the project's: merge, squash or rebase; unset, `MERGE_METHOD` to replace).
  Known limit of that fallback: a thread still counts as answered after the reviewer writes again ("still broken"), when
  the author opened it, or when "security" appears only in a reply. **Operator override** (#233): the operator may always merge past the gate, and the
  override is always annotated: a PR comment whose first line is `/merge-override <sha> <reason>` (reason
  mandatory; `merge_gate.override_permission`, default admin) turns the gate's answer into "may merge" for that head,
  the missing lines staying on record; the sha is required (the gate prints it), so an override never moves to another
  head. With the `gate` job of `harness-pr.yml`
  (`merge-gate.yml`, #313), the gate's answer is the commit status `merge-gate` (pending while only CI runs: add the `workflow_run` trigger on your CI workflows so it updates
  when CI finishes). The status is
  scoped to PRs into the integration branch, `hotfix/*` PRs and batch slices: on any other PR (a promotion) only a
  green one is published, never a red one (#299). It can be a
  required check of the integration branch: pin its source to GitHub Actions, since anyone with write access can post a
  status (`repo-settings.py` pins it when `.github/repo-settings.json` lists the check, [ADOPTION](ADOPTION.md)
  §Repository settings "as code"). A merge made without the gate and without an override gets a comment asking the operator for the reason, and
  the dashboard counts both. A resolved review thread fires no event: run the gate before merging anyway.
  **Human-docs-only PR** (#234): the label `review: bypass` replaces the adversarial verdict when there is no verdict
  and every changed file, and the former name of a renamed one, is a human doc (`merge_gate.no_review_paths`:
  `README.md`, `docs/*.md`, images under `docs/`) and none an agent or CI instruction (`review_required_paths`:
  `AGENTS.md`, `CLAUDE.md`, `SKILL.md`, `.claude/`, `.github/`, `plugins/`, `templates/`…, any case, always
  reviewed); the models line reads `reviewer: none (review: bypass)`; the gate's workflow records the bypass on the PR
  (who set the label, the files); without that job, say so on the PR. A verdict posted anyway still counts (CHANGES
  REQUESTED or a stale APPROVED blocks) when its author has `verdict_permission`. In the harness repository, `docs/` holds agent rules: its
  `.harness/config.json` narrows the label to `README.md` and `communication/`.
  Then run the label reconcile, once the project has it (#62). A report (a PR comment carrying
  `<!-- harness:report -->`, otherwise the PR body) keeps its `Open questions` section empty or `none`.
- No new PR while one of your own has a review comment without a reply.
- Before opening: search for duplicates (issues and PRs, open and closed) and for PRs that touch the same files.

## Changelog fragments
The harness's own `CHANGELOG.md` is never edited by a PR (#202): a PR adds **one file**,
`changelog.d/<issue>-<slug>.md`, holding one bullet in the CHANGELOG style with its `**Action**` line
([changelog.d/README.md](../changelog.d/README.md)). Parallel PRs add different files, so none conflicts on
`## Unreleased`, which stays empty between releases. `scripts/changelog-release.py X.Y.Z` assembles them at release
([BRANCHING-RELEASE](BRANCHING-RELEASE.md) §Versions and tags); `--check` validates them and runs with the unit tests.
A project can take the same scheme: `pr-hygiene.yml` with `require-changelog: true` and
`changelog-fragments: changelog.d` accepts a new fragment in place of the PR's "Changelog" section (default: section
only). The ledger below is the other way to the same end, for files a script folds after each merge.

## Ledger: never a conflict on a shared file
Optional building block, for projects that keep a shared log-like file (CHANGELOG, What's New, gap report, tracking
table) that many PRs would want to modify at the same time.
- A work PR **never touches** these files. Its entries go in a `### Ledger` section of the **PR body**, in fenced
  blocks whose language is the entry type (e.g. ` ```changelog `, ` ```gap-new `). **The section is the entry,
  labels are bookkeeping done by the steward**: the author sets no label (child and cloud sessions often cannot).
  No entry: no block, or the line `None (<reason>)` (`None (tests only)`), the one spelling of an empty section.
- `pr-hygiene.yml` (input `ledger-label`) fails a ready PR whose section is malformed (a block without a type, a
  block not closed, `None` without a reason, `None (…)` next to blocks), quoting the entry and the expected format;
  a PR that carries the label without entry blocks gets one notice (stale label), never a failure.
- **Doc impact**: the section always has a `Docs:` line, outside the blocks, listing the doc files the PR makes
  untrue (`Docs: README.md, docs/USAGE.md`), or `Docs: none (<reason>)` (`Docs: none (internal refactor)`). Docs
  never drift further than one merge: the steward reads the line at merge time. `pr-hygiene.yml` warns, never
  fails, when a ready PR changes code paths (input `docs-code-paths`, default every file but `.md`; empty switches it
  off) and has no `Docs:` line, when `none` has no reason, or when a listed file does not exist on the PR head.
  Without a ledger, the same line lives in the PR body; nothing else changes.
- After each merge, a **steward** (upkeep role, [STEWARDS](STEWARDS.md) §2, `doc-steward.yml`) runs the project's
  script that reads the `### Ledger` sections of the PRs merged since its last pass (the `ledger` label, if a project
  still sets it, is only a hint) and **folds** their entries into the files, in **a single draft docs PR**; once
  that PR is merged, the next pass marks each folded PR `ledger: done`, the only label the harness writes. The
  script gets the pending PR numbers in `STEWARD_LEDGER_PRS`, **in merge order** (oldest first), and may write the
  ones it folded to the file `$STEWARD_FOLDED` (otherwise all count as folded); the others stay in their PR, are
  listed in the docs PR's "Unplaced entries" section and stay pending for the next pass.
- **One folder at a time.** Only the steward folds, on **one fixed branch**: `doc-steward.yml`'s `branch` input
  (default `docs/steward`); no session folds on a branch of its own. While a PR from that branch is open, a second
  fold is **refused** with its link and nothing is pushed; merging it starts the next pass, which covers every merge
  since. The harness enforces it in `doc-steward.yml` (before deciding and before pushing); a fold run by hand calls
  the same guard first: `python3 .harness/scripts/doc-steward.py fold-guard --repo <owner/name> --branch docs/steward
  --head-branch "$(git branch --show-current)"` (exit 0 free, 1 refused, 2 could not check: no fold either).
- **Entry types.** The fence language is the type. Table types (one row or cell of a named table: ` ```changelog `,
  ` ```gap-new `…) are the project's, defined by its fold script. The **`note`** type is the harness's, for text
  outside the tables: first line `<file>` or `<file> § <heading>`, then the text, appended at the end of that
  section (or of the file); already there, nothing changes. A note is folded at the next pass like any entry, never
  held for an operator "yes". The fold script may call `doc-steward.py note --entry <file>` (exit 0 placed, 1
  unplaced with the reason, which goes to the unplaced list).
- **Contested place: the first merged wins.** Two entries of one pass that target the same place (a cell, a row)
  with different texts: neither is dropped. The fold script applies the first merged, counts both PRs as folded,
  and writes one JSON line per contested place to `$STEWARD_CONTESTED`
  (`{"place": "docs/gaps.md: row Export, column Status", "first": 9, "first_text": "…", "second": 12, "second_text":
  "…"}`). The docs PR lists them in a "Contested entries" section, as "contested: #9 vs #12" with both texts; a human
  or the orchestrator settles each in that PR (a reviewed commit) before merging it.
- The fold is that PR's **"Fold the ledger" commit**, verified without an adversarial review: **the script must
  reproduce it** (on its base, the command written in the commit message, then `git diff --exit-code <commit>`, shows
  no difference). The PR's other commits (docs named by the `Docs:` lines) are reviewed like any change.
- No lock, no conflict, no late push to rebase a log, no CI rerun for one line.
- The adversarial reviewer reviews the `### Ledger` section like code. A malformed entry is reported in the docs PR,
  quoted with the expected format, and not folded (the others are): the author fixes the PR body, not the files.

Wiring the block in: the harness provides the convention, the PR body checks (`pr-hygiene.yml`, inputs
`ledger-label` and `docs-code-paths`), the fold guard and the `note` helper; the project provides its fold script
(block format, target files, order, idempotence, the contract above: `$STEWARD_FOLDED`, `$STEWARD_CONTESTED`), declared in
`.harness/config.json` → `ledger` (`enabled`, `label`, `fold_command`), and a CI check that refuses a PR outside
the steward's branch touching the ledger files (it must not require the label either). The label `ledger: done` goes
in `.github/labels.local.json` (`ledger` too while older PRs carry it). Full example (block format, script, check): `tooling/docs/README.md` of HFRnow
(branch `dev-swift`, #620). Without a ledger (`ledger.enabled` missing or false), none of this applies.

## Lanes, drift brief, milestone gates (opt-in)
For a project with more PRs than its maintainers can read one by one (#102, #206). **Off by default**: a project
that does not turn it on ([ADOPTION](ADOPTION.md#optional-lanes-drift-brief-milestone-gates)) gets no new label,
check or template.

**Lanes.** Every ready PR names one lane in its body, on a line of its own:

| Line | When |
|---|---|
| `Lane: roadmap <id>` | it serves a row of the roadmap document; `<id>` exists there **on the base branch** |
| `Lane: improvement` | code health: tests, refactor, tooling, performance; no new capability |
| `Lane: nice-to-have` | small and welcome, not planned |
| `Lane: drift` | not on the roadmap: it carries a drift brief and waits on a human decision |

The line lives in the body because a contributor without any right can write it and a script can read it. The
`lane: …` labels (`.harness/lanes/labels.json`) are an optional view an admin adds: a label alone counts as the
lane (except `roadmap`, whose id only the body carries); a label that disagrees with the line fails. `pr-hygiene.yml`
with `lanes: true` fails a ready PR without a lane, with an unknown or doubled lane, with a roadmap id not found in
`roadmap-file` (default `docs/ROADMAP.md`) on the base, or a drift PR without its complete brief. Drafts, promotion
PRs and exempt authors are not checked, as for the other body lines.

**Roadmap document.** Any Markdown file; an id is a word of letters, digits, `-`, `_` or `.` (`R-12`, `G9.b`)
written in it, typically in the first column of a table; the check looks for it as a whole word. Example:
`.harness/lanes/ROADMAP.md`. Read on the base, so a PR cannot add the row it claims: the roadmap is a human decision.

**Drift brief.** A drift PR carries a `### Drift brief` section (`drift-heading`) with five fields, each filled in:
`User story`, `Serves` (the intent, with a link), `Cost`, `Delays` (roadmap ids that wait), `If refused`. A drift
issue (form `.harness/lanes/drift.yml`) asks the same fields and opens with `status: needs-decision`. Only a human
moves it: `issue-reconcile.py` never moves `needs-decision` ([METHODOLOGY](METHODOLOGY.md) §4), and no agent decides
it. A refused drift is closed with the reason; an accepted one gets a roadmap id or `Lane: nice-to-have`.

**Milestone gates.** The roadmap document may cut its rows into stages; each stage states its **gate**, a measured
number and how it is measured (`90 % of parity rows done, by <command>`). Issues of a later stage carry
`status: on-hold` until the gate is met; the maintainer who reads the number lifts it (`on-hold` → `ready`) and
writes the measure in a comment. No workflow measures the gate or lifts the hold.

**Who can do what** (lowest role that suffices): a contributor writes the `Lane:` line and the brief; a maintainer
decides a drift and lifts an `on-hold`; an admin turns the check on, adds the labels and the drift form.

## Batches by intent (opt-in)
For a project whose maintainers review and merge PR by PR and cannot keep up (#102, #209). One roadmap row (or one
epic) is delivered as small PRs into **one batch branch**; the batch then gets **one intent review** against that
row, **one full CI** and **one merge** into the integration branch. It replaces batches built by arrival (N
unrelated PRs merged together, observed on a large agent-built project): a batch built by intent can be reviewed
against one goal. **Off by default**: a project that does not turn it on
([ADOPTION](ADOPTION.md#optional-batches-by-intent)) sees no new check, line or branch.

**Names.** The batch branch is `batch/<key>` (prefix: `batch-prefix` of `pr-hygiene.yml`, `batches.prefix` of the
merge gate), cut from the up-to-date integration branch. With lanes on, `<key>` **must** be a roadmap id
(`batch/R-12`): the batch PR's `Lane: roadmap <key>` is checked against the roadmap, so an epic gets a roadmap row
before it gets a batch. Without lanes, any stable key (`batch/i102` for epic #102). A **slice** is a PR into `batch/<key>`; the
**batch PR** is the PR from `batch/<key>` into the integration branch.

| | Slice (PR into `batch/<key>`) | Batch PR (`batch/<key>` → integration branch) |
|---|---|---|
| Size | one issue, small enough for a diff review in one sitting | the row's whole change |
| Body | the usual lines (`Closes #n`, `Claim:`, `Docs:`, models: the reviewer is the code reviewer); with lanes, no `Lane:` line needed (it inherits `roadmap <key>`), another lane or id fails | `Lane: roadmap <key>` (with lanes), one `Closes #n` per slice issue (a merge into a non-default branch closes nothing), the list of slices, the radius |
| Intent review | none of its own: the merge gate accepts a slice **with no verdict**; a verdict posted anyway still counts (CHANGES REQUESTED or stale blocks) when its author has `merge_gate.verdict_permission` | once, by the adversarial reviewer, given the roadmap row or epic and the whole diff `<integration>...batch/<key>` ([ORCHESTRATION](ORCHESTRATION.md) §3) |
| Code review | yes, on each slice (diff only, [REVIEW-ROUNDS](REVIEW-ROUNDS.md) §The two reviews) | done per slice; a review service that runs on the batch PR anyway sends its findings to a fix slice |
| CI | the cheap checks; a workflow filtered on `pull_request: branches: [<integration>]` already skips slices | the full CI, on the batch PR's head |
| Merge | by a maintainer, merge gate as usual | once, merge gate: also **no open slice** into the branch (deleting the branch would retarget an open slice to the base, unreviewed) |

**Procedure.**
1. A maintainer cuts `batch/<key>` from the integration branch and opens the batch PR **as a draft** at once, so the
   batch is visible and has a place for its list and its report. One batch per roadmap row; one batch open per row.
2. Slices are opened into `batch/<key>` (a fork can target any branch of the upstream repository: a contributor needs
   no right). Each is merged on its own merit, gate included.
3. When the row's definition of done is met, the batch PR goes ready: intent review, full CI, merge gate, one merge.
   The merge method is the project's: squash keeps one commit per intent on the base (one revert undoes the row); a
   merge commit keeps each slice revertable on its own. Then the branch is deleted.

**Order inside a batch.** What others build on first (interfaces, data formats, migrations), then what uses it, then
docs and clean-up. Otherwise the first ready slice is merged first. Slices are merged **one at a time** by one
person (the batch's maintainer, or the orchestrator when delegated), never two in parallel. A slice that needs
another says `Depends on #n` and stays a draft until #n is merged. The batch branch takes the integration branch by
a **merge** (never a rebase, never a force-push: the branch is shared), through a PR like any slice, when it
conflicts or right before the batch PR goes ready.

**Two green slices that break each other.** Each slice is tested against the batch branch as it was; after a merge,
the next one can turn the branch red. The project runs its tests on pushes to `batch/**` (cheap or full, its choice;
the batch PR is a draft until the end, and nothing costly runs on a draft, [CI-BUDGET](CI-BUDGET.md) §2), otherwise
the break shows at the latest on the batch PR's full CI. The first red run after a green one names the commit that
broke it (`git log --first-parent batch/<key>` gives the merge order). Then:
1. **freeze**: no slice is merged into that batch until it is green again (the batch PR's check list shows it);
2. **who fixes**: the author of the slice merged last, in a new slice (`fix/...` into `batch/<key>`) that names both
   PRs; the other author reviews it;
3. **when it takes longer** than the project's bound (default: one working session): a maintainer reverts the last
   slice by a slice PR (`git revert -m 1 <merge>` or the squash commit), reopens its issue, and its author redoes it
   on the green branch. Never on the integration branch: a break inside a batch never reaches it.

**Size and age: guidance, not caps.** The scale a row needs varies (a decoder, a migration, a rename across the tree
are large by nature): the harness sets no maximum number of slices or days. A batch ends when its row is done, not at
N PRs. Signs that it should be cut or closed early, read by the maintainer: it is older than about two weeks without
a green full CI on its head; merging the base in conflicts again and again; slices of another row keep arriving; the
intent review no longer fits one sitting. Cut the row into two rows (two batches) rather than letting one grow.
How a lot states its radius and when a size needs a justification: §Blast radius below.

**What the checks do** (both off until turned on):
- `pr-hygiene.yml` with `batch-prefix: "batch/"`, on a ready PR (a draft, the batch PR included until it goes ready,
  only gets the flow check, as for every PR): one notice naming the batch on a slice or a batch PR; with `lanes`,
  a slice without a `Lane:` line inherits `roadmap <key>`, and a slice or batch PR naming another lane or another
  roadmap id fails (a batch carries one intent).
- `merge-gate.py` with `.harness/config.json` › `batches.enabled`: a slice with no adversarial verdict passes that
  line (`ok`, "the intent review is given once, on the batch PR"); the batch PR needs its own APPROVED verdict on its
  head and the line "no open slice into `batch/<key>`".

**Who can do what** (lowest role that suffices): a contributor opens slices and writes their lines; a maintainer cuts
the batch branch, merges slices, freezes, reverts and owns the batch PR (or delegates it to the orchestrator); an
admin turns the checks on and may add a ruleset on `batch/**` (PR required, no force-push, no deletion before merge).

## Blast radius and module boundaries (opt-in)
For a project where thousands of PRs touch one tree (#102, #210). **No maximum size**: a format decoder, a data
migration or a rename across the tree are large by nature, and the harness refuses nothing for its size. It asks
the lot to say how far it reaches, and the project to read the signs that a lot was too big. Everything here is
guidance: no new label, check or required line; a project adopts what helps.

**Module boundaries: the project's own tool.** The harness prescribes no architecture and ships no checker. Where
the project has modules (crates, packages, layers), it declares the allowed dependencies in the form its stack
already has and runs the check in its local gate and its CI (a layering check such as a
`cargo xtask layers` command, `import-linter`, `dependency-cruiser`, Gradle or Bazel visibility, a CODEOWNERS entry per
module). The project names that command in its `CLAUDE.md` or `AGENTS.md` so agents run it before opening a PR. A
lot that must cross a boundary changes the declaration **in the same lot**, so the exception is reviewed with it.
A project with no modules skips this.

**Declared radius (optional field).** One short field in the PR body next to the intent (for a batch, in the batch
PR, §Batches), written by the author, for a lot that goes beyond one module or is hard to undo:

```
Radius: modules <a, b> · public interfaces <changed or none> · data/formats <migration or none> · irreversible <what, or none>
Size: <one sentence: why this cannot be cut smaller>   # only above the project's threshold, if it has one
```

- Not a rule for every PR: a small, local lot leaves it out.
- **Thresholds are the project's** (files, lines, modules touched; or none): above one, the lot is **not refused**;
  it adds the `Size:` sentence and takes the heavier path, below. The harness gives no default number.
- **Heavier path** (the project's choice of which parts): the full CI instead of the cheap checks, an intent review
  given the whole radius (a human or the adversarial reviewer, [ORCHESTRATION](ORCHESTRATION.md) §3), merged alone
  (no other lot merged between its last green CI and its merge).

**A large-by-nature change.** Cut it so that each step is green and reversible, in this order: (1) the seam that
makes the change safe (an interface, a flag, a compatibility shim, a test that pins the old behaviour);
(2) the change itself, module by module or format part by format part; (3) the removal of the old path. Where the
steps are many, deliver them as slices of one batch (§Batches): small reviews per slice, one intent review and one
merge for the whole. A mechanical change (tree-wide rename, formatter, codemod) is **one lot of its own**, containing
only the mechanical edit and the command that produced it, so a reviewer checks the command and a sample, not
every line. **One large lot at a time** on a given integration branch, with a full CI between two; small independent
lots (disjoint modules) may go together. A migration states in `Radius:` what cannot be reverted and how a revert
is done (down-migration, backup, forward fix).

**When two green lots collide.** Each lot was tested against the base as it was, so two lots that touch the same
module, interface or file can break each other once both are merged. To lower the chance: say the radius, check
open PRs on the same modules before opening (§Pull requests), and merge one at a time with the next lot updated
from the base (a merge, never a rebase of a shared branch). When it happens inside a batch, follow §Batches (freeze,
the last-merged author fixes, revert past the bound). On the integration branch: the author of the lot merged last
fixes forward, within the project's bound (default: one working session); past it, a maintainer reverts by a PR
(`git revert -m 1 <merge>` or the squash commit) and reopens its issue. The other author reviews the fix. A red base is fixed before anything else is merged.

**Signals, not limits.** A lot was too big when: it broke another green lot; its review took more rounds than the
bound ([REVIEW-ROUNDS](REVIEW-ROUNDS.md#convergence-a-settled-finding-stays-settled)); its revert was not clean; CI runs or re-runs per merged PR grew
([FINOPS](FINOPS.md#friction-kpis-per-pr-opt-in) §4 reports rounds, relaunches and re-runs per PR where the project
records them; CI time is read from the CI provider's own metrics). The maintainer reads them and adjusts the project's threshold or the way the next lot is cut;
nothing is refused for a past signal.

**Who can do what** (lowest role that suffices): a contributor writes `Radius:` and `Size:` and runs the project's
boundary check; a maintainer decides the heavier path, merges, and reverts; an admin adds the boundary check to the
CI. Thresholds, if any, are written next to the boundary command in the project's `CLAUDE.md` or `AGENTS.md`.
There is nothing to turn on: adopting this is reading this section.

## GitHub comments
- **Claim**: a comment whose **first line** is `/claim <id>`, with a `Context:` line (branch, worktree, session:
  [ORCHESTRATION](ORCHESTRATION.md) §7) and the plan in 3 to 5 bullets. `<id>` is the
  agent's id ([ORCHESTRATION](ORCHESTRATION.md) §7), or `human/<login>` for a human; it does not change until the
  end of the work. The issue's comments are **replayed in order**: the first claim wins, another `/claim` is
  refused while the first holds; `/release` (or `/release <id>`) hands it back; `/unclaim` is a synonym (some agent proxies rewrite a line-start `/release`). Only the comments of repository
  members (owner, members, collaborators) count: a contributor without rights asks a member to claim for them. A
  project can automate the replay (a workflow that sets and removes the status label, and replies to a refused
  claim); without automation, the orchestrator or the maintainer sets the label.
- End: done, PR link, what is left, decisions taken, to validate on the device.
- Issue resolved without `Closes`: "Resolved by #PR". Merge into a branch that does not close issues: "Done in
  #PR (merged as `<sha>`)", then check that it is closed.
- Blocker: a comment that starts with `BLOCKED:` with the exact question or the list of what is missing.
- Decision needed from the operator, in an autonomous session: a line ending with "Decision needed (operator)",
  then move on to the next item.
- Never `@mention` a person or a bot without a reason (it sends emails); some posting paths alter a
  mention: read the stored body back (LESSONS L46).
- **Every comment written by an agent ends with an attribution footer that names the agent.** Claude Code:
  ```
  ---
  _Generated by [Claude Code](https://claude.ai/code)_
  ```

## Persistence: backward compatibility
**A save written by a published version must stay readable by every later version.**
- New field → optional or with a default value, decoded tolerantly (`decodeIfPresent`).
- Renamed or removed field → migration on read (old key read then converted, dedicated function such as
  `migrate(legacy:)`), tested with a real save from the old version (frozen test file).
- The format version (`payloadVersion`) is incremented only for a change that cannot be migrated, and that needs
  a product decision (`status: needs-decision` issue).
- Accepted trade-off: an older version may not be able to read a more recent save (devices not up to date that
  share iCloud).
- SwiftData + CloudKit: never `@Attribute(.unique)`, optional or defaulted properties, optional relationships.

## Version and "What's New"
Lot PRs touch **neither** the version (`MARKETING_VERSION` or equivalent) **nor** the What's New file: both are
handled at integration (version set on the integration branch by a dedicated PR, What's New folded from the
`### Ledger` sections of the PRs by the steward, or written from their descriptions without a ledger), then tag
`vX.Y.Z` after the promotion. Detail: [BRANCHING-RELEASE](BRANCHING-RELEASE.md).

## Docs
- One file, one role; `CLAUDE.md` (or `AGENTS.md`) is the single entry point, everything else hangs off it.
- The `.md` files carry the durable context and point to issues `#n`; a TODO lives in an issue.
- Domain rules are sourced (regulation or protocol file kept up to date, dated facts).
- A structuring decision = an ADR (`docs/adr/NNNN-title.md`, template [adr/TEMPLATE.md](adr/TEMPLATE.md)). An
  accepted ADR is not rewritten: it is superseded by another.
- An operator's personal instructions go in an unversioned `CLAUDE.local.md`, not in the repository.

## Repository identity
Every repository that follows the harness says what it is without anyone opening a file: a **description**,
**topics**, a **banner** and a **social preview**.

| Item | Where it lives | Rule |
|---|---|---|
| **Description** | `.github/repo-settings.json` → `repository.description` | one sentence: what the project does, for whom; not the template's text, not a feature list; kept true when the scope changes |
| **Topics** | `.github/repo-settings.json` → `topics` | 5 to 15 keywords a visitor would search for: domain, technology, use; lowercase, digits and hyphens, 50 characters at most, 20 topics at most ([GitHub docs](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/classifying-your-repository-with-topics)); prefer a topic already in wide use to an invented word |

Both are changed by PR and applied at merge ([ADOPTION](ADOPTION.md) §Repository settings "as code");
`repo-settings.py` warns if they are missing or malformed, and never sends the template's description.

The **two images** state the intent at first glance (what the project does and for whom, not a decorative logo
or a screenshot; a stylised mock-up that conveys the intent is fine):

| Image | File | Format | Where it is used |
|---|---|---|---|
| **Banner** | `docs/assets/header.png` (a 1280×360 source rendered at 2x; `banner.svg` or `banner.png` still accepted) | wide (about 3:1), readable at 800 px wide, clean background (light and dark themes), alt text that describes it | first image of `README.md`, above the centred title (`readme-check.py` › `header.banner` reports one placed after it) |
| **Social preview** | `docs/assets/social-preview.png`, its source next to it (`.svg` or other) | PNG **1280×640**, under 1 MB, the essentials more than 40 px from the edges | preview of the repository link (social networks, messaging apps) |

- Both share the same motif and the same project name. Text: one sentence of intent, **or** one sentence plus up to
  three short capability chips (a few words each); no feature list beyond that. It is in **English** (a link preview
  travels beyond the project's audience), unless the project's audience speaks only one other language. No secret,
  no personal data.
- **No third-party logo or brand mark.** Naming a product in text is allowed when the project integrates with it
  (nominative use, e.g. "plug-in for <Platform>"); follow the owner's brand guidelines for wording, and never use its
  logo, colours or look to suggest endorsement.
- **Screenshot vs mock-up**: a screenshot of the real product is discouraged (it dates quickly and may expose data);
  a stylised mock-up of the planned or actual UI that conveys the intent is allowed, with no real data.
- **Legibility**: each image must stay readable as a small thumbnail (400×200 for the social preview). This is
  the hard requirement; chips and mock-ups give way to it.
- Anything beyond this (more text, a logo under licence) is a deviation, recorded in the project's "Harness
  overrides".
- The social preview **is uploaded by hand**: repository → Settings → General → Social preview
  ([GitHub docs](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/customizing-your-repositorys-social-media-preview),
  which also gives the size and the weight). It is a repository setting: the agent prepares the file and reports
  it, the operator uploads it (ESSENTIALS §Guardrails). `repo-settings.py` does not cover it.
- They change when the project's intent changes, not at every version. The doc steward checks the four items
  ([STEWARDS](STEWARDS.md) §2); missing or out of date → an issue.

## Secrets
No secret in the repository. CI secrets in GitHub secrets; locally, in configuration files ignored by git;
third-party API keys injected, never committed. gitleaks and push protection block: never bypass them. A
vulnerability is reported privately (SECURITY.md), never in a public issue.
