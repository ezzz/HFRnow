# LOT-157 — « Supprimer mon compte » (deletion request by mail)

- **Module:** App
- **Difficulty / model:** easy · Opus 5.5 → Fable (AGENTS.md §6)
- **Issue:** [#247](https://github.com/ezzz/HFRnow/issues/247); 1:1 parity reset: [#1726](https://github.com/ezzz/HFRnow/issues/1726) (#1911)
- **Depends on:** LOT-081 (accounts, #99), LOT-119 (settings, #210)

## Legacy sources
At `87fe0d1c` (`legacy/duo-inner-cover`, AGENTS.md §2; `git show 87fe0d1c:<path>`):

| Where | What |
|---|---|
| `HFRswift/Swift/PlusTab.swift:55-63` | iPhone Plus tab: the red "Supprimer mon compte" row opens the mail composer at once (no screen), or the alert "Mail indisponible" when no mail account is set up (`:71-75`). |
| `HFRswift/Swift/PlusTab.swift:79-107` | `AccountDeletionView` (iPad sidebar, `MainWindow.swift:2017-2018`): a `ContentUnavailableView` "Une demande de suppression sera préparée dans l’application Mail." and a destructive "Préparer la demande" button opening the same composer. |
| `HFRswift/Swift/PlusTab.swift:139-181` | `DeleteAccountMailComposeView`: `MFMailComposeViewController` with a fixed recipient (`:150`), subject (`:149`) and body (`:151-154`); it closes when the user is done. |
| `Classes/MultisManager.m:125-153` | Removing an account deletes its Keychain entry only; legacy has no wipe of the account's other data. |

## Legacy counterpart (app lots)
- `App/SwiftHFR/Accounts/AccountDeletionView.swift` — `HFRswift/Swift/PlusTab.swift (AccountDeletionView)` @ `87fe0d1c`.
- `App/SwiftHFR/Accounts/AccountDeletionRequest.swift` — the two flags of `PlusHomeView` and `AccountDeletionView` @ `87fe0d1c`, in a testable model.
- `App/SwiftHFR/Accounts/AccountDeletionMail.swift`, `AccountDeletionMailComposer.swift` — `HFRswift/Swift/PlusTab.swift (DeleteAccountMailComposeView)` @ `87fe0d1c`.
- `App/SwiftHFR/Root/PlusView.swift` — `HFRswift/Swift/PlusTab.swift (PlusHomeView)` @ `87fe0d1c`.

## Behaviour
1. **iPhone, Plus tab**: « Supprimer mon compte » opens the system mail composer, filled in. The user reads the mail and sends it from their own mail account, or cancels: the app sends nothing by itself and contacts no server.
2. **Sidebar (iPad, unfolded Duo)**: the entry shows legacy's screen; « Préparer la demande » opens the same mail.
3. **No mail account on the device**: the alert « Mail indisponible », with legacy's message of each place.
4. **The mail**: legacy's subject and body, word for word. The recipient is HFR's address of legacy, a build setting (`ACCOUNT_DELETION_MAIL_ADDRESS` in `App/Config/Shared.xcconfig`), as ADR 0007 asks for the alert mail's.
5. Nothing on the device is erased. « Déconnexion » in the account menu removes an account from the app (LOT-081).

## UX evolutions (app lots)
None: GAP-166 is closed. When the layout changes from sidebar to tab bar on this entry (a fold, Slide Over), the Plus tab shows the sidebar's screen, as for every Plus entry.

## Removed (#1726, operator scope of 2026-12-13)
The first version of this lot (#745) replaced the mail by a screen with a link to HFR's « Données personnelles » page and an erase of one account's data on this device. Legacy has neither, so both went, with `AccountDeletionModel` and `AccountDataEraser` (`scripts/parity_guard.json`).

What stays of it, because the legacy import (LOT-158) reads it: the list of accounts erased by earlier builds, the Keychain item `hfr.legacyImport.erased.v1` (`KeychainErasedAccountStore`). An account a user erased before this change is still not brought back by the import:

- the accounts step skips an erased account; when it was legacy's main account, the global items stay its own and are skipped, not given to the account logged in now;
- the blocklist step skips a list filed under an erased account's pseudo or legacy display name; when legacy's accounts cannot be read (so its display name is unknown), the step waits for the next run;
- the super-favourites, smiley favourites and drafts steps write nothing when the account that receives them (`globalAccount`) is erased, and are done for good;
- a list that cannot be read (device locked, newer or corrupted format) holds those steps back to the next run; the other steps run. It is never overwritten.

No code adds to that list any more: its writers (`LegacyImporter.forget`, `ErasedAccountStore.insert`) and the per-account wipes of the stores went with #2069.

## Fixtures
None.

## Tests
`AccountDeletionTests`: the mail or the alert, the mail's text, the recipient from the build setting. The composer itself is not shown in a test.

## Device checks
On an iPhone with a mail account: the row opens the filled mail; Annuler and Envoyer close it (send to no one: cancel). Without a mail account: the alert. On an iPad: the screen, then the same. #1471.
