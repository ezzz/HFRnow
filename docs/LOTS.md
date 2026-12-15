# Migration lots

The **plan** of the migration: scope, module, dependencies, model routing and priority of every lot, each linked to its issue on ezzz/HFRnow. Rules: [AGENTS.md §5](../AGENTS.md#5-the-migration-loop-one-lot).
Live state (claim, owner, status, PRs, blockers) is on the issues, never here ([ORCHESTRATION](agents/ORCHESTRATION.md#claims)): [open lot issues](https://github.com/ezzz/HFRnow/issues?q=is%3Aissue+is%3Aopen+label%3A%22type%3A+lot%22). The issues of `francoisgn/ios-app_SwiftHFR` (the mirror) are **frozen history**, linked from each lot issue; never claim, comment on or close them.
Lots come from the [Phase 1 audit](audit/README.md); the "Audit" column maps each lot to the audit proposals it merges.

- **Claim** a lot with a `/claim <session-id>` comment on its issue, **before** writing code (an orchestrator claims for the sessions it launches). Check first that the issue is `status: ready` and not `status: claimed`, `status: blocked`, `status: on-hold` or `status: needs-decision`. The PR that does the work says `LOT-XXX`, `Closes #N` (a partial PR: `Refs #N` and what is left) and, on its own line, `Claim: <session-id>` ([AGENTS.md §8](../AGENTS.md#8-git-and-pr-workflow)).
- **New lot**: an issue (`type: lot`, `### Summary` first, `status: ready` once its dependencies are done, else `status: blocked` with a `### Blocked by` section naming them, or `status: on-hold` when a decision holds it, such as an M5 lot while M5 is not open: [AGENTS.md §7](../AGENTS.md#7-labels-and-prioritization)), then a PR that adds its row here, linked to that issue, and its spec stub.
- This file changes only when the plan does (a new lot, a changed scope, dependency or routing). Progress on a lot never edits it.

Model column: author → reviewer ([AGENTS.md §6](../AGENTS.md#6-model-routing-which-agent-does-what)).
**Fixtures-free** lots (✱) can start before Phase 2; a lot that lists fixtures in its spec still cannot *close* without them.
**Critical path** (★): LOT-001 → 002 → 022 → 023 → 038 → 052 (longest chain). Highest-risk chain for reading topics: 003 → 030 → 034.

## Phase 1 — audit

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-000 | Audit the legacy engine, split into lots | docs | difficult | Opus → Fable | — | all | — | [#37](https://github.com/ezzz/HFRnow/issues/37) |

## Phase 2 — fixtures and oracle

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-001 ★ | Prerequisite: legacy app builds and runs on the Mac (Carthage, Xcode). Fixture capture kit + anonymizer that decodes obfuscated quote/edit/crypt-link payloads, redacts, re-encodes (test: no decoded fixture contains `hash_check=` or a real pseudo). One merged capture checklist in `docs/FIXTURES.md`, including the open points of HFR-PROTOCOL §7 and research/redface2-comparison §4.4 | tooling | medium | Sonnet → Fable | — | B6, C8, D9, review F7/F8 | — | [#38](https://github.com/ezzz/HFRnow/issues/38) |
| LOT-002 ★ | Oracle exporter: legacy list parsers → JSON | tooling (legacy app) | medium | Sonnet → Fable | 001 | B10 | — | [#39](https://github.com/ezzz/HFRnow/issues/39) |
| LOT-003 | Oracle exporter: legacy topic-page parsing (`LinkItem`, page metadata, actions, `toHTML`) → JSON | tooling (legacy app) | medium | Opus → Fable | 001 | C00 | — | [#40](https://github.com/ezzz/HFRnow/issues/40) |
| LOT-004 | Oracle exporter: forms, write responses, storage formats (synthetic keychain blob, plists, MPStorage JSON) | tooling (legacy app) | medium | Sonnet → Fable | 001 | D9, E fixtures | — | [#41](https://github.com/ezzz/HFRnow/issues/41) |
| LOT-005 | Oracle exporter: small parsers (search redirect, `editprofil` hash/avatar, smiley search, smiley wiki, poll, public profile) → JSON | tooling (legacy app) | medium | Sonnet → Fable | 001 | B8, C07, D9, review F4 | — | [#42](https://github.com/ezzz/HFRnow/issues/42) |

## Phase 3 — engine

LOT-090 to LOT-098 (2026-10-27) and LOT-172 (2026-10-28, [ADR 0013](adr/0013-storage-tiers.md)) are engine lots added for the app phase. They are numbered outside the module-range convention (the free numbers of each range were too few); their Module column is authoritative.

### Models (`HFRModels`)

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-010 ✱ | List models: forums, topics, flags, pagination, search hits, favourites sections | HFRModels | easy | Sonnet → Opus | — | B1 | — | [#43](https://github.com/ezzz/HFRnow/issues/43) |
| LOT-011 ✱ | Topic page & message models, `MessageContent` (normalized HTML, signature, typed images/smileys/links/embeds — the LOT-034 output), `MessageActions`, poll | HFRModels | easy | Sonnet → Opus | — | C01 | — | [#44](https://github.com/ezzz/HFRnow/issues/44) |
| LOT-012 ✱ | Form & write models (`ForumForm`, `HopResponse`, `RehostedImage`, AQ items), bundled smiley catalogue resource | HFRModels | easy | Sonnet → Opus | — | D1, D2, D10 | — | [#45](https://github.com/ezzz/HFRnow/issues/45) |
| LOT-013 ✱ | Account, `StoredCookie` (Codable, never `HTTPCookie`), settings enums, MPStorage document types | HFRModels | easy | Sonnet → Opus | — | E-3, E-6 | — | [#46](https://github.com/ezzz/HFRnow/issues/46) |
| LOT-014 ✱ | Forum catalogue: category id table, URL aliases | HFRModels | trivial | Haiku → Sonnet | 010 | B2 | — | [#47](https://github.com/ezzz/HFRnow/issues/47) |
| LOT-096 | Emoji → smiley suggestion table | HFRModels | easy | Sonnet → Opus | 012 | FEAT-012 | medium | [#188](https://github.com/ezzz/HFRnow/issues/188) |
| LOT-167 | `PageNavigation` exactness flag (exact page count or lower bound), so lists show "Page N" without a fake total; exact per-row page count kept | HFRModels | easy | Sonnet → Opus | 010 | FEAT-003, HFR-PROTOCOL §7b B1 | high | [#279](https://github.com/ezzz/HFRnow/issues/279) |

### Parsing (`HFRParsing`)

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-020 ✱ | Parsing core: selector helpers, HFR dates (Europe/Paris), URL helpers, obfuscated-URL decoder, integer extraction, typed errors | HFRParsing | medium | Opus → Fable | 010, 011 | B3, C02, D4 | — | [#48](https://github.com/ezzz/HFRnow/issues/48) |
| LOT-021 | Forum list (home page) parser (returns all categories; hiding Apple for reviewers is app policy, Q-7) | HFRParsing | medium | Sonnet → Opus | 010, 020, 002 | B4 | — | [#49](https://github.com/ezzz/HFRnow/issues/49) |
| LOT-022 ★ | Topic list parser (forums, MP, search results) — critical path | HFRParsing | difficult | Opus → Fable | 010, 020, 002 | B5 | — | [#50](https://github.com/ezzz/HFRnow/issues/50) |
| LOT-023 ★ | MP list specifics + unread badge (one parser for the 3 legacy variants) | HFRParsing | easy | Sonnet → Opus | 022 | B6, NET-13 | medium | [#51](https://github.com/ezzz/HFRnow/issues/51) |
| LOT-024 | Favourites page parser | HFRParsing | medium | Sonnet → Opus | 022 | B7 | high | [#52](https://github.com/ezzz/HFRnow/issues/52) |
| LOT-025 | Small parsers: search redirect, `editprofil` page (hash, avatar), smiley search results, AQ listing and AQ RSS feed | HFRParsing | easy | Sonnet → Opus | 020, 005 | B8, NET-04, NET-12, D6, D9 | — | [#53](https://github.com/ezzz/HFRnow/issues/53) |
| LOT-026 | Poll parser (vote / results / closed) | HFRParsing | medium | Sonnet → Opus | 011, 020, 005 | B9, C07, D11 | — | [#54](https://github.com/ezzz/HFRnow/issues/54) |
| LOT-027 | User profile page parser (`/hfr/profil-NNN.htm`: fields, avatar, personal smileys) | HFRParsing | medium | Sonnet → Opus | 010, 020, 005 | review F4 | — | [#55](https://github.com/ezzz/HFRnow/issues/55) |
| LOT-028 | AQ listing and AQ RSS feed parsers (the AQ part of LOT-025), HTML entities decoded | HFRParsing | easy | Sonnet → Opus | 020, 012 | D6, B4 | low | [#56](https://github.com/ezzz/HFRnow/issues/56) |
| LOT-030 | Message block extraction — core of the topic page | HFRParsing | difficult | Fable → Opus | 011, 020, 003 | C03 | — | [#57](https://github.com/ezzz/HFRnow/issues/57) |
| LOT-031 | Per-message action links (quote, edit, alert, profile, MP, flag, quoteJS) | HFRParsing | medium | Opus → Fable | 030 | C04 | medium | [#58](https://github.com/ezzz/HFRnow/issues/58) |
| LOT-032 | Quote analysis (authors, nesting) | HFRParsing | medium | Sonnet → Opus | 030 | C05 | medium | [#59](https://github.com/ezzz/HFRnow/issues/59) |
| LOT-033 | Topic page metadata (title, pagination, answer form, hidden fields) | HFRParsing | medium | Sonnet → Opus | 011, 020, 003 | C06 | — | [#60](https://github.com/ezzz/HFRnow/issues/60) |
| LOT-034 | Content normalization (smileys, images, links, signature, code, spoilers) | HFRParsing | difficult | Fable → Opus | 030, ADR 0006 | C08 | high | [#61](https://github.com/ezzz/HFRnow/issues/61) |
| LOT-035 | Video embed detection (fixes the YouTube hour bug) | HFRParsing | easy | Sonnet → Opus | 034 | C09 | low | [#62](https://github.com/ezzz/HFRnow/issues/62) |
| LOT-036 | `hop` form parser (inputs, selects, `content_form` textarea incl. `[quotemsg]` prefill, entity decoding) | HFRParsing | medium | Sonnet → Opus | 012, 020, 004 | D1 | medium | [#63](https://github.com/ezzz/HFRnow/issues/63) |
| LOT-037 | `hop` response classifier (success, rejected, logged out, already alerted) | HFRParsing | medium | Sonnet → Opus | 012, 004 | D2 | medium | [#64](https://github.com/ezzz/HFRnow/issues/64) |
| LOT-038 ★ | MPStorage page parsing (locate the storage MP, read its JSON) | HFRParsing | medium | Sonnet → Opus | 023, 030 | D8 | medium | [#65](https://github.com/ezzz/HFRnow/issues/65) |
| LOT-095 | Inbound link router (HFR URL → route) | HFRParsing | easy | Sonnet → Opus | 020, 014 | FEAT-020 | high | [#187](https://github.com/ezzz/HFRnow/issues/187) |
| LOT-097 | BBCode preview renderer (ADR first) | HFRParsing | difficult | Fable → Opus | 034, 020 | FEAT-013 | medium | [#189](https://github.com/ezzz/HFRnow/issues/189) |

### Network (`HFRNetwork`) — transport, endpoints, sessions, raw fetchers

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-040 ✱ | Transport: protocol + URLSession + mock, form encoding (fixes accent bug), charset decoding, timeouts, typed errors incl. HTTP status | HFRNetwork | easy | Sonnet → Opus | — | NET-01, NET-14 | — | [#66](https://github.com/ezzz/HFRnow/issues/66) |
| LOT-041 ✱ | Endpoint catalogue (typed URL builders) | HFRNetwork | easy | Sonnet → Opus | 040, 014 | NET-02 | — | [#67](https://github.com/ezzz/HFRnow/issues/67) |
| LOT-042 ✱ | Per-account session: isolated cookie jar, `hash_check` with `updateHashCheck(_:)`, multi-quote cookie (exact id match), `StoredCookie` import/export | HFRNetwork | medium | Opus → Fable | 040, 013 | NET-03, C16, D4 | — | [#68](https://github.com/ezzz/HFRnow/issues/68) |
| LOT-045 ✱ | Page fetchers: lists and topic page (final URL after redirects); cookie-less client for prefetch and images, since authenticated topic GETs mark flags read | HFRNetwork | easy | Sonnet → Opus | 041, 042 | NET-08, NET-09 | — | [#71](https://github.com/ezzz/HFRnow/issues/71) |
| LOT-056 | Image hosts: rehost client (key and base URL injected; legacy key reused for now, ADR 0007) + host adapter table (Referer for reho.st, keyless hosts, http-only hosts) | HFRNetwork | easy | Sonnet → Opus | 012 | D10 | medium | [#82](https://github.com/ezzz/HFRnow/issues/82) |
| LOT-098 | Giphy client (search, trending; key and base URL injected) | HFRNetwork | easy | Sonnet → Opus | 040, 071 | legacy parity | medium | [#190](https://github.com/ezzz/HFRnow/issues/190) |

### Flows (`HFRClient`) — fetch → parse → submit → classify ([ADR 0008](adr/0008-hfrclient-orchestration-module.md))

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-043 | Login (validate before replacing cookies) | HFRClient | medium | Opus → Fable | 042, 025 | NET-04 | high | [#69](https://github.com/ezzz/HFRnow/issues/69) |
| LOT-044 | Session health & refresh (expiry detection, cookie merge) | HFRClient | medium | Opus → Fable | 042, 013 | NET-07 | medium | [#70](https://github.com/ezzz/HFRnow/issues/70) |
| LOT-046 | Search: global (meta-refresh flow, banned-word list → refuse with a warning, Q-7) and intra-topic (no-redirect flow) | HFRClient | medium | Sonnet → Opus | 041, 025 | NET-10, NET-11 | medium | [#72](https://github.com/ezzz/HFRnow/issues/72) |
| LOT-047 | MP unread count poll (scheduling stays in the app) | HFRClient | easy | Sonnet → Opus | 023, 045 | NET-13 | medium | [#73](https://github.com/ezzz/HFRnow/issues/73) |
| LOT-048 | Post-form engine: reply, edit, delete (incl. first post = whole topic), new topic, new MP, MP reply — posts as the **selected** account (Q-8); `verifrequet`, browser checkbox semantics, refuses non-BMP characters (Q-3), per-flow success markers, never reports success unless HFR confirmed it | HFRClient | difficult | Opus → Fable | 036, 037, 042 | D3 | medium | [#74](https://github.com/ezzz/HFRnow/issues/74) |
| LOT-049 | Quote engine: quote template GET, `[quotemsg]` selection formatter | HFRClient | medium | Opus → Fable | 048, 031 | D4 | medium | [#75](https://github.com/ezzz/HFRnow/issues/75) |
| LOT-050 | Moderator alert | HFRClient | easy | Sonnet → Opus | 036, 037 | D5 | medium | [#76](https://github.com/ezzz/HFRnow/issues/76) |
| LOT-051 | Topic flags & favourites writes | HFRClient | medium | Opus → Fable | 037, 042 | D7 | medium | [#77](https://github.com/ezzz/HFRnow/issues/77) |
| LOT-052 ★ | MPStorage transport (find, read, create, update; conflict-aware) | HFRClient | difficult | Opus → Fable | 038, 048, 062 | D8 | medium | [#78](https://github.com/ezzz/HFRnow/issues/78) |
| LOT-053 | Smileys: search, wiki | HFRClient | easy | Sonnet → Opus | 025 | NET-12, D9 | low | [#79](https://github.com/ezzz/HFRnow/issues/79) |
| LOT-054 | Poll vote | HFRClient | medium | Opus → Fable | 026, 037 | D11 | medium | [#80](https://github.com/ezzz/HFRnow/issues/80) |
| LOT-055 | AQ client: per-topic check, create, RSS feed + "new since" badge; returns every item with its category (hiding Apple for reviewers is app policy, Q-7) | HFRClient | easy | Sonnet → Opus | 028, 071 | D6 | low | [#81](https://github.com/ezzz/HFRnow/issues/81) |
| LOT-057 | REST browsing client (`rest_api.php`: categories, topics, flag buckets) with HTML fallback | HFRClient | medium | Opus → Fable | 040, 041, 010, 021, 022, 024, 001 | redface2 E1 | medium | [#83](https://github.com/ezzz/HFRnow/issues/83) |
| LOT-168 | Forum list completeness: every HFR sub-forum from the REST sub-forum list, home page first, injection table checked against the capture | HFRClient | easy | Sonnet → Opus | 057, 021 | B4 (completeness) | low | [#286](https://github.com/ezzz/HFRnow/issues/286) |
| LOT-058 | MP actions: mark unread, group MP members, MP quote | HFRClient | easy | Sonnet → Opus | 042, 045, 036 | redface2 E6, E8, E9 | low | [#84](https://github.com/ezzz/HFRnow/issues/84) |
| LOT-092 | Check-updates flow (MPs and flags) | HFRClient | medium | Sonnet → Opus | 047, 024, 037, 045 | FEAT-005, FEAT-001 | medium | [#184](https://github.com/ezzz/HFRnow/issues/184) |
| LOT-093 | Filtered-posts flow (posts quoted N times, whitelisted authors) | HFRClient | medium | Sonnet → Opus | 030, 032, 045 | legacy parity | medium | [#185](https://github.com/ezzz/HFRnow/issues/185) |
| LOT-094 | MP thread delete | HFRClient | easy | Opus → Fable | 037, 041, 042 | legacy parity | medium | [#186](https://github.com/ezzz/HFRnow/issues/186) |

### Storage (`HFRStorage`)

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-060 ✱ | Settings catalogue & store (legacy key names kept) | HFRStorage | easy | Sonnet → Opus | 013 | E-1 | — | [#85](https://github.com/ezzz/HFRnow/issues/85) |
| LOT-061 ✱ | Blacklist / whitelist store (never overwrite with empty) | HFRStorage | medium | Sonnet → Opus | 013 | E-2 | — | [#86](https://github.com/ezzz/HFRnow/issues/86) |
| LOT-062 ✱ | MPStorage document codec & merge (incl. `mpFlags` for MP list decoration) — pure value logic, usable by `HFRClient` | HFRModels | medium | Opus → Fable | 013 | E-3 | — | [#87](https://github.com/ezzz/HFRnow/issues/87) |
| LOT-063 ✱ | Drafts per context | HFRStorage | easy | Sonnet → Opus | 013 | E-4, D12 | — | [#88](https://github.com/ezzz/HFRnow/issues/88) |
| LOT-064 | Small stores: super-favourites, favourites layout, smiley favourites, histories | HFRStorage | medium | Sonnet → Opus | 013, 004 | E-5 | medium | [#89](https://github.com/ezzz/HFRnow/issues/89) |
| LOT-065 ✱ | Account & credential store: protocol + in-memory/file (Linux) + Keychain under `#if canImport(Security)`, versioned envelope | HFRStorage | difficult | Opus → Fable | 013 | E-6, NET-05 | — | [#90](https://github.com/ezzz/HFRnow/issues/90) |
| LOT-066 ✱ | Caches: avatars, temporary files, eviction | HFRStorage | easy | Sonnet → Opus | — | E-8, C17 | — | [#91](https://github.com/ezzz/HFRnow/issues/91) |
| LOT-067 | Legacy data import on update (accounts, lists, settings, drafts, smiley favourites, layout), idempotent, never deletes the source; also removes the legacy app caches on first launch (e.g. `Caches/cache/topic-*.htm`) | HFRStorage | difficult | Opus → Fable | 060, 061, 064, 065, 004 | E-7, NET-06 | medium | [#92](https://github.com/ezzz/HFRnow/issues/92) |
| LOT-068 | Offline reading: save topics/pages for reading without network, list and evict them (Q-5) | HFRStorage | medium | Sonnet → Opus | 011, 066 | E-8, `OfflineStorage.m` | medium | [#93](https://github.com/ezzz/HFRnow/issues/93) |
| LOT-090 | Reading-position store (device store; the fine position is also mirrored to iCloud KVS by LOT-172, ADR 0013 Q13) | HFRStorage | easy | Sonnet → Opus | 013 | FEAT-001, FEAT-007, FEAT-015 | medium | [#182](https://github.com/ezzz/HFRnow/issues/182) |
| LOT-091 | Notification ledger (already-notified state) | HFRStorage | easy | Sonnet → Opus | 013 | FEAT-005 | medium | [#183](https://github.com/ezzz/HFRnow/issues/183) |
| LOT-172 | iCloud key-value sync store ([ADR 0013](adr/0013-storage-tiers.md)): `SyncedKeyValueStore` protocol, `NSUbiquitousKeyValueStore` implementation under `#if canImport(Darwin)` + in-memory, UserDefaults mirror, `Setting.scope`, list envelopes (allowlist, super-favourites, smiley favourites), bounded reading positions, initial-sync and account-change rules, budget test | HFRStorage | medium | Sonnet → Opus | 060, 061, 064, 090 | ADR 0013, FEAT-015 | medium | [#311](https://github.com/ezzz/HFRnow/issues/311) |

### Gates

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-071 | Third-party services: inventory (image rehost, AQ, Giphy…), data sent, owner, first-use notices, configuration (Q-4, ADR 0007) | docs | easy | Opus → Fable | — | review Q-4 | medium | [#95](https://github.com/ezzz/HFRnow/issues/95) |
| LOT-072 | Shared pseudo normaliser (ZWSP and format characters, case rules) used by blocklist, drafts and accounts; removes the three private copies | HFRStorage | easy | Sonnet → Opus | 061, 063, 065 | reviews of #30, #31, #34 | low | [#96](https://github.com/ezzz/HFRnow/issues/96) |
| LOT-073 | MPStorage JSON tokenizer that preserves number lexemes natively, replacing the private-use marker workaround of LOT-062 | HFRModels | medium | Opus → Fable | 062 | review of #33 | low | [#97](https://github.com/ezzz/HFRnow/issues/97) |
| LOT-070 | Parity gates: differential roll-up, persistence parity checklist, write chapter of HFR-PROTOCOL | docs/tests | medium | Opus → Fable | 055, 057 | C18, E-9, D13 | medium | [#94](https://github.com/ezzz/HFRnow/issues/94) |

## Phase 4 — app: first usable build

**First usable build** = LOT-080 to LOT-083 and their dependencies: log in, browse forums, topics and flags, read a topic (read-only).
Posting comes next (LOT-036, 037, 048, 031, 049). The app module is `App` (the Xcode target); it may use every `HFRKit` module.

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-080 | iOS app target: Xcode 27 project in `App/` (iOS 27 then, 26 since #1688), local package `HFRKit` linked, simulator and device build, app build job in CI, ADR on the project-file strategy | App | medium | Opus → Fable | — | ROADMAP Phase 4 | high | [#98](https://github.com/ezzz/HFRnow/issues/98) |
| LOT-081 | Accounts and login screen: add, select and remove an account, login through `HFRClient`, credentials in the account store, session restored at launch, typed errors shown | App | medium | Opus → Fable | 080, 043, 065 | E-6, NET-04 | high | [#99](https://github.com/ezzz/HFRnow/issues/99) |
| LOT-082 | Adaptive navigation: one `NavigationSplitView` app (iPhone, iPad, foldables) forums → topics → messages; forum list, topic list with pagination, flags/favourites; hiding the Apple category for reviewers is applied here (Q-7) | App | medium | Sonnet → Opus | 080, 021, 022, 024, 045 | B1-B7 | high | [#100](https://github.com/ezzz/HFRnow/issues/100) |
| LOT-083 | Topic reader: page shell and resources, message HTML builder from the normalized `MessageContent` (ADR 0006), WebView without remote scripts, page navigation, images through the cookie-less client; image loading policy C (operator 2026-10-27, recorded by LOT-071): no private/LAN hosts, no non-image `*.hardware.fr` paths, third-party images on tap or per the image setting | App | difficult | Opus → Fable | 080, 030, 033, 034, 045, 071 | C12, C13 | high | [#101](https://github.com/ezzz/HFRnow/issues/101) |

## Phase 4 — app: legacy parity and features

Every legacy function and the Phase 4 features, one reviewable PR per lot; each issue holds the scope, legacy sources, captures and acceptance criteria. The Audit column names the FEAT a lot implements (FEAT issues are umbrellas, see [FEATURES.md](FEATURES.md)) or `legacy parity`; `MVP` marks the lots the operator added to the MVP on 2026-10-27. LOT-164 is the legacy-parity gate, LOT-165 the App Store submission. LOT-129 is unused (folded into LOT-130).

### Posting

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-084 | Reply composer (send, drafts, errors) | App | medium | Opus → Fable | 048, 063, 081, 083 | legacy parity · MVP | high | [#176](https://github.com/ezzz/HFRnow/issues/176) |
| LOT-085 | Composer insertion engine and Edit-menu BBCode actions, plus the legacy clear / undo / redo and quote splitting (the visible toolbar is LOT-174, M4) | App | medium | Sonnet → Opus | 084 | legacy parity | medium | [#177](https://github.com/ezzz/HFRnow/issues/177) |
| LOT-174 | Visible formatting toolbar in the composer: cells of 48 pt (40 pt in compact density) scaled with the text size, `[url]` in both forms, a distinct upload icon (beta-test finding #592; the Edit-menu actions stay in LOT-085) | App | medium | Sonnet → Opus | 085 | UXD-18 · GAP 084, 085, 086 | low | [#414](https://github.com/ezzz/HFRnow/issues/414) |
| LOT-086 | Quote and multi-quote into the composer | App | medium | Opus → Fable | 049, 084, 087 | legacy parity | high | [#178](https://github.com/ezzz/HFRnow/issues/178) |
| LOT-088 | Edit own messages (the first post too, with its title and subcategory) and delete them, except the first post (deleting the first post is LOT-175, M5) | App | medium | Opus → Fable | 048, 084, 087 | legacy parity | medium | [#180](https://github.com/ezzz/HFRnow/issues/180) |
| LOT-089 | New topic composer | App | medium | Opus → Fable | 048, 084, 082 | legacy parity | medium | [#181](https://github.com/ezzz/HFRnow/issues/181) |
| LOT-100 | Poll creation in the new-topic composer and in the edit of a topic's first post, as legacy at 2fe43da3, [spec](lots/LOT-100-poll-creation.md) | App | medium | Sonnet → Opus | 089, 088 | backport of legacy evolution: absent at 2440d79 (only `have_sondage` is read), added at 2fe43da3 (`c7693a88`: "Ajouter un sondage", `AnswerView.swift:873-906`, `TopicPollDraft.swift:4-53`); M4 (operator 2026-11-09, #655) | low | [#191](https://github.com/ezzz/HFRnow/issues/191) |
| LOT-101 | Archived drafts per topic and their picker in the composer, as legacy at 2fe43da3, [spec](lots/LOT-101-archived-drafts.md) | App | easy | Sonnet → Opus | 063, 084 | backport of legacy evolution: absent at 2440d79, added at 2fe43da3 (`196620d2`: 3 archived drafts per topic and a picker, `AnswerView.swift:103-272, 685-760, 1855-2001`); M4 (operator 2026-11-09, #655) | low | [#192](https://github.com/ezzz/HFRnow/issues/192) |
| LOT-102 | Image upload and insertion (rehost) | App | medium | Opus → Fable | 056, 084, 060, 160 | legacy parity | medium | [#193](https://github.com/ezzz/HFRnow/issues/193) |
| LOT-103 | Upload history (local) | App | easy | Sonnet → Opus | 102, 064 | FEAT-019 | low | [#194](https://github.com/ezzz/HFRnow/issues/194) |
| LOT-104 | Smiley picker: catalogue, favourites, insert | App | medium | Sonnet → Opus | 084, 064 | legacy parity | medium | [#195](https://github.com/ezzz/HFRnow/issues/195) |
| LOT-105 | Smiley search, history and wiki keywords | App | easy | Sonnet → Opus | 104, 053 | legacy parity | low | [#196](https://github.com/ezzz/HFRnow/issues/196) |
| LOT-151 | Emoji refusal with smiley suggestion | App | easy | Sonnet → Opus | 096, 084, 104 | FEAT-012 | medium | [#241](https://github.com/ezzz/HFRnow/issues/241) |
| LOT-152 | Preview before send | App | medium | Sonnet → Opus | 097, 084, 083 | FEAT-013 | medium | [#242](https://github.com/ezzz/HFRnow/issues/242) |
| LOT-153 | Quote tray and quick-reply bar | App | medium | Opus → Fable | 086 | FEAT-006 | high | [#243](https://github.com/ezzz/HFRnow/issues/243) |
| LOT-155 | GIF picker in the composer (Giphy) | App | easy | Sonnet → Opus | 098, 084, 071 | legacy parity | medium | [#245](https://github.com/ezzz/HFRnow/issues/245) |

### Reader

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-087 | Message actions menu and typed JS bridge | App | medium | Opus → Fable | 083, 031 | legacy parity | high | [#179](https://github.com/ezzz/HFRnow/issues/179) |
| LOT-106 | Reader display settings (layout, signatures, swipe pages; text size moved to LOT-169) | App | medium | Sonnet → Opus | 083, 060 | legacy parity | medium | [#197](https://github.com/ezzz/HFRnow/issues/197) |
| LOT-107 | Image loading setting (never / Wi-Fi / always) | App | easy | Sonnet → Opus | 083, 060 | FEAT-011 | medium | [#198](https://github.com/ezzz/HFRnow/issues/198) |
| LOT-108 | Video placeholder, player on tap | App | easy | Sonnet → Opus | 035, 083 | legacy parity (H.1: the placeholder is new, LOT-071 D-071-2) | low | [#199](https://github.com/ezzz/HFRnow/issues/199) |
| LOT-109 | Image viewer: full screen, save, copy link, and the HD gallery with swipe (shipped together, #472) | App | medium | Sonnet → Opus | 083, 056, 160 | FEAT-014 | medium | [#200](https://github.com/ezzz/HFRnow/issues/200) |
| LOT-110 | Page navigator | App | easy | Sonnet → Opus | 083, 033 | FEAT-002 | high | [#201](https://github.com/ezzz/HFRnow/issues/201) |
| LOT-111 | First-unread landing and the legacy separator (the 'Nouveau' banner is LOT-178, M5) | App | medium | Sonnet → Opus | 083, 090 | FEAT-007 | high | [#202](https://github.com/ezzz/HFRnow/issues/202) |
| LOT-112 | Page scrubber | App | medium | Sonnet → Opus | 110, 111 | FEAT-004 | medium | [#203](https://github.com/ezzz/HFRnow/issues/203) |
| LOT-113 | Search inside a topic | App | easy | Sonnet → Opus | 046, 083 | legacy parity | medium | [#204](https://github.com/ezzz/HFRnow/issues/204) |
| LOT-114 | Filter posts view | App | medium | Sonnet → Opus | 093, 083, 061 | legacy parity | medium | [#205](https://github.com/ezzz/HFRnow/issues/205) |
| LOT-117 | Blacklist / whitelist in the reader (visibility policy) | App | medium | Sonnet → Opus | 061, 083, 032 | legacy parity | medium | [#208](https://github.com/ezzz/HFRnow/issues/208) |
| LOT-136 | Poll display and vote | App | medium | Opus → Fable | 026, 054, 083 | legacy parity | medium | [#226](https://github.com/ezzz/HFRnow/issues/226) |
| LOT-137 | Link handling in the reader (internal in app, external in browser) | App | medium | Sonnet → Opus | 095, 083 | legacy parity | high | [#227](https://github.com/ezzz/HFRnow/issues/227) |
| LOT-139 | Offline reading | App | medium | Sonnet → Opus | 068, 083 | legacy parity | medium | [#229](https://github.com/ezzz/HFRnow/issues/229) |

### Lists

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-124 | Favourites options and super favourites | App | medium | Sonnet → Opus | 064, 082, 119 | legacy parity | medium | [#215](https://github.com/ezzz/HFRnow/issues/215) |
| LOT-125 | List swipes and topic actions: the legacy swipes (Lu, Supprimer) and the legacy context menu (the uniform swipe set, FEAT-008, is LOT-177, M5) | App | medium | Opus → Fable | 051, 064, 082, 124 | FEAT-008 | high | [#216](https://github.com/ezzz/HFRnow/issues/216) |
| LOT-143 | Home 'À suivre' (MPs, super favourites, favourites, flags) | App | medium | Sonnet → Opus | 126, 124, 090, 092, 082 | FEAT-001 | high | [#233](https://github.com/ezzz/HFRnow/issues/233) |
| LOT-144 | Home: AQ section, sidebar entry and start-screen setting | App | easy | Sonnet → Opus | 143, 133, 119 | FEAT-001 | medium | [#234](https://github.com/ezzz/HFRnow/issues/234) |

### Private messages

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-126 | MP list screen and unread badge | App | medium | Sonnet → Opus | 023, 045, 082 | legacy parity | high | [#217](https://github.com/ezzz/HFRnow/issues/217) |
| LOT-127 | MP actions: mark unread in the reader (the MP list row menu, mark unread and delete, is [#676](https://github.com/ezzz/HFRnow/issues/676), M4; group members are LOT-181, M5) | App | easy | Opus → Fable | 058, 094, 126 | legacy parity (H.1: mark unread; list-row mark unread and delete are legacy at 2fe43da3, `4a4f493f`, operator 2026-11-09 on #676; members are new) | medium | [#218](https://github.com/ezzz/HFRnow/issues/218) |
| LOT-128 | New MP to one recipient from a message and from the list button, MP reply composer (several recipients and entries from profiles are LOT-182, M5) | App | medium | Opus → Fable | 048, 084, 126 | legacy parity | high | [#219](https://github.com/ezzz/HFRnow/issues/219) |
| LOT-171 | One-to-one and group MP lists (setting, default one list; switch MP / MP multiples), group MPs read and answered like topics (operator 2026-10-28) | App | medium | Sonnet → Opus | 126, 119, 083, 128 | legacy parity | medium | [#297](https://github.com/ezzz/HFRnow/issues/297) |

### MPStorage sync

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-130 | MPStorage sync service and settings; a per-HFR-account state record `mpstorage.<account key>` (key = LOT-172's frozen `accountKey`, ADR 0013 §7; `unasked` / `on` / `declined` / `off`, iCloud KVS) replaces the app-wide `mpstorage_active`: `on` by itself when the account already has a storage thread, else asked at the first bookmark or blacklist write (creating the thread is a write), one account's choice never applies to another; remote load merges instead of replacing ([ADR 0013](adr/0013-storage-tiers.md) §7, operator 2026-10-28); the state record lives in the LOT-172 synced store | App | difficult | Opus → Fable | 052, 062, 060, 119, 081, 126, 172 | legacy parity | medium | [#220](https://github.com/ezzz/HFRnow/issues/220) |
| LOT-131 | Blacklist sync with MPStorage | App | medium | Opus → Fable | 130, 061, 118 | legacy parity | low | [#221](https://github.com/ezzz/HFRnow/issues/221) |
| LOT-132 | Bookmarks | App | medium | Opus → Fable | 130, 087 | legacy parity | medium | [#222](https://github.com/ezzz/HFRnow/issues/222) |

### Settings and appearance

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-118 | Blacklist / whitelist management | App | easy | Sonnet → Opus | 061, 119 | legacy parity | medium | [#209](https://github.com/ezzz/HFRnow/issues/209) |
| LOT-119 | Settings screen and general settings | App | medium | Sonnet → Opus | 060, 066, 080 | legacy parity | high | [#210](https://github.com/ezzz/HFRnow/issues/210) |
| LOT-120 | System-settings shortcut, version, static pages; About links to the app's HFR topics, opened in the app (the cache sizes legacy shows at 2fe43da3, `AppSettingsView.swift:547-577`, are LOT-179, M4; cache clearing is LOT-187, M5; operator 2026-11-09, #655) | App | easy | Sonnet → Opus | 119, 066, 083, 095 | legacy parity | low | [#211](https://github.com/ezzz/HFRnow/issues/211) |
| LOT-179 | Cache sizes in Réglages > Maintenance ("Caches de l'app", "Pages HTML" with the file count, the purge rule in the footer), as legacy at 2fe43da3, [spec](lots/LOT-179-cache-sizes.md); clearing is LOT-187 (M5) | App | easy | Sonnet → Opus | 120, 066 | backport of legacy evolution: absent at 2440d79, added at 2fe43da3 (`c7693a88`, `AppSettingsView.swift:547-577`); M4 (operator 2026-11-09, #655) · GAP 152 | low | [#419](https://github.com/ezzz/HFRnow/issues/419) |
| LOT-121 | Theme parity (auto theme, accent, dark brightness) | App | medium | Sonnet → Opus | 060, 119, 083 | legacy parity | medium | [#212](https://github.com/ezzz/HFRnow/issues/212) |
| LOT-122 | Appearance: darker dark, OLED black, separators, themes with defaults unchanged (the single accent with a live preview is LOT-180, M5). The dark styles removed by #1900 (parity reset, #1911) | App | medium | Sonnet → Opus | 121 | FEAT-010 | medium | [#213](https://github.com/ezzz/HFRnow/issues/213) |
| LOT-123 | Alternate app icons and haptics | App | easy | Sonnet → Opus | 119 | legacy parity | low | [#214](https://github.com/ezzz/HFRnow/issues/214) |
| LOT-166 | Seasonal engine (windows, automatic switch, opt-out, restore, decorations, crossing objects, overlays) and the Noël themes (Noël soft, Noël abusé, sleigh, popup, elves), [THEMES.md](THEMES.md) §4–§5; Noël soft before 2026-12-01 (operator 2026-10-28); Noël abusé needs LOT-188 (its last PR, 2026 only if 188 lands in time). Removed by #1899 (parity reset, #1911) | App | difficult | Opus → Fable | 122 | FEAT-010 (seasonal themes; spec: operator 2026-10-28) | high | [#256](https://github.com/ezzz/HFRnow/issues/256) |
| LOT-188 | Theme engine (`<id>.theme.json` tokens, contrast test) and the theme gallery in Réglages › Thème; Legacy = today's look, unchanged ([THEMES.md](THEMES.md), [spec](lots/LOT-188-theme-engine.md)). Removed by #1900 (parity reset, #1911) | App | difficult | Opus → Fable | 121, 122 | operator 2026-10-28 (themes) | medium | [#729](https://github.com/ezzz/HFRnow/issues/729) |
| LOT-189 | App icon picker by pack, dated icons with windows and « Revenir à l'icône précédente ? », the two Noël icons ([ICONS.md](ICONS.md)) | App | medium | Sonnet → Opus | 123 | operator 2026-10-28 (icons) | medium | [#730](https://github.com/ezzz/HFRnow/issues/730) |
| LOT-190 | App icon art: Orange, Classique Blue, Beta rouge, the X-face pack, Halloween and all-year season icons ([ICONS.md](ICONS.md)). Removed by #1901 (parity reset, #1911): legacy's eight icons only | App | medium | Sonnet → Opus | 189 | operator 2026-10-28 (icons) | low | [#731](https://github.com/ezzz/HFRnow/issues/731) |
| LOT-191 | Samain themes: Spooktober soft and abusé, crossing items, witch sweep (first window October 2027). Removed by #1899 (parity reset, #1911) | App | medium | Sonnet → Opus | 166, 188 | operator 2026-10-28 (themes) | low | [#732](https://github.com/ezzz/HFRnow/issues/732) |
| LOT-192 | Themes Swift and Rétro 5250. Removed by #1900 (parity reset, #1911) | App | medium | Sonnet → Opus | 188 | operator 2026-10-28 (themes) | low | [#733](https://github.com/ezzz/HFRnow/issues/733) |
| LOT-193 | Themes OG clair and OG gris (the web forum's skins, colours from the captured stylesheets). Removed by #1900 (parity reset, #1911) | App | medium | Sonnet → Opus | 188 | operator 2026-10-28 (themes) | low | [#734](https://github.com/ezzz/HFRnow/issues/734) |
| LOT-194 | Fête nationale: Marianne and fireworks overlay on the first launch of 14 July. Removed by #1899 (parity reset, #1911) | App | easy | Sonnet → Opus | 166 | operator 2026-10-28 (themes) | low | [#735](https://github.com/ezzz/HFRnow/issues/735) |
| LOT-169 | App-wide text size slider (below and above the default, an offset on Dynamic Type) and compact density, every screen including the reader (operator 2026-10-28). Slider replaced by legacy's « Taille du texte » picker by #1903 (parity reset, #1911); the type scale and compact density stay | App | medium | Sonnet → Opus | 119, 082, 083 | FEAT-010 (compact mode) | high | [#295](https://github.com/ezzz/HFRnow/issues/295) |

### Accounts and profile

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-116 | User profile screen | App | medium | Sonnet → Opus | 027, 045, 080 | legacy parity | medium | [#207](https://github.com/ezzz/HFRnow/issues/207) |
| LOT-142 | Session expiry sheet | App | medium | Opus → Fable | 044, 084, 063, 081 | FEAT-009 | high | [#232](https://github.com/ezzz/HFRnow/issues/232) |
| LOT-156 | Multi-account consistency | App | medium | Opus → Fable | 081, 084, 130, 140 | legacy parity | medium | [#246](https://github.com/ezzz/HFRnow/issues/246) |
| LOT-157 | Account deletion screen (HFR procedure) and local data wipe | App | easy | Opus → Fable | 081, 119 | legacy parity | medium | [#247](https://github.com/ezzz/HFRnow/issues/247) |
| LOT-158 | Legacy data import on first launch | App | medium | Opus → Fable | 067, 081, 119 | legacy parity | high | [#248](https://github.com/ezzz/HFRnow/issues/248) |
| LOT-173 | Opt-in "Synchro des comptes dans iCloud" (formerly "Synchroniser mes comptes via le trousseau iCloud", #1065) (second, synchronizable Keychain item; the device-only item stays the master; bootstrap on a new device, newest-envelope-wins divergence, switching off writes a dated tombstone envelope that switches off every device whose `enabledAt` is not later than its `deletedAt` (ties fail closed; absence of the item proves nothing; only an explicit switch-on overwrites it; a push never lowers the item's `enabledAt`, a later `enabledAt` switches a device off until the user switches on again, a device whose `enabledAt` is later than a tombstone re-writes its envelope over it, a switch-on over a full envelope adopts its `enabledAt` and merges the accounts by frozen account key (newest credentials per account) so devices that each hold accounts stay on together, and a bootstrapped device switched off while provisional (until its first local credential change or first confirming read) drops only the imported accounts): [ADR 0013](adr/0013-storage-tiers.md) §6, confirmed by the maintainer in the spec) and optional Face ID / code app lock with grace delay (operator 2026-10-28); security-routed. Removed by #1903 (parity reset, #1911); the retired sync items are purged at every launch | App | medium | Opus → Fable | 065, 081, 119, 160 | ADR 0013 | medium | [#312](https://github.com/ezzz/HFRnow/issues/312) |

### Background and notifications

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-140 | Background MP check, badge and notification | App | medium | Opus → Fable | 047, 044, 065, 126, 119 | legacy parity | high | [#230](https://github.com/ezzz/HFRnow/issues/230) |
| LOT-141 | 'Vérifier HFR' App Intent | App | medium | Sonnet → Opus | 092, 091, 140 | FEAT-005 | medium | [#231](https://github.com/ezzz/HFRnow/issues/231) |

### Navigation and platform

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-115 | Forum search screen | App | medium | Sonnet → Opus | 046, 082 | legacy parity | medium | [#206](https://github.com/ezzz/HFRnow/issues/206) |
| LOT-133 | Alertes Qualitaÿ feed and badge | App | easy | Sonnet → Opus | 055, 082, 119 | legacy parity | low | [#223](https://github.com/ezzz/HFRnow/issues/223) |
| LOT-134 | AQ check and creation from a message, 'already signalled' check (the first-use notice is LOT-183, M5) | App | easy | Opus → Fable | 055, 087, 071 | legacy parity | low | [#224](https://github.com/ezzz/HFRnow/issues/224) |
| LOT-135 | Moderator alert screen | App | easy | Opus → Fable | 050, 087 | legacy parity | medium | [#225](https://github.com/ezzz/HFRnow/issues/225) |
| LOT-138 | Universal links, share and clipboard | App | medium | Sonnet → Opus | 095, 137 | FEAT-020 | high | [#228](https://github.com/ezzz/HFRnow/issues/228) |
| LOT-145 | State restoration per scene | App | medium | Opus → Fable | 090, 082, 083 | FEAT-015 | medium | [#235](https://github.com/ezzz/HFRnow/issues/235) |
| LOT-146 | iPad multi-window: several windows of the app, each its own root, as legacy at 2fe43da3, [spec](lots/LOT-146-multi-window.md) | App | medium | Sonnet → Opus | 170 | backport of legacy evolution: `UIApplicationSupportsMultipleScenes` false at 2440d79, true at 2fe43da3 (`afec5433`, `HFRswift/Info.plist:206-207`); M4 (operator 2026-11-09, #655) | medium | [#236](https://github.com/ezzz/HFRnow/issues/236) |
| LOT-147 | iPhone Duo inner screen as legacy at 2fe43da3: split root when the scene is regular in both dimensions, full-width topic in portrait, fold / unfold handoff (`FoldHandoffStore`), orientation locks lifted when unfolded, and on the cover screen Actualiser and Retour at the bottom of the toolbar column (legacy code at 87fe0d1c intends it on Catégories, the topic lists, Favoris and Messages; the Mac check on #372 measured Actualiser still at the top on Catégories and Messages, a legacy defect not ported; SwiftHFR target: the bottom on Catégories and Messages; the topic lists and Favoris have no Actualiser button, a pull refreshes them, #1206) (the FEAT-016 additions legacy lacks left this lot for M5, on hold, on 2026-11-19: operator on #237, the spec's "Moved to M5" section and appendix), [spec](lots/LOT-147-duo-ipad-columns.md) | App | difficult | Fable → Opus | 082, 170 | backport of legacy evolution (2fe43da3, and 87fe0d1c for the cover-screen thumb actions, legacy PR #372); M4, the whole lot (operator 2026-11-09, #655; the handoff already on #659) · FEAT-016's legacy part; its additions in M4 on 2026-11-09, then M5 on hold (operator 2026-11-19, #237; carried by #160) | high | [#237](https://github.com/ezzz/HFRnow/issues/237) |
| LOT-170 | Root tab bar Catégories / Favoris / Messages / Plus with MP badge (iPhone), legacy sidebar (regular-width iPad), Plus menu, start tab, minimize on scroll; no Drapeaux/Favoris on top of Catégories (operator 2026-10-28) | App | medium | Sonnet → Opus | 080, 081, 082, 083, 119 | legacy parity · MVP | high | [#296](https://github.com/ezzz/HFRnow/issues/296) |

### Compliance and release

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-159 | App Review policy and UGC compliance | App | medium | Opus → Fable | 082, 115, 133, 135, 118 | legacy parity | high | [#249](https://github.com/ezzz/HFRnow/issues/249) |
| LOT-160 | Privacy manifest, permissions and entitlements | App | easy | Sonnet → Opus | 080 | legacy parity · MVP | high | [#250](https://github.com/ezzz/HFRnow/issues/250) |
| LOT-161 | Release pipeline: archive and TestFlight upload | App | medium | Opus → Fable | 080, 160 | legacy parity | high | [#251](https://github.com/ezzz/HFRnow/issues/251) |
| LOT-162 | Accessibility pass: lists, navigation, accounts, settings | App | medium | Sonnet → Opus | 119, 125, 126 | legacy parity | medium | [#252](https://github.com/ezzz/HFRnow/issues/252) |
| LOT-163 | Accessibility pass: reader and composer | App | medium | Sonnet → Opus | 083, 084, 106 | legacy parity | medium | [#253](https://github.com/ezzz/HFRnow/issues/253) |
| LOT-164 | Legacy parity gate | App | medium | Opus → Fable | 070, 081, 083, 084, 085, 086, 087, 088, 089, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 113, 114, 115, 116, 117, 118, 119, 120, 121, 123, 124, 125, 126, 127, 128, 130, 131, 132, 133, 134, 135, 136, 137, 139, 140, 146, 147, 155, 156, 157, 158, 169, 170, 179, 185, 186 | legacy parity | high | [#254](https://github.com/ezzz/HFRnow/issues/254) |
| LOT-165 | App Store submission | App | medium | Opus → Fable | 159, 161, 164 | legacy parity | high | [#255](https://github.com/ezzz/HFRnow/issues/255) |

### Liquid Glass and the iOS 27 HIG

Operator decision of 2026-11-07 on [#545](https://github.com/ezzz/HFRnow/issues/545): Liquid Glass is M4 parity, and where the HIG and legacy differ the HIG wins, each divergence recorded in [GAP-LEGACY-VS-SWIFT.md](migration/GAP-LEGACY-VS-SWIFT.md#liquid-glass-and-the-ios-27-hig-decided-2026-11-07-545) (GAP-220 to GAP-226, with GAP-008 and GAP-142). Two exceptions keep the HIG precedence off on purpose and must not be changed to match the HIG: the reader's tab bar, hidden while a topic is open (GAP-008, UXD-02), and the in-app light / dark / auto setting (GAP-142). The M5 item of the same topic, LOT-174, stays in M5; LOT-147 moved to M4 on 2026-11-09 (#655) as the legacy iPhone Duo layout; the FEAT-016 additions legacy lacks (tab rail, pinned or on-demand sidebar) moved with it that day (#237) and went back to M5, on hold, on 2026-11-19 (#237, carried by #160; the tab rail declined).

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-185 | Liquid Glass outside the reader, from the legacy `LiquidGlass.swift` helpers: glass on the floating toasts, the list pagers and the buttons of floating controls; notice cards keep their materials; bars as system toolbars; plain symbols (the reader is LOT-186, the composer bar LOT-174) | App | easy | Sonnet → Opus | — | legacy parity (#545) | high | [#548](https://github.com/ezzz/HFRnow/issues/548) |
| LOT-186 | Reader chrome for Liquid Glass and iOS 27: the legacy page controls as system glass bottom-bar items (absorbs #428, UXD-10), the web view under the bars, scroll restore, the reader toast, the reader's "…" menu moved to the system overflow menu (Duo HIG); after #424 (hidden tab bar, PR #540) | App | medium | Opus → Fable | 083 | legacy parity (#428; #545) | high | [#549](https://github.com/ezzz/HFRnow/issues/549) |

## Phase 5 — app: iOS 27 experience

Continuous reading, keyboard and system integration, and the features that wait on a design document or a feasibility capture. The iPhone Duo layout (LOT-147) moved to "Navigation and platform" on 2026-11-09 (#655): legacy has it at `2fe43da3`. Its FEAT-016 additions (tab rail, pinned or on-demand sidebar) moved with it the same day (operator, #237) and back to M5, on hold, on 2026-11-19 (operator, #237): the tab rail is declined (not a HIG pattern), the cover-screen tab bar kept while reading and the three-mode sidebar picker are the M5 work, with the LOT-147 spec's appendix as their starting point and [#160](https://github.com/ezzz/HFRnow/issues/160) carrying them.

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-148 | Continuous scrolling (option) | App | difficult | Opus → Fable | 083, 045, 106 | FEAT-017 | low | [#238](https://github.com/ezzz/HFRnow/issues/238) |
| LOT-149 | Keyboard shortcuts | App | easy | Sonnet → Opus | 083, 084, 110 | FEAT-021 | low | [#239](https://github.com/ezzz/HFRnow/issues/239) |
| LOT-150 | Spotlight for read topics | App | easy | Sonnet → Opus | 090, 137 | FEAT-021 | low | [#240](https://github.com/ezzz/HFRnow/issues/240) |
| LOT-154 | 'On t'a cité' (posts quoting me) | App | medium | Sonnet → Opus | 143, 141 | FEAT-018 | low | [#244](https://github.com/ezzz/HFRnow/issues/244) |

## M5 · UX evolutions

Applied on 2026-11-02 (operator decisions on [#379](https://github.com/ezzz/HFRnow/issues/379), tracked on [#413](https://github.com/ezzz/HFRnow/issues/413)). **M4 = validated legacy parity; M5 = evolutions**: any change from what was initially planned or from what the legacy app does (every deferred option B, the FEAT items, the (b) halves of split lots) goes to M5 and is never dropped. M1–M4 port ezzz's Swift layer with the legacy UX. The classification is in [GAP-LEGACY-VS-SWIFT.md](migration/GAP-LEGACY-VS-SWIFT.md#convergence-classification-h1), and the decision of each UXD row is in [its table](migration/GAP-LEGACY-VS-SWIFT.md#ux-decisions-of-2026-11-02).

**Whole lots moved to M5** (their rows above keep their id and issue; the milestone is in `tooling/roadmap` and on the boards):
- from M2: LOT-110, 112, 138, 142, 143, 151 (UXD-16 picked A), 152, 153;
- from M4: LOT-141, 144, 145, 148, 149, 150, 154, 190 (app icon art: a deliberate evolution, not parity; operator 2026-11-16, #731).

**Back to M4 on 2026-11-09** (operator, [#655](https://github.com/ezzz/HFRnow/issues/655)): LOT-100, 101, 146, 147 and the cache sizes of LOT-179 are in `2fe43da3`, then the legacy reference (now `87fe0d1c`, AGENTS.md §2), so they are **backports of legacy evolution** (behaviour legacy added during SwiftHFR's development), not evolutions. They are told apart from the initial port, the parity fixes, the deliberate gaps and the operator or beta feedback by their Audit cell ("backport of legacy evolution") and by the `Source` value `port: legacy evolution (2fe43da3)` of their GAP rows (`port: legacy evolution (87fe0d1c)` for the rows of the 2026-11-10 move of the reference to `87fe0d1c`, the five beta-feedback commits of #372: cover-screen freeze #681, `[fixed]` swipe #672, cover-screen thumb actions in LOT-147). LOT-146 and LOT-147 no longer depend on LOT-145 (M5): legacy at `2fe43da3` has no per-scene state restoration (`HFRswift/Swift/HFRswiftApp.swift:25-30`: one `WindowGroup`, no `SceneStorage` or `NSUserActivity`), and the fold handoff is an in-memory store (`FoldHandoffStore.swift:11-88`). LOT-164 depends on the five again. Cache clearing, which legacy still cannot reach at `2fe43da3` (the "Vider le cache ?" alert of `AppSettingsView.swift:637-644` is never presented), stays here as LOT-187. The FEAT-016 additions of LOT-147 (tab rail when folded, sidebar pinned or on demand), evolutions legacy lacks, were put in M4 by the operator on 2026-11-09 (#237) and went back to M5, on hold, on 2026-11-19 (operator, #237; carried by #160, the tab rail declined); GAP-655 (`b·operator`).

**Dependencies changed** so that M4 does not wait on M5: LOT-164 (parity gate) no longer depends on 100, 101, 110 and 146 (100, 101 and 146 are back since 2026-11-09, below); LOT-163 no longer depends on 112 (the scrubber's adjustable action goes with LOT-112). The moved lots depend only on each other or on M1–M4 lots. LOT-162, which depends on 125, is unaffected because LOT-125 is split, not moved.

**Splits.** The (a) part keeps the lot id, issue and milestone. The (b) part is a new M5 lot (rows below, `status: on-hold` until M4 parity is validated and the orchestrator opens M5, `m5.M5_OPEN`):

| Split | Lot (a) → new lot (b) | Stays in the lot (a) | New M5 lot (b) | GAP | UXD |
|---|---|---|---|---|---|
| 085b | LOT-085 → LOT-174 | insertion engine and Edit-menu BBCode actions, plus the legacy clear / undo / redo and quote splitting (`AnswerView.swift:500-511`, `ReplyComposer.swift:141-175` @ 2440d79) | Visible formatting toolbar in the composer | 084, 085, 086 | 18 |
| 088b | LOT-088 → LOT-175 | edit own messages (the first post too), delete with confirmation except on the first post | Delete the first post of a topic, which deletes the topic, with a confirmation | 097 | 14 |
| 109b | LOT-109 → LOT-176 | full-screen viewer, save, copy link | HD image gallery with swipe between the images of a topic: shipped in LOT-109 (#472, 2026-11-06), nothing left for LOT-176 | 057 | — |
| 125b | LOT-125 → LOT-177 | legacy swipes (leading Lu, trailing Supprimer) and the legacy context menu: Première page, Dernière page, Dernière réponse, Page numéro…, Copier le lien (`Favorites.swift:1073-1097`, `Common.swift:3050-3093` @ 2440d79) | Uniform swipe set in every list: Lu with "Annuler", Super favori and Retirer swipes, FEAT-008 | 028, 029, 034 | 08 |
| 111b | LOT-111 → LOT-178 | first-unread landing and legacy separator | "Nouveau" banner at the first unread message | 063 | 11 |
| 120b | LOT-120 → LOT-187 | system-settings shortcut, version, static pages, About links in the app; the cache sizes are LOT-179, M4 (legacy at 2fe43da3, operator 2026-11-09, #655) | Cache clearing in the settings (LOT-179 kept only the sizes) | 152 | — |
| 122b | LOT-122 → LOT-180 | darker dark, OLED black, separators (themes, defaults unchanged) | Single accent colour with a live preview | 145, 146 | 22 |
| 127b | LOT-127 → LOT-181 | mark unread (`OnlineMessagesTableViewController.m` `markUnread` @ 2440d79); the MP list row menu (mark unread, delete, `MPListView.swift:85-158, 800-826` @ 2fe43da3) is parity under #676 (M4, operator 2026-11-09) | MP group members | 118 | 20 |
| 128b | LOT-128 → LOT-182 | new MP to one recipient from a message, the list "Nouveau message" button (legacy, #398), MP reply | MP to several recipients and entry from profiles | 114 | 20 |
| 134b | LOT-134 → LOT-183 | "already signalled" check and creation | First-use notice of the "already signalled" check, unless Q-4 proves an App Review need | none | — |

| Lot | Scope | Module | Difficulty | Model | Depends on | Audit | Priority | Issue |
|---|---|---|---|---|---|---|---|---|
| LOT-175 | Delete the first post of a public topic, which deletes the whole topic, with a confirmation (the (b) half of LOT-088; in a private message the recipient keeps the thread, [HFR-PROTOCOL](HFR-PROTOCOL.md) §7 X1) | App | medium | Opus → Fable | 088 | UXD-14 · GAP 097 | low | [#415](https://github.com/ezzz/HFRnow/issues/415) |
| LOT-176 | Nothing left beyond parity: the HD gallery with swipe shipped in LOT-109 (#472, operator decision 2026-11-06); to be closed as not planned | App | medium | Sonnet → Opus | 109 | none · GAP 057 · FEAT-014 | low | [#416](https://github.com/ezzz/HFRnow/issues/416) |
| LOT-177 | Uniform swipe set in every list: Lu with "Annuler", Super favori and Retirer swipes, FEAT-008 (the (b) half of LOT-125) | App | medium | Opus → Fable | 125 | UXD-08 · GAP 028, 029, 034 · FEAT-008 | low | [#417](https://github.com/ezzz/HFRnow/issues/417) |
| LOT-178 | "Nouveau" banner at the first unread message (the (b) half of LOT-111; the legacy separator stays there) | App | medium | Sonnet → Opus | 111 | UXD-11 · GAP 063 · FEAT-007 | low | [#418](https://github.com/ezzz/HFRnow/issues/418) |
| LOT-180 | Single accent colour with a live preview (the (b) half of LOT-122; the legacy hue slider stays in LOT-121) | App | medium | Sonnet → Opus | 122 | UXD-22 · GAP 145, 146 · FEAT-010 | low | [#420](https://github.com/ezzz/HFRnow/issues/420) |
| LOT-181 | MP group members (the (b) half of LOT-127; mark unread stays there, thread deletion moved to #676, M4, operator 2026-11-09) | App | easy | Opus → Fable | 127 | UXD-20 · GAP 118 | low | [#421](https://github.com/ezzz/HFRnow/issues/421) |
| LOT-182 | MP to several recipients and entry from profiles (the (b) half of LOT-128; the list button stays there, shipped in #398) | App | medium | Opus → Fable | 128 | UXD-20 · GAP 114 | low | [#422](https://github.com/ezzz/HFRnow/issues/422) |
| LOT-183 | First-use notice of the "already signalled" check, unless Q-4 proves an App Review need (the (b) half of LOT-134) | App | easy | Opus → Fable | 134 | none · GAP none | low | [#423](https://github.com/ezzz/HFRnow/issues/423) |
| LOT-187 | Cache clearing in the settings (the (b) half of LOT-120 left in M5 once LOT-179, the cache sizes, went to M4 on 2026-11-09, #655; legacy cannot reach its "Vider le cache ?" alert at 2fe43da3), [spec](lots/LOT-187-cache-clearing.md) | App | easy | Sonnet → Opus | 179 | none · GAP 152 | low | [#689](https://github.com/ezzz/HFRnow/issues/689) |
| LOT-184 | On-demand « aperçu HFR »: `POST /apercu.php` flow (session check, `hash_check`, one POST), its answer through the LOT-034 normalizer and the reader path; engine only: LOT-152 adds the « aperçu HFR » action to its screen once this flow is merged, no dependency between them ([ADR 0014](adr/0014-bbcode-preview-renderer.md) O-1 = (b), operator decision 2026-11-02 on #189) | HFRClient | medium | Opus → Fable | 097, 044, 036 | none · GAP none · FEAT-013 | low | [#449](https://github.com/ezzz/HFRnow/issues/449) |

## Phase 4 backlog — app side (not engine)

Pure Swift but app-side, kept here so nothing is lost (each item now has a lot above, decomposition of 2026-10-27): visibility policy (BL/WL/filters, C10) · filtered-posts use case (C11, candidate for `HFRClient`) · message HTML builder (C12) · page shell & resources (C13) · typed JS bridge (C14) · message action policy (C15) · image/GIF decoding (E-8) · background MP check scheduling (NET-13) · Giphy (E-10) · MP list decoration with `mpFlags` · account deletion mail and other hard-coded addresses (Q-10) · static pages, alternate icons, haptics, tab-bar settings UI · App Review policy: hide the Apple category (cat 25) when logged out or for the configured review account (Q-7) · inbound link router (forum links open the app) · Dynamic Type everywhere · iPad multi-window and favourites side panel · "posts quoting me" view (`quote_only=1`, unverified: [HFR-PROTOCOL §7b](HFR-PROTOCOL.md#7b-reported-by-bybifok-to-verify-with-our-fixtures) B11, capture [#126](https://github.com/ezzz/HFRnow/issues/126)) · reply "+" carries selected quotes, classic post layout option (user feedback, docs/research/user-feedback-p450-510.md).

## Wave plan (orchestrator)

**MVP** = the first usable build (LOT-080 to 083 and their engine dependencies) plus login/session (LOT-043, 044) and posting basics (LOT-036, 037, 048, and the reply composer LOT-084), the legacy root tab bar (LOT-170, operator 2026-10-28) and the session wiring [#300](https://github.com/ezzz/HFRnow/issues/300), released through TestFlight only (LOT-160 in the MVP; LOT-161, the release pipeline, moved to M4: the first beta ships at M4 close, operator 2026-11-05; operator 2026-10-27). The App Store update comes later (LOT-157, 158, 159, 164, 165). App lots (080 → 081, 082, 083) run on the Mac session only. The waves, their order and the MVP task list are tracked on the roadmap issue [#166](https://github.com/ezzz/HFRnow/issues/166) (`type: roadmap`), not here.

## Other work

Work that is not a lot is an issue too, never only a session's memory: pre-commit config and its CI job [#142](https://github.com/ezzz/HFRnow/issues/142), cutover follow-ups [#143](https://github.com/ezzz/HFRnow/issues/143), CodeQL on `App/` [#144](https://github.com/ezzz/HFRnow/issues/144); the legacy bugs found by Bybifok, to check and fix in SwiftHFR, [#102](https://github.com/ezzz/HFRnow/issues/102), [#103](https://github.com/ezzz/HFRnow/issues/103), [#104](https://github.com/ezzz/HFRnow/issues/104), [#105](https://github.com/ezzz/HFRnow/issues/105), [#106](https://github.com/ezzz/HFRnow/issues/106), [#107](https://github.com/ezzz/HFRnow/issues/107), [#108](https://github.com/ezzz/HFRnow/issues/108) (label `moust4ki aka bybifok finding`); the app features FEAT-001…021, [#145](https://github.com/ezzz/HFRnow/issues/145)–[#165](https://github.com/ezzz/HFRnow/issues/165) (index: [FEATURES.md](FEATURES.md)).

## Capture backlog (Mac)

Page states that merged lots list as **pending capture** are issues labelled [`host: mac`](https://github.com/ezzz/HFRnow/issues?q=is%3Aissue+is%3Aopen+label%3A%22host%3A+mac%22), one per state, each with the lots that want it and the capture rules (LOT-001 kit, anonymized, legacy oracle when a parser consumes it, never hand-built in the cloud, LESSONS 36): [#109](https://github.com/ezzz/HFRnow/issues/109), [#110](https://github.com/ezzz/HFRnow/issues/110), [#111](https://github.com/ezzz/HFRnow/issues/111), [#112](https://github.com/ezzz/HFRnow/issues/112), [#113](https://github.com/ezzz/HFRnow/issues/113), [#114](https://github.com/ezzz/HFRnow/issues/114), [#115](https://github.com/ezzz/HFRnow/issues/115), [#117](https://github.com/ezzz/HFRnow/issues/117), [#118](https://github.com/ezzz/HFRnow/issues/118), [#119](https://github.com/ezzz/HFRnow/issues/119), [#120](https://github.com/ezzz/HFRnow/issues/120), [#121](https://github.com/ezzz/HFRnow/issues/121), [#122](https://github.com/ezzz/HFRnow/issues/122), [#123](https://github.com/ezzz/HFRnow/issues/123), [#124](https://github.com/ezzz/HFRnow/issues/124), [#125](https://github.com/ezzz/HFRnow/issues/125), [#126](https://github.com/ezzz/HFRnow/issues/126), [#127](https://github.com/ezzz/HFRnow/issues/127), [#129](https://github.com/ezzz/HFRnow/issues/129), [#130](https://github.com/ezzz/HFRnow/issues/130), [#131](https://github.com/ezzz/HFRnow/issues/131), [#132](https://github.com/ezzz/HFRnow/issues/132), [#133](https://github.com/ezzz/HFRnow/issues/133), [#134](https://github.com/ezzz/HFRnow/issues/134), [#135](https://github.com/ezzz/HFRnow/issues/135), [#136](https://github.com/ezzz/HFRnow/issues/136), [#137](https://github.com/ezzz/HFRnow/issues/137), [#138](https://github.com/ezzz/HFRnow/issues/138), [#139](https://github.com/ezzz/HFRnow/issues/139), [#140](https://github.com/ezzz/HFRnow/issues/140), [#141](https://github.com/ezzz/HFRnow/issues/141), [#168](https://github.com/ezzz/HFRnow/issues/168), [#169](https://github.com/ezzz/HFRnow/issues/169), [#170](https://github.com/ezzz/HFRnow/issues/170), [#171](https://github.com/ezzz/HFRnow/issues/171), [#172](https://github.com/ezzz/HFRnow/issues/172), [#173](https://github.com/ezzz/HFRnow/issues/173), [#174](https://github.com/ezzz/HFRnow/issues/174), [#175](https://github.com/ezzz/HFRnow/issues/175), [#265](https://github.com/ezzz/HFRnow/issues/265), [#266](https://github.com/ezzz/HFRnow/issues/266), [#267](https://github.com/ezzz/HFRnow/issues/267), [#272](https://github.com/ezzz/HFRnow/issues/272), [#273](https://github.com/ezzz/HFRnow/issues/273), [#274](https://github.com/ezzz/HFRnow/issues/274), [#275](https://github.com/ezzz/HFRnow/issues/275), [#276](https://github.com/ezzz/HFRnow/issues/276), [#277](https://github.com/ezzz/HFRnow/issues/277), [#278](https://github.com/ezzz/HFRnow/issues/278), [#281](https://github.com/ezzz/HFRnow/issues/281), [#282](https://github.com/ezzz/HFRnow/issues/282), [#283](https://github.com/ezzz/HFRnow/issues/283), [#285](https://github.com/ezzz/HFRnow/issues/285), [#287](https://github.com/ezzz/HFRnow/issues/287), [#288](https://github.com/ezzz/HFRnow/issues/288), [#289](https://github.com/ezzz/HFRnow/issues/289), [#290](https://github.com/ezzz/HFRnow/issues/290), [#298](https://github.com/ezzz/HFRnow/issues/298). A new pending capture is a new issue.

