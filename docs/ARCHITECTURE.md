# Architecture

![SwiftHFR target architecture](architecture/architecture.svg)

Editable source: [architecture.excalidraw](architecture/architecture.excalidraw).

## Layers

```
App (SwiftUI, iOS 26+)                composition root, navigation, views, view models
  │                                  App/SwiftHFR.xcodeproj, links every HFRKit module (ADR 0012)
  │
  ├── Feature modules (later)          Forums, Topic, Composer, PrivateMessages, …
  │
  └── HFRKit (Packages/HFRKit)         UI-free engine, Foundation-only
        ├── HFRModels                  value types (Forum, Topic, Message, …). No dependencies.
        ├── HFRParsing   → HFRModels   HTML → models; BBCode → models for the preview (ADR 0014). Pure functions. SwiftSoup inside only.
        ├── HFRNetwork   → HFRModels   URLSession client, cookies, session, accounts, typed endpoints
        ├── HFRStorage   → HFRModels   settings, drafts, blacklist/whitelist, local favorites, caches, iCloud KVS mirror (ADR 0013)
        └── HFRClient    → HFRModels, HFRParsing, HFRNetwork
                                       multi-step flows: login, posting, search, MPStorage… (ADR 0008)
```

## Dependency rules (enforced by `Package.swift`)

1. `HFRModels` depends on nothing.
2. `HFRParsing`, `HFRNetwork`, `HFRStorage` depend only on `HFRModels` — **never on each other**.
   Multi-step flows are composed in `HFRClient`; the app persists their results with `HFRStorage`.
3. `HFRClient` sits above Parsing and Network to compose multi-step flows; it never depends on `HFRStorage` ([ADR 0008](adr/0008-hfrclient-orchestration-module.md)).
4. Nothing in `HFRKit` imports SwiftUI, UIKit or WebKit. The engine must build and test on Linux.
5. Third-party code is confined: SwiftSoup is visible only inside `HFRParsing` ([ADR 0002](adr/0002-swiftsoup-html-parser.md)).
6. `package` access is for seams between HFRKit modules that the app must not use (`HFRSession.probe(cookies:now:)`, #320); `internal` stays per module and `public` is the app's API.
7. A rule two of those modules both need lives once in `HFRModels/Rules` (they cannot import each other): `PseudoKey` (are two pseudos the same member), `ForumOrigin` (is this an `https` page of the forum), `CanonicalTopicPath` (topic and page of `…-sujet_<topic>_<page>.htm`), `PositiveInteger`, `QueryParameter` (#1552). `SharedRulesSourceTests` fails on a new copy.

## Linux rules

The engine is tested on Linux CI, so Apple-only APIs are isolated:
- `URLSession`, `HTTPCookie`, `HTTPCookieStorage` come from `FoundationNetworking` on Linux: `#if canImport(FoundationNetworking) import FoundationNetworking #endif` in `HFRNetwork`.
- Cookies cross module boundaries only as the Codable value type `StoredCookie` (HFRModels), never as `HTTPCookie`.
- Keychain (`Security`) is used only behind a protocol, with the Keychain implementation under `#if canImport(Security)` and in-memory/file implementations for Linux tests.
- `XMLParser` (RSS) comes from `FoundationXML` on Linux.
- `NSUbiquitousKeyValueStore` (iCloud key-value store, [ADR 0013](adr/0013-storage-tiers.md)) is not in swift-corelibs-foundation: it is used only behind the `SyncedKeyValueStore` protocol in `HFRStorage`, with the Apple implementation under `#if canImport(Darwin)` and an in-memory implementation for Linux tests. Secrets never go through it.

## Abstractions

Protocols exist only where a second implementation is realistic ([ADR 0001](adr/0001-modular-swift-packages.md)):

| Boundary | Why |
|---|---|
| HTTP transport (`HFRNetwork`) | mock transport in tests |
| HTML backend (`HFRParsing`) | SwiftSoup replaceable without touching parsers' callers |
| Persistence (`HFRStorage`) | in-memory store in tests |

## Native lists and the reader (#572)

One definition of a row, a separator and a state tint, so no screen draws its own:

- **Native lists** (Catégories, topic lists, favourites, MPs, search, filtered posts, offline, accounts, profile): one explicit `List` style, set only by `listLook()` (`App/SwiftHFR/Common/ListLook.swift`: inset-grouped card by default, the « Lignes denses » view behind Réglages › Expérimental, #1107), with system separators and system background colours. A row's state (unread, super favourite, flag, selection) goes through `RowTint`, always with a dot or a text cue too. Insets, avatar size and density come from `ListDensity` only.
- **Held by a test**: `ListLookSourceTests` fails a `List` that does not call `listLook()` (the sidebar and the sheet forms are on its allowlist, with their reason) and any `.listStyle(` outside `ListLook.swift` (`Experimental/` is skipped: its options carry their own `EXPERIMENTAL` marker).
- **Reader**: one stylesheet, `reader.css`, legacy's (#1832, #1902). The rule between messages is legacy's: the header's own 1 px top border in `--color-text2` (`style-liste-light.css:153-160` @ `87fe0d1c`), one token for light and dark. There is no alternating tint since #1210 (legacy has none).

## Why this shape

- **Parallel work**: several agents can work in different modules without conflicts; contracts are explicit.
- **Testability**: parsing is the riskiest part of the migration and is fully testable offline on fixtures.
- **Replaceability**: the legacy vendor libraries are what made the old app hard to evolve; we confine every dependency.
