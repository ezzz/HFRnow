# LOT-157 — Account deletion screen (HFR procedure) and local data wipe

- **Module:** App
- **Difficulty / model:** easy · Opus 5.5 → Fable (AGENTS.md §6)
- **Issue:** [#247](https://github.com/ezzz/HFRnow/issues/247)
- **Depends on:** LOT-081 (accounts, #99), LOT-119 (settings, #210), capture CAP-N6 (#174, `R98a`, merged in #435)

## Legacy sources
At `87fe0d1c` (`legacy/duo-inner-cover`, AGENTS.md §2; `git show 87fe0d1c:<path>`):

| Where | What |
|---|---|
| `HFRswift/Swift/PlusTab.swift:55-63` | iPhone Plus tab: the red "Supprimer mon compte" row opens the mail composer at once (no screen), or the alert "Mail indisponible" when no mail account is set up (`:71-75`). |
| `HFRswift/Swift/PlusTab.swift:79-110` | `AccountDeletionView` (iPad sidebar, `MainWindow.swift:2017-2018`): a `ContentUnavailableView` "Une demande de suppression sera préparée dans l’application Mail." and a destructive "Préparer la demande" button opening the same composer. |
| `HFRswift/Swift/PlusTab.swift:139-174` | `DeleteAccountMailComposeView`: `MFMailComposeViewController` with a fixed subject, a fixed body and a recipient address hard-coded in source (Q-10). |
| `Classes/MultisManager.m:125-153` | Removing an account deletes its Keychain entry only; legacy has no wipe of the account's other data. |

## Legacy counterpart (app lots)
- `App/SwiftHFR/Accounts/AccountDeletionView.swift` — `HFRswift/Swift/PlusTab.swift (AccountDeletionView)` @ `87fe0d1c`.
- `App/SwiftHFR/Accounts/AccountDeletionModel.swift` — none @ `87fe0d1c` (legacy had no state beyond the composer sheet).
- `App/SwiftHFR/Accounts/AccountDataEraser.swift` — none @ `87fe0d1c` (legacy had no wipe).
- `App/SwiftHFR/Root/PlusView.swift (PlusEntryView)` — `HFRswift/Swift/PlusTab.swift (PlusHomeView)` and `MainWindow.swift:2017-2018` @ `87fe0d1c`: both the iPhone row and the iPad sidebar entry open the screen.

## UX evolutions (app lots)
- **GAP-166**, `b`: the mail composer is replaced by a screen that explains the account belongs to HFR and opens HFR's own procedure (its "Données personnelles" page) in the browser, plus a per-account wipe of this app's data. Why: no address in source (Q-10, issue #247 scope, operator 2026-10-27), and the forum has no deletion page of its own (`R98a`). **Conflict to settle:** UXD-21 (2026-11-02) says "account deletion stays the legacy mail composer unless App Review asks". This spec follows the issue's scope and Q-10 (no composer, no address); see "Decisions needed".
- The iPhone row now opens a screen, as the iPad entry did (one entry point, LESSONS 7).

## Behaviour
### The screen ("Supprimer mon compte")
1. **Explanation**: the account belongs to the forum Hardware.fr, not to the app; the app cannot delete it. HFR explains on its "Données personnelles" page how to exercise the GDPR rights, deletion included.
2. **Link** "Ouvrir la page Données personnelles": opens `https://www.hardware.fr/html/donnees_personnelles/` in the default browser (SwiftUI `Link`; the in-app browser setting does not apply: the request goes to the user's own browser, with no app cookie). Source: `R98a` and the footer of every forum page (`R01`), [HFR-PROTOCOL §6b "Account deletion"](../HFR-PROTOCOL.md). No mail composer, no e-mail address in source (Q-10). The app sends nothing to the forum.
3. **This device**: one destructive row per account in the app, "Effacer les données de <nom>", each behind a confirmation that says what goes and that the HFR account itself is not deleted. Logged out (no account): the section says there is no account on this device.
4. **Leftovers**: one destructive row per account key that still has data in a per-account store but is no longer a stored account ("Effacer les données restantes de <clé>", behind its own confirmation): an account removed with "Retirer" (LOT-081 keeps its data), a wipe that failed in part, a draft saved after the wipe. They are read back from the stores (`AccountDataEraser.accountKeys()`, new engine reads `DraftStore.accountKeys()` and `PseudoListStore.blocklistAccountKeys()`, keys compared with `AccountKey`, now public), so they survive a relaunch. A key that is a stored account again is never erased as a leftover. None is offered while the account store cannot be read (`storeProblem`: device locked, newer version, corrupted), since those accounts may still exist.
5. **Result**: success says the data of that account is erased from this device; a partial failure names the stores that could not be erased, and the account stays offered as a leftover. A Keychain item that could not be deleted is named, with "Réessayer"; opening the screen also deletes an empty item (one a refusal left before a relaunch, or "Retirer" of the last account, which LOT-081 leaves as an empty envelope). A refused Keychain removal is reported and nothing else is erased; so is a refused record in the legacy import's list of erased accounts ("Le compte n’a pas pu être exclu de l’import de l’ancienne app : rien n’a été effacé. Réessayez."), which comes first.

### The wipe (one account, this device only)
Order: the account recorded as erased for the legacy import first (removing the current account runs an incomplete import again, which must already skip it), then the account itself, then its data, so no screen keeps writing as that account (the root environment is rebuilt on the next current account, LOT-081).

| Store (ADR 0013 appendix) | Where | How |
|---|---|---|
| Credentials, cookies, `hash_check`, avatar bytes (A) | Keychain item `hfr.accounts.v1` | `AccountsModel.remove(_:)` (`deleteAccount(pseudo:)`), then `removeStoreItemIfEmpty()`: when no account is left, the item itself is deleted (`removeAll()`), so no Keychain item remains |
| Live session cookies (A) | the account's in-memory `HFRSession` (ephemeral jar, never `HTTPCookieStorage.shared`) | dropped with the account; the current account moves to the first remaining one |
| Drafts (D, LOT-063) | `Application Support/Drafts/drafts.json` | `DraftStore.discardAll(account:)` |
| Blocklist (B, LOT-061 local copy) | `Application Support/PseudoLists/lists.json` | `PseudoListStore.replaceBlocklist(with: [], account:)` (removes the account's key) |
| Reading positions (D, LOT-090) | `Application Support/Positions/positions.json` | `ReadingPositionStore.removeAccount(_:)` for every stored spelling whose `AccountKey` is the account's (positions are keyed by the reader's spelling, not by the key); an unreadable file is reported, not skipped |
| Super-favourites (C, LOT-064) | `Application Support/Favorites/super-favorites.json` | `SuperFavoritesStore.replace([], account:)` (removes the account's key) |
| App smiley favourites (C, LOT-064) | `Application Support/SmileyFavorites/favorites.json` | `AppSmileyFavoritesStore.replace([], account:)` (removes the account's key) |
| Notification ledger (LOT-091, #1594) | `Application Support/Notifications/ledger.json` | `NotificationLedgerStore.removeAccount(_:)` (the account's baseline: unread counts, marks, last check) |
| Legacy items set aside (LOT-158, D1/D2) | `Application Support/LegacyImport/pending.json` | `LegacyPendingStore.discardAll(account:)`: the account's pending super-favourites and reply-draft texts |
| Legacy import of the account (LOT-158), **first** | Keychain item `hfr.legacyImport.erased.v1` | `LegacyImporter.forget(account:)` records the account's key before the account is removed, so no later import brings it, its blocklist or the global items it would receive back (skip rules: Edge cases, "Legacy import") |

Every step is run even when an earlier one failed; the failures are returned by name. Each store keeps the other accounts' entries untouched (tests).

**Not erased, because they belong to no account** (shared by every account and the logged-out visitor, ADR 0013): the allowlist (C, global), the folded favourites sections (device UI state), the smiley search history, the rehost upload history, the offline topics (LOT-068), the avatar and page caches (public forum images and pages, rebuilt on demand), the settings, and the legacy import's own state (`LegacyImport/state.json`: steps done, the pseudo that receives legacy's global items). The screen's footer says so.

**Legacy import (LOT-158, operator decision (b), 2026-11-10).** The legacy app's own data stays where legacy left it: the import only reads it (LOT-067): the `HFR_COMPTES_KEY` Keychain item (cookies, `hash_check`, avatar of every legacy account), legacy's `UserDefaults` keys and its `Documents` files (blocklists keyed by display name, smiley favourites, drafts). So that it cannot bring an erased account back, the wipe first records the account in a device-only Keychain item, `hfr.legacyImport.erased.v1` (`KeychainErasedAccountStore`, after first unlock, never synchronizable), which the import reads before every run (rules under Edge cases, "Legacy import").

**Not wired in the app yet** (nothing to erase today): the iCloud KVS lists and positions (LOT-172's `SyncedListsStore` has no app caller; its `eraseAccount(_:)` exists since #1595 and the eraser calls it, before the local kinds, when #447 wires the sync), the MPStorage local copy and its sync state (LOT-130; not wired to an account's data yet, not checked by #1594). LOT-158's `pending.json` and the notification ledger (LOT-091, `Notifications/ledger.json`, #1594: kind `notificationLedger`, listed by `accountKeys()`) are wired and erased above. Each lot that wires a per-account store adds it to `AccountDataEraser` (a test lists the stores it erases, so the change is visible).

## Edge cases
- **Corrupted or locked Keychain item**: the removal throws; the screen shows the store message (LOT-081 `AccountMessages`) and erases nothing else.
- **Account removed elsewhere meanwhile** (manage screen): `unknownAccount`, shown; nothing else erased.
- **Drafts set aside** (#1183): a drafts file set aside (`.corrupt`, whole or for some unreadable entries) keeps every account's texts as they were; the account erase removes the account's drafts from `drafts.json`, not from the `.corrupt` copies, as for every store's set-aside data.
- **A store that cannot be read** (corrupt file): its erase throws and is reported by name. The store never overwrites unreadable data (its own rule); its keys are not listed as leftovers either (an unreadable store lists none). For the reading positions, the screen then offers « Repartir de zéro… » (#1182): once confirmed the file is set aside as `.corrupt` (never deleted), so the app reads no position of any account any more (the bytes stay in the `.corrupt` copy).
- **An erased-accounts list that cannot be read** (a corrupted item, not a newer one): it is never overwritten, and nothing in the app recovers it either. Until it is, every legacy-import step that writes for an account fails at each run (`sourceUnavailable`, so the import summary reports it at each launch), and every wipe is refused before it erases anything.
- **A write in flight as the erased account**: the composer saves its draft when it disappears (`ReplyComposerView.swift:124-127`), and erasing the current account rebuilds the root navigation, so a composer open in another window (iPad) writes its draft back right after the wipe. It then shows as a leftover the next time the screen is opened (the list is read when the accounts change, before that late write); erasing it removes it.
- **Two taps**: one erase runs at a time; the buttons are disabled while it runs.
- **Erasing the current account** changes the current session, so the root navigation is rebuilt (`RootView`, LOT-081) and the Plus entry reopens: the model is app-wide (`SwiftHFRApp`), not view state, so the result is still on screen after the rebuild.
- **Traps for the lots that wire synced stores** (nothing is wired today): an empty list written by `replace([])` is a value that iCloud KVS syncs (ADR 0013 Amendment 2), so once LOT-172 mirrors these lists a wipe would empty them on every device of the Apple ID: that lot decides whether the wipe writes through or only clears the local copy. With LOT-173's opt-in Keychain sync, a device whose device-only item is gone bootstraps from a full synchronizable envelope (ADR 0013 §6): that lot makes the wipe write the account out of the synchronizable item too, or the accounts come back.
- **Legacy import** (LOT-158, decision (b)). The import reads the list of erased accounts before every run, and:
  - the accounts step skips an erased account; when it was legacy's main account, the global items stay its own and are skipped, not given to the account logged in now;
  - the blocklist step skips a list filed under an erased account's pseudo or legacy display name; when an account is erased and legacy's accounts cannot be read (so its display name is unknown), the step waits for the next run;
  - the super-favourites, smiley favourites and drafts steps write nothing when the account that receives them (`globalAccount`) is erased, and are done for good;
  - a list that cannot be read (device locked, newer or corrupted format) holds those steps back to the next run; the other steps run.

  The list is a Keychain item, like `HFR_COMPTES_KEY`, so deleting and reinstalling the app (which keeps both) does not forget it. Once the import is complete, an account legacy's item does not list is not recorded (nothing could come back). A key is never removed: **logging in again as an erased account does not restore its legacy items** (its blocklist and the global items it would have received stay in the legacy container, not imported); its SwiftHFR data starts empty.
- **An import running when the account is erased**: the importer serializes its runs and `forget` (one importer for the app, `LegacyImportServices.liveImporter`), and the wipe records the account before removing it. So a run in progress finishes first (what it wrote is then erased by the wipe, or shows as a leftover), and the run that the removal of the current account starts (LOT-158) already skips it. That run's summary sheet can open over this screen's result (accepted, core 2026-11-10).
- **Opt-in account sync (LOT-173, #760)**: once it lands, every removed account must be reported to the sync, or the iCloud copy brings it back (its spec, Edge cases). `AccountsModel.remove(_:)` reports its own; the wipe adds nothing else to the account store.
- "Retirer" on the accounts screen (LOT-081) still removes only the account (legacy `MultisManager.m:125-153`): the data stays for a re-login. The wipe is the explicit action of this screen.

## Fixtures
None new. `R98a` (CAP-N6, #174) and `R01` are the sources of the URL.

## Intentional differences from legacy
- No mail composer and no hard-coded recipient (Q-10); the screen links HFR's own published procedure.
- The local wipe is new (App Store 5.1.1(v): the app's own copy of the account's data can be removed).

## Decisions taken
- **Legacy Keychain item** (core, 2026-11-10, on #745): option (b), a device-only list of erased accounts that the legacy import skips (above), rather than writing legacy's item or leaving it to a follow-up.

## Decisions needed
1. **UXD-21 vs. issue scope**: keep this screen (default: link to HFR's "Données personnelles" page, no address in source), or restore the legacy mail composer (needs the recipient address in source or in configuration, Q-10).
2. **Wording** of the French strings (defaults in `AccountDeletionView.swift`).
3. **Device-wide stores**: a second action "Effacer toutes les données de l’app" (allowlist, histories, offline topics, caches, settings) is not offered; default: not offered (the per-account wipe covers what identifies the account; the rest is shared).

## Mac checks
`xcodebuild build test` on iPhone 18 Pro and an iPad simulator (iOS 27.0); light, dark and Dynamic Type XL on the screen; the link opens Safari on the "Données personnelles" page; after a wipe of the only account, Keychain Access shows no `hfr.accounts.v1` item for the app; on a device upgraded from legacy, after a wipe of a legacy account, deleting and reinstalling the app does not bring it back (the `hfr.legacyImport.erased.v1` item holds its key).

## Learnings
To copy into AGENTS.md §11 when the lot closes.
