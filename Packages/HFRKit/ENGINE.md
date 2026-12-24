# HFRKit engine: version, scope and drift

HFRKit is shared by two apps that started from the same commit, `fork-base` (`b1655a1`): HFR β
([francoisgn/ios-app_swift_HFR](https://github.com/francoisgn/ios-app_swift_HFR), the **upstream**, source of truth)
and Super HFR+ ([ezzz/HFRnow](https://github.com/ezzz/HFRnow) `dev-swift`, the **downstream**). This file says what is
versioned, how a version is cut, how the downstream takes it (a **backport**) and how the gap between the two (the
**drift**) is tracked. It is the same in both repositories except §Deviations of this repository.

HFR β is the more advanced version (operator, 2026-12-21,
[francoisgn/ios-app_swift_HFR#1097](https://github.com/francoisgn/ios-app_swift_HFR/issues/1097#issuecomment-7914207219)):
a **backport** goes from HFR β to Super HFR+, a **forward-port** from Super HFR+ to HFR β.
Licence rule for both: [ADR 0019](https://github.com/francoisgn/ios-app_swift_HFR/blob/dev-swift/docs/adr/0019-engine-exchange-with-super-hfr.md), §Licence.

## Scope

- **Versioned core**: `HFRParsing`, `HFRNetwork`, `HFRClient`, `HFRModels` (except `Theme/` and `Settings/`),
  `Package.swift`, `Package.resolved`, and the tests and fixtures of these paths.
- **Local, not versioned, each app's own**: `HFRModels/Theme/`, `HFRModels/Settings/`, all of `HFRStorage/` (settings,
  syncs, small stores: the app's state, not HFR's protocol) and their tests. Each repository does what it wants there;
  it is never drift.
- The exact paths are in [`engine.json`](engine.json) (`core`, `local`; the longest matching entry wins), read by
  `scripts/hfrkit-drift.py`. `meta` lists the files of this convention (`VERSION`, this file, the changelog, the
  version constant and its test), which are neither compared nor need a changelog line.

## Version

- SemVer `MAJOR.MINOR.PATCH` of the **core** only:
  - **MAJOR**: a `public` symbol removed or renamed, a signature changed, a new case in a `public` enum a client
    switches over, or a persisted format the previous version cannot read;
  - **MINOR**: a new `public` API, or a new HFR behaviour (route, field, flow);
  - **PATCH**: a fix with no API change.
- **One source**: [`VERSION`](VERSION), one line `X.Y.Z`. `engine.json`'s `version` repeats it (the check compares
  them).
- **One constant**: `HFRKitVersion.current` in `HFRModels`, for the app to show (À propos, diagnostics, a forum answer:
  « moteur Swift HFRKit X.Y.Z »; no screen reads it yet). `HFRKitVersionTests` fails when it differs from `VERSION`.
- **Tag**: `hfrkit-vX.Y.Z`, on the upstream `dev-swift` commit that carries the version, set by the operator. A version
  exists only once it is tagged upstream.
- **First versions**: `0.9.0` is the core at `fork-base` (`b1655a1`), a commit both histories hold, so the same tag can
  live on both sides; `1.0.0` is the upstream `dev-swift` core when this convention merged.

## Changelog

[`CHANGELOG.md`](CHANGELOG.md), [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), with an `## [Unreleased]`
section. Each entry: `- <sentence> (#PR, upstream)`, plus `— persisted format` when it changes one. Upstream, a PR
that touches a core file (Markdown aside) without adding a `- ` entry under `## [Unreleased]` fails `hfrkit-drift.py
check` (the `Docs consistency` job), and so does a new path under `Sources/` or `Tests/` that `engine.json` does not
classify. A Dependabot bump of `Package.swift` cannot add its line: the release PR adds it.

## Declared deviations (the legitimate drift)

`engine.json` of each repository holds `version`, the core version this repository **claims**, and `deviations`, a list
of `{ "path", "kind": "removed" | "modified" | "added", "reason", "ref" }` (a directory path covers what is below it).
A core path that differs from the claimed tag **and** is not declared is **drift**, to be handled. A backport never
brings back a declared deviation.

## Flows

| Case | Where | How |
|---|---|---|
| Engine change | upstream first, always | a normal PR + an `Unreleased` line |
| Release | upstream | PR `chore(hfrkit): release X.Y.Z`: `VERSION`, `engine.json`, the constant, `Unreleased` → `[X.Y.Z] - date`; then the operator tags |
| Backport | downstream | one PR per tagged version, titled `[SwiftHFR] HFRKit X.Y.Z backport`: core only, declared deviations kept; `VERSION`, `engine.json` `version` and `HFRKitVersion.current` move to `X.Y.Z`, with the changelog and this file (its last section excepted). From outside the package it takes only the test support of a core capture, without which the downstream's checks fail (`tooling/fixtures/`: the `corpus.d` entry, the anonymizer rule and its test). No `App/` or local file, except the adaptation a MAJOR change forces for the app, the local modules and their tests to compile (e.g. a new enum case, a removed or renamed symbol, a changed signature), with the test of that adaptation, listed in the PR, with no other behaviour change |
| Engine fix born downstream | downstream → upstream | an upstream issue `HFRKit: forward-port <subject>` with the link; the fix enters an upstream version, then comes back by backport. Never two different cores under one number |
| Product removal downstream on a core path | downstream | a `deviations` line in the same PR |

## Tracking

- `python3 scripts/hfrkit-drift.py check --base <ref>` (upstream only): a core change needs a changelog line; `VERSION`
  is `X.Y.Z` and equals `engine.json`'s `version`.
- `python3 scripts/hfrkit-drift.py report --downstream <ref> [--upstream <ref|tag>]`: compares the downstream core,
  file by file, with the tag it claims and prints Markdown: `ok`, `declared`, `drift` (a deviation of another kind than
  declared included), `unclassified`, `local`, and the stale deviations (declared, but the file matches again).
- One umbrella issue on each side, `HFRKit: engine sync`: claimed version, last report, pending backports; updated at
  every release and backport.

## Routine

The upstream's agent does steps 1 to 3 (the tag is the operator's; what it posts on the downstream follows AGENTS.md §0);
the backport itself is the downstream's, when that project wants it (operator, 2026-12-24). Nothing upstream waits for it.

1. An engine PR upstream adds an `Unreleased` line (the check enforces it).
2. When it is worth a version: the release PR, then the operator's tag.
3. Fetch the downstream into the upstream clone
   (`git fetch https://github.com/ezzz/HFRnow.git dev-swift:refs/remotes/ezzz/dev-swift`), then
   `python3 scripts/hfrkit-drift.py report --upstream hfrkit-vX.Y.Z --downstream ezzz/dev-swift`.
   - The downstream claims an older version (`drift` is then that version's own diff): one issue there, `[SwiftHFR] HFRKit
     X.Y.Z backport`, with the tag, the changelog section, the `App/` adaptation a MAJOR change forces and this report.
     The downstream's agent takes it.
   - The downstream claims `X.Y.Z` and `drift` > 0: a forward-port issue upstream, or a `deviations` line downstream.
   - Update both umbrella issues.
4. A product removal downstream on the core: a `deviations` line, in the same PR.

## Deviations of this repository

This is the downstream. `engine.json` claims the version in `VERSION` and lists its deviations from it; the first ones
come from the parity reset of 2026-12 (ezzz/HFRnow#1921, ezzz/HFRnow#1923): the rehost retention removed (upload
limits, lifetime, delete link) and comments that cited a spec or feature this repository no longer has. A backport keeps them as they are here.
`scripts/hfrkit-drift.py` lives in the upstream only: run `report` there.
