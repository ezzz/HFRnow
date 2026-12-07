# Lessons table

Self-review against this table before every PR and every review fix. Extend it after every review round (REVIEW-ROUNDS.md step 9).
Seeded from a previous multi-agent project, filtered for SwiftHFR.

| # | Lesson | Source |
|---|---|---|
| 1 | Every public type/function added or touched has a one-line doc comment | seed |
| 2 | A test fails without the change and cannot pass trivially | seed |
| 3 | Docs, PR description and specs match the code exactly; no docs for unreleased behaviour | seed |
| 4 | No needless copies of large data (HTML pages, images); state behaviour at limits (memory, disk, huge topics) | seed |
| 5 | Every failure path reports something actionable; async results refresh the UI | seed |
| 6 | Identifiers are unique and outside other namespaces | seed |
| 7 | Every entry point stays consistent (menu, button, gesture, shortcut, deep link) | seed |
| 8 | No ignored errors on file-system/keychain/permission calls; races considered | seed |
| 9 | A matching/ordering fix covers both orders and every combination, not only the reported one | seed |
| 10 | Measure a performance claim before reporting or fixing it | seed |
| 11 | A guard covers every path that acts, not only the obvious one | seed |
| 12 | Tracking docs (LOTS, HFR-PROTOCOL, ADR) updated in the same commit as the change | seed |
| 13 | Tests check the action's own result, not the last notification/state change (another one can replace it) | seed |
| 14 | After a merge with conflicts, review the whole conflicted file against both parents | seed |
| 15 | A scripted edit is verified by reading the diff line by line, not only by the script's own check | seed |
| 16 | Re-check head SHA and checks right before publishing a status | seed |
| 17 | HFR facts (URL, field, cookie, selector) cite a legacy file:line or a fixture | SwiftHFR |
| 18 | Fixtures and logs contain no real pseudo, cookie, token or private content | SwiftHFR |
| 19 | Every "depends on" between lots respects module direction; a flow that parses then submits belongs to `HFRClient`. Enforced by `scripts/check-lot-deps.py` in CI | LOT-000 reviews (Fable F1, CodeRabbit) |
| 20 | A `\|` inside a code span in a Markdown table must be escaped, or the row breaks. Enforced by markdownlint (MD056) in CI | LOT-000 CodeRabbit |
| 21 | SwiftLint is not installed in cloud sessions: before pushing, check line length (≤ 140), `String(decoding:)` (flagged by `optional_data_string_conversion`), identifier length, `inclusive_language` (e.g. no `blacklist` identifiers; the wire key may keep it), `vertical_whitespace` (one empty line), `type_body_length` (250 lines) and `cyclomatic_complexity` (10 per function) | wave 1 (C1, C2); LOT-034 |
| 22 | On Linux, `Date.description` crashes on non-finite dates: never let a test print a value holding one | wave 1 (C1) |
| 23 | After late edits, check `git ls-files` (tracked changes), not only untracked files, before pushing | wave 1 (C1) |
| 24 | swift-corelibs-foundation ignores `timeoutInterval` and per-task redirect delegates, and `URLProtocol` cannot redirect: enforce deadlines yourself and test redirects against a loopback server | wave 1 (C2) |
| 25 | A test socket server must be closed by the thread that owns it, otherwise its file descriptor number can be reused by another server | wave 1 (C2) |
| 26 | Parse HTML with `SwiftSoup.parseHTML`, never `parse`: `parse` switches to the XML parser when a page starts with `<?xml` | wave 1 (C4) |
| 27 | SwiftLint runs locally from its Linux release binary (or builds from source in ~10 min): lint before pushing instead of spending a CI round | wave 1–2 (C4, C3b) |
| 28 | `URL.cachesDirectory` does not exist on Linux, and `FileManager.replaceItemAt` fails there: use explicit paths and `rename(2)` for atomic writes | wave 2 (C3a, C3b) |
| 29 | Never let file deletion follow symlinks: validate every path component from the root, refuse symlinked roots, areas and entries | wave 2 (C3a, CodeRabbit) |
| 30 | On Linux, `URLSession` carries the cookies it added onto a followed redirect, whatever the new host: account sessions refuse redirects that leave the allowed hosts | wave 2 (C2c, Fable) |
| 31 | Keep other clients' JSON numbers as written (lexeme or Decimal), never through `Double`: preserved data must round-trip byte-exact | wave 2 (Fable on LOT-062) |
| 32 | Header-name checks (in code and in tests) must trim and lowercase names, or `" Cookie"` slips through | wave 2 (C2c) |
| 33 | An anonymizer's position list is checked by an independent verifier (other parser, other patterns) and by a grep of names harvested from the **raw** files; the list that produced the output never vouches for it. Tests isolate one position each (a name also caught elsewhere hides a missing selector) | PR #38 Fable review (LOT-001) |
| 34 | Patterns over attribute values are quote-aware: a raw `'` inside a double-quoted value ended two "independent" regexes at the same place | LOT-001 v2 fix round |
| 35 | Before starting a parser lot, check **both** inputs exist: the captures it reads **and** a legacy-oracle exporter that covers it (ADR 0004). Fixtures alone are not a requirement met | wave 3 (CodeRabbit on #45, LOT-025) |
| 36 | A capture checklist row skipped or "dropped" by the capture session is a gap to send back to it, not a cue to hand-build the page in the cloud | wave 3 (R33/R56, LOT-026/027) |
| 37 | A URL extracted from a page and then requested with the session must be checked for scheme **and** host: an explicit `http://host:80/` passes a host-only check | wave 3 (CodeRabbit on #45, CWE-319) |
| 38 | Read the capture before designing states: the checklist expected poll results for anonymous visitors, the page shows the voting form | wave 3 (C5, LOT-026) |
| 39 | Redaction rules decide by position (DOM cell), never by what the content looks like: a "keep digits, they are page numbers" rule kept digit-only MP subjects. A derived form of a name (URL slug) follows the source's own transformation, measured on real pairs (HFR keeps 3 title words, so a name can appear by one word) | LOT-001 corpus fix round (CodeRabbit); slug rule measured in HFR-PROTOCOL.md §6 "Topic slug" (R04, R05a, R05b, R06, R07, R09, R27-list, R50b) |
| 40 | Stacked PRs that share one generated file (e.g. `hfrnow.patch`) are merged in order with merge commits, never rebased or force-pushed; after a squash merge of the lower PR, merge master into the next branch and keep that branch's own version of the shared file | LOT-002..004 merges |
| 41 | Bot review rounds on docs-heavy PRs: batch the fixes, reply to and resolve every thread (master requires resolved conversations), and merge once required checks are green **and** the operator has approved merging (AGENTS.md §0) | LOT-002..004 CodeRabbit rounds |
| 42 | Parallel lots that append to the same shared doc section (HFR-PROTOCOL §6c) conflict on every merge: create the shared heading first, each lot adds only its own `###` subsection, and the orchestrator resolves by keeping all subsections | wave 4 (#45, #52, #53, #55, #59) |
| 43 | A link a parser returns that the app may follow with the session (actions, pager, lists) is restricted to the forum origin (`HFRURL.forumRelativePath`); member-supplied links (websites) stay external and are documented as never requested with the session | wave 4 (Fable on #55, orchestrator on #53, #59) |
| 44 | "Not found" must stay distinguishable from "could not read": a page whose rows all fail, or a login wall on a URL that always has a body, throws instead of returning an empty list | wave 4 (Fable on #55, orchestrator on #53) |
| 45 | Green CI is not a merge criterion on its own: a UI-first PR (ezzz/HFRnow#5–#6) compiled, yet dropped user settings, broke `[code]` fonts and replaced a just-finished navigation. Require a spec, tests, a rebase on the current base and a review by someone other than the author | Review of Bybifok's PRs, 2026-10-26 |
| 46 | Before calling something "already fixed", "done" or "a duplicate", check current `dev-swift` and the latest comments: a report can be older than the last merge, and reporters reopen with new cases | wave 4 (stale Mac report on LOT-005/027); other project's harness |
| 47 | At every check-in, re-read reviews, CI and **all** open threads on our PRs: bots post late threads after a PR looked ready | wave 4 (late CodeRabbit threads on #45, #52, #55, #59); other project's harness |
| 48 | Background work (draft autosave, MP polling, offline saves) goes through the normal code path, so its side effects run, and never lands in the middle of a user interaction | other project's harness, for Phase 4 |
| 49 | Code that runs on every frame, render or loop iteration (SwiftUI `body`, scroll and change handlers) skips per-item work and side effects on empty input; the view still shows its empty, loading or error state | other project's harness, for Phase 4 |
| 50 | A Swift Testing test that cancels its own task is reported as *cancelled*, neither passed nor failed: drive cancellation through a child `Task` and await its value | wave 1 (LOT-043) |
| 51 | An oracle computed with one settings combination hides what that setting changed (legacy embedded video links as iframes, text included): set those items aside explicitly on our side **and** count them against the oracle's, never skip them silently | LOT-034 (Fable) |
| 52 | A lot that adds facts legacy never computed differential-tests the legacy-derivable subset from the existing oracle output and checks the new facts against captures; it does not wait for a new exporter | wave 5 (LOT-032) |
| 53 | A `@Test(arguments:)` array of string literals joined with `+` can exceed the type-checker time limit and fail the whole test target (with a wall of output): write the literals out in full, pipe `swift test` through `grep` | LOT-095 |
| 54 | On the Mac, an app test that fails makes `xcodebuild test` run `simctl diagnose` for up to 10 minutes; for mutation runs, filter with the full Swift Testing name (`Suite/test()`, a filter without `()` runs nothing) and check the run reports tests executed | LOT-084 |
| 55 | A value read from an answer and written back into a shared session (a token, a cookie) is a compare-and-set against what the session held when the request left, in one actor turn: a login or refresh adopted meanwhile is fresher | #308 (Fable on LOT-051) |
| 56 | A test of a host or cookie hazard must fail without any network path: assert the policy itself (`hosts`, the probe's seed), never a local refusal that the mutation under test removes, which then sends the request for real | #320 (a mutation run sent one GET `/` to the forum with a fake `md_user`) |
| 57 | A local mark set by a user action (read, removed, hidden) is dropped only by a load that **started after** it: a reload already in flight brings a page from before the action. Test the row action on the state the parser really gives that list | LOT-125 (Fable round 1) |
| 58 | A worktree under `/private/tmp` (a session scratchpad) loses files macOS has not read for three days, dotfiles included: stage explicit paths, never `git add -A <dir>`, and read `git diff --cached --stat` for deletions before every commit | LOT-172 (a commit deleted 50 files; restored in the next one) |
| 59 | A script that updates a branch from a second worktree moves that branch under any checkout that has it checked out. Plain `git fetch origin b:b`, `git switch b` and a merge or reset there are refused by git; `git update-ref refs/heads/b`, `git fetch --update-head-ok` and `--ignore-other-worktrees` are not. The moved checkout's working tree and index then disagree with its `HEAD`. Keep a checkout that such scripts update from other worktrees **detached** (`git switch --detach`), and let only one worktree own a branch | #773, 2026-11-10 |
| 60 | A "case list covers the map" test only covers the folders its author listed: 17 of 195 oracles (whole folders such as `M2-writes`, `LOT-003-settings`) were read by no test. Opening is not comparing either: a suite that reads every file of a folder (the link router) hides the rest. Own every oracle in one test that ties each map case to the case list a suite compares (`OracleOwnershipTests`, LOT-070 gate A), and use `strace -e trace=openat` only as a second measure | LOT-070 (Fable rounds 1-2) |
| 61 | Before writing a behaviour, `git grep` for the one that already does it, and call it. A fix made to one copy is made in the shared code or in every copy, in the same PR: name the copies you checked in the PR description. A difference between two copies carries a comment with its reason, or it is drift | #836 (15 families; #1089, #1154, #1162, #1152 and #1439 each fixed or wrote one copy of several); operator decision of 2026-11-30 |
