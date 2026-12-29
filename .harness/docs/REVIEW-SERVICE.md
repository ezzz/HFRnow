# Review service: the in-house equivalent of CodeRabbit

Definition of the harness's automatic PR review service: the **code** review ("is the code correct and clean?",
input = the diff). It **complements** the session's adversarial review, the **intent** review
([ORCHESTRATION](ORCHESTRATION.md) §3, [REVIEW-ROUNDS](REVIEW-ROUNDS.md) §The two reviews), and does not replace it. Implementation: reusable workflow
`.github/workflows/ai-review.yml` (action `anthropics/claude-code-action`, pinned by SHA; or, with `engine: api`, one
direct Messages API call, [§4](#credit-that-does-not-cover-claude-code-engine-api)).

## 1. Service contract

| Item | Definition |
|---|---|
| Trigger | **Ready** PR (`ready_for_review`, then `synchronize`); never a draft; project-local label `review: skip` → skipped |
| Inputs | Diff `base...head`, `CLAUDE.md`, `ESSENTIALS.md`, `LESSONS.md`, project instructions (`.harness/review-instructions.md`); the issue intent is the adversarial review's input, not this one's |
| Output | **One** review comment per head: verdict `APPROVED` / `CHANGES REQUESTED`, numbered findings (High / Medium / Low / Nit, `file:line`, failure scenario, fix), "Verified" list |
| Rights | Read the code; a PR **comment** only (`gh pr comment`), never a GitHub review: it cannot approve, even under prompt injection. No commit, no push, no merge |
| Model | Tier ≥ the issue's, **other** than the author if possible; default: solid; frontier for risky flows |
| Secrets | `ANTHROPIC_API_KEY` or `CLAUDE_CODE_OAUTH_TOKEN` (repository or organisation secret), or none with keyless workload identity federation ([§4](#keyless-auth-wif)); no credential → skipped with a notice. `engine: api`: the key or federation only |
| Forks | Job skipped by its head repository, whatever the credential (a fork has no secret either); this is why the check is **never required** in the ruleset |
| Cost | 1 Linux job + the tokens of one review; cancelled by a new push (`concurrency`); bounded turns |

## 2. What sets it apart from a generic bot
- It judges against **our** rules: lessons (`L..`), conventions, definition of done, cited sources, CI budget.
- It does not comment on style that a linter catches, and groups the cases of one class (fewer rounds).
- An exploitable flaw is never detailed publicly.
- Its findings follow [REVIEW-ROUNDS](REVIEW-ROUNDS.md) like CodeRabbit's: a claim to verify, one commit
  per round, one reply per thread.

## 3. Optimising rounds (agentic volume)
A repository where agents push most of the commits multiplies reviews. Levers, from most to least effective:
1. **Prevent**: `/lessons-check` and the adversarial review **before** "Ready"; the service must find only what
   escaped both. A finding already in LESSONS = the self-review needs tightening.
2. **One review per ready head**, not per push: frequent pushes to the draft while working (no review), one push per
   round once it is ready. CodeRabbit's defaults review every push: the harness seeds settings that do not
   ([§5](#5-coderabbit-in-a-harness-project)).
3. **Incremental review**: on the next round, instruct it to review only `last-reviewed-sha...head` (the service reads
   its previous review).
4. **Bound**: a round with no finding on the current head ends the loop; beyond 3 rounds, minor findings are deferred and a real defect needs
   the operator's go ([REVIEW-ROUNDS](REVIEW-ROUNDS.md) §Convergence, [FINOPS](FINOPS.md) §3). Settled findings are listed in the PR and not reopened without new evidence.
5. **Grade**: project-local label `review: skip` for trivial PRs (patch Dependabot, typo), frontier model only
   on the labels `type: security`, `difficulty: medium` or `difficulty: hard`.

## 4. Setting it up in a project
1. Secret `ANTHROPIC_API_KEY` (or Claude Code OAuth token), or keyless auth (below); Claude GitHub app installed by
   the owner (L57).
2. In `.github/workflows/harness.yml`, enable the `review` job (commented template).
3. Optional: `.harness/review-instructions.md` (rules per directory, like CodeRabbit's `path_instructions`).
4. If CodeRabbit stays installed: keep both for a while, compare the relevant findings over 10 PRs, then
   keep only one (do not pay twice).

### Keyless auth (WIF)

Optional, for `ai-review.yml` and `doc-steward.yml`: the job exchanges its GitHub OIDC token for a short-lived
Anthropic token (workload identity federation), so no API key is stored in GitHub. The inputs and the precedence are
those of `anthropics/claude-code-action`
([setup.md](https://github.com/anthropics/claude-code-action/blob/main/docs/setup.md#workload-identity-federation),
[WIF docs](https://platform.claude.com/docs/en/manage-claude/workload-identity-federation)).

1. **Claude Console** › Settings › Workload identity (organisation admin): an issuer
   `https://token.actions.githubusercontent.com`, a service account, and a federation rule targeting it. Keep the rule
   as narrow as the two workflows need
   ([GitHub Actions guide](https://platform.claude.com/docs/en/manage-claude/wif-providers/github-actions#restrict-which-workflows-can-authenticate)):
   - **Claims**: `repository` **and** `repository_id` of the one repository that calls the workflows (the id survives
     a rename or a re-created repository). Owner-wide (`repository_owner` + `repository_owner_id`) is the looser
     trade-off: every repository of the owner can then mint a token, and without a `ref` constraint so can a
     `pull_request` run from a fork when that run is given an OIDC token (Anthropic's guide warns about exactly this).
   - **Condition** (CEL): `claims.event_name in ["pull_request", "workflow_dispatch"]`, the only events on which an
     agent job runs (review: `pull_request`; steward: `pull_request` closed, `workflow_dispatch`; the weekly audit has
     no agent). Never `push`, never `pull_request_target` (it runs with the base repository's rights on a fork's PR).
     Add `&& claims.job_workflow_ref.startsWith("francoisgn/belayline-agentic-harness/.github/workflows/")` so that
     only the harness workflows can authenticate, not any other workflow of the repository (`job_workflow_ref` is the
     reusable workflow that runs the job, [GitHub OIDC reference](https://docs.github.com/en/actions/reference/security/oidc#custom-claims-provided-by-github);
     use your fork's path if you call a fork).
   - **Workspace**: enable the rule for **one dedicated workspace** with a spend limit, so a leaked or misused token is
     bounded. A rule enabled for several workspaces needs the `anthropic_workspace_id` input as well, otherwise every
     exchange fails with an opaque 401; Console › authentication history shows the reason (`workspace_id_required`)
     ([WIF reference](https://platform.claude.com/docs/en/manage-claude/wif-reference#token-exchange-request)).
2. **Repository variables** (not secrets, these are identifiers): `ANTHROPIC_FEDERATION_RULE_ID` (`fdrl_…`),
   `ANTHROPIC_ORGANIZATION_ID` (organisation UUID), and `ANTHROPIC_WORKSPACE_ID` (`wrkspc_…`) only for a
   multi-workspace rule.
3. **Caller job**: harness **0.11.0** or later (the release whose CHANGELOG lists #259; on an older pin an unknown
   `with:` input invalidates the whole caller workflow, every job of `harness.yml`), `id-token: write` in its
   `permissions` (a reusable workflow gets no more than its caller grants), and the inputs:

   ```yaml
   permissions:
     contents: read
     pull-requests: write
     issues: read
     id-token: write
   uses: francoisgn/belayline-agentic-harness/.github/workflows/ai-review.yml@v1.1.0   # or later
   with:
     anthropic_federation_rule_id: ${{ vars.ANTHROPIC_FEDERATION_RULE_ID }}
     anthropic_organization_id: ${{ vars.ANTHROPIC_ORGANIZATION_ID }}
     # anthropic_workspace_id: ${{ vars.ANTHROPIC_WORKSPACE_ID }}   # multi-workspace rule only
   ```

Rule and organization inputs set: the workflow does **not** pass `ANTHROPIC_API_KEY` / `CLAUDE_CODE_OAUTH_TOKEN` to
the action (a static credential would win over federation), so a secret left in place is ignored. Only one of the two
set: the job fails. Neither: the secrets, as before. The action's `classify_inline_comments` needs an API key and is
skipped under federation; the review service posts one PR comment and no inline comment, so nothing changes here.
**Forks**: a PR from a fork never reaches the agent, whatever the credential: `ai-review.yml` skips it by its head
repository, and `doc-steward.yml` skips a merged fork PR the same way (the next pass folds it). This guard is explicit
because the OIDC token alone does not stop a fork: a fork's `pull_request` run gets a read-only `GITHUB_TOKEN`, but a
private repository can send write tokens to fork PRs
([GitHub: workflows for forks of private repositories](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository#enabling-workflows-for-forks-of-private-repositories)).
Switch-off: empty the variables (or drop the inputs).

### Credit that does not cover Claude Code: `engine: api`

Both workflows run Claude **Code** by default (`anthropics/claude-code-action`). Some Anthropic credit pays for the
Claude API but not for Claude Code, e.g. a promotional "API credit" valid for the Agent SDK, the API, Batch, the
Playground and managed agents: with it, the action fails with `400 billing_error` ("Credit balance is too low") while a
plain Messages call with the same key or federated token succeeds (observed on 2026-12-17 on an organisation holding such credit; the credit's own terms list the products it
covers). For that case both workflows take the input `engine: api` (default
`claude-code`, unchanged), which replaces Claude Code (harness 1.1.0 or later) by direct calls to `POST /v1/messages`
(`.harness/scripts/claude-api.py`, standard library, `anthropic-version: 2026-10-21`,
[API versions](https://platform.claude.com/docs/en/api/versioning)):

| | `claude-code` (default) | `api` |
|---|---|---|
| Credentials | `ANTHROPIC_API_KEY`, `CLAUDE_CODE_OAUTH_TOKEN` or federation | `ANTHROPIC_API_KEY` (`x-api-key`) or federation (the script exchanges a GitHub OIDC token itself and renews before expiry or once on a 401, always from a new OIDC token, so a pass may outlast one token, [token exchange](https://platform.claude.com/docs/en/manage-claude/wif-reference#token-exchange-request); both tokens masked, never on a command line). `CLAUDE_CODE_OAUTH_TOKEN` alone → skipped with a notice |
| Review | an agent that reads the repository, incremental after its first review | one call over the diff (`base...head`, truncated past 150 kB and then said so), the rules (`CLAUDE.md`, `AGENTS.md`, `ESSENTIALS.md`, `LESSONS.md`, project instructions) and the script **read from the base branch**, never from the PR head; one comment per head (hidden marker `belayline-ai-review head=<sha>`, a re-run posts nothing), same format; the workflow writes the verdict line itself (model the API reports, reviewed head) and refuses a reply holding a second one or a harness marker (by design also a reply line that quotes the verdict format, or starts with a verdict word and holds "head": no comment, a warning). The PR's `.gitattributes` cannot hide a change (overridden in the runner's clone); the comment lists what the model was not shown (each binary file, the diff past the cap) and the workflow adds it to the verdict line's `unverified: N`, on top of the model's own count |
| Doc steward | an agent edits the named files | one call per file a `Docs:` line names (at most 10 per pass, 48 kB each): the file, then per PR its title, body and diff excerpt (truncated). The reply is `NO_CHANGE`, `UNPLACED: <reason>` or the whole file between two marker lines carrying a per-run nonce; it is written to that path only (relative, `.md`, existing regular file, no symlink, never `.github/`, `.harness/`, `.git/`) and never run. A truncated reply, any other text, or a file shrunk by more than half is not applied. The summary gives the lines added and removed per file; an update that removes many (over 20 % of the file and at least 5, or 20 more than it adds) is applied and listed to be checked. CRLF files stay CRLF, a file that mixes line endings is left alone |
| Failure | review: a warning and a job summary line, not a red run ([below](#when-the-review-cannot-run)); doc steward: the step fails | a warning, never a red run: no review comment; the steward lists every file not updated as unplaced in its docs PR or, when the pass changed nothing and opens none, in the job summary. A refusal (billing, credential, permission, model, a redirect, never followed) or an outage after one retry stops the pass |
| Cost | turns of the agent | tokens of the calls, with two thresholds for the steward, 400k tokens and 18 minutes per pass, checked before each call: the call under way may go past them (the job itself stops at 30 minutes); each call's `usage` in the job summary |

PR text and diffs are untrusted data in both engines; in `api` the model only returns text, which the workflow parses
and never executes. Switch-off: drop `engine: api`.

### When the review cannot run

With either engine, `ai-review.yml` does not end red when the review could not run (call refused: billing,
authentication, rate limit, overload; outage): a red check would point at the PR. The verdict is the review comment,
never the colour of the check: a green `AI review` with no comment on the head means **not reviewed**.

**The merge gate no longer stops on such a run.** Its CI line (`merge-gate.py`) judges every check run on the head,
this one included: a failed `claude-code` run, a turn limit that the PR's size caused included, used to be red there
and is now green. The gate has no line for the code review, so none of its lines reports that it is missing. Its
approval line is unchanged: the adversarial review verdict on the head is asked for as before, with the same
exceptions ([CONVENTIONS](CONVENTIONS.md) §Pull requests). Before merging, look for the `**AI review (…)**` comment
naming the head **and** check that the run has no such warning: with the warning, a comment does not prove a complete
review. Re-run the job, or have the head reviewed another way.

One case has no warning: a run still going at the job's `timeout-minutes` (20), such as a call that hangs, is
cancelled. The check is then not green.

- `claude-code` (default): a `::warning::` and a job summary line saying that no complete review is confirmed for the head (a comment posted
  before the failure may be incomplete), with the error fields
  of the action's execution file (error kind of the last answer, HTTP status, message: 300 characters, credentials redacted; never the
  prompt). A billing refusal points to `engine: api`. The same applies to what the action refuses before it calls
  Claude (a permission of the caller, a bot actor, its installation): no error text then, and the cause is in the
  error annotation of the `Review` step, which the run keeps. A turn limit (`max-turns`) is reported the same way.
- `api`: a `::warning::` naming the likely causes; the script's message is in the log.
- Both: an invalid `engine` input or half a federation pair still fails the `Credentials` step.

`doc-steward.yml` with `claude-code` still ends red when the call is refused.

## 5. CodeRabbit in a harness project
CodeRabbit's defaults break "one review per ready head": `reviews.auto_review.auto_incremental_review` defaults to
`true` ("Re-run the review on each push") and `auto_pause_after_reviewed_commits` to `5`. Below 10 stars it does not
review on its own at all ("does not receive automatic reviews because it has fewer than 10 stars", ezzz/HFRnow#906);
a `@coderabbitai review` comment starts one.

**Seeded settings.** The sync creates `.coderabbit.yaml` from `templates/.coderabbit.yaml` when it is missing and
never rewrites it (`seed` in `harness.manifest`). Keys, as the
[configuration reference](https://docs.coderabbit.ai/reference/configuration) states them (read 2026-11-15):

| Key | CodeRabbit default | Seeded | Meaning (quoted) |
|---|---|---|---|
| `language` | `en-US` | `en-US` | "Set the language for reviews by using the corresponding ISO language code." Set the project's |
| `reviews.path_filters` | `[]` | `!.harness/**`, `!.claude/skills/**`, `!.claude/agents/**` | "Specify file patterns to include or exclude in a review using glob patterns (e.g., `!dist/**`, `src/**`)." Excludes the vendored harness |
| `reviews.auto_review.enabled` | `true` | `true` | "Review PRs automatically." |
| `reviews.auto_review.drafts` | `false` | `false` | "Include draft PRs." |
| `reviews.auto_review.auto_incremental_review` | `true` | `false` | "Re-run the review on each push." |
| `reviews.auto_review.auto_pause_after_reviewed_commits` | `5` | `2` | "Pause automatic reviews after this many reviewed commits since the last pause. Set to 0 to disable." A backstop if incremental review is turned back on |

`@coderabbitai review` "Reviews the commits pushed since CodeRabbit's last review of the pull request" and "Works
whether or not automatic reviews are enabled for the repository"
([review commands](https://docs.coderabbit.ai/reference/review-commands), read 2026-11-15).

**Who asks for the review of a later head.** `.harness/config.json` › `coderabbit.agent_requests_review`, default
`false`; an operator turns it on for the repositories where agents may post the request themselves (operator
decision, 2026-11-15). On, `/review-round` posts `@coderabbitai review` followed by `Head: <sha>` itself, and only
when all hold: the PR is ready (never a draft); CodeRabbit has no review of that head; no comment already asks for
that head. At most one request per head SHA: if the bot stays silent after it, the round falls back as
[REVIEW-ROUNDS](REVIEW-ROUNDS.md) §The two reviews says, and never posts again for that head (no loop). Post it
with `gh api`, then read the stored body back (`gh api repos/<o>/<r>/issues/comments/<id> --jq .body`): a request
whose mention came out altered (LESSONS L46) does not count; delete it and the operator posts it. CodeRabbit ignored
a request posted with `GITHUB_TOKEN` (`github-actions[bot]`) in one test (2026-12-14, #251). Off, the agent asks the
operator to post it, as before.

**Free-tier limits** (CodeRabbit docs, read 2026-12-02):
- Reviews: the Free plan allows "1 (Summary only)" PR review per hour per developer, and "150" files per review
  ([plans, Rate limits](https://docs.coderabbit.ai/management/plans#rate-limits)); review limits are "enforced per
  developer over rolling time windows". A rate-limited push gets a comment and a passing check "Review rate limited"
  ([rate limits](https://docs.coderabbit.ai/management/rate-limits)). Its review footers say the same (about 1 review
  per hour): the allowance, like the chat-message limit, is shared by all repositories of the same owner/account, and
  a request over it is dropped, not queued; ask again with `@coderabbitai review` after the time CodeRabbit gives.
- Chat: "CodeRabbit limits how many chat messages each person can send in an hour", the number "comes from the plan of
  the organization or account that owns the repository", the window is fixed, one hour, and about 20 messages in
  10 seconds in one repository pause chat there for about a minute
  ([chat](https://docs.coderabbit.ai/guide/chat#chat-rate-limits)). The plans page lists the Free plan's Chat as
  "N/A": the number is **not stated** there. Issue #163 cites 25 messages per hour per owner and a 100-file free limit (25 per hour from the chat docs URL; the 100 files
  without a source); what the first adopter observed was "Rate Limit Exceeded … wait 22 minutes" after 18 thread replies
  plus follow-ups. The docs read today say Chat "N/A" and 150 files: not reconciled. "Summary only" on the Free plan
  may mean a review without inline findings. Chat counts while `chat.auto_reply` is on and CodeRabbit started the
  thread, a lever not tested here.
- Automatic reviews: "For public repositories with less than 10 stars, CodeRabbit requires reviews to be triggered
  manually" (plans page): `coderabbit.agent_requests_review` must be on, or the operator posts `@coderabbitai review`.
  The harness's own repository posts it from `.github/workflows/coderabbit-trigger.yml`, once per ready PR, with a
  user's token, not `GITHUB_TOKEN` (CodeRabbit ignores `github-actions[bot]`, tested on #252): secret
  `CODERABBIT_TRIGGER_TOKEN`, a fine-grained PAT limited to the repositories that use the trigger ("Pull requests:
  read and write" only); the opt-in workflow for projects is still to do (#251).
- Consequence for the rounds: batch the replies on CodeRabbit threads ([REVIEW-ROUNDS](REVIEW-ROUNDS.md) §CodeRabbit
  threads), and the seeded `path_filters` exclude the vendored harness (`.harness/**`, `.claude/skills/**`,
  `.claude/agents/**`) so a PR that updates it stays under the file cap; the project's own skills and agents there are
  excluded too, so narrow the globs if it has some. Limits change: read the pages before relying
  on a number.

**Draft to ready: to verify.** Neither page above says whether CodeRabbit reviews a PR when it moves from draft to
ready with these settings, and CodeRabbit skips this harness's repository, so it was not tested here. Test it once
on a real PR of a project with the seeded `.coderabbit.yaml` and write the result here:
1. Open a PR as a draft and push one commit: CodeRabbit must not review (`drafts: false`).
2. Mark it "Ready for review" without pushing, wait 10 minutes: note whether CodeRabbit reviews that head.
3. Push one more commit to the ready PR, wait 10 minutes: note whether it reviews it (expected: no, incremental
   review off). If step 2 gave no review, `@coderabbitai review` is the way to get the first one, as for later heads.
