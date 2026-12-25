# LOT-084 — Reply composer (send, drafts, errors)

> **Replaced in part by [#2032](https://github.com/ezzz/HFRnow/issues/2032) (operator, 2026-12-24: as legacy).** A confirmed send shows « Hooray », closes after 0.8 s and
> reloads the last page in place (`reloadAfterReply`), at its end when nothing newer is on it; from another page nothing moves. A failed send, unconfirmed ones included,
> is legacy's sentence in a toast (`ComposerMessages.sendFailure`), the text kept: no banner, no "Voir le sujet", no `.checkTopic`,
> no `showLatestPost`. Nothing is resent by the app. The reader's composer is a full-screen cover on the iPad too.

- **Module:** App (`App/SwiftHFR/Composer/`, entry point in `App/SwiftHFR/Reader/`)
- **Difficulty / model:** medium (Opus 5.5 → Fable)
- **Issue:** [#176](https://github.com/ezzz/HFRnow/issues/176) (MVP, roadmap [#166](https://github.com/ezzz/HFRnow/issues/166))
- **Depends on:** LOT-048 (`PostingFlow`, `PostingError`, `PostingResult`), LOT-063 (`DraftStore`, `DraftContext`), LOT-081
  (current account and its session, `AppEnvironment`), LOT-083 (reader, `TopicReaderModel`), LOT-033 (`answerFormURL`)

As a logged-in member reading a topic, I write and send a reply from the reader. Quote, multi-quote, edit, new topic,
private messages, smileys, formatting, images and polls are other lots.

## Legacy sources

Legacy app: `master` of ezzz/HFRnow (read-only), SwiftUI layer `HFRswift/`. Functional reference only; no view is copied.

| Legacy | Replaced by |
|---|---|
| `HFRswift/Swift/MessagesView.swift:4557-4569` (`openQuickReplyComposer`: draft text, `composerSubmitURL = topicAnswerURL`), `:5481-5494` (menu "Répondre" only when `topicAnswerURL != nil`), `:3744` (`topicAnswerURL` read from the page) | `TopicReaderModel.replyTarget` (the page's `answerURL`), "Répondre" toolbar button |
| `HFRswift/Swift/MessagesView.swift:5324-5338` (`AnswerView` in a full-screen cover) | `ReplyComposerView` (sheet) + `ReplyComposerModel` |
| `HFRswift/Swift/AnswerView.swift:1462-1526` (`postMessage`: success toast, text cleared, draft cleared, dismiss; any error → toast, text kept) | `ReplyComposerModel.send()`, `ComposerMessages` |
| `HFRswift/Swift/ReplyService.swift:144-185` (`postReply`: form fetched from the answer URL at send time) | `LiveReplyPoster` over `PostingFlow.loadForm` + `reply` (LOT-048) |
| `HFRswift/Swift/AnswerView.swift:137-190` (`ReplyDraftStore`: one active draft per topic in `UserDefaults`), `:277-285` (`ComposerDraftPersistence`), `:603-620` (saved on `onDisappear` only), `:1501-1510` (cleared after a successful post) | `DraftStore` (LOT-063), context `.reply(topic:page: 1)`, debounced autosave |
| `HFRswift/Swift/MessagesView.swift:5019-5049` (`reloadAfterPostedReply`: reload only when on the last page) | `TopicReaderModel.composerDidClose` / `showLatestPost` |
| `HFRswift/Swift/AnswerView.swift:3143-3175` (`ReplyTextEditor`, a `UITextView` rewritten from SwiftUI state); legacy backlog HFR-001 (third-party keyboards; backlog p. 501, back in 4.0.1 p. 502-505, [user feedback](../research/user-feedback-p450-510.md)) | SwiftUI `TextEditor`, default keyboard type |

## Behaviour

**Entry.** `ReaderPage.answerURL` is LOT-033's `answerFormURL` (the first link of `#repondre_form`, `https` on the forum
host; a non-default port is refused too, as `PostingFlow` does). `TopicReaderModel.replyTarget` is non-nil when the page
on screen has that link **and** names its topic (the draft key), and the link's own `cat` and `post` name that same
topic (`HFRURL.topicID(in:)`; `#repondre_form` comes after the messages in `R61d`, so a parser slip never posts to
another topic); the reader's "Répondre" button is active only then and only with a current account
(`AppEnvironment.composer`, nil when logged out), and `ReaderReplyFlow` presents the sheet. The link is absent logged out (`R20`, `R31`) and present logged in
(`R21`, `R61d`). A locked topic seen by a member (`R122a`, verified) has no form either: a page of messages served
logged in (non-empty search `hash_check`, `ReaderPage.servedLoggedIn`) without the form shows the button greyed and
disabled, « Sujet fermé » (`ReaderReplyButton`, operator 2026-12-03, #1650), and the « … » menu offers no « Répondre ».
Logged out, a page served anonymously to an account (expired session, `R20`/`R31`) and a page without messages (the
maintenance page, a `.hop` notice) show no button. This departs from legacy @ 87fe0d1c, whose bottom-bar button
ignores the form (`MessagesView.swift:5680-5691`) and fails on send (`AnswerView.swift:1462-1467`); only its « … » item
checks it (`MessagesView.swift:5587`). A page without the form for another reason reads « Sujet fermé » too (accepted by
the operator): a ban or a category the account may not post in (not captured), a private conversation its owner deleted
(`RU2`), and an answer link the parser refuses (host or scheme: `answerURL` is nil). A link the parser keeps but
`replyTarget` refuses (another topic or port) shows no button. If HFR serves no form at send time, the
composer shows HFR's own sentence (`PostingError.formUnavailable(message:)`).

**Typing** (#437, `KeyboardEmoji`). An insertion in the text that holds a keyboard emoji is refused whole, with no message, as
legacy (`AnswerView.swift:3292-3297`, `:3367-3373` @ 87fe0d1c): typed, or pasted with other text, nothing goes in and the caret or
selection stays. Legacy's rule is a scalar shown as an emoji by default or able to take a skin tone, so ✅ and ☝ are refused although
HFR keeps them, and 🌶 goes in although HFR cuts the message there: the check at send catches it. The subject and recipient fields
have no such rule, as in legacy. `TextEditor` gives the text after the change, not the insertion: a change is refused when it
adds a keyboard emoji to the ones already there, and the selection given back is the part of the old text it replaced. The system's
undo, which legacy does not filter, cannot be told from typing: a text the composer already had is accepted, so typing again an emoji
just deleted, at the same place, goes in too.

**Sending** (`ReplyComposerModel.send`). Refused locally, nothing requested: blank text (Send disabled) and characters
with a scalar above U+FFFF (Q-3: HFR cuts the message at the first one and answers success, `W12`), listed in the
message. Most emoji never get that far: see Typing. Then the exact text is written to the draft, and `ReplyPosting.reply(_:formURL:)` runs: `LiveReplyPoster` fetches
the composer at `formURL` through the **current account's** session (`AppEnvironment.session`, decision Q-8) and posts
with LOT-048's `reply`. One send at a time; the editor, Cancel and swipe-to-dismiss are disabled while it runs.

- `PostingResult` (HFR confirmed this reply, LOT-048 §8): the draft is discarded, the sheet closes with `.sent`, and
  `TopicReaderModel.composerDidClose` shows HFR's sentence ("Votre réponse a été postée avec succès !") in a banner for 4 s and opens the topic's latest
  post (below).
- Any `PostingError`: the text stays, the draft keeps it, `ComposerMessages` says what happened. HFR's own sentence is shown
  for `rejected` (flood, empty body `W33`, bad token) and `formUnavailable`; `notLoggedIn` sends to the Comptes menu;
  transport failures say nothing was sent. Only `unconfirmed` says the reply may have been posted; it offers "Voir le
  sujet", which closes with the draft kept (`.checkTopic`) and opens the latest post, so the user checks before sending
  again. Nothing is ever resent automatically.

**Latest post** (`TopicReaderModel.showLatestPost`). HFR's refresh after a reply is not used. The only public reply
captured posted a form fetched at `page=1` (`R61b`, body `page=1`) and refreshes to page 1 (`W30`:
`…sujet_6510_1.htm#bas`), while the reply landed at the end of the last page (`R61d`). Whether HFR echoes the form's
`page` is pending capture (an edit posted with `page=30` refreshes to page 30, `W31`; the app's answer link carries the
page shown, `R61d`). The reader asks for page `maxPage + 1` of the topic shown (the reply may have opened a page; past
the end HFR redirects to the last page, `R24`, on `forum2.php` and on the canonical path) and opens it at its last
message (never the continuation block).

**Drafts** (LOT-063). Context `.reply(topic:page: 1)`: one reply draft per topic and account, whatever the page (legacy: one
per topic). The account is the current one (`md_user` key). `ComposerServices.liveDrafts` is the app's single store,
`Application Support/Drafts/drafts.json`.

- Restored when the sheet opens; the editor is disabled until it is read, and nothing is written before, so a stored
  draft is never overwritten unseen.
- Saved while typing, 1 s after the last keystroke (one write per pause, LOT-063 asks to debounce), through the same
  `persist` as every other save (LESSONS 48); written at once when the app leaves the foreground and when the sheet goes
  away without « Fermer » (a swipe down, or an account switch rebuilds the screens).
- « Fermer » asks nothing (#1943, parity reset #1911): it writes the text as the draft and closes, as legacy's dismiss
  (`AnswerView.swift:603-619`, `ReplyDraftStore.saveActiveText` `:166-189` @ `87fe0d1c`); an emptied text removes the draft.
  Swiping the sheet down is allowed again and keeps the text the same way (UXD-15); it stays blocked while a send runs and
  after an unconfirmed one, so that close goes through « Fermer » or « Voir le sujet » as `.checkTopic` (legacy has no
  unconfirmed state: any failure is a toast, `AnswerView.swift:1518-1524`). The
  "Garder ce texte ?" question (« Garder le brouillon » / « Supprimer le brouillon » / « Continuer la saisie ») is gone.
- Discarded only after a confirmed send or when the text is emptied. A pending autosave is cancelled and a running one awaited before
  any discard (each autosave waits for the one it replaced), so it never brings the draft back.
- A blank (whitespace-only) text is stored as no draft.
- A draft file that cannot be read or written shows a warning; the text on screen stays and can be sent. "Voir le sujet"
  closes only once the draft is written; otherwise the sheet stays open with the warning. « Fermer » always closes
  (#1943: the warning's « Fermer sans enregistrer » exit is gone): when the write is refused it closes as
  `.closedWithoutSaving`, the pending autosave cancelled, nothing written afterwards and a stored draft left as it was,
  so a store that refuses every write never traps the user in the sheet; after an unconfirmed send it closes as
  `.checkTopic`, so the reader still opens the latest post (the text is gone, a retyped reply could post twice). The
  store is not reloaded on the way: a read that works again would let a write replace a stored draft the editor never
  showed.

**Editor.** SwiftUI `TextEditor`, `.body` (Dynamic Type), default keyboard (no `asciiCapable`, third-party keyboards work),
focused on open. The sheet's keyboard safe area keeps the caret above the keyboard; the editor never rewrites its text
(legacy cursor jumps came from re-applying state to a `UITextView`).

**Layout** (#653). Legacy's top bar: "Fermer" (`xmark`, the close choice below), "Brouillons" (LOT-101), the title, "Envoyer"
(`arrow.up`); the editor in a rounded card with legacy's control row (clear, undo, redo, Smileys, GIF, image, **Aa**) just under
it; on iPhone every composer is a card docked on the keyboard that grows with the text, the page visible and scrollable above,
its taps ignored meanwhile. Spec: [LOT-174 § Composer layout and control row](LOT-174-formatting-toolbar.md#composer-layout-and-control-row-653-m4).

## Edge cases

- Account switch while the sheet is open: `RootView` rebuilds the navigation; the sheet goes away and its text is saved as
  the previous account's draft. The poster keeps the session it was built with, so a send already running stays that
  account's (Q-8).
- Several pages of new posts between the last load and the reply: `maxPage + 1` may not be the last page; the reader shows
  the page served and its number.
- Another member posts between the reply and the reload: the last message is theirs, the reply just above.
- The draft cannot be deleted after a confirmed send (disk error): the reply is still reported as sent; the stale draft
  comes back at the next reply in that topic, where the user can discard it.
  Keeping the sheet open instead would leave Send enabled on a posted text (double post).
- A latest-post load that fails: "Réessayer" asks the same page again and still opens at its last message.
- An `unconfirmed` reply that was in fact posted, sent again by the user: a double post. The message says to check first.
- The page names no topic (a canonical path whose page has no form fields): no "Répondre" (no draft key).

## Fixtures

No new capture. `R61d` (logged in, answer link, own post last), `R20` and `R31` (no answer form) feed
`ReplyEntryTests` through `LiveTopicPageSource.parse`. Sentences of `W30`, `W33` and HFR-PROTOCOL §7 E15 are used as
scripted outcomes; the posting itself is LOT-048's, tested on `R61b`, `W30`–`W33` there.

## Tests

`App/SwiftHFRTests/Composer/`:
- `ReplyComposerSendTests`: a confirmed reply is sent once through the topic's form and clears the draft; every other
  outcome (13 cases) keeps text and draft with its message, `mayHavePosted` only for `unconfirmed`; non-BMP refused
  before any request (BMP characters sent); blank text; one send at a time, typing and Cancel ignored meanwhile; the
  draft holds the exact text before the request leaves; a pending autosave never brings the draft back; "Voir le sujet"
  only after `unconfirmed`; typing clears the failure message.
- `KeyboardEmojiTests`: what is refused whole and silently, what goes in, the refusal at send of what goes in, deletion and undo around
  an emoji already there, text and selection given back to the editor, nothing of it in the draft; `KeyboardEmojiHostedTests`: the
  real editor drops the emoji.
- `ReplyComposerDraftTests`: restore per topic and account; one write per typing pause; restore after a kill (new store
  on the same file); background flush; nothing written before the restore; « Fermer » keeps the text without asking, with
  no late write, or removes an emptied draft; a blank text leaves no draft; "Voir le sujet" stays open when the draft
  cannot be written; write and read failures reported; « Fermer » with a store that refuses the write still closes, leaves
  the stored draft and writes nothing afterwards (#1943).
- `ReplyEntryTests`: the reply is offered only with an answer form and a topic, and not when the answer link names
  another topic; after a confirmed reply the reader asks
  for `maxPage + 1`, opens at the last message (not the continuation block) and shows HFR's sentence, on `forum2.php` and
  canonical paths; after an unconfirmed one the same page without sentence, after a plain close nothing; `R61d`
  gives its answer link, `R20` and `R31` none; the live poster refuses an off-forum link without a request; HFR's
  sentence is shown on refusals; only `unconfirmed` says "peut-être".

Shown to fail without the change (each mutation run locally makes its test fail): no discard after a confirmed send, no
local non-BMP check, no debounce, no wait for a running autosave before a discard, no save before sending, closing before
the restore, `maxPage` instead of `maxPage + 1`, the continuation block as last message, no `answerURL` from the page, a
reply offered without answer link, `mayHavePosted` on every failure, no latest post after a confirmed or an unconfirmed
reply; CodeRabbit round 1: closing on a failed keep, discard or "Voir le sujet" write, whitespace stored as a draft;
Fable round (reasoned, not run on a Mac): no exit while the store refuses writes, no autosave cancel on that exit, a reply
offered on an answer link to another topic; Fable delta: no latest post after closing without saving an unconfirmed
reply. The autosave
chaining (a replaced save that already woke up) has no failing test: `DraftStore` is an actor and that save is enqueued
before any later discard on the main actor, so the race cannot be produced; the chain removes the dependency on that
order.

## Pending capture

- What HFR answers to a reply POSTed to a locked topic, or to a topic where the account may not post (#131). The pages
  themselves are captured: a locked topic seen logged in has no answer link (`R122a`, the button reads « Sujet fermé »,
  #1650), and its reply composer GET is the ordinary form (`R131a`, `R131b`). HFR's sentence is shown if it serves no form.
- Edit or quote form whose stored text starts with a newline (#130): not used by the reply composer (empty composer).
- A public reply posted from a form fetched at another page than 1 (the app's case, `R61d`'s link carries the page
  shown): whether HFR's refresh echoes that `page`. Not needed: the reader does not use the refresh.

## Intentional differences from legacy

1. Success only on LOT-048's confirmation of this reply (legacy: no link in `.hop`, `W17b` was a "success"); legacy's
   "Hooray" toast becomes HFR's own sentence.
2. Drafts per topic and account in LOT-063's file store, saved while typing (legacy: `UserDefaults`, saved on dismiss
   only, one store for every account); the archived drafts list (legacy `ReplyDraftPickerSheet`, 3 per topic) is not
   ported here: it is [LOT-101](LOT-101-archived-drafts.md) (M4, legacy at `2fe43da3`, #655), which keeps it in the same store.
3. Cancel asks keep / discard; swipe-down is blocked while there is text (legacy: swipe kept or lost the text depending
   on the path, user feedback p. 498-506).
4. The non-BMP characters that typing lets through (« Typing » above) refused before sending, with the list (legacy Swift sent them
   and HFR cut the message).
5. After a reply the reader opens the topic's latest post wherever the user was reading (legacy reloaded only when the
   last page was on screen).
6. Every failure message says whether something may have been posted (legacy: `localizedDescription` or "Ooops").

## UX evolutions (H.1)
Classification of directive H.1 (2026-11-01): the `H.1` column of [GAP-LEGACY-VS-SWIFT.md](../migration/GAP-LEGACY-VS-SWIFT.md#convergence-classification-h1). The decision of each UXD row (2026-11-02) is in [the decisions table](../migration/GAP-LEGACY-VS-SWIFT.md#ux-decisions-of-2026-11-02). The code names its legacy counterparts in `// Port of …` comments (AGENTS.md §4), added by [#378](https://github.com/ezzz/HFRnow/pull/378).
- GAP-092 draft per topic and account, autosaved: kept (no lost text; `master` has per-topic drafts). Swipe-down blocked while text is present: `b`, shipped, decided 2026-11-02, **UXD-15** (recommendation: dismiss saves the draft, as legacy).
- GAP-100 errors that say whether anything was posted, never resent: `a` (safety; same toast flow, better wording).
- GAP-095 emoji: refused while typing as legacy (`a`, #437); the refusal at send stays for what legacy's rule lets through (`b`, **UXD-16**).

### Decisions of 2026-11-02 (UXD)

Operator decisions on [#379](https://github.com/ezzz/HFRnow/issues/379): every UXD row takes its recommendation. M4 is the validated legacy parity, M5 the evolutions.
- **UXD-15:** per-topic and per-account drafts are kept (an operator exception to "defaults keep the legacy UX": no lost text, and `master` has them). **A** for swipe-down: dismissing saves the draft ([#429](https://github.com/ezzz/HFRnow/issues/429), M2).
- **UXD-16: A.** Keyboard emoji are silently blocked while typing, as in the legacy app: this lot shipped the opposite (free typing, refusal at send), so the port is a follow-up ([#437](https://github.com/ezzz/HFRnow/issues/437), M2); the send-time refusal stays as the safety net for pasted text.
  Replaced for pasted text by the 1:1 parity reset ([#1911](https://github.com/ezzz/HFRnow/issues/1911), 2026-12-23): a paste that holds a keyboard emoji is refused whole while typing, as legacy; the refusal at send catches what legacy's rule lets through.
- **UXD-19: A.** Session expired while composing: the "Session expirée" toast keeps the text and nothing is ever resent automatically (already here).

## Learnings

- A reply form fetched at `page=1` refreshes to page 1 (`#bas`, `W30`), not to the page that holds the reply; whether HFR
  echoes another form `page` is pending capture. To show the new post, ask past the last page (`R24` redirects to the
  last one).
- A debounced save and a discard race: cancel the pending save and await a running one before discarding, or the draft
  comes back after a confirmed send.
