# LOT-130 — MPStorage sync service and settings

- **Module:** HFRStorage (`MPStorage/`: the per-account state record and the device copy), HFRClient (`MPStorage/MPStorageSync.swift`: the sync loop), App (`MPStorage/`: the model, the "Stockage MP" settings section, the MP list decoration)
- **Difficulty / model:** difficult (Opus 5.5 author → Fable 5.1 reviewer)
- **Issue:** [#220](https://github.com/ezzz/HFRnow/issues/220) · implements [ADR 0013](../adr/0013-storage-tiers.md) §2, §4 and §7 for MPStorage
- **Depends on:** LOT-052 (`MPStorageTransport`), LOT-062 (`MPStorageMerge`, document edits), LOT-060 (`SettingsStore`), LOT-119 (Réglages), LOT-081 (accounts), LOT-126 (MP list), LOT-172 (`AccountKey`; its `SyncedSettingsStore` was removed by #1949), all done.
- **Followed by:** LOT-131 (blacklist sync, #221) and LOT-132 (bookmarks, #222) call this lot's edit and consent API; the reader's MP-flag write and the opening at the flag came with #858.

> **Since #2035 (operator, 2026-12-24) the storage has one switch for the app, as legacy:** [ADR 0013, Amendment 12](../adr/0013-storage-tiers.md). `MPStorageSwitch` (`mpstorage_active`, off by default) replaces the state per account, which is read once for its first value (`MPStorageSyncStateStore`, read-only). The creation question is legacy's alert (`MPStorageAlerts`: OK creates, Annuler turns the storage off), asked at a start or a sync that finds no thread and at the switch-on; there is no question at a first write (`writeConsent`, `asksConsent` and the « Oui » / « Non » choice are gone). What follows describes the rest; where it speaks of a record, a state or a consent, it records what was delivered first.

## Legacy sources
`https://github.com/ezzz/HFRnow` @ `87fe0d1c` (AGENTS.md §2). Line numbers of `Classes/MPStorage.m` are the same at `2440d79` (no change between them).

| Legacy | Behaviour | Replaced by |
|---|---|---|
| `HFRswift/Swift/AppSettingsView.swift:112-113` | `@AppStorage("mpstorage_active")` (default false), `@AppStorage("mpstorage_last_rw")` (default `-`) | per-account `MPStorageSyncRecord` (ADR 0013 §7); per-account last sync in the device copy |
| `AppSettingsView.swift:233-256` (`handleMPStorageToggle`) | switching on needs a login ("Vous devez être identifié sur le forum pour activer le MP storage."), then `initOrResetMP`; a failure switches off with "Échec de l'initialisation du MP storage." | `MPStorageSyncModel.setEnabled(true)` |
| `AppSettingsView.swift:258-270` (`reloadMPStorage`) | "Resynchroniser MP storage": `initOrResetMP` again | `MPStorageSyncModel.resync()` |
| `AppSettingsView.swift:534-545` (`mpStorageSection`) | section "Stockage MP": toggle "Activer le stockage MP", then "Dernier accès" and "Resynchroniser MP storage" while on | `MPStorageSettingsSection` |
| `Classes/MPStorage.m:81-143` (`initOrResetMP:fromView:`) | while on: cached `post` per pseudo (`dicMPStorage_postid`), else search; not found → "Le MP de stockage n'a pas été trouvé. Voulez-vous qu'il soit créé ?" (OK creates, Cancel switches off); then loads the blacklist | `MPStorageSync.detect()` / `sync()` / `create()`; the question moves to the first write (ADR 0013 §7) |
| `MPStorage.m:147-176` (`reloadMPStorageAsynchronous…`) | reload (skipped after a failed save), `updateLastSucessAcessDate` on success | `MPStorageSync.sync()` (pending edits pushed first, never skipped) |
| `MPStorage.m:969-978` (`updateLastSucessAcessDate`) | `dd-MM-yyyy HH:mm:ss` in a volatile `registerDefaults:` value | `MPStorageSyncCopy.lastSync`, persisted (ADR 0013 §4) |
| `MPStorage.m:527-545` (`getUrlFlagForTopidId:`, URL at `:539`), `:547-565` (`getPageFlagForTopidId:`) | the flag of thread `post`: `forum2.php?config=hfr.inc&cat=prive&post=<post>&page=<page>&p=<p>&sondage=0&owntopic=0&trash=0&trash_post=0&print=0&numreponse=0&quote_only=0&new=0&nojs=0#<href>`; page `-1` when none | `MPStorageSync.flag(forThread:in:)`; the link: `MessageListModel.positionOpening(of:)` (#858) |
| `HFRswift/Swift/MPListView.swift:354-373` (`topicsDecoratedWithMPStorageFlags`), `:376-377` | while on: group rows ("Interlocuteurs multiples") with a flag get the flag URL, its page (else the URL's page, else the row's), max page at least that page | `MessageListModel.flag(for:)` |
| `MPListView.swift:775-786` (`interlocutorLabel`) | a flagged group row reads `⚑ <page> / <max>` instead of "Interlocuteurs multiples" | `MessageRowView` |
| `Classes/HFRMPViewController.m:225-262` (`didSelectRowAtIndexPath:`), `Common.swift:2740` | while on, a group row opens its flag URL, else the latest message | `MessageListModel.positionOpening(of:)`, with the flag whenever MP storage is on (#1727) |
| `Classes/HFRMPViewController.m:32-36`, `Classes/MultisManager.m:85, 104`, `Classes/HFRplusAppDelegate.m:155-156, 508-509` | reload at each MP list load, at account change and at launch | `MPStorageSyncModel.start()` (account change rebuilds the model) |

## Legacy counterpart (app lots)
- `App/SwiftHFR/MPStorage/MPStorageSyncModel.swift`: `HFRswift/Swift/AppSettingsView.swift (handleMPStorageToggle, reloadMPStorage)` and `Classes/MPStorage.m (initOrResetMP:)` @ `87fe0d1c`, GAP-181.
- `App/SwiftHFR/MPStorage/MPStorageSettingsSection.swift`: `HFRswift/Swift/AppSettingsView.swift (mpStorageSection)` @ `87fe0d1c`, GAP-181, GAP-140.
- `App/SwiftHFR/Messages/MessageListModel.swift`, `MessageRowView.swift`: `HFRswift/Swift/MPListView.swift (topicsDecoratedWithMPStorageFlags, interlocutorLabel)` and `Classes/HFRMPViewController.m (didSelectRowAtIndexPath:)` @ `87fe0d1c`, GAP-119.

## UX evolutions (app lots)
- **GAP-181** (`b·needed`, ADR 0013 §7, operator 2026-10-28): one state per HFR account (`unasked`, `on`, `declined`, `off`) instead of one app-wide switch; on by itself when the account already has a storage thread; never a thread created without asking. The section shows the **current** account's state: switching account switches the section (the other accounts keep theirs).
- **GAP-119** (`a`, ported with changes): the flag decoration, only while the account's state is `on`; since #858 the reader moves the flag and the row opens at it, and since #1727 all of it whenever the storage is on, as legacy. A stale or missing document never blocks the list: the rows simply show no flag.
- "Dernier accès" survives a relaunch (legacy lost it, `MPStorage.m:969-978`): CHANGELOG-LEGACY row 29's lot, recorded with LOT-060.

## Behaviour

### The state record (HFRStorage, `MPStorageSyncStateStore`)
- Key `mpstorage.<account key>` (LOT-172's `AccountKey`, ADR 0013 §7), value a JSON string `{"decidedAt":"<ISO 8601>","state":"<state>"}` (keys sorted; #859 adds `disabled`, below), in the app's `SettingsStore` (`UserDefaults`; the iCloud copy of LOT-172 was removed by #1949).
- Optional `disabled` (#859): the sorted names of the functions switched off (`blacklist`, `bookmarks`, `mpFlags`); absent or empty = every function on (legacy parity), a name this build does not know is kept, and it syncs through iCloud KVS with the state. **Forward-compat limit:** a build without #859 ignores `disabled` and keeps syncing every function, and its master toggle rewrites `{state, decidedAt}`, erasing the list on every device; builds already released cannot be fixed. `set(_:for:at:)` keeps the list as stored; nothing writes it any more (#1909). App (#1014 replaced #859's per-function switches): the list is no longer read. Legacy's single switch governs the blacklist, the bookmarks and the group flags (`mpFlags`). `MPStorageSyncModel.isEnabled(_:)` gates `flag(for:)`, `edit(_:_:)`, `writeConsent(for:)` and `document(for:)` (the read accessor LOT-131/132 use) on the account's record alone (#1727: the group flags follow the storage, as legacy). A `mpFlags` entry a member wrote under #859 disables nothing. « MP multiples → dark topic », the device option that added the app's own position and the unread mark, was removed with Réglages › Expérimental (#1898): its key `experimental.mpDarkTopic` and the older `experimental.mpStorageSwitches` are ignored on read.
- `record(for:)`: absent → `unasked`, `decidedAt` nil; a value this build cannot read (another shape, an unknown state written by a newer build) → `nil`, **unreadable**: no sync, no automatic change; only the member's explicit choice in Réglages overwrites it.
- `set(_:for:at:)` writes the state and the date; an empty account key is refused (nothing written).
- `applyLegacySwitch(_:accounts:)`: LOT-067's `LegacyMPStorageSwitch` once (ADR 0013 §7): `.active` → every listed account whose record is `unasked` becomes `on`; `.inactive` and `.notRead` change nothing. The import is not wired in the app yet (LOT-067 wiring); this is the function it calls.
- `SyncedSettingsStore.syncKeys(_:)` and `MPStorageSyncStateStore.keys(for:)` were removed by #1949 with the iCloud sync: the records stay on the device.

### The device copy (HFRStorage, `MPStorageCopyStore`)
One device-only file (`Application Support/MPStorage/copies.json`, `SmallStoreDocument` version 1), keyed by account key: `post` (the thread id, legacy `dicMPStorage_postid`), `base` (the document text last read: LOT-062's merge base), `basePost` (the thread it was read from, #2035; absent from an older file, where it is `post`), `pending` (the text with the local edits not yet written, nil when none), `lastSync` (the last successful read or write), `lastSearch` (the last search that found no thread or stopped at its page limit: #1395). The texts hold pseudos: device-only, never in iCloud (ADR 0013 appendix B). Unreadable or newer file: reads answer nothing, writes throw (LOT-064 rule).

### The sync loop (HFRClient, `MPStorageSync`)
An actor per sync model (one per account root) over an `MPStorageRemote` (`LiveMPStorageRemote` = LOT-052's transport in the account's `HFRSession`) and an `MPStorageSyncPersistence` (the app's adapter over `MPStorageCopyStore`). It never reads the state record: the app calls it only when the record allows it.

| Call | What it does |
|---|---|
| `copy()` | the stored copy (post, base, pending, dates); `document` = `pending ?? base`, decoded |
| `detect(now:)` | read-only (ADR 0013 §7, "found → on"): the cached `post` is read; a stale one (`notAddressed`) is looked for in the list (`findThread`) and forgotten once the list was read to its end without it; found → the document becomes the base, `.found`; the list ends without it → `lastSearch = now`, `.notFound`. `searchLimitReached` → `.failed`, no thread or base stored, but `lastSearch = now` (#1395); every other error → `.failed`, nothing stored |
| `sync(now:)` | reads the cached thread, or, when it is unknown or `notAddressed` (deleted, another account's), the thread the MP list shows (`.noThread` when none: nothing written, the cached id dropped, the edits kept). With no pending edit: base = the document read. With a pending edit: `save(pending, base: <stored base>, at:)` (LOT-052 merge-write-read back, the base being the copy the edits were made on); success → base = the copy read back, pending cleared. `notVerified(readBack: nil)` (a concurrent write) → saved again once. Any failure keeps `pending` and `base` as they were (a failed sync never undoes a local edit, ADR 0013 §2, §4); `posting(.unconfirmed)` keeps `pending` too: the next save re-reads, and the merge writes nothing when the edit is already stored. A thread deleted between the read and the write (`posting(.formUnavailable)`) is a failure; the next sync's read finds it gone. `lastSync = now` on success only |
| `create(now:)` | the member agreed: `create(stamp:)` (LOT-052: the MP list is always searched just before the POST, never a second thread: #2035 removed #1395's shortcut after a fresh search). It writes nothing else: true when the device holds something the thread has not, and the app then calls `sync`, so a write that fails is never said to be a creation that failed |
| (every call) | the base is a thread's own (`basePost`): the thread missed then found again is merged against it. When the thread is created, or the search finds another one, the document shown becomes `pending`, merged with no base, and the next write unites it with what the thread holds (LOT-062 without base). Merged against the old base, every item the new thread lacks would read as deleted, and leave the device (#2035) |
| `edit(_:)` | local first (ADR 0013 §2): applies a LOT-062 mutation to `pending ?? base`, stores the result as `pending`; `false` (nothing changed) stores nothing. Throws `notLoaded` without a base (never read), and the LOT-062 refusals (`noWritableEntry`, non-BMP) before storing anything. The app then calls `sync` |
| `flag(forThread:in:)` | the `mpFlags` item of thread `post` in a document's writable entry (`MPStorage.m:527-565`), the first with that number; `document()` decodes the copy shown (`pending ?? base`) |

One call at a time: each call waits for the one queued before it (an actor alone would interleave them at every `await`), so an edit never lands between a sync's read and its write. A call saves the copy before it returns or throws: a failure still keeps the thread id it found; a copy that cannot be saved is `storage`.

### The app (`MPStorageSyncModel`, `@MainActor @Observable`, one per account session)
Built by `RootModel` with the current account (nil logged out, LOT-081: a new account is a new model, so no account's state or document is ever shown under another).
- `start()` (Messages tab and Réglages appearing, once per model; after a network failure it runs again at the next appearance, as legacy reloaded at each MP list load, `HFRMPViewController.m:32-36`, but never after a search that hit its limit or found no thread; the list's own load never waits for it): the copy is shown, then, logged in and with the switch on, `sync`; no thread → the creation question. Switch off → nothing is fetched (#2035).
- `setEnabled(true)` (Réglages): needs a session (« Erreur », "Vous devez être identifié sur le forum pour activer le MP storage."); `detect` (the cached thread, else the list) `.found` → on, then `sync` (edits already pending are written); not found → `asksCreation`, the question "Le MP de stockage n'a pas été trouvé. Voulez-vous qu'il soit créé ?" (`MPStorage.m:91`); any other failure → still off, « Erreur », "Échec de l'initialisation du MP storage." `answerCreation(true)` → `create`, on when it succeeds (then `sync` when the device holds something to write; a failure there leaves it on), else off with « Oups ! », "Failed to create MPStorage : …"; `answerCreation(false)` → off. `setEnabled(false)` → off: nothing is deleted, on the forum or on the device.
- `resync()` → `sync` (only while `on`).
- `edit(_:)` applies a LOT-062 edit and syncs, only while the switch is on; `reloadSwitch()` reads the switch again before a first write and when the settings change: each window (LOT-146) has its own model over the one switch.
- `status`: `idle`, `working`, `failed(<French message>)`; `lastSync`; `threadMissing` after a sync that found no thread ("Le MP de stockage est introuvable."). Messages never hold document text or pseudos: network, search limit, unreadable forum document, unconfirmed write, login, refused write, unreadable device copy, and a generic failure.
- `flag(for:)`: a group thread's flag, only while the record is `on` and the flag has a page above 0.
- LOT-131 additions: `afterSync(before, after)`, called after every successful call that found the thread, except an edit that changed nothing (the blocklist merge; `run` loads the copy first when none is shown, so `before` is never a false "never read").

### Settings ("Stockage MP", after "Messages")
One toggle "Activer le stockage MP", then while on "Dernier accès" (date, or "Jamais") and the button "Resynchroniser MP storage" (disabled while working), a progress row while working, and the failure message in red. Logged out the same rows show; switching on or syncing again says « Erreur » and why (`AppSettingsView.swift:233-270` @ `87fe0d1c`, #2035).

### MP list decoration
While the record is `on`, a group row (`PrivateMessageThread.isGroup`) whose thread has a flag reads `⚑ <page> / <max>` instead of "Interlocuteurs multiples" (`MPListView.swift:775-786`), max = the larger of the row's page count and the flag page (`:368`). A one-to-one row is never decorated (`MPListView.swift:359`). A flag without a page above 0 is skipped (legacy's URL would hold `(null)`). The row opens at the flag, as legacy opens the flag's URL (`MPStorage.m:539`), because the reader moves the flag forward while reading (#858, #1727: whenever MP storage is on); this lot alone, with nobody moving the flag, would have opened an old page forever after the in-place update (Fable review, round 1). The list never waits for MPStorage: the decoration reads the copy in memory, and appears when `start()` has read it.

## Edge cases
- The forum's storage message is not a readable document (`.invalidDocument`) while the switch is on, or at a switch-on: the switch goes off and an alert says « Oups ! » / « Le MP de stockage semble être erroné. La fonctionnalité va être désactivée. », as legacy (`MPStorage.m:888-891` @ `87fe0d1c`, #1717). Nothing is written to the forum and the device copy keeps its edits; switching on reads the message again.
- Two devices: each has its own switch; the document merges (LOT-062).
- A thread deleted from another device while on: `sync` searches again; not found → `.noThread`, the section says "Le MP de stockage est introuvable." and the creation question is asked.
- `searchLimitReached` (more than 50 MP pages without the thread): `failed`, never "not found", so nothing is ever created from it (LOT-052).
- The device copy unreadable (or written by a newer build): "La copie locale du stockage MP est illisible.", nothing is synced (nothing could be stored) and nothing overwrites it. Réglages offers « Repartir de zéro… » (#1182): once confirmed the copies are set aside as `.corrupt` (never deleted, pending edits included) and the next sync reads the forum's document.
- An edit while a sync runs: queued after it, never inside its read-merge-write.
- Account removed: its record and copy stay (ADR 0013: nothing deleted); logging in again finds them.

## Out of scope (follow-ups)
- **Writing MP flags from the reader and opening a group row at its flag** (`MessagesView.swift:3582-3606`, `OnlineMessagesTableViewController.m:1797-1811`, `HFRMPViewController.m:228-251`, link `MPStorage.m:539` @ `87fe0d1c`: after a group MP page loads, the flag moves forward to the page's last message; a tap opens the flag). Shipped together in #858, and since #1727 whenever MP storage is on, as legacy: the flag moves in the device copy at each page and is sent once when the conversation is left (`MPStorageSyncModel+Flags.swift`, out of `Experimental/` since #1806).
- LOT-131 and LOT-132: the blacklist and bookmark edits, with the consent question in their screens.
- #447: (the iCloud part went with #1949); LOT-067 wiring: `applyLegacySwitch`.

## Fixtures
No new capture. The engine tests use LOT-052's `MPStorageCapture` text (`R60b`'s `content_form`) and LOT-062-style synthetic documents; `MPStorageSyncTests` drives a scripted `MPStorageRemote`, so no request can leave the process (HFRSession is never built there). Every HFR fact used here is LOT-052's (HFR-PROTOCOL §3.3, §6c LOT-052) or legacy code cited above.

## Tests
- HFRStorageTests: `MPStorageSwitchTests` (off by default, the current account's old state read once, legacy's value kept without one, a record never written), `MPStorageSyncStateStoreTests` (read only), `MPStorageCopyStoreTests` (per account, unreadable file refuses writes, newer version).
- HFRClientTests: `MPStorageSyncTests` (detection: cached thread, stale thread searched, another read failure keeps it without searching, not found dated, search limit is a failure, pending base kept; sync: no edit, pending written on the stored base and cleared, four failures keep the edits, `notVerified` merged once more, a second one reported, an unreadable read-back not written again, no thread, thread id kept after a failed read, unsaved copy; creation: searched again, failure changes nothing; another or a new thread, `MPStorageSyncThreadChangeTests`: never the old base, everything the device holds, the same thread keeps its base, missed or not; edits: local first, built on each other, no-op, before any read, refused; an edit queued behind a sync in flight; flag lookup in the `0.1` entry only). The forum side is a scripted `MPStorageRemote`: no session exists, so no request can leave the process.
- App (`App/SwiftHFRTests/MPStorage/`): `MPStorageSyncModelTests` (nothing fetched with the switch off, start once, a start that failed on the network runs again, a search at its limit asks nothing, a missing thread asks; toggle on with and without thread, the two answers, a failed creation, off deletes nothing, logged out, network failure; the switch shared by windows and accounts; edit only while on; flags only on group rows while on), `MPStorageFlagTests` (label, opening still at the latest message, no label off or without a page). Their SwiftUI-free part (the model, the copy adapter) also compiled and passed on Linux against HFRKit.

## Intentional differences from legacy
1. The creation question is asked only when the MP list was read to its end; legacy asks after a network failure too. The switch is on after a creation; legacy's Réglages had already put it back to off (#2035).
2. Edits are local first and merged on the next sync; a failed save no longer blocks reloads (`MPStorage.m:156-167` skipped every reload after one failed save, forever in that process).
3. "Dernier accès" is persisted and per account.
4. « Annuler » turns the storage off also when a known thread disappeared; legacy leaves it on there and asks again at the next launch.

## Learnings
To copy into AGENTS.md §11 when the lot closes.
- An actor serialises calls only between suspension points: a read-merge-write that awaits the forum needs its own queue, or an edit made during the read is saved over.
- Porting a read of shared state (an MP flag) without its write freezes it: a position nobody moves any more must not drive navigation.
