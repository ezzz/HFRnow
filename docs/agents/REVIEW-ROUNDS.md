# Handling a review round (CodeRabbit, CodeQL, humans)

Each round costs a CI run, a re-review and tokens. Do it once, completely.

1. **Read everything first**: inline comments, "Outside diff range", nitpicks, the "Prompt for AI agents" block, every open thread on the PR.
2. **A finding is a claim to verify, not an order.** Trace a real path (input/caller → failure).
   Real and the fix is proportionate → fix. Far-fetched or the fix costs more than it buys → reply in its thread with the traced path and why not, and tell the maintainer.
   **Security findings stay open until the maintainer decides.**
3. **Fix the class, not the instance**: list neighbouring cases (other entry points, other parsers/endpoints with the same pattern, reverse order, other limits) and fix them all, one test per case.
4. **Every test is shown to fail without the fix** (revert the core change, watch it fail) and drives the real entry point, not only a helper. A filtered test run must report tests actually executed.
5. **Adversarial check before pushing**: a separate agent gets the finding, the diff and [LESSONS.md](LESSONS.md) — not your conclusion — and is told to find what the fix misses or breaks. Fold its findings in.
6. **One commit + one push per round**, every finding handled. Never push finding by finding.
7. **Then one reply per thread** (fixing commit, or why not), in the same work unit as the push. A push alone is not an answer. Outside-diff findings: one PR comment addressed to the bot.
8. **Optional findings** (nit, suggestion): never start a push for them. One-line reply; fold them into the next push that touches those files.
9. **After the round**: compare findings with [LESSONS.md](LESSONS.md). Already listed = the self-review missed it, tighten that step. New kind = new row.

CodeRabbit can skip a review ("Review skipped") or pause on a branch: after pushing, check that it reviewed the new head, and if not, ask for `@coderabbitai review`. From cloud sessions `@mentions` are altered, so the operator posts it. Check again afterwards: the round is complete only when CodeRabbit has reviewed the pushed head.

**Linux-only children** (no Xcode, #956): push as usual, then add the `compile-check` label to your draft only once the work is finished, just before asking for review, and wait for a green **Compile check** run (macOS `build-for-testing`, drafts only, no tests, not a required check) before asking for adversarial review; every push while it is labelled costs a macOS run, so remove the label once the check is green.

**Verdict format** (#1813, operator 2026-12-09): every adversarial verdict is posted word for word on the PR, negative ones included: its heading `**Adversarial review (<model>, <reviewer id>, round <n>)**` on a line of its own, the numbered findings, then a final line exactly `APPROVED — head <full sha>` or `CHANGES REQUESTED — head <full sha>`. `merge-gate.py` reads that form, and the one-line `**Adversarial review (…): APPROVED | CHANGES REQUESTED** — head <sha>` of the first #1813 verdicts: `Adversarial review` (not "delta review"), the words `APPROVED` or `CHANGES REQUESTED` (not `APPROVE` / `REQUEST CHANGES`), and the head sha after them; a quoted (`>`) or fenced line never counts, a heading with no exact final line (a hyphen or en dash for `—`, bold, a bullet, a trailing dot) is an unreadable verdict that blocks the merge until a correct one is posted, and the latest verdict on the PR wins. An older verdict (`APPROVE`, sha in the parentheses) counts as none: restate it in this form (AGENTS.md §12).

**What an adversarial APPROVED covers** (operator, 2026-12-09, #1813; replaces the `--remerge-diff` condition of #612):
- The head it names, and the heads reached from it by merges of `dev-swift` only, conflict resolutions included (operator, 2026-12-09: a PR is never left blocked; whoever resolves a conflict answers for it). `merge-gate.py` then says `approval of <sha> holds: only dev-swift merges since`.
- Any other commit after it (a nit fixed after "APPROVED, with nits" included, a rebase, a merge of another branch) needs a verdict on the new head (a delta review by the reviewer, posted in the form above) before the merge; `merge-gate.py` reports the old one as a "stale approval".
- A last verdict of CHANGES REQUESTED is never merged: one more round, or the operator's decision written on the PR.
- A **ledger PR** (branch `docs/ledger-<date>`, touching only `docs/CHANGELOG-LEGACY.md`, `docs/migration/GAP-LEGACY-VS-SWIFT.md` and the two fragment folders: the `### Ledger` entries of merged PRs with a `### Ledger` section, written by `ledger.py`) needs no adversarial review. It is valid only if the script reproduces it: its description gives the command, and on the PR's base `python3 tooling/docs/ledger.py fold --apply --prs <listed PRs> && git diff --exit-code <head>` shows no difference. Merge on green CI. The `ledger-note` entries it lists are applied by hand in a separate PR on a branch `docs/ledger-notes-<date>`: that one is **not** reproducible by the script, so it gets an adversarial review like any other docs change.

**The `### Ledger` section is reviewed like the code** (#620): the reviewer checks each block against the diff (the legacy file:line or capture exists, the GAP row says what the PR does, the French summary is true), and that the PR touches none of the ledger paths.

**Quarantine of flaky app tests** (#1571, operator 2026-11-30: a PR is blocked only by tests that concern it). The list is `.github/flaky-tests.txt`: one `<Target>/<Suite>/<function>(labels:)  #<issue>` per line, validated by `scripts/flaky_tests.py check` (unit test `scripts/tests/test_flaky_tests.py`).
- The required App job skips the listed tests (`-skip-testing`); the next step of the same job, **Quarantined tests**, runs only them from the same build products (`test-without-building`, 15 min limit, `continue-on-error`): a failure is a warning annotation plus a job summary, never a red check. No second build, no change to the ruleset. Local `scripts/mac-ci.sh` skips them too.
- **Enter** when a test fails on a PR that does not touch it, with an open issue naming the cause (an entry without an issue is refused). The same PR adds the line. A test the PR touches is never quarantined. A real stuck state is quarantined too (it stays on its issue), but never explained away as "flaky".
- **Leave** only after its fix and 10 green runs in a row under load, in the PR that removes the line. No longer timeout, no retry as a substitute: a hosted wait gets a `.timeLimit` and a named failure (#851).

CI noise vs real failure: a check failing in seconds with no log (missing token, unavailable service) is not "CI red" — say so and point to the real checks (build, tests, lint, CodeQL). "Flaky" is not a cause: one re-run at most, then investigate.
