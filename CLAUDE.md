@AGENTS.md

> Author: github.com/francoisgn. Origin: the SwiftHFR project, built on the Belayline agentic harness vendored in `.harness/`.

# Guardrails for Claude sessions

AGENTS.md (imported above) holds every project rule, and wins over the framework block at the end of this file (AGENTS.md §12). These are the ones a Claude session must never break; when in doubt, stop and ask the operator.

- Work on **`dev-swift`** only: `git fetch origin dev-swift && git switch dev-swift` first, then branch from it. Never branch from, push to or target `master` (legacy app), and ignore the `CLAUDE.md` found on `master`.
- Never push to `dev-swift` directly, never force-push a shared branch, never bypass the ruleset, push protection or gitleaks.
- One task per session: one issue on ezzz/HFRnow, claimed first with `/claim <session-id>` (`docs/LOTS.md` is the plan, not the tracker), worked from its single description: the lot or feature spec, or the issue for a bug, chore or docs change. Every PR says `Closes #N` (or `Refs #N` for partial work) and `Claim: <session-id>`; a small fix without an issue says `Direct-PR: <reason>` instead.
- Never guess HFR behaviour: if a URL, field, cookie or selector is not in the legacy code or a fixture, stop and say what to capture.
- No secrets, cookies, real pseudos or tokens anywhere: code, fixtures, logs, commits, PR text.
- Consequential actions wait for the operator's confirmation (AGENTS.md §0): merges outside the AGENTS.md §8 merge policy, repository settings, anything on another repository, messages outside GitHub.
- A merged PR closes its `Closes #N` issue (a `Refs #N` one stays open): every PR names its issue (`Closes #N`, or `Refs #N` for partial work); a PR without one (and without a `Direct-PR:` reason, Dependabot excepted) is still merged, but flagged to the orchestrator as a tracking blind spot; since merges into `dev-swift` do not close issues, whoever merges closes it right after with `Done in #PR (merged as <sha>)` and checks it is closed, and the author keeps that closure as a to-do until verified (AGENTS.md §8).
- A PR is ready only when it meets the [merge criteria](CONTRIBUTING.md#2-merge-criteria); resolve every CodeRabbit conversation after fixing or answering it.
- Merge only through the gate (AGENTS.md §8, #1813), from a Mac or a cloud session: `python3 .harness/scripts/merge-gate.py <pr> --repo ezzz/HFRnow`, then `gh pr merge <pr> --squash --match-head-commit <sha>` with the sha it prints, only on `may merge`; without GraphQL (cloud), `gh api -X PUT repos/ezzz/HFRnow/pulls/<pr>/merge -f merge_method=squash -f sha=<sha>`. Never merge a PR whose last verdict is CHANGES REQUESTED without another round or the operator's decision written on the PR; an APPROVED holds through merges of `dev-swift` into the branch (conflicts resolved, never left blocked), not through any other commit.

<!-- harness:begin harness -->
## Shared harness: Belayline 0.9.0

This block is managed by `scripts/harness-sync.sh`, which lives in the [Belayline](https://github.com/francoisgn/belayline-agentic-harness) harness repository, not in this repository: do not edit it here (propose changes in the harness). To update: skill `/harness-update`, or, from the root of this repository, clone the harness at the wanted tag next to it (`git clone --depth 1 --branch vX.Y.Z https://github.com/francoisgn/belayline-agentic-harness.git ../belayline`) then run `../belayline/scripts/harness-sync.sh --target .` (`.harness/docs/ADOPTION.md` §Updates).

**Precedence**: the project rules win over the harness. The project records each deviation from the harness, with its reason, in the "Harness overrides" section of its `AGENTS.md`; its settings go in `.harness/config.json`; everything outside this block belongs to the project. Order on a conflict: "Harness overrides" section, then the rest of the project rules (`AGENTS.md`, `CLAUDE.md`), then `.harness/config.json`, then `.harness/docs/`. Report an unresolved conflict in an issue of the project.

@.harness/docs/ESSENTIALS.md

Read as the task requires (not loaded by default): method `.harness/docs/METHODOLOGY.md`, conventions `.harness/docs/CONVENTIONS.md`, lessons `.harness/docs/LESSONS.md` (self-review before every PR), reviews `.harness/docs/REVIEW-ROUNDS.md`, orchestration and model choice `.harness/docs/ORCHESTRATION.md`, branches and releases `.harness/docs/BRANCHING-RELEASE.md`, CI budget and security `.harness/docs/CI-BUDGET.md`, project README `.harness/docs/README-STANDARD.md`, Mac handoff `.harness/docs/MAC-HANDOFF.md`.
Skills: `/intent`, `/lot-start`, `/lot-finish`, `/local-check`, `/review-round`, `/feedback-triage`, `/lessons-check`, `/readme-update`, `/status-report`, `/compliance-review`, `/lesson-propose`, `/harness-update`.
<!-- harness:end harness -->
