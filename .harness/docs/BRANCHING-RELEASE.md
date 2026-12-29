# Branches, versions and releases

Sources: practice proven on a published app (model A: branch document and flow-check workflow);
`AGENTS.md` §8, `CONTRIBUTING.md` §2 and rulesets of HFRnow (model B).

## Two models, one choice per project
The project writes its model in `CLAUDE.md` and in `.harness/config.json` (`branch_model`, `integration_branch`,
`protected_branches`: the list that the `guard-git` hook protects).

### Model A: integration → candidate → production (published app)
```
lot/*, fix/*, feat/*, chore/*, docs/*, dependabot/*  ──PR──▶  develop  ──PR──▶  beta  ──PR──▶  master
                                         integration     TestFlight      App Store
hotfix/* (from master) ──PR──▶ master, then carried over master → beta → develop
```
- `develop` is the default branch (PRs, Dependabot and scheduled workflows target it).
- **Promotion** = PR `develop → beta` then `beta → master` as a **merge commit**, never a squash: the histories stay
  identical from one branch to the next.
- **Hotfix**: `hotfix/<subject>` from `master`, PR to `master`, then PR `master → beta` and `beta → develop` (or
  cherry-pick) so the fix is not lost.
- Guardrail: `pr-hygiene.yml` with `flow: "beta:develop beta:hotfix/* master:beta master:hotfix/*"` refuses any PR to
  `beta` or `master` outside the flow; towards `develop`, nothing is enforced automatically.

### Model B: a single integration branch (engine, library, shared project)
- An integration branch protected by a ruleset: PR required, required checks, squash only, no force-push,
  conversations resolved. The "up to date with the base" requirement can be dropped so that CI does not rerun at
  every neighbouring merge (HFRnow, 28 October).
- **Squash** merge (one PR = one commit). Auto-merge, if allowed, is a merge decision.
- If merges do not close issues (integration branch that is not the default branch), whoever merges closes the
  issue with "Done in #PR (merged as `<sha>`)" and checks that it is closed.

### Batch branches (opt-in, either model)
`batch/<key>`, cut from the integration branch for one roadmap row or epic: slices merge into it, then one batch PR
merges it into the integration branch, and it is deleted. Shared like any integration branch: never rebased or
force-pushed; it takes the base by a merge. Rules, order and what to do when two green slices break each other:
[CONVENTIONS](CONVENTIONS.md#batches-by-intent-opt-in).

## Common rules
- **No direct push** to a protected branch; **never force-push** a shared branch; never bypass a ruleset, push
  protection or gitleaks.
- Two lines of defence: the `guard-git` hook on the agent side refuses, before execution, force pushes, pushes to a
  protected branch (also `HEAD` or a bare `git push` from it), their deletion and `--no-verify`, through grouped
  options, `git -C`/`-c` and the common shell wrappers; it lets `--dry-run` through. It also refuses a `git commit`
  on a detached HEAD (outside a rebase), and, from a reviewer subagent (its `agent_type` names a reviewer),
  `checkout`, `switch`, `reset` and `stash` in the author's checkout: a reviewer works in a throwaway worktree. It fails **open** (unreadable
  input, python3 missing) and can be bypassed (git alias, intermediate script or one passed on a shell's standard
  input, API): **the real protection remains the server-side ruleset** (PR required, no force-push, no deletion),
  always enabled.
- Work branches: `<type>/<short-name>` with the types `lot`, `fix`, `feat`, `chore`, `docs` (adjustable:
  `.harness/config.json` → `branch_types`), plus `hotfix/` in model A. One PR per lot, `Closes #n` for each issue.
- GitHub settings (rulesets, merge commits allowed, Dependabot alerts, auto-merge): versioned like code
  (`.github/rulesets/*.json` + `scripts/configure-repo.sh`, idempotent, run by the maintainer; a cloud session
  cannot change them). Tracked in a `type: chore` issue until it is done.

## Versions and tags
- **Semver `MAJOR.MINOR.PATCH`**, tag `vX.Y.Z`:
  - PATCH: fixes with no visible change to the expected behaviour;
  - MINOR: features, compatible visible changes;
  - MAJOR: breaking change (for an app: save format that cannot be migrated, prior `status: needs-decision`
    product decision; for the harness: a change to its stable list that requires an action in the projects).
  From 1.0.0 this holds for the harness: what it keeps stable is in [Stability from 1.0.0](#stability-from-100).
- The version (`MARKETING_VERSION` of the project's configurations, or `VERSION`) and the "What's New" entry are
  **not** modified by lot PRs. At integration:
  1. a PR "Version: <branch> moves to X.Y.Z" sets the version on the integration branch;
  2. the What's New entry (or `CHANGELOG.md`) is folded from the `### Ledger` sections of the merged PRs by the
     steward ([CONVENTIONS](CONVENTIONS.md) §Ledger), or, without a ledger, written from their descriptions;
  3. promotion (model A) or merge (model B);
  4. annotated tag `vX.Y.Z` on the production branch **after** the merge, by the operator (consequential action);
  5. release tracking issue (`type: chore`) closed, with the link to the tag and to the published build.
- **The harness itself: `VERSION` tells the gap.** `master` never carries a consumer-visible change under an already
  released number. `VERSION` (and `plugins/harness/.claude-plugin/plugin.json`) on `master` is the **next** version
  with the pre-release mark `-dev` (`0.4.0-dev`), from the first merged change after a release; a change a project
  need not act on still moves it (CHANGELOG: "Action: none"). Each change adds its entry as a fragment
  `changelog.d/<issue>-<slug>.md`, never by editing `CHANGELOG.md` ([CONVENTIONS](CONVENTIONS.md) §Changelog
  fragments). The release PR runs `python3 scripts/changelog-release.py X.Y.Z [--date YYYY-MM-DD]`: it moves the
  fragments (then any text left under `## Unreleased`) into `## X.Y.Z — date`, keeps `## Unreleased` empty, deletes
  the fragments and removes the mark from `VERSION` and `plugin.json`; the operator tags `vX.Y.Z`; the next change
  sets the next `-dev`. `ci.yml` and `scripts/local-check.sh` ("Valid JSON and consistent versions") fail on a
  non-empty `## Unreleased` or a pending fragment under a released number, or a `-dev` of a number that already has
  its CHANGELOG heading. A project sees its gap
  with `harness-sync.sh --check` and at session start ("vendored X (commit) · harness now Y, N commits ahead"),
  when a harness clone is at hand (`HARNESS_CLONE`, `../belayline`); never a network call.
- Build number: incremented at each TestFlight / App Store upload, independent of the version.

### Stability from 1.0.0
From 1.0.0, a change to the stable list below that makes an adopting project do more than move its pin and
run `scripts/harness-sync.sh` is a MAJOR (2.0.0). A MINOR adds without breaking; a PATCH fixes. A renamed input or key
keeps its old name as a deprecated alias until the next MAJOR (`require_token` for `require-token`). Each CHANGELOG
entry still has its **Action** line.

Stable (only a MAJOR breaks them):
- the `.harness/config.json` keys and defaults listed in
  [ADOPTION](ADOPTION.md#per-project-settings-language-and-exclusions) (a test keeps that list complete), except the
  opt-in ones below;
- the label names in `templates/.github/labels.json`, except `needs: host`;
- the PR and issue lines: `Closes #n` / `Refs #n` / `Direct-PR: <reason>`, `Claim: <id>`, `Docs:`, `Author model: … ·
  reviewer: …`, the `Open questions` section, and the `nits:` prefix of a commit that applies a verdict's nits;
- the verdict lines: `**Adversarial|AI review (…): <VERDICT>** — head <sha>` or `**Compliance review <framework> (…):
  <VERDICT>** — head <sha>`, or the heading `**… review (…)**` then a final line `<VERDICT> — head <sha>`, with
  APPROVED (or `APPROVED, with nits`), CHANGES REQUESTED, COMPLIANT, GAPS or OUT OF SCOPE, optionally followed by
  `· unverified: N`; a verdict the gate cannot read is UNREADABLE and blocks;
- the comment commands `/claim`, `/release`, `/unclaim` and `/merge-override`;
- the markers `<!-- harness:begin <id> -->` / `<!-- harness:end <id> -->`, `<!-- harness:report -->` and
  `<!-- harness:state -->`;
- the flags and exit codes of `harness-sync.sh` (0 ok, 1 drift, 2 usage or error, 3 conflicts, 4 first adoption
  stopped) and of the vendored scripts, except those of the features below;
- the manifest modes (`copy`, `tree`, `block`, `seed`, `jsonmerge`, `refbump`) and the vendored paths: `.harness/`,
  `.claude/skills/`, `.claude/agents/`, `.claude/settings.json` and the managed blocks of `AGENTS.md` and `CLAUDE.md`;
- the file names and inputs of the reusable workflows (except the inputs of the features below), the `REPO_ADMIN_TOKEN`
  secret, the job names of the `harness.yml`, `harness-pr.yml`, `harness-relay.yml` and `harness-sync.yml`
  templates — the seeded workflows — and the `merge-gate` status context. **Which seeded file a job sits in is part
  of this**: moving a job from one to another leaves an adopter's own seeded copy untouched and therefore unfixed,
  so it is a MAJOR — except where a release is recorded below as a deviation: 1.1.0 moved `pr`, `gate` and
  `steward` out of `harness.yml` into `harness-pr.yml` in a MINOR (#313, [§ Recorded deviations](#recorded-deviations));
- the **job names of the reusable workflows** (`scan`'s `name:` and the others): a required context is
  `caller / called`, so renaming one of them breaks every ruleset that requires it. Their `if:` conditions are not
  stable;
- the names of the skills and of the agents under `plugins/harness/`.

Not covered (a MINOR may change them; the CHANGELOG says so, with its Action):
- the opt-in features: lanes, batches, `pr_kpis`, `post_merge_verification`, the ledger, binary artefacts,
  `merge_gate.approval_survives_base_merges`, `coderabbit.agent_requests_review`;
- the content of the compliance agents: "(to verify)" identifiers and dated regulatory snapshots (#289);
- the host handoff: `needs: host`, [MAC-HANDOFF](MAC-HANDOFF.md), `toolchain_parity`, `xcodebuild_signing`; it will
  be generalised after 1.0 (#279), keeping its links working;
- the review service and keyless auth: all of `ai-review.yml`; in `doc-steward.yml` (its other inputs are stable), the
  `engine` and `anthropic_*` inputs; for both workflows, the `api` engine (`claude-api.py`: flags, exit codes, caps,
  behaviour) and the `ANTHROPIC_API_KEY` and `CLAUDE_CODE_OAUTH_TOKEN` secrets; the CodeRabbit setup (its opt-in
  workflow is still to do, #251);
- the wording of `docs/`, the lessons, `communication/` and the comments in the workflow templates
  (those of `harness-relay.yml` included, not its job names);
- the output text of the scripts: read their exit codes;
- coding agents other than Claude Code: the `AGENTS.md` block is not verified with them.

### Recorded deviations

A deviation is a release that breaks a rule above on purpose. It is listed here, with its reason, rather than
left to be discovered in the diff. The rule it breaks stays in force for every later release.

- **1.1.0 (#313)** — moved `pr`, `gate` and `steward` out of `harness.yml` into the new seeded `harness-pr.yml`
  without going to 2.0.0, against the rule that which seeded file a job sits in is stable. The maintainer took
  that call knowing the cost. The bug fixed is a required check that a title, body or label edit left
  "Expected — waiting for status to be reported", so a PR with everything green stayed `blocked`; the only other
  shape measured for the fix published that context as `skipped`, which GitHub counts as successful, and so would
  have turned a red or still-running security scan green on a label. The harness refuses that for its own gate
  (`flow-metrics.py`, `latest_runs`, #249/#280) and would not ship it here. 1.0.0 was one day old. What it costs
  an adopter is both steps of this release's **Action** in the CHANGELOG, and no *automatic* sync performs either
  of them: **copying `harness-pr.yml` into `.github/workflows/` by hand** (the weekly sync always runs with
  `--skip-seed`, so it never creates a seeded file, whatever `HARNESS_SYNC_WORKFLOWS` is set to; a local run of
  `harness-sync.sh` without that flag does create it, along with every other seeded file the project deleted,
  unless they are listed under `exclude` in `.harness/config.json`), then editing
  their own seeded `harness.yml` to cut its trigger down and move three jobs out. Done apart, each half
  misbehaves: the copy alone makes `pr` and `gate` run twice, the edit alone leaves the project with no PR
  hygiene and no merge gate at all. The adopter is warned by their own sync PR, whatever release their
  `harness-sync.yml` comes from: that workflow runs the new release's `harness-sync.sh` and pastes its log into
  the PR body, and the script names the missing `harness-pr.yml` there — which is why that note sits in the script
  and not only in the template workflow. At release, the `@vX.Y.Z` references of
  `templates/.github/workflows/harness-pr.yml` move with those of the other templates: a copy still calling
  `pr-hygiene.yml@v1.0.0` has neither the caller guard nor the inner one.
- **1.1.0 (#322)** — `readme-check.py` checks the README header by default. What a check verifies is not on the stable
  list, but the effect is the one a MINOR should not have: a README created from the 1.0.0 template passes at 1.0.0 and
  fails after a sync, and the `docs` job turns red until the header is edited or `"readme": {"header": false}` is set in
  `.harness/config.json`. Kept because the README template and README-STANDARD state these
  rules from the same release (#303), and nothing would check them otherwise.

## Binary artefacts
Heavy delivery outputs that are not code (store visuals, videos, signed builds, PDFs) never go in git, even on a
separate branch or with LFS: no useful diff, every version weighs on history and clones, LFS spends a quota with no
real increment. Pattern proven on a published app (2026-11). Six points:
1. **Readable reference**: `<artefact>-X.Y.Z.zip` and its `.sha256` attached to the release `vX.Y.Z`. Nothing in
   git history; the asset can be deleted at any time.
2. **Invariant**: the latest release carrying the artefact holds exactly what is in production. Any change, even
   partial: rebuild the archive, attach it to the new release, remove it from the previous one.
3. **Built from production, not from the disk**: the project's script asks the source of truth (a store API, a
   CMS…), finds each local file by checksum, fails if one is missing, and passes the list to the archive script,
   which adds a manifest, a `SHA256SUMS` and the explicit order.
4. **History and backup off GitHub**: `<storage root>/<repo>/<artefact>/<version>/`, backed up with deduplication
   (snapshots, NAS backup, S3 copy). The increment is managed there.
5. **Sensitive data** (a demo video that shows an identifier): only in the private storage, never in a release.
6. **In the repo, only pointers**: the doc gives the rule, the locations and the script; the generating tooling is
   versioned, its outputs are not.

> **Public repository: release assets are public.** "Anyone with read access to a repository can view and compare
> releases" ([GitHub docs](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases),
> read 2026-12-02), and everyone has read access to a public repository. Signed builds and anything with personal
> data go to the private storage only.

**Tooling.** Declare each artefact in `.harness/config.json` › `artifacts.items`
(`{"store-visuals": {"publishable": true}, "demo-video": {"sensitive": true}}`), then
`python3 .harness/scripts/archive-artifact.py <name> <version> <files…>` (the docstring is the reference):
- builds the archive reproducibly (same files, same checksum), attaches it and its `.sha256` to the **existing**
  release `v<version>` (creating the release and its tag stays the operator's), checks that the release lists both,
  and only then removes the artefact from every other release, newer ones included (archiving a hotfix `1.1.1`
  strips it from `v1.2.0`: what you archive is what is in production); a missing file, a checksum conflict or a
  failed upload removes nothing;
- refuses to attach an artefact declared `sensitive`, or one not declared `publishable` when the repository is
  public (or its visibility unknown): it goes to the private storage only;
- copies to the storage root, from `HARNESS_ARTIFACT_STORAGE` (prefer it: a personal path stays out of the
  repository) or `artifacts.storage_root`. Unset or unreachable (a cloud session cannot reach a home NAS): the release
  step still runs and the copy is reported **not done**, exit 3, with the `--no-release` command to run on a machine
  that reaches the storage ([MAC-HANDOFF](MAC-HANDOFF.md)); never skipped silently;
- reads and prints no credential (`gh` authenticates itself).

**End of lot.** `/lot-finish` runs `archive-artifact.py --check`: with artefacts declared, it runs the project's
`artifacts.production_check` once per artefact (`ARTIFACT_NAME` set; exit 0 matches production, 1 does not); no
command: "could not check", said in the PR. Switched off: declare no artefact (the check prints "skipped").
Store-specific production readers (App Store Connect, Play Console…) and backup tooling stay the project's.

## Deployment
TestFlight on the candidate branch, App Store on the production branch: Apple Developer account, then App Store
Connect API key (GitHub secrets) or Xcode Cloud. Until this is wired up, a `type: chore` issue tracks it.
