# LOT-090 — Reading-position store

- **Module:** HFRStorage
- **Status:** removed. The app stopped writing positions with #1950 (parity reset #1911: legacy keeps the scroll position in memory only, `MessagesView.swift:796-801` @ 87fe0d1c) and the store and its tests went with #2069. The file earlier builds wrote is deleted at every launch (`RetiredReadingPositionsPurge`, which stays). The rest of this file records what was built.
- **Difficulty / model:** easy (Opus 5.5 → Fable; the plan routes Sonnet → Opus, this lot was taken by an Opus helper)
- **Issue:** [#182](https://github.com/ezzz/HFRnow/issues/182)
- **Depends on:** LOT-013 (#46): `Account.id`, the account key; `TopicID` and `CategoryID` (HFRModels) come from LOT-010 (francoisgn/ios-app_SwiftHFR#18, merged)
- **Implements:** FEAT-001 (#145), #151, FEAT-015 (#159), all proposed by Bybifok ([`moust4ki`](https://github.com/moust4ki)); credit in [CREDITS.md](../../CREDITS.md)

## Legacy sources

Legacy app: `origin/master` of ezzz/HFRnow @ `21173e7`. Legacy never persisted a reading position: this is a new capability.

| Legacy | What it gives this lot |
|---|---|
| `HFRswift/Swift/MessagesView.swift:796-801` (`WebView.ScrollPosition`) | the position legacy tracked: scroll `y`, viewport and content height, and `visibleAnchor`, held in `@State` (`lastWebViewScrollPosition`, `:3091`, set at `:5240-5241`) and lost when the screen or the app closes |
| `MessagesView.swift:979-1005` (`postAnchorForMessage`, `visiblePostAnchor`) | the anchor is the `t<numreponse>` of the topmost visible message |
| `backlog.md:72, 78` (HFR-002, HFR-009) | legacy moved from restoring a scroll offset to restoring a message anchor, because offsets broke after a reply or a refresh: the message number is the primary key of a position, the offset only refines it |
| `MessagesView.swift:3484-3494` (`updateMPStorageFlagIfNeeded`) | the one forward-only rule legacy had: the MPStorage flag of a multi-recipient MP is written only when the page is not lower than the stored one (`guard pageToSave >= currentStoredPage`) |

## Behaviour

Code in `Sources/HFRStorage/ReadingPositions/`, tests in `Tests/HFRStorageTests/ReadingPositions/`.

- **`ReadingPosition`** (`Codable`, ids and integers only, operator note on #182): `page` (from 1), `messageNumber` (`numreponse` of the topmost message seen, optional), `offset` (inside that message, the app's own unit, optional), `updatedAt` (when recorded; LOT-172's iCloud mirror keeps the newest per topic).
- **Order** (`isAhead(of:)`): when both positions have a message number, the message number decides, then the offset (nil = 0); otherwise the page decides, and on the same page a known message beats an unknown one. `updatedAt` plays no part. Message numbers grow in posting order (HFR-PROTOCOL §6c LOT-090). If deletions can move a later message to an earlier page (not captured yet, see Pending capture), the message number still orders it, so a later message on an earlier page stays ahead.
- **`ReadingPositionStore`** (actor), keyed by account identifier and `TopicID` (category **and** topic number):
  - `advance(_:to:account:)` records the position only when it is ahead of the stored one (or none is stored); otherwise it returns false and writes nothing. `reset(_:to:account:)` records it whatever the stored one (explicit backwards move).
  - `position(of:account:)`, `records(for:)` (most recently updated first: what the iCloud mirror will take the head of).
  - `remove(_:account:)`, `removeAccount(_:)` (account removed from the app).
  - **Bounded per account**: `limitPerAccount` (default 500, at least 1). Writing a new topic beyond the limit evicts the least recently updated topics of that account; the record just written is always kept, even if its date is the oldest (device clock moved back). Other accounts are never evicted.
- **Accounts** are keyed by `AccountKey` (#1184; ADR 0013 §7: U+200B removed, lower-cased, frozen), as every other per-account store: positions recorded under "Alice" are found under "alice", and an account whose key is empty is refused. Files written before stored the caller's spelling: the spellings of one key are merged on read (per topic the newest `updatedAt`, equal dates to the position ahead, nothing dropped) and saved under the key at the next write. Not LOT-061's `PseudoNormalizer`, whose rule may change (LOT-072, #96): the account key is frozen.
- **Persistence** (`SmallStorePersistence<ReadingPositionDocument>`: `load`, `save`, `quarantineUnreadableData`, #1539): `FileReadingPositionPersistence` (one JSON document, `Data.write(options: .atomic)`, dates as seconds since 1970) and `InMemoryReadingPositionPersistence` (typealiases of the shared small-store ones).
- **Failure guard** (same rule as LOT-061): a document that cannot be read or decoded, or whose `version` is newer than this code, makes reads answer nothing and every write throw (`loadFailed`, `unsupportedVersion`); nothing is saved over it. Ways out: `reload()` or `discardUnreadableData()` (moves the file to `<name>.corrupt`, an earlier backup kept under a unique name, never deleted). A failed save throws `saveFailed` and leaves memory unchanged.

## Edge cases

- Same position again (equal message and offset, or equal page without message numbers): `advance` returns false and does not save; the date is not refreshed, so `updatedAt` stays the time the position last moved.
- Invalid input is refused before anything is written: empty account (`emptyAccount`), topic number ≤ 0, page < 1, message number ≤ 0 or negative offset (`invalidPosition`).
- Same topic number in two categories, or a private-message thread with the number of a forum topic: different topics.
- Removing an account's last topic removes the account's key from the document.
- Concurrent calls are serialised by the actor; memory never gets ahead of the file.
- Same message at the same offset on another page (messages deleted before it moved it to an earlier page): not ahead, so the stored page can be stale. A reader restores by message number (`numreponse=`, which lets HFR pick the page, LOT-095), so the page is only a fallback when no message number is stored.
- A position without a message number (a page reported before its anchors are known) moves forward by page. If the next report on that page has a message number lower than the last one known, it is accepted: the stored message can step back within one page. This needs both an anchorless report and pages reshaped so that an earlier message now sits on a later page (deletions cannot do this; a restored message or a changed page boundary could; not captured); the reader then reopens a few messages early, never on another topic. A high-water mark would cost a format field for that case, so none is kept.
- Each write saves the whole document atomically (about 55 KB per account at the 500-topic limit): callers coalesce, recording on a page change or when scrolling ends, never on every scroll event (LESSONS 49).

## Fixtures

None for the store (synthetic documents, temporary directories). The message-number order it relies on is measured on the corpus topic pages (`R20`, `R21`, `R22a`, `R22b`, `R23`, `R24`, `R26`-`R28` and the others with two messages or more), recorded in HFR-PROTOCOL §6c.

## Tests

- `ReadingPositionOrderTests`: message beats page, offset within a message, page without both numbers, known beats unknown, date ignored, validity bounds.
- `ReadingPositionStoreTests`: first record saved, never backwards, explicit reset, accounts apart and keyed by `AccountKey` (`StoreGuardsTests`: any spelling, spellings merged on read, empty key refused, version read first), category part of the key, newest-first records, per-account eviction, a new record kept despite an old date, limit below 1, removal of a topic and of an account, invalid input unsaved.
- `ReadingPositionStoreFailureTests`: unreadable data answers nothing and refuses writes, discard and reload, newer format never overwritten, failed save leaves memory unchanged.
- `FileReadingPositionPersistenceTests`: missing file, round trip without temporary files, exact JSON of a record (ids and numbers only), corrupt file kept and set aside, earlier backup kept.

Shown to fail with the behaviour removed: an `advance` that always accepts, no eviction, a failed load treated as an empty store, and a page-first order each make the matching tests fail.

## Pending capture

- A topic page after messages were deleted: whether later messages move to an earlier page. The order rule does not depend on it.

## Intentional differences from legacy

- Positions survive the screen, the window and a relaunch (legacy kept them in `@State` only), per account.
- The forward-only rule covers every topic and compares messages, not only pages (legacy compared pages, for the MPStorage flag only).

## Learnings

- A position that must survive deletions is keyed by message number, not by page: the page of a message is the server's to decide (see LOT-095 on `numreponse`).
