# LOT-140 — Background MP check, badge and notification

- **Module:** App (`App/SwiftHFR/Notifications/`); the ledger in HFRStorage (LOT-091)
- **Difficulty / model:** medium (Opus 5.5 → Fable 5.2)
- **Issue:** [#230](https://github.com/ezzz/HFRnow/issues/230), with the operator's scope decisions of 2026-11-07 and the UI comparison of 2026-11-11 on that issue
- **Status:** Réglages › Notifications MP is legacy's (`AppSettingsView.swift:527-531` @ 87fe0d1c): « Badge messages non lus » only. The notification and its tap are legacy's since #2054: one fixed text, the MP list. The check always notifies and asks iOS for its next run after 60 s, as legacy (`MPBackgroundService.swift:37`); the prompt waits for a current account (#1172).
- **Depends on:** LOT-047 (`MPUnreadPoll`), LOT-044 (`SessionRefreshFlow`, not called here: see Behaviour), LOT-065 (credential store), LOT-126 (MP list), LOT-119 (settings screen); LOT-091's ledger (`NotificationLedgerStore`)

## Legacy sources
`git show 87fe0d1c:<path>` (AGENTS.md §2).

| Legacy @ `87fe0d1c` | What it does |
|---|---|
| `HFRswift/Swift/MPBackgroundService.swift:15, 21-31` | `BGAppRefreshTask` `com.hfrplus.refresh_mp`, registered from the app's `init` (`HFRswiftApp.swift:21`) |
| `MPBackgroundService.swift:35-44` | `scheduleAppRefresh`: `earliestBeginDate` = now + 60 s; called when the scene goes to the background (`HFRswiftApp.swift:31-35`) and at the start of every run (`:71`) |
| `MPBackgroundService.swift:48-55`, `HFRswiftApp.swift:27-29` | asks for notification permission (`.alert`, `.sound`, `.badge`) at every launch: the system shows the prompt once |
| `MPBackgroundService.swift:60-66`, `MainWindow.swift:1564-1567, 1779-1784` | app icon badge = `nb_mp` when `mp_badge_enabled`, else 0, set by the running app when either changes; the background run does not set it |
| `MPBackgroundService.swift:70-108` | one `GET https://forum.hardware.fr` (5 s) with the shared cookie jar, count from `cCatTopic red`; stores it in `nb_mp`; notifies when it is higher than the stored one |
| `MPBackgroundService.swift:140-160` | one notification, body "Vous avez un nouveau message privé", sound default, `userInfo` `destination = messages`, random identifier (they stack), no thread identifier |
| `Classes/HFRplusAppDelegate.m:186-212`, `HFRswift/Swift/Common.swift:55-67`, `MainWindow.swift:1656-1665, 1786-1788` | tap: a pending "open messages" flag in `UserDefaults`, the root selects the Messages tab and reloads it |
| `HFRswift/Info.plist:5-8, 211-215` | `BGTaskSchedulerPermittedIdentifiers` = `com.hfrplus.refresh_mp`; `UIBackgroundModes` `fetch`, `processing` |
| `HFRswift/Swift/AppSettingsView.swift:527-531` | section "Notifications MP": one switch, "Badge messages non lus" (`mp_badge_enabled`, default on) |
| `Classes/HFRplusAppDelegate.m:488` | the debugger command that simulates the task (device check) |

## Legacy counterpart (app lots)
- `App/SwiftHFR/Notifications/MPBackgroundCheck.swift` — `HFRswift/Swift/MPBackgroundService.swift (MPBackgroundService.performBackgroundCheck)` @ 87fe0d1c
- `App/SwiftHFR/Notifications/MPBackgroundScheduler.swift` — `MPBackgroundService.swift (registerBGTask, scheduleAppRefresh)` @ 87fe0d1c
- `App/SwiftHFR/Notifications/MPNotificationCenter.swift` — `MPBackgroundService.swift (requestNotificationAuthorization, updateAppIconBadge, scheduleNotification)` @ 87fe0d1c
- `App/SwiftHFR/Notifications/MPNotificationRouter.swift` — `HFRswift/Swift/Common.swift (MessagesNotificationNavigation)` @ 87fe0d1c
- `App/SwiftHFR/Notifications/MPNotificationSettingsSection.swift` + `MPNotificationSettingsModel.swift` — `HFRswift/Swift/AppSettingsView.swift (notificationsSection)` @ 87fe0d1c

## UX evolutions (app lots)
All `b·operator` (operator decisions of 2026-11-07 on #230), rows GAP-011, GAP-190, GAP-191, GAP-192 edited in the PR's `### Ledger`:
- (One notification per conversation and a tap that opens it: back to legacy's fixed text and list, #2054.)
- Réglages › Notifications MP gains "Vérifier les messages" (15 min to 4 h, Jamais; default 30 min), its footer, « Dernière vérification » and a button to iOS's notification settings (GAP-190).
- The background run sets the app icon badge too (GAP-192): legacy only set it from the running app, so the icon kept the last count the app saw.
- Réglages › Notifications MP gains a « Notifications » switch (default on) and an alert when a switch disagrees with iOS's settings (GAP-190, `b·operator`, operator decision of 2026-11-18 on #1060, D10).

## Behaviour

### Check (`MPBackgroundCheck.run(now:)`)
1. **Setting:** none: every run checks.
2. **Account:** the current (main) account of the credential store (LOT-065; the Keychain items are `AfterFirstUnlock`, Q-9). None, or an unreadable store → nothing is sent.
3. **Stamp:** `NotificationLedgerStore.markChecked(account:at:)` (no interval, as legacy; each run asks iOS for the next one 60 s ahead, `MPBackgroundService.swift:37` @ 87fe0d1c). The ledger unwritable → stop. A check is stamped whatever it then finds (LOT-091).
4. **Count:** `MPUnreadPoll(session:).unreadCount()` (LOT-047) on a session built from the stored cookies and `hash_check`, used for this run only and never written back to the store or to `AccountsModel` (D3). `nil` (no information), `.sessionExpired` or any error → stop: no notification, no badge change, nothing recorded (#230 acceptance, LOT-047 contract). `SessionRefreshFlow` is not called: the next foreground launch checks the session (`AccountsModel.restore`, #300) and asks for a new login; a background run has no one to ask.
5. **List:** `PageFetcher.privateMessages(page: 1)` + `PrivateMessageListParser` (LOT-126), never a thread page (E25: a thread page marks it read). A failure here keeps the count (step 6 records it with no thread set).
6. **News:** `recordNews(NotificationSummary(unreadPrivateMessages: count, unreadThreads: <topic numbers of unread rows of page 1>, listedThreads: <topic numbers of every row>, unreadThreadMarks: <their reply count and last post>))`, one actor step (LOT-091).
7. **Notification** (#2054, as legacy `MPBackgroundService.swift:93-101` @ 87fe0d1c): one « Vous avez un nouveau message privé » when an MP is new (`MPBackgroundCheck.announces`): the list read now and before, a conversation became unread; else the count rose from a recorded one. Several new MPs give one notification. No repeat for an MP already announced: a reply in a conversation still unread is no news (legacy's count does not move), nor when newer ones had pushed it off page 1: an unread conversation the list no longer holds stays in the ledger while the count leaves room for it, and counts as news again only if the count went up; and after an announcement from the count alone the ledger forgets the conversations (`forgetThreads`), so the next list read is a baseline.
8. **Badge:** `setBadgeCount(count)` when `mp_badge_enabled`, else 0.

At most 2 requests per run (`GET /`, the MP list page 1), as the operator decided.

### Notification (`MPNotificationCenter.content()`)
Legacy's (`:140-160`): the fixed body, no title, no pseudo, the default sound, `userInfo` `destination = messages`, a random identifier, 3 s later. No category.

### Scheduling (`MPBackgroundScheduler`)
- SwiftUI's `.backgroundTask(.appRefresh("com.hfrplus.refresh_mp"))` scene modifier is the handler (legacy registers the same identifier, so the system keeps the update path); the run reschedules first, as legacy.
- `earliestBeginDate = now + interval` (operator: "ce délai est un minimum, pas une garantie"); "Jamais" cancels the pending request. Scheduled when the scene goes to the background, at the start of each run, and when the setting changes.

### Permission
The prompt (`requestAuthorization([.alert, .sound, .badge])`) is no longer asked at launch as legacy did (`HFRswiftApp.swift:27-29` @ 87fe0d1c, operator's comparison of 2026-11-11), but in context (#1172, HIG › Privacy « Requesting permission »: avoid asking at launch, ask when a feature needs it): `MPNotificationPrompt` asks when an account becomes current (`AppLifecycle.currentAccountChanged`: a stored account restored, a login, a switch), only while iOS never asked (`.notDetermined`) and « Notifications » or "Badge messages non lus" is on. Logged out, nothing is asked. Réglages still asks when either switch is turned on (below). The prompt comes before the account's legacy import step, never over its summary. iOS shows the prompt once whatever asks.

### Tap
`AppDelegate` is the `UNUserNotificationCenter` delegate through a main-actor conformance (the async handler returns on the main actor). `MPNotificationRouter.shared` holds the tap. The root selects Messages and `MessageListModel.showList()` closes the open conversation and reloads the list, as legacy (`MainWindow.swift:1656-1665`); a notification an earlier build left with a conversation's number does the same. A tap that cold-launches the app waits for the root to be built.

### Foreground
- The running app sets the icon badge from the Messages badge count (`RootModel.unreadPrivateMessages`, which already applies `mp_badge_enabled`), as legacy `MainWindow.swift:1779-1784`; a badge iOS did not show (no badge permission yet, or refused) is set again when the app is back on screen, a shown one is not (legacy sets it on every return, `MainWindow.swift:2588-2593` @ 87fe0d1c; #1060).
- What the app shows is recorded in the ledger (LOT-091 rule, legacy `HFRplusAppDelegate.m:706`): every count a page announces (`record(unreadPrivateMessages:)`), and, after the newest list load applied, page 1's unread set as shown with its reply counts and last posts (#571), never on the signed-out content; a read or a mark unread here (a mark unread before its reload, which may fail) changes that conversation alone (`NotificationLedger.setThread`, #1006: the list on screen may predate a background check, so a stale set never replaces the ledger's; tests `MPNotificationStaleListTests`). The list records no count: it carries none, and the badge's can be stale. A superseded load records nothing. The member's own "Marquer comme non lu" is therefore not news. A conversation seen unread in the app is not notified by the next background run; one read here leaves the ledger's set, so its next reply is.

### Settings (Réglages › Notifications MP)
- « Notifications » (`mp_notifications_enabled`, new, default on, so an absent key keeps notifications on; never synced; operator, 2026-11-18, #1060): off, the check shows no notification (step 7); the badge keeps following "Badge messages non lus".
- "Badge messages non lus" (`mp_badge_enabled`, legacy).
- "Vérifier les messages": 15 min, 30 min, 1 h, 2 h, 4 h, Jamais (`mp_check_interval`, minutes, `0` = Jamais, default 30; an unknown stored value reads as 30). Footer « Au plus souvent toutes les <durée>. iOS décide du moment réel ; ce délai est un minimum, pas une garantie. » (« Aucune vérification en arrière-plan. » for Jamais).
- « Dernière vérification : <heure> » from the ledger of the current account (absent before the first one).
- « Réglages des notifications » opens iOS's notification settings of the app (`UIApplication.openNotificationSettingsURLString`).
- When a switch disagrees with iOS's settings (`notificationSettings()`, #1060): « Notifications » on while iOS refuses notifications, or "Badge messages non lus" on while iOS shows no badge (and iOS has been asked), an alert « Notifications désactivées dans iOS » / « Autorisez SwiftHFR dans Réglages › Notifications pour recevoir les messages privés. » (badge: « …pour voir la pastille sur l’icône. »), buttons « Ouvrir les réglages » and « Annuler ». iOS is read each time Réglages appears (back from a sub-screen too) and each time the app is active again; each kind of alert is shown at most once per opening of Réglages (the life of its `SettingsView`: a pop back from Thème is not a new opening), and never over another alert. Refused notifications take the badge with them: with « Notifications » on, their alert alone is shown, never a badge alert after it. Turning a switch on checks it again, even after its alert this opening. « Notifications » or « Badge messages non lus » turned on while iOS never asked shows the system prompt, no alert (the badge too since #1172: an account can be current without the prompt when both switches were off). The checks and the alert hang on the Réglages `Form` (`mpNotificationPermissionChecks`), not on a row of the lazy list, so they run with the section out of sight.
- No Do Not Disturb option: the app cannot read Focus, and iOS filters per Focus (operator).

### Logs
No pseudo, no subject, no count in logs (operator): only the outcome kind.

## Edge cases
- First check of an account: the ledger records the thread set silently (LOT-091 baseline); the count rule of the ledger would report the count as news, but no notification is built from the count when the list was read.
- Two runs with no change: no news (ledger), no notification.
- An unknown or expired answer: nothing recorded, nothing notified, badge kept.
- Account switched between a run and a tap: the tap opens the current account's list.
- A list read with no conversation newly unread sends nothing, even when the count rose (the count alone can rise from an older count the app recorded; a reply to a conversation already unread is not announced, #2054).
- A member who never opened Messages and whose list was never read by a check has no thread baseline: the first check that reads the list records it silently, so a conversation new at that moment is not notified (once per account; LOT-091 baseline).
- The ledger file unwritable: `markChecked` throws → the run stops (no notification loop, LOT-091).

## Fixtures
Captures read in place (no new fixture): `R336`-`R338` (#567, reply in an unread one-to-one conversation), `R610a`/`R610b` (an older read row becomes unread, #610), `R610e`/`R610g` (group row, creator's list), `R13u1`, `R13a` (MP lists), through `PrivateMessageListParser`.

**Reply in an already-unread conversation (#571):** it changes only `repliesCount` and the last-post date (`R336` → `R337` → `R338`, HFR-PROTOCOL §6c LOT-140). The ledger still keeps both per unread conversation (LOT-091 thread marks), but the check no longer announces it (#2054): legacy's count does not move. App test `MPBackgroundCheckTests/replyInAnUnreadConversation`.

## Intentional differences from legacy
| # | Legacy | Port | Why |
|---|---|---|---|
| D3 | shared cookie jar, cookies the answer sets kept | a session for the run only, written back nowhere | one session per account (LOT-081), no stale write (LOT-047 D3) |
| D4 | `earliestBeginDate` 60 s | the chosen interval (default 30 min) and the ledger's interval guard | operator 2026-11-07 |
| D5 | the background run never sets the icon badge | it does, per `mp_badge_enabled` | an icon badge that only moves while the app runs is stale whenever it matters |
| D6 | `UIBackgroundModes` `fetch` and `processing` | `fetch` only | `processing` serves `BGProcessingTask`, which neither app uses |
| D7 | one global `nb_mp`, `nb_mp_failure` | the per-account ledger (LOT-091 D1-D4) | LOT-091 |
| D8 | tap opens the Messages tab | the conversation, or the list for a summary | operator 2026-11-07 |
| D9 | notification triggered 3 s after the check (`UNTimeIntervalNotificationTrigger(timeInterval: 3)`, `MPBackgroundService.swift:148`) | delivered at once (`trigger: nil`) | nothing waits on the delay; a background task should finish quickly |
| D10 | Notifications MP has the badge switch only (`AppSettingsView.swift:527-531` @ 87fe0d1c); the app never reads iOS's notification settings | a « Notifications » switch (`mp_notifications_enabled`, default on: off, no notification, the badge kept) and an alert when a switch disagrees with iOS's settings | operator 2026-11-18 (#1060): a member who turned notifications off in iOS, or never allowed them, was not told |

## Tests
- HFRClient `MPNotificationPlanTests` (Linux): texts of a one-to-one and a group row from captures, identifiers, order, the burst limit (5 → five, 6 → summary), an unknown number, an empty news list.
- HFRStorage `MPCheckIntervalTests`: values, default, an unknown stored value.
- App `MPBackgroundCheckTests`: Jamais sends nothing; not due sends nothing; `nil` / expired / network error → no notification, no badge, nothing recorded; a list failure keeps the count; two identical runs → one notification; badge off → 0; first run silent. App `MPNotificationRoutingTests` and `MessageListModel` open-from-notification test.
- App `MPBackgroundCheckTests/notificationsOff` (#1060): « Notifications » off → nothing delivered or withdrawn, news recorded, badge kept.
- App `MPNotificationPromptTests` (#1172): logged out nothing is asked; an account becoming current asks once while iOS never asked, never after an answer, nor with both switches off; only `LiveNotificationPermission` calls `requestAuthorization(options:)`. `MultiWindowTests`: the prompt follows the account change once, never the launch.
- App `MPNotificationPermissionTests` (#1060, fake `NotificationPermissionReading`): the stored switch (absent = on), the alert for each iOS state, once per kind per opening with iOS read on every return, the badge alert after the notifications one, one alert at a time, the prompt when iOS never asked, the French texts. `MPNotificationChecksHostedTests`: the real Réglages screen, the section out of sight, shows the alert on opening and reads iOS again on coming back.

## Learnings
To copy into AGENTS.md §11 when the lot closes.
