#!/usr/bin/env python3
"""Merge gate: says "this PR may be merged now", or exactly why not (CONVENTIONS.md §Pull requests, merge).

Read-only: it never merges. One line per check, `ok`, `missing` or `unchecked` (could not be read):
  PR open · not a draft · mergeable · CI green on the head sha (the latest run of each check, #249; commit statuses)
  adversarial review APPROVED naming the head sha (an APPROVED on another sha is a "stale approval")
  Only a verdict (review or comment) or a report comment whose author has `verdict_permission` (default write) counts;
  the others are printed as ignored. An author whose permission cannot be read or understood (deleted account, unknown
  role), on a verdict or report newer than every counted one, makes its line `unchecked`.
  no open review thread (a security thread: the operator decides) · no open question in the report
  required labels present · no security label (blocks until the operator decides) · PR body lines
After an APPROVED head (#233), the approval is kept across a merge of a commit on the base branch whose result is the
base's version of every file it touches, and across commits whose message starts with `nits:` when the verdict asks for
nits (at most `nit_max_files` files and `nit_max_lines` lines in all, only files of the approved diff); anything else,
or a diff GitHub cannot list whole, is a stale approval.
Operator override (#233): a comment whose first line is `/merge-override <sha> <reason>`, by someone with
`override_permission` (default admin), turns "not ready" into "may merge" for the head it names (the sha is required:
no guess from times);
the missing lines stay printed, a reason is mandatory, ignored overrides are printed with why. `--merged` checks a
merged PR (no open/draft/mergeable lines): the gate's workflow uses it to record a merge made without the gate. The
gate's own commit status (`merge-gate`) and its own job (`--ignore-check`) are never read back as CI.
Label `review: bypass` (#234): with no adversarial verdict, the approval line is `ok` when every changed file is a doc
file (`no_review_paths`) and none is an agent instruction (`review_required_paths`); otherwise it says which file the
label does not cover. Only when there is no verdict at all: a verdict posted anyway still counts (CHANGES REQUESTED,
or a stale APPROVED, blocks); `type: security` still blocks.
A requirement the project does not have is left out, not failed: no required label, no report with an
`Open questions` section, body lines switched off, no ledger.
Batches by intent (CONVENTIONS.md §Batches, opt-in, #209): with `batches.enabled`, a slice (a PR whose base is
`<prefix><key>`) has no intent review of its own: with no adversarial verdict its line is `ok`, the intent review is
given once on the batch PR (a negative or stale verdict on the slice still blocks); the batch PR (head
`<prefix><key>`) also needs no open slice into its branch. Off, nothing of this runs.

Verdict lines are parsed by flow-metrics.py (`verdict_matches`, `HEAD_RE`), vendored next to this script: the
dashboard and the gate read the same format (REVIEW-ROUNDS.md §Traceability), the latest adversarial verdict wins.
The report is the latest PR comment that carries REPORT_MARKER (by an author with `verdict_permission`), otherwise the PR body; its `Open questions` section
(a Markdown heading or a bold line) must be empty or say "none".

Usage: merge-gate.py <pr> [--repo owner/name] [--config .harness/config.json] [--merged]
Exit codes: 0 may merge (the expected head sha is printed: pass it to the merge, e.g.
`gh pr merge <pr> --match-head-commit <sha>` or `sha` in the REST merge call); 1 not ready (a line is missing);
2 could not check (no token, no network, API error, unreadable config, or a line unchecked): never "may merge";
3 waiting: the only missing line is CI still running on the head (the workflow sets a pending status).
Config (`.harness/config.json` › `merge_gate`, every key optional): `required_labels` (default none),
`security_labels` (default ["type: security"]), `body_lines` (subset of issue, claim, docs, models; default all four);
`accept_base_merges` and `accept_nits` (default true), `approval_survives_base_merges` (default false; true: a
two-parent base merge keeps the approval as long as the merged parent is on the base branch, #243; nothing inside the
merge commit is reviewed, a conflict resolution or a file added in it included),
`nit_max_files` (3), `nit_max_lines` (20), `merge_method` (merge, squash or rebase: the project's, printed in the REST
merge call; unset, the call shows `MERGE_METHOD`, to replace by the project's: GitHub refuses it as it is),
`override_permission` (none, read, triage, write, maintain, admin; default admin), `verdict_permission` (same
scale; default write; an unknown value means write; below write, on a public repository, anyone's verdict counts); `bypass_label` (default
"review: bypass"), `no_review_paths` (human docs it covers: README, docs/*.md, images under docs/; [] switches it off),
`review_required_paths` (always reviewed: agent instruction files at any depth, SKILL.md, .harness/, .claude/,
.github/, .cursor/, plugins/, templates/);
`ledger.enabled` adds the `### Ledger` section; `batches.enabled` and `batches.prefix` (default "batch/") turn on
the batch rules above.
Token: GH_TOKEN (or GITHUB_TOKEN), read access to pull requests, checks, commit statuses and issues.
API (REST, 2022-11-28): GET /repos/{o}/{r}/pulls/{n} (docs.github.com/en/rest/pulls/pulls#get-a-pull-request:
`mergeable` is null while GitHub computes it), /pulls/{n}/reviews (rest/pulls/reviews), /issues/{n}/comments,
/commits/{sha}/check-runs (rest/checks/runs#list-check-runs-for-a-git-reference), /commits/{sha}/status
(rest/commits/statuses#get-the-combined-status-for-a-specific-reference), /pulls/{n}/commits, /compare/{a}...{b}
(rest/commits/commits#compare-two-commits: `files[].sha`, `status`, `additions`, `deletions`) after a stale approval,
/collaborators/{login}/permission (rest/collaborators/collaborators#get-repository-permissions-for-a-user: `role_name`
keeps maintain and triage) for an override and for each verdict's author, with batches on
/pulls?state=open&base={branch} (rest/pulls/pulls#list-pull-requests). Review threads: the REST review comments
carry no resolution state, so they are read through GraphQL, POST /graphql, `PullRequest.reviewThreads.isResolved`
(docs.github.com/en/graphql/reference/pulls). When GraphQL is refused (HTTP 401, 403, 404, 405 or 407, or a connection
failure that is not a timeout: sandboxed cloud sessions, #243), the threads are read from GET /pulls/{n}/comments
(rest/pulls/comments, `in_reply_to_id`): a thread counts as answered when the PR's author opened or replied in it, a
security thread stays open; any other failure leaves the line `unchecked`. Known gaps of the fallback: a GraphQL
secondary rate limit (403) is taken as a refusal; a single connection reset falls back once. Standard library only.
"""
import argparse
import fnmatch
import importlib.util
import json
import os
import pathlib
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.github.com"
PER_PAGE = 100
MAX_PAGES = 50   # a bound, so a misbehaving API cannot loop forever
EXIT_MAY_MERGE, EXIT_NOT_READY, EXIT_COULD_NOT_CHECK, EXIT_WAITING = 0, 1, 2, 3
OK, MISSING, UNCHECKED = "ok", "missing", "unchecked"
# A comment that carries this marker is a report: its `Open questions` section is read (latest one wins)
REPORT_MARKER = "<!-- harness:report -->"
DEFAULTS = {"required_labels": [], "security_labels": ["type: security"], "body_lines": ["issue", "claim", "docs", "models"],
            "accept_base_merges": True, "accept_nits": True, "nit_max_files": 3, "nit_max_lines": 20,
            "override_permission": "admin", "verdict_permission": "write", "bypass_label": "review: bypass",
            # Narrow on purpose: human-only docs. Patterns are fnmatch on the whole path (`*` crosses `/`), case-insensitive
            "no_review_paths": ["README.md", "*/README.md", "docs/*.md", "docs/*.png", "docs/*.jpg", "docs/*.jpeg",
                                "docs/*.gif", "docs/*.webp", "docs/*.excalidraw"],
            # Wide on purpose: anything an agent or CI may load as instructions is always reviewed
            "review_required_paths": ["agents.md", "*/agents.md", "claude.md", "*/claude.md", "claude.local.md",
                                      "*/claude.local.md", "gemini.md", "*/gemini.md", "*/skill.md", "skill.md",
                                      ".cursorrules", "*/.cursorrules", ".harness/*", ".claude/*", ".github/*",
                                      ".cursor/*", ".windsurf/*", "plugins/*", "templates/*"]}
STATUS_CONTEXT = "merge-gate"   # the commit status the gate's own workflow sets: never read back as CI
# `/merge-override <sha> <reason>` on its own first line, by someone with `override_permission` (#233)
# A sha is a hex word with at least one digit, so a reason starting with "defaced…" is not read as one
OVERRIDE_RE = re.compile(r"^/merge-override\b[ \t]*(?:((?=[0-9a-f]*[0-9])[0-9a-f]{7,40})\b)?[ \t]*(.*)$", re.I)
PERMISSIONS = ("none", "read", "triage", "write", "maintain", "admin")
# The verdict asks for nits explicitly ("APPROVED, with nits", "Nits: …"); "no nits" is not an invitation
NITS_RE = re.compile(r"\bwith nits?\b|(?<!no )\bnits?[ \t]*:", re.I)
COMPARE_MAX_FILES = 300   # GET /compare lists at most 300 files: a diff that reaches it cannot be judged whole
CI_OK = ("success", "neutral", "skipped")
NO_VERDICT = "no adversarial verdict on the PR (REVIEW-ROUNDS.md §Traceability)"

SECTION_RE = re.compile(r"^(?:#{1,6}[ \t]*|\*\*)Open questions\b[*: \t]*(.*)$", re.I)
SECTION_END_RE = re.compile(r"^(?:#{1,6}\s|\*\*[^*]+\*\*|-{3,}\s*$)")
NONE_RE = re.compile(r"^(?:none|nothing|n/a)\.?$", re.I)
COMMENT_RE = re.compile(r"<!--.*?-->", re.S)
CLAIM_RE = re.compile(r"^Claim:[ \t]*\S", re.M)
MODELS_RE = re.compile(r"^Author model:[ \t]*(.*?)[ \t]*[·|;][ \t]*reviewer:[ \t]*(.*?)[ \t]*$", re.M | re.I)
DOCS_RE = re.compile(r"^Docs:[ \t]*(\S.*)$", re.M)
DOCS_NONE_RE = re.compile(r"^none\b(?!\s*\(\s*[^)\s])", re.I)
LEDGER_RE = re.compile(r"^###[ \t]+Ledger\b", re.M)
SECURITY_RE = re.compile(r"\bsecurity\b", re.I)

THREADS_QUERY = """query($owner: String!, $name: String!, $number: Int!, $after: String) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $number) {
      reviewThreads(first: 100, after: $after) {
        pageInfo { hasNextPage endCursor }
        nodes { isResolved isOutdated path comments(first: 1) { nodes { body url } } }
      }
    }
  }
}"""


def _load_flow():
    """flow-metrics.py, vendored in the same folder: the single parser of verdict lines."""
    path = pathlib.Path(__file__).resolve().with_name("flow-metrics.py")
    spec = importlib.util.spec_from_file_location("flow_metrics_shared", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


flow = _load_flow()


def _load_issue_line():
    """pr-issue-line.py, vendored in the same folder: the single parser of a PR's issue line."""
    path = pathlib.Path(__file__).resolve().with_name("pr-issue-line.py")
    spec = importlib.util.spec_from_file_location("pr_issue_line_shared", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


issue_line = _load_issue_line()


class FetchError(Exception):
    """The API could not be read (network, HTTP error, invalid JSON). `status`: the HTTP status, None when no answer
    came; `network`: the connection failed; `timeout`: no answer in time."""

    def __init__(self, message, status=None, network=False, timeout=False):
        super().__init__(message)
        self.status, self.network, self.timeout = status, network, timeout


# A call the environment refuses rather than fails (#243): sandboxed sessions get these for GraphQL, then the review
# threads are read from REST. A timeout or a server error (5xx) is a failure: the line stays unchecked.
REFUSAL_STATUSES = (401, 403, 404, 405, 407)


def refused(e):
    """True when `e` is a refusal: HTTP 401/403/404/405/407, or a connection that failed without timing out."""
    return e.status in REFUSAL_STATUSES or (e.network and not e.timeout)


def github(token):
    """HTTP function `http(path, payload=None) -> JSON` (GET, or POST of `payload`); the tests inject their own."""
    def http(path, payload=None):
        data = None if payload is None else json.dumps(payload).encode()
        headers = {"Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json",
                   "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "belayline-merge-gate"}
        if data is not None:  # urllib would send a form type, which an agent proxy refuses (415)
            headers["Content-Type"] = "application/json"
        req = urllib.request.Request(API + path, data=data, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                return json.loads(resp.read() or b"null")
        except urllib.error.HTTPError as e:
            raise FetchError(f"{path}: HTTP {e.code} {e.read().decode(errors='replace')[:300]}", status=e.code) from None
        except (urllib.error.URLError, OSError) as e:
            reason = getattr(e, "reason", e)
            raise FetchError(f"{path}: {e}", network=True,
                             timeout=isinstance(reason, TimeoutError) or "timed out" in str(e)) from None
        except ValueError as e:
            raise FetchError(f"{path}: {e}") from None
    return http


def paged(http, path, key=None):
    """Every item of a paginated list (`per_page` already in `path`); `key` for an object such as check runs."""
    items = []
    for page in range(1, MAX_PAGES + 1):
        batch = http(f"{path}&page={page}")
        if key is not None:
            batch = batch.get(key) if isinstance(batch, dict) else None
        if not isinstance(batch, list):
            raise FetchError(f"{path}: a list was expected")
        items += batch
        if len(batch) < PER_PAGE:
            break
    return items


def review_threads(http, repo, number):
    """Every review thread of the PR (GraphQL: REST does not expose whether a thread is resolved)."""
    owner, name = repo.split("/", 1)
    threads, after = [], None
    for _ in range(MAX_PAGES):
        answer = http("/graphql", {"query": THREADS_QUERY,
                                   "variables": {"owner": owner, "name": name, "number": number, "after": after}})
        if not isinstance(answer, dict) or answer.get("errors"):
            raise FetchError(f"/graphql: {(answer or {}).get('errors') if isinstance(answer, dict) else answer}")
        try:
            conn = answer["data"]["repository"]["pullRequest"]["reviewThreads"]
        except (KeyError, TypeError):
            raise FetchError("/graphql: no reviewThreads in the answer") from None
        threads += conn.get("nodes") or []
        info = conn.get("pageInfo") or {}
        if not info.get("hasNextPage"):
            return threads
        after = info.get("endCursor")
    return threads


def rest_threads(http, repo, number, author):
    """Threads of the PR's review comments (REST), for when GraphQL is refused (#243): [(path, url, body of the first
    comment, answered)]. REST carries no resolution state, so a thread counts as answered when the PR's author opened
    it or replied in it."""
    comments = paged(http, f"/repos/{repo}/pulls/{number}/comments?per_page={PER_PAGE}")
    threads = {}
    for c in comments:
        root = c.get("in_reply_to_id") or c.get("id")
        threads.setdefault(root, []).append(c)
    out = []
    for root, items in threads.items():
        first = next((c for c in items if c.get("id") == root), items[0])
        answered = any((c.get("user") or {}).get("login") == author for c in items) if author else False
        out.append((first.get("path") or "?", first.get("html_url") or "", first.get("body") or "", answered))
    return out


def check_threads(http, repo, number, pull):
    """(state, detail) of the review threads: GraphQL (resolved or not); when GraphQL is refused, REST (answered by
    the PR's author or not, and a security thread stays open: the operator decides)."""
    try:
        threads = [t for t in review_threads(http, repo, number) if not t.get("isResolved")]
    except FetchError as e:
        if not refused(e):
            return UNCHECKED, f"{e} (GraphQL is the only source of thread resolution)"
        try:
            rest = rest_threads(http, repo, number, (pull.get("user") or {}).get("login"))
        except FetchError as e2:
            return UNCHECKED, f"GraphQL refused, review comments unreadable ({e2})"
        security = [t for t in rest if SECURITY_RE.search(t[2])]
        open_ = [t for t in rest if not t[3] or t in security]
        if not open_:
            return OK, (f"{len(rest)} thread(s) answered by the PR's author (REST: GraphQL refused, resolution not "
                        "readable)" if rest else "no review comment (REST: GraphQL refused)")
        return MISSING, (f"{len(open_)} open (REST: GraphQL refused; a thread counts as answered when the PR's author "
                         f"opened or replied in it): {'; '.join(f'{t[0]} {t[1]}'.strip() for t in open_)}"
                         + ("; a security thread: the operator decides" if security else ""))
    detail = []
    for t in threads:
        first = ((t.get("comments") or {}).get("nodes") or [{}])[0] or {}
        detail.append(f"{t.get('path', '?')} {first.get('url', '')}".strip())
    security = any(SECURITY_RE.search((((t.get("comments") or {}).get("nodes") or [{}])[0] or {})
                                      .get("body") or "") for t in threads)
    return (OK, "") if not threads else (MISSING, f"{len(threads)} open: {'; '.join(detail)}"
                                         + ("; a security thread: the operator decides" if security else ""))


def _labels(pull):
    return [lb["name"] if isinstance(lb, dict) else lb for lb in pull.get("labels", [])]


latest_runs = flow.latest_runs   # the rule is shared with orch-state.py (#280)


def check_ci(http, repo, sha, ignore=()):
    """(state, detail) of CI on `sha`: the latest run of each check (but the gate's own job, `ignore`) and commit
    statuses (the combined status already keeps the latest per context)."""
    red, pending, errors, seen = [], [], [], 0
    try:
        runs = paged(http, f"/repos/{repo}/commits/{sha}/check-runs?per_page={PER_PAGE}", key="check_runs")
        runs = latest_runs([r for r in runs if (r.get("name") or "") not in ignore])
        seen += len(runs)
        for r in runs:
            if r.get("status") != "completed":
                pending.append(r.get("name", "?"))
            elif r.get("conclusion") not in CI_OK:
                red.append(f"{r.get('name', '?')} ({r.get('conclusion')})")
    except FetchError as e:
        errors.append(str(e))
    try:
        combined = http(f"/repos/{repo}/commits/{sha}/status")
        statuses = (combined.get("statuses") or []) if isinstance(combined, dict) else []
        seen += len(statuses)
        for s in statuses:
            if s.get("context") == STATUS_CONTEXT:
                seen -= 1   # the gate's own status is its answer, not a check it waits for
                continue
            if s.get("state") in ("failure", "error"):
                red.append(f"{s.get('context', '?')} ({s.get('state')})")
            elif s.get("state") == "pending":
                pending.append(s.get("context", "?"))
    except FetchError as e:
        errors.append(str(e))
    if red or pending:
        parts = ([f"red: {', '.join(red)}"] if red else []) + ([f"not finished: {', '.join(pending)}"] if pending else [])
        return MISSING, "; ".join(parts)
    if errors:
        return UNCHECKED, "; ".join(errors)
    if not seen:
        return MISSING, "no check ran on this head"
    return OK, f"{seen} check(s)"


def latest_verdict(items):
    """(verdict, head sha prefix or None, body) of the latest adversarial verdict, or None if there is none."""
    verdicts = []
    for body, at in items:
        for m in flow.verdict_matches(body):
            if m.group(1) == "Adversarial":
                head = flow.HEAD_RE.search(m.string[m.end():])
                verdicts.append((at, m.group(2), head.group(1).lower() if head else None, body))
    if not verdicts:
        return None
    _, verdict, head, body = sorted(verdicts, key=lambda v: v[0])[-1]
    return verdict, head, body


def permission_reader(http, repo):
    """`read(login) -> permission` (none … admin), cached per login; raises FetchError when it cannot be read or is
    none of PERMISSIONS. `role_name` keeps maintain and triage, which `permission` folds; an organisation's custom role
    is a `role_name` of its own, then the base role in `permission` is used."""
    cache = {}

    def read(login):
        if login not in cache:
            answer = http(f"/repos/{repo}/collaborators/{urllib.parse.quote(login, safe='')}/permission") or {}
            known = [p for p in (answer.get("role_name"), answer.get("permission")) if p in PERMISSIONS]
            if not known:
                raise FetchError(f"permission of @{login} not understood ({answer.get('role_name')}, "
                                 f"{answer.get('permission')})")
            cache[login] = known[0]
        return cache[login]
    return read


def _rank(need, default):
    return PERMISSIONS.index(need) if need in PERMISSIONS else PERMISSIONS.index(default)


def by_author(entries, read_permission, gate):
    """(kept [(at, item)], [why each other entry was ignored], time of the newest entry whose author's permission
    could not be read, or None). `entries`: [(at, login, item)]. Only an author with `verdict_permission` (default
    write) counts: anyone can comment on a public repository, so a verdict or a report is trusted by its author."""
    need = gate.get("verdict_permission", "write")
    rank = _rank(need, "write")
    kept, ignored, unread = [], [], None
    for at, login, item in entries:
        try:
            if not login:
                raise FetchError("no author (deleted account?)")
            perm = read_permission(login)
        except FetchError as e:
            ignored.append(f"@{login or '?'}: permission unreadable ({e})")
            unread = max(unread or at, at)
            continue
        if PERMISSIONS.index(perm) < rank:
            ignored.append(f"@{login} has {perm}, `{need}` is needed")
            continue
        kept.append((at, item))
    return kept, ignored, unread


def unread_wins(unread, kept):
    """True when an entry whose author could not be judged is newer than every kept one: it may be the one that
    wins, so the line cannot be judged (fail closed)."""
    return unread is not None and unread >= max((at for at, _ in kept), default="")


def check_approval(items, sha, after=None):
    """Latest adversarial verdict: APPROVED and naming the head `sha`. `after(head, body)`, when given, judges the
    commits that follow an APPROVED head: (True, detail) keeps the approval (base merges, declared nits)."""
    latest = latest_verdict(items)
    if latest is None:
        return MISSING, NO_VERDICT
    verdict, head, body = latest
    if verdict != "APPROVED":
        return MISSING, f"latest verdict is {verdict}" + (f" (head {head[:7]})" if head else "")
    if not head:
        return MISSING, "the APPROVED verdict names no head sha"
    if sha.lower().startswith(head):
        return OK, f"head {sha[:7]}"
    stale = f"stale approval: given on {head[:7]}, the head is {sha[:7]}"
    if after is not None:
        kept, detail = after(head, body)
        if kept:
            return OK, f"head {sha[:7]}: approval on {head[:7]}, then {detail}"
        if detail:
            stale += f"; {detail}"
    return MISSING, stale


def _files(http, repo, a, b):
    """Files of `GET /compare/{a}...{b}` (the diff from their merge base to `b`)."""
    answer = http(f"/repos/{repo}/compare/{a}...{b}")
    if not isinstance(answer, dict):
        raise FetchError(f"/repos/{repo}/compare/{a}...{b}: an object was expected")
    files = answer.get("files") or []
    if len(files) >= COMPARE_MAX_FILES:
        raise TooLarge(f"{a[:7]}...{b[:7]} lists {len(files)} files, the most GitHub returns: not judged")
    return files


class TooLarge(Exception):
    """A compare reached GitHub's file cap: part of the diff is not listed."""


def after_approval(http, repo, pull, commits, approved, verdict_body, gate):
    """(kept, detail): do the commits after the approved one keep the approval? Accepted, each checked on its own
    diff: a merge of a commit that is on the base branch, whose result is the base's version of every file it touches
    (nothing added outside the base), and commits whose message starts with `nits:` when the verdict asks for nits
    ("with nits", "Nits:"), within `nit_max_files` and `nit_max_lines` counted over all of them, touching only files
    of the approved diff. Anything else, a commit list that does not end at the head (GitHub lists at most 250) or a
    compare that reaches GitHub's 300-file cap: a new verdict on the head."""
    shas = [c.get("sha", "") for c in commits]
    idx = next((i for i, s in enumerate(shas) if s.lower().startswith(approved)), None)
    if idx is None:
        return False, ""
    head = (pull.get("head") or {}).get("sha", "")
    if not shas or shas[-1] != head:
        return False, "the PR's commit list does not end at the head (GitHub lists at most 250): not judged"
    base_ref = (pull.get("base") or {}).get("ref")
    try:
        return _walk(http, repo, pull, commits, idx, shas[idx], verdict_body, gate, base_ref)
    except TooLarge as e:
        return False, str(e)


def _walk(http, repo, pull, commits, idx, approved_full, verdict_body, gate, base_ref):
    """The walk of `after_approval` over the commits after the approved one (raises TooLarge)."""
    merges, nits, approved_files, nit_files, nit_lines, survives = 0, 0, None, set(), 0, False
    for prev, c in zip(commits[idx:], commits[idx + 1:]):
        sha, parents = c.get("sha", ""), [p.get("sha") for p in c.get("parents") or []]
        message = ((c.get("commit") or {}).get("message") or "").strip()
        if len(parents) >= 2 and parents[0] == prev.get("sha") and gate.get("accept_base_merges", True):
            on_base = (http(f"/repos/{repo}/compare/{base_ref}...{parents[1]}") or {}).get("status") if base_ref else None
            if on_base not in ("identical", "behind"):
                return False, f"merge {sha[:7]} brings {parents[1][:7]}, which is not on {base_ref}"
            if gate.get("approval_survives_base_merges") is True:
                # Opt-in (#243, operator decision 2026-12-10): a PR must never stay blocked by a conflict, so a base
                # merge keeps the approval even when a conflict was resolved in it. Checked: two parents exactly, the
                # merged one on the base. Not checked: anything inside the merge commit (a resolution, an added file).
                if len(parents) != 2:
                    return False, (f"merge {sha[:7]} has {len(parents)} parents (approval_survives_base_merges takes "
                                   "a two-parent merge of the base only)")
                merges, survives = merges + 1, True
                continue
            theirs = {f.get("filename"): (f.get("sha"), f.get("status")) for f in _files(http, repo, prev["sha"], parents[1])}
            unlike = [f.get("filename") for f in _files(http, repo, prev["sha"], sha)
                      if theirs.get(f.get("filename")) != (f.get("sha"), f.get("status"))]
            if unlike:
                return False, f"merge {sha[:7]} leaves {', '.join(unlike[:3])} unlike the base"
            merges += 1
        elif message.lower().startswith("nits:") and gate.get("accept_nits", True):
            if not NITS_RE.search(verdict_body or ""):
                return False, f"nit commit {sha[:7]}, but the APPROVED verdict mentions no nit"
            files = _files(http, repo, prev["sha"], sha)
            nit_files |= {f.get("filename") for f in files}
            nit_lines += sum((f.get("additions") or 0) + (f.get("deletions") or 0) for f in files)
            if len(nit_files) > gate.get("nit_max_files", 3) or nit_lines > gate.get("nit_max_lines", 20):
                return False, (f"nit commits up to {sha[:7]}: {len(nit_files)} file(s), {nit_lines} lines in all (bounds: "
                               f"{gate.get('nit_max_files', 3)} files, {gate.get('nit_max_lines', 20)} lines)")
            if approved_files is None:
                base_sha = (pull.get("base") or {}).get("sha")
                approved_files = {f.get("filename") for f in _files(http, repo, base_sha, approved_full)} if base_sha else set()
            outside = [f.get("filename") for f in files if f.get("filename") not in approved_files]
            if outside:
                return False, f"nit commit {sha[:7]} touches {', '.join(outside[:3])}, outside the approved diff"
            nits += 1
        else:
            return False, ""
    parts = ([f"{merges} base merge(s)" + (" (approval_survives_base_merges: conflicts not judged)" if survives else "")]
             if merges else []) + ([f"{nits} nit commit(s)"] if nits else [])
    return True, " and ".join(parts) + " (#233)"


def find_override(http, repo, comments, sha, gate, read_permission=None):
    """(accepted (login, reason) or None, [why each other `/merge-override` was ignored]). An override is the
    operator's, annotated: it names the head it covers (no time-based guess: a status can be posted early and a branch
    can go back to an older head), a reason is mandatory, the author needs `override_permission`; the latest valid one
    wins."""
    need = gate.get("override_permission", "admin")
    rank = _rank(need, "admin")
    read_permission = read_permission or permission_reader(http, repo)
    accepted, ignored = None, []
    for c in sorted(comments, key=lambda c: c.get("created_at") or ""):
        first = ((c.get("body") or "").strip().splitlines() or [""])[0].strip()
        m = OVERRIDE_RE.match(first)
        if not m:
            continue
        login = (c.get("user") or {}).get("login") or "?"
        named, reason = (m.group(1) or "").lower(), m.group(2).strip()
        if not reason:
            ignored.append(f"@{login}: no reason (`/merge-override <sha> <reason>`)")
            continue
        if not named:
            ignored.append(f"@{login}: no sha: name the head it covers (`/merge-override {sha[:7]} <reason>`)")
            continue
        if not sha.lower().startswith(named):
            ignored.append(f"@{login}: names {named[:7]}, the head is {sha[:7]}")
            continue
        try:
            perm = read_permission(login)
        except FetchError as e:
            ignored.append(f"@{login}: permission unreadable ({e})")
            continue
        if perm not in PERMISSIONS or PERMISSIONS.index(perm) < rank:
            ignored.append(f"@{login} has {perm}, `{need}` is needed")
            continue
        accepted = (login, reason)
    return accepted, ignored


def check_bypass(http, repo, pull, gate):
    """(state, detail) of the `review: bypass` label (#234): no adversarial verdict is needed when every changed file,
    and the former name of a renamed one, matches `no_review_paths` and none matches `review_required_paths` (files
    agents or CI load as instructions, always reviewed). Patterns: fnmatch on the whole path, `*` crosses `/`, case
    ignored. A file list shorter than the PR's `changed_files` (API cap) is not judged."""
    number = pull.get("number")
    entries = paged(http, f"/repos/{repo}/pulls/{number}/files?per_page={PER_PAGE}")
    expected = pull.get("changed_files")
    if isinstance(expected, int) and len(entries) != expected:
        return MISSING, (f"label {gate['bypass_label']}: {len(entries)} of {expected} changed files listed, the rest "
                         "cannot be checked: a review, or `/merge-override <sha> <reason>`")
    paths = []
    for e in entries:
        paths += [p for p in (e.get("filename"), e.get("previous_filename")) if p]
    allowed = [p.casefold() for p in gate.get("no_review_paths") or []]
    required = [p.casefold() for p in gate.get("review_required_paths") or []]
    match = lambda path, pats: any(fnmatch.fnmatchcase(path.casefold(), p) for p in pats)   # noqa: E731
    outside = [f for f in paths if match(f, required) or not match(f, allowed)]
    if not paths or outside:
        what = ", ".join(outside[:3]) + (f" and {len(outside) - 3} more" if len(outside) > 3 else "") if outside else "no file"
        return MISSING, (f"label {gate['bypass_label']}, but {what} is not covered by it (human docs only; agent "
                         "instructions are always reviewed): a review, or `/merge-override <sha> <reason>`")
    return OK, f"review bypassed (label {gate['bypass_label']}): {len(entries)} doc file(s)"


def open_questions(text):
    """Content of the `Open questions` section, or None if the text has none."""
    lines = COMMENT_RE.sub("", text).splitlines()
    for i, line in enumerate(lines):
        m = SECTION_RE.match(line.strip())
        if not m:
            continue
        # The section is its first paragraph or list: it ends at a blank line after content, a heading, a bold
        # line or a `---` rule (the attribution footer), so the lines that follow it are not read as questions.
        content = [m.group(1)]
        for following in lines[i + 1:]:
            if SECTION_END_RE.match(following.strip()) or (not following.strip() and any(c.strip() for c in content)):
                break
            content.append(following)
        items = [re.sub(r"^(?:[-*+]|\d+[.)])\s+", "", c.strip()).strip("_* ") for c in content]
        return [c for c in items if c]
    return None


def batch_key(ref, prefix):
    """The batch key of a branch `<prefix><key>`, or None when `ref` is not a batch branch (or batches are off)."""
    if prefix and isinstance(ref, str) and ref.startswith(prefix) and len(ref) > len(prefix):
        return ref[len(prefix):]
    return None


def check_slices(http, repo, branch):
    """(state, detail) of the batch PR's slices: none may still be open against its branch."""
    try:
        slices = paged(http, f"/repos/{repo}/pulls?state=open&base={urllib.parse.quote(branch, safe='')}"
                             f"&per_page={PER_PAGE}")
    except FetchError as e:
        return UNCHECKED, str(e)
    if slices:
        return MISSING, (f"{len(slices)} still open: " + ", ".join(f"#{p.get('number', '?')}" for p in slices)
                         + "; merge or retarget them first (an open slice would be retargeted to the base, unreviewed)")
    return OK, ""


def check_questions(body, comments):
    """(state, detail), or None when the project has no report with an `Open questions` section."""
    reports = [c for c in comments if REPORT_MARKER in (c.get("body") or "")]
    if reports:
        latest = sorted(reports, key=lambda c: c.get("created_at") or "")[-1]
        found, where = open_questions(latest.get("body") or ""), "latest report comment"
        if found is None:
            return MISSING, f"the {where} has no `Open questions` section"
    else:
        found, where = open_questions(body), "PR body"
        if found is None:
            return None
    if all(NONE_RE.match(item) for item in found):
        return OK, where
    return MISSING, f"{len(found)} unanswered in the {where}: {found[0][:80]}"


def check_body(body, lines, ledger):
    """(state, detail) of the lines the project requires in the PR body, or None if it requires none."""
    if not lines and not ledger:
        return None
    text = COMMENT_RE.sub("", body)
    gaps = []
    if "issue" in lines and not (issue_line.linked(text) or issue_line.direct_pr(text)):
        gaps.append("Closes/Refs #n (or Direct-PR:)")
    if "claim" in lines and not CLAIM_RE.search(text):
        gaps.append("Claim:")
    if "models" in lines:
        m = MODELS_RE.search(text)
        names = [re.sub(r"\s+", " ", re.sub(r"\(.*?\)", "", g)).strip().lower() for g in m.groups()] if m else []
        if not m or any(n.strip("…. ") in ("", "tbd", "?") for n in names):
            gaps.append("Author model: … · reviewer: … (both models named)")
        elif names[0] == names[1]:
            gaps.append("Author model and reviewer model must differ")
    docs_scope = text
    if ledger:
        m = LEDGER_RE.search(text)
        if not m:
            gaps.append("### Ledger section")
        docs_scope = text[m.end():] if m else ""
    if "docs" in lines or ledger:
        docs = DOCS_RE.search(docs_scope)
        where = " in ### Ledger" if ledger else ""
        if not docs:
            gaps.append(f"Docs:{where}")
        elif DOCS_NONE_RE.match(docs.group(1).strip()):
            gaps.append("Docs: none without a (reason)")
    return (MISSING, "lacks " + ", ".join(gaps)) if gaps else (OK, "")


def load_config(path):
    """(merge_gate settings, ledger on). A missing file means the defaults; an unreadable one raises ValueError."""
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        data = {}
    except (OSError, ValueError) as e:
        raise ValueError(f"{path}: {e}") from None
    if not isinstance(data, dict):
        raise ValueError(f"{path}: a JSON object was expected")
    gate = dict(DEFAULTS)
    gate.update(data.get("merge_gate") or {})
    # Off unless `batches.enabled` is literally true: any other value (missing, false, "false", not an object) leaves
    # the gate as it was before batches existed; only a bad prefix of an enabled batch setting is an error.
    batches = data.get("batches")
    gate["batch_prefix"] = None
    if isinstance(batches, dict) and batches.get("enabled") is True:
        prefix = batches.get("prefix", "batch/")
        if not isinstance(prefix, str) or not prefix.strip():
            raise ValueError(f"{path}: `batches.prefix` must be a non-empty string")
        gate["batch_prefix"] = prefix.strip()
    if gate.get("merge_method") not in (None, "merge", "squash", "rebase"):
        raise ValueError(f"{path}: `merge_gate.merge_method` must be merge, squash or rebase")
    return gate, bool((data.get("ledger") or {}).get("enabled"))


def evaluate(http, repo, number, gate, ledger, merged=False, ignore=()):
    """(head sha, [(state, label, detail)], override (login, reason) or None, [ignored overrides]); raises FetchError
    when the PR itself cannot be read. `merged`: the PR was merged; the lines about an open PR are left out."""
    pull = http(f"/repos/{repo}/pulls/{number}")
    if not isinstance(pull, dict) or not (pull.get("head") or {}).get("sha"):
        raise FetchError(f"/repos/{repo}/pulls/{number}: not a pull request")
    sha = pull["head"]["sha"]
    rows = []

    def add(label, result):
        if result is not None:
            rows.append((result[0], label, result[1]))

    if not merged:
        is_open = pull.get("state") == "open" and not pull.get("merged")
        add("PR open", (OK, "") if is_open else (MISSING, "already merged" if pull.get("merged") else "closed"))
        add("not a draft", (MISSING, "the PR is a draft") if pull.get("draft") else (OK, ""))
        mergeable = pull.get("mergeable")
        add("mergeable", (OK, "") if mergeable is True else
            (UNCHECKED, "GitHub is still computing it; run again in a few seconds") if mergeable is None else
            (MISSING, f"mergeable_state: {pull.get('mergeable_state')}"))
    elif not pull.get("merged"):
        add("PR merged", (MISSING, "not merged"))
    commits_cache = []

    def pr_commits():
        if not commits_cache:
            commits_cache.append(paged(http, f"/repos/{repo}/pulls/{number}/commits?per_page={PER_PAGE}"))
        return commits_cache[0]
    add(f"CI green on head {sha[:7]}", check_ci(http, repo, sha, ignore))

    comments = []   # stays empty when they cannot be read: no override is then taken into account
    read_permission = permission_reader(http, repo)
    verdicts_ignored = []
    try:
        reviews = paged(http, f"/repos/{repo}/pulls/{number}/reviews?per_page={PER_PAGE}")
        comments = paged(http, f"/repos/{repo}/issues/{number}/comments?per_page={PER_PAGE}")
    except FetchError as e:
        add("adversarial review APPROVED on the head", (UNCHECKED, str(e)))
        add("no open question in the report", (UNCHECKED, str(e)))
    else:
        login = lambda x: (x.get("user") or {}).get("login")   # noqa: E731
        is_verdict = lambda body: any(m.group(1) == "Adversarial" for m in flow.verdict_matches(body))   # noqa: E731
        entries = [(r["submitted_at"], login(r), r.get("body") or "") for r in reviews if r.get("submitted_at")]
        entries += [(c.get("created_at") or "", login(c), c.get("body") or "") for c in comments]
        kept, why, unread = by_author([e for e in entries if is_verdict(e[2])], read_permission, gate)
        verdicts_ignored += [f"verdict ignored: {w}" for w in why]
        items = [(body, at) for at, body in kept]
        def after(approved, body):
            try:
                return after_approval(http, repo, pull, pr_commits(), approved, body, gate)
            except FetchError as e:
                return False, f"commits after it unreadable ({e})"
        approval = check_approval(items, sha, after)
        if unread_wins(unread, kept):
            approval = (UNCHECKED, "the latest verdict's author permission is unreadable")
        bypass = gate.get("bypass_label")
        if bypass and bypass in _labels(pull) and approval[0] == MISSING and approval[1] == NO_VERDICT:
            try:
                approval = check_bypass(http, repo, dict(pull, number=number), gate)
            except FetchError as e:
                approval = (UNCHECKED, f"label {bypass}: changed files unreadable ({e})")
        slice_of = batch_key((pull.get("base") or {}).get("ref"), gate.get("batch_prefix"))
        if slice_of and approval[0] == MISSING and approval[1] == NO_VERDICT:
            approval = (OK, f"slice of batch {slice_of}: the intent review is given once, on the batch PR")
        add("adversarial review APPROVED on the head", approval)
        reports = [(c.get("created_at") or "", login(c), c) for c in comments if REPORT_MARKER in (c.get("body") or "")]
        kept, why, unread = by_author(reports, read_permission, gate)
        verdicts_ignored += [f"report ignored: {w}" for w in why]
        add("no open question in the report",
            (UNCHECKED, "the latest report's author permission is unreadable") if unread_wins(unread, kept) else
            check_questions(pull.get("body") or "", [c for _, c in kept]))

    add("no open review thread", check_threads(http, repo, number, pull))

    head_ref = (pull.get("head") or {}).get("ref")
    if batch_key(head_ref, gate.get("batch_prefix")) and not batch_key((pull.get("base") or {}).get("ref"),
                                                                       gate.get("batch_prefix")):
        add(f"no open slice into {head_ref}", check_slices(http, repo, head_ref))

    labels = _labels(pull)
    required = [lb for lb in gate.get("required_labels") or [] if lb not in labels]
    if gate.get("required_labels"):
        add("required labels present", (MISSING, "lacks " + ", ".join(required)) if required else (OK, ""))
    if gate.get("security_labels"):
        found = [lb for lb in labels if lb in gate["security_labels"]]
        add("no security label", (MISSING, f"{', '.join(found)}: blocks until the operator decides")
            if found else (OK, ""))
    add("PR body lines", check_body(pull.get("body") or "", gate.get("body_lines") or [], ledger))

    override, ignored = None, []
    comments_ = comments
    if any(OVERRIDE_RE.match(((c.get("body") or "").strip().splitlines() or [""])[0].strip()) for c in comments_):
        override, ignored = find_override(http, repo, comments_, sha, gate, read_permission)
    return sha, rows, override, verdicts_ignored + [f"override ignored: {w}" for w in ignored]


def run(argv=None, http=None, env=None, out=sys.stdout):
    env = os.environ if env is None else env
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("pr", type=int)
    ap.add_argument("--repo", default=env.get("GITHUB_REPOSITORY"))
    ap.add_argument("--config", default=".harness/config.json")
    ap.add_argument("--ignore-check", action="append", default=[], metavar="NAME",
                    help="leave out the check run named exactly NAME (the gate's own job); repeatable")
    ap.add_argument("--merged", action="store_true",
                    help="the PR was merged: check what was merged (the gate's workflow records a merge without it)")
    a = ap.parse_args(argv)

    def say(text):
        print(text, file=out)

    def cannot(reason):
        say(f"⚠ could not check PR #{a.pr}: {reason}. Never merge on this answer.")
        return EXIT_COULD_NOT_CHECK

    try:
        gate, ledger = load_config(a.config)
    except ValueError as e:
        return cannot(f"config unreadable ({e})")
    token = env.get("GH_TOKEN") or env.get("GITHUB_TOKEN")
    if not token:
        return cannot("no token (GH_TOKEN or GITHUB_TOKEN)")
    if not a.repo or "/" not in a.repo:
        return cannot("no repository (--repo owner/name or GITHUB_REPOSITORY)")
    try:
        sha, rows, override, ignored = evaluate(http or github(token), a.repo, a.pr, gate, ledger, merged=a.merged,
                                                 ignore=a.ignore_check)
    except FetchError as e:
        return cannot(str(e))
    say(f"Merge gate of {a.repo}#{a.pr}, head {sha}")
    for state, label, detail in rows:
        say(f"{state:<9} {label}" + (f": {detail}" if detail else ""))
    for why in ignored:
        say(f"note      {why}")
    if any(r[0] == OK and r[2].startswith("review bypassed (label") for r in rows):
        # One line of its own, read by the gate's workflow to record the bypass on the PR (#234)
        say("bypass    review bypassed by label: the gate's workflow records it on the PR; without that job, say so on the PR")
    missing = sum(1 for r in rows if r[0] == MISSING)
    unchecked = sum(1 for r in rows if r[0] == UNCHECKED)
    if override and (missing or unchecked):
        say(f"✔ may merge, overridden by @{override[0]}: {override[1]} (head {sha[:7]}; the lines above stay on "
            f"record). Expected head {sha} (gh pr merge {a.pr} --match-head-commit {sha})")
        return EXIT_MAY_MERGE
    waiting = [r for r in rows if r[0] == MISSING and r[1].startswith("CI green") and r[2].startswith("not finished")]
    if missing == 1 and waiting and not unchecked:
        say("… waiting: only CI is still running on this head; run the gate again when it is done")
        return EXIT_WAITING
    if missing:
        say(f"✘ not ready: {missing} missing" + (f", {unchecked} unchecked" if unchecked else ""))
        return EXIT_NOT_READY
    if unchecked:
        say(f"⚠ could not check: {unchecked} line(s) unchecked. Never merge on this answer.")
        return EXIT_COULD_NOT_CHECK
    say(f"✔ may merge: expected head {sha} (gh pr merge {a.pr} --match-head-commit {sha}; without GraphQL: gh api -X "
        f"PUT repos/{a.repo}/pulls/{a.pr}/merge -f merge_method={gate.get('merge_method') or 'MERGE_METHOD'} "
        f"-f sha={sha})")
    return EXIT_MAY_MERGE


if __name__ == "__main__":
    sys.exit(run())
