# Contributing

Thanks for helping! Humans and AI agents follow the same process. The rules are in **[AGENTS.md](AGENTS.md)**; this page is the path from a task to a merged PR.

![From the issue to the merge: claim an issue or a lot, branch from dev-swift, write the spec, code and tests, second-model review, open the PR, iterate with CI and CodeRabbit, squash merge; a red check or an unresolved comment sends the work back to the code](docs/assets/work-process.png)

## 1. From a task to a PR

1. Read **[AGENTS.md](AGENTS.md)** — guardrails, conventions, migration loop, labels, definition of done.
2. **Claim** before writing anything ([ORCHESTRATION](docs/agents/ORCHESTRATION.md#claims)): pick a [`status: ready` issue](https://github.com/ezzz/HFRnow/issues?q=is%3Aissue+is%3Aopen+label%3A%22status%3A+ready%22) nobody claimed and comment `/claim <your-id>` (`human/<your-login>` or `<host>/<session>`); the first claim wins. Comment `/release` if you stop. [docs/LOTS.md](docs/LOTS.md) is the plan of the lots, each linked to its issue.
   The old issues of `francoisgn/ios-app_SwiftHFR` linked from the lot issues are frozen history: read them, never claim or comment there.
3. Branch from **`dev-swift`** (`lot/…`, `fix/…`, `feat/…`, `chore/…`, `docs/…`); contributors without write access work from a fork. Never branch from or target `master`: it is the legacy app.
4. Work from **one description**: the spec file `docs/lots/LOT-XXX-*.md` for a lot, `docs/features/FEAT-XXX.md` for an app feature; the issue for a bug, a chore or a docs change. Never guess how HFR behaves ([AGENTS.md §3](AGENTS.md#3-ground-rules)).
5. Code with its tests; run `swift test --package-path Packages/HFRKit` and SwiftLint locally when you can; self-review against [LESSONS](docs/agents/LESSONS.md). Agent-written code is reviewed by a different model before the PR ([AGENTS.md §6](AGENTS.md#6-model-routing-which-agent-does-what)).
6. Open the PR against `dev-swift` with the template: `Closes #N` (or `Refs #N` for partial work) and `Claim: <your-id>`, the lot (`LOT-XXX`) if it is one, what changed and why, the tests. Break-glass for a small fix without an issue: `Direct-PR: <reason>`.
7. **Proposing an app icon?** Open an issue first, then follow [docs/ICONS.md](docs/ICONS.md) §5: the checklist lists what the PR must show. Themes are not open to proposals ([docs/THEMES.md](docs/THEMES.md) §8).

Issues: enabled on ezzz/HFRnow since 2026-10-27, shared with the legacy app (its items are out of SwiftHFR's scope). Every issue starts with a `### Summary` heading (a user story "As a …, I want …, so that …" or a two-line executive summary). Issue forms and the claim workflows only run from the default branch, which is still the legacy app: until they land there, open a blank issue titled `[SwiftHFR] …` with one label per axis ([AGENTS.md §7](AGENTS.md#7-labels-and-prioritization)); the orchestrator (or the maintainer) sets `status: claimed` by hand, and whoever merges closes the `Closes #N` issue right after the merge and checks it is closed ([ORCHESTRATION](docs/agents/ORCHESTRATION.md#still-manual-until-the-workflows-are-on-master)).
Security problems go through [SECURITY.md](SECURITY.md), never a public issue.

## 2. Merge criteria

![What happens when a PR is opened: the 9 required checks and CodeRabbit run, then the PR is merged when everything is green, conflict-free and resolved; otherwise fix, push and everything runs again](docs/assets/ci-pipeline.png)

A PR into `dev-swift` is merged only when **all** of these hold (enforced by the [`dev-swift` ruleset](.github/rulesets/dev-swift.json)):

- [ ] **The 9 required checks are green**:

  | Check | What it verifies |
  |---|---|
  | `SwiftLint` | Style and conventions of the Swift code |
  | `HFRKit tests (Linux)` | The engine builds and its tests pass on Linux (Swift 6.2) |
  | `HFRKit tests (macOS) + iOS 27 build` | Same on macOS, plus a build for iOS 27; skipped, and counted as passed, when the PR touches neither `Packages/` nor `ci.yml` (if change detection fails, the gated checks run anyway) |
  | `App build + tests (iOS 27 simulator)` | The app builds and its tests pass on the iOS 27 simulator, plus an unsigned Release build; skipped, and counted as passed, when the PR touches neither `App/`, `Packages/` nor `ci.yml` |
  | `App build + smoke tests (iOS 26 simulator)` (workflow `iOS 26 smoke`) | Not required: the app builds for the minimum system, iOS 26, and the suites whose values depend on the system pass there. Builds with the iOS 26 SDK (Xcode 26) on the standard `macos-26` runner. Runs only on a PR labelled `ios26` (#1688, #1740); the required checks stay on `xcode-27` |
  | `Analyze (actions)` | CodeQL analysis of the workflows |
  | `gitleaks` | No secret (password, cookie, key) in the PR's commits |
  | `review` | Dependency review (SCA): no dependency with a known vulnerability of moderate severity or more |
  | `Docs consistency` | Lot dependencies respect the module rules; markdown tables and links are valid; GAP and changelog fragments (format, unique IDs, no clash with a row; stale tallies only warn, [#612](https://github.com/ezzz/HFRnow/issues/612)); a PR does not touch `docs/CHANGELOG-LEGACY.md`, the GAP report or their fragment folders (its entries go in a `### Ledger` section of the body folded by the steward after the merge, [#620](https://github.com/ezzz/HFRnow/issues/620)); the `### Ledger` section, when there is one, parses (no entry: no section; the label is never read, [#826](https://github.com/ezzz/HFRnow/issues/826)) |
  | `Fixture tooling tests` | The anonymizer works and the committed capture corpus holds no personal data |

  While the PR is a **draft**, the macOS checks its change needs (HFRKit on macOS when `Packages/` changes, the app when `App/` or `Packages/` changes) do not use a macOS runner: a Linux gate fails them at once, and they run for real when the PR is marked ready for review. Iterate as a draft, mark it ready for the final run. CodeQL's Swift analysis (`Analyze (swift)`, macOS) is not required on PRs: it runs on every push to `dev-swift`, and on a PR when the PR carries the `codeql` label, which is wanted for session, cookie, token and posting changes ([#477](https://github.com/ezzz/HFRnow/issues/477), [ADR 0005](docs/adr/0005-ci-and-supply-chain-security.md)).
- [ ] **No conflict** with `dev-swift`: rebase or merge `dev-swift` into the branch; everything runs again. The branch does not have to be up to date with `dev-swift` otherwise (requirement removed by the owner on 2026-10-28).
- [ ] **Every conversation is resolved**, CodeRabbit's included: for each comment, either fix and push, or reply why not — **then resolve the conversation**. A reply alone does not unblock the merge, except where GraphQL is refused (a cloud session cannot resolve, and `merge-gate.py` reads a reply by the PR author as answered there, AGENTS.md §8).
- [ ] The latest adversarial verdict is **APPROVED on the head** (a CHANGES REQUESTED is never merged without another round or the operator's decision on the PR; merges of `dev-swift` after the APPROVED keep it, any other commit needs a new verdict), and `python3 .harness/scripts/merge-gate.py <pr> --repo ezzz/HFRnow` says `may merge`: merge with the sha it prints (`--match-head-commit`, [AGENTS.md §8](AGENTS.md#8-git-and-pr-workflow), #1813).
- [ ] The [definition of done](AGENTS.md#9-definition-of-done) is met.

No human approval is required ([ADR 0011](docs/adr/0011-contribution-model-and-feature-intake.md)): the author merges once everything above holds. Every new commit re-runs the checks and CodeRabbit. The merge is a **squash** (one commit per PR). Auto-merge is enabled (2026-10-28): a PR set to auto-merge is squashed as soon as everything above holds; for an agent, turning it on is a merge decision (AGENTS.md §0). Only the repository owner can bypass these rules, for emergencies.
Dependabot PRs follow the same criteria. After the merge, CI and CodeQL run again on `dev-swift`, and the mirror `francoisgn/ios-app_SwiftHFR` follows within the hour.

Tool documentation: [CodeRabbit](https://docs.coderabbit.ai/) · [CodeQL](https://docs.github.com/en/code-security/code-scanning/introduction-to-code-scanning/about-code-scanning-with-codeql) · [Dependabot](https://docs.github.com/en/code-security/dependabot) · [dependency review](https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/about-dependency-review) · [secret scanning](https://docs.github.com/en/code-security/secret-scanning/introduction/about-secret-scanning) and [push protection](https://docs.github.com/en/code-security/secret-scanning/introduction/about-push-protection) · [gitleaks](https://github.com/gitleaks/gitleaks) · [SwiftLint](https://github.com/realm/SwiftLint) · [rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets).

## 3. License

By contributing you agree that your contribution is licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE), except contributions to `docs/HFR-PROTOCOL.md` and to fixtures under `Packages/HFRKit/Tests/**/Fixtures/`, which are licensed under [CC BY 4.0](LICENSE-docs.md).

## 4. Pre-commit and ShellCheck

[`.pre-commit-config.yaml`](.pre-commit-config.yaml) holds the syntax, secret and shell hooks; the **Pre-commit** CI job replays `pre-commit run --all-files` on every PR. Run it locally with `pip install pre-commit==4.7.0 && pre-commit run --all-files` (optionally `pre-commit install`).

Pinned versions (update by hand, Dependabot does not read this file; hook repos are frozen to commit SHAs with the tag in a comment, as the workflow actions are): `pre-commit` 4.7.0 (CI), [`pre-commit-hooks`](https://github.com/pre-commit/pre-commit-hooks) v6.0.0, [`shellcheck-py`](https://github.com/shellcheck-py/shellcheck-py) v0.11.0.1 (ShellCheck 0.11.0). ShellCheck covers every `*.sh` and every executable file with a sh/bash shebang; a finding is fixed, or silenced with an inline `# shellcheck disable=SCxxxx # reason`. The hooks never reformat files, so captured fixtures stay byte-exact.
