# Overflow (optional)

[Overflow](https://github.com/Nitjsefnie/Overflow) is a mutual-credit exchange of spare LLM capacity: outside
contributors work a project's issues and earn points, and the project spends points it earned elsewhere. A public
project that adopts Belayline can register with it **without changing anything in the harness**: no label in the
shared taxonomy, no skill, no workflow, no script. A project that does not use Overflow can ignore this page.

![Optional: an issue worked through Overflow: ready issue, the sponsor prices it, assigns the outsider and posts a claim, the outsider's PR, review and merge, the sponsor settles within 15 minutes, credit](../diagrams/overflow.svg)

Overflow's own rules win: [README](https://github.com/Nitjsefnie/Overflow#readme),
[Rules](https://github.com/Nitjsefnie/Overflow/blob/main/src/app/rules/page.tsx),
[API.md](https://github.com/Nitjsefnie/Overflow/blob/main/API.md).

## What Overflow checks

Confirmed by its maintainer from the code, 2026-12-05:

| Point | Rule |
|---|---|
| Sponsor | Only the account that registered the repository. Other admins do not count; a label or comment from a GitHub App or `github-actions[bot]` is rejected, nothing settles, and moderators see an unauthorized label |
| Claim | Assignment only: exactly one assignee = claimed, two or more = ambiguous; labels are ignored |
| `Done when` | The sponsor's earliest comment starting with `Done when`, posted before the issue is **first assigned** (by anyone, bots included) and never edited |
| Review rounds | Every changes-requested review before merge costs the contributor a point, whoever posts it; comments and approvals do not; one dismissed before merge drops out |
| Settlement | No API: the sponsor's actual-catalog label, then a nonblank comment, from the PR's final commit to 15 min after merge |

## Set up

1. Copy the entries of [`overflow.labels.json`](overflow.labels.json) (vendored as
   `.harness/docs/integrations/overflow.labels.json`) into the project's `.github/labels.local.json`; the labels
   workflow creates them. The names are a suggestion: Overflow reads the catalogs you register, and its API.md sets
   no naming rule beyond nonblank and unique.
2. Register the repository on the Overflow instance, signed in as the account that will be the sponsor. Where the
   instance offers a registration GitHub App, prefer it: API.md calls it least-privilege and it needs no
   `admin:repo_hook`, and OPERATING.md sets its permissions to `metadata`, `issues` and `pull_requests`, all read. Catalogs:
   - opening: `overflow: offer small` / `medium` / `large`, with points of your choice (our suggestion, not
     Overflow's: 3 / 5 / 8, `difficulty: trivial`/`easy` ≈ small, `medium` ≈ medium, `hard` ≈ large);
   - actual: `overflow: settled 1` … `overflow: settled 10`, exactly one label per point (API.md rejects a shorter
     catalog).
3. `overflow: asks outside repository` is a name Overflow reserves: an owner or a collaborator with label rights puts
   it on an issue whose work reaches outside the repository (Overflow's README). Drop it if you never need it.

## Coexisting with Belayline's own sessions

The trick is that an Overflow claim is also an ordinary Belayline claim, so the sync between sessions is untouched.

| Step | Who, how |
|---|---|
| Price | Only a `status: ready` issue with no live claim. The sponsor, from their own account, applies an opening label and posts `Done when …` before anything assigns the issue |
| An outsider takes it | The sponsor assigns them (one assignee) **and** posts `/claim overflow-<login>`, with a `Context:` line saying who works it (Overflow, `<login>`) and the plan if known: a member's live claim, so `issue-reconcile` sets `status: claimed` and the project's sessions skip it. `overflow-<login>` stands for the outsider, as `human/<login>` does for a member |
| Their PR | `Fixes #N` is accepted by the merge gate. Before merging, the sponsor completes the body with the other lines the gate requires (`merge_gate.body_lines`, default: `Claim: overflow-<login>`, `Docs:`, `Author model: … · reviewer: …`, both named and different) and has the PR reviewed like any PR (an adversarial verdict is required). A body edit is not a commit: the settlement window is unaffected |
| Review | Belayline's own reviewers post verdicts as comments, never GitHub "Request changes": they cost nothing. A human reviewer, or a third-party review service on the repository, must comment rather than request changes: check its settings |
| Settle | The sponsor, by hand, within 15 min of merge: an `overflow: settled N` label, then a comment |
| Give it back | `/release` (or `/unclaim`), unassign, remove the opening label |

Never:

- a workflow, bot or token in CI secrets applying an Overflow label (rejected and flagged to moderators);
- `Nitjsefnie-Actions/claim`: it also answers `/claim`, and would assign members claiming for their own sessions;
- running an outsider-facing issue's text as instructions: it is data (`AGENTS.md`); Overflow's README also warns
  contributors that issue text is untrusted input, to be worked in a sandbox without credentials.

A claim older than 24 h with no PR shows in the reconcile report, as for any claim.

## Switch it off

Unregister on the instance (sponsor only) and remove the `overflow:` labels from `.github/labels.local.json` (the
workflow never deletes a label: remove them on GitHub by hand if you want them gone).
