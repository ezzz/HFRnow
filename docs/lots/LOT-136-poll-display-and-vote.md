# LOT-136 — Poll display and vote

- **Module:** App (`App/SwiftHFR/Polls/`, hooks in `Reader/` and `Composer/ReplyPosting.swift`)
- **Difficulty / model:** medium · Sonnet (author, cloud child of cloud/orch) → Opus (reviewer, as the orchestrator's brief). LOTS.md routes the lot Opus → Fable; the routing deviation is the orchestrator's. A state-changing flow: merged by the orchestrator or the maintainer (AGENTS §8)
- **Issue:** [#226](https://github.com/ezzz/HFRnow/issues/226)
- **Depends on:** LOT-026 (`PollParser`), LOT-054 (`PollVoteFlow`), LOT-083 (reader)

## Legacy sources
`HFRswift/Swift/PollView.swift` (`PollViewModel`, `PollToolbarButton`, `PollSheet`, `PollContentView`, `PollResultRow`, lines 1-305) and `HFRswift/Swift/MessagesView.swift:4675-4680` (toolbar button) @ 2440d79. Vote write path: `PollVoteSubmitter` (`PollData.swift:45-99`), replaced by LOT-054, not touched here.

## Legacy counterpart
| SwiftHFR | Legacy @ 2440d79 |
|---|---|
| `Polls/PollModel.swift` | `PollView.swift` (`PollViewModel`: selection, `submitVote`) |
| `Polls/PollToolbarButton.swift` (#1702) | `PollView.swift:89-121` (`PollToolbarButton`) @ 87fe0d1c |
| `Polls/PollSheet.swift` (`ReaderPollFlow`, `PollSheet`) | `PollView.swift` (`PollSheet`, `PollContentView`, `PollResultRow`); `MessagesView.swift:4675-4680` |
| `Polls/PollVoting.swift` | none (legacy called `PollVoteSubmitter` directly) |

**Legacy at `2fe43da3`** (catch-up of #655): the poll button shows only for a usable poll and the sheet switches to the results after a vote (`9ec06a2b`, `HFRswift/Swift/MessagesView.swift:3232-3240`, `PollView.swift:43`): parity with this lot. `c7693a88` adds "Voir les résultats" on a votable poll, confirmed first because it forfeits the vote (`PollView.swift:167-174, 258`; POST `sondage_submit=Voir les résultats`, `PollData.swift:45-80`): ported by [#684](https://github.com/ezzz/HFRnow/issues/684). Poll creation is LOT-100.

## UX evolutions
GAP-059 (port, ezzz Swift layer).
- The button shows for a results poll too, as legacy @ 87fe0d1c (`MessagesView.swift:3296-3302`); at `2440d79` legacy showed it only for a poll not yet voted.
- HFR's closed / multi-pseudo notice and total line are shown (LOT-026 `Poll.notice`, `Poll.footer`). `b·needed`: it explains why a poll cannot be voted.
- After a vote the topic page is reloaded and the sheet shows the results from it; legacy closed the sheet and called `onVoteSucceeded`.
- A vote that may have been counted (`unconfirmed`) or that HFR says is already given reloads the topic and **cannot be sent again** from that sheet.

## Behaviour
- `ReaderPage.poll` is `PollParser.poll(in:)` of the page when `TopicPageMetadata.hasPoll`; a poll shape the parser refuses gives `nil` (LOT-026 "Callers": it never fails the page).
- `ReaderPollFlow` adds the poll button when the page has a poll, and the sheet. `PollToolbarButton` (#1702, legacy `PollView.swift:89-121` @ 87fe0d1c): a filled glass circle while a vote is open (« Sondage, vote disponible »), a plain accent symbol for results only (« Sondage, résultats »).
- `PollModel` holds the chosen answers and the phase (`idle`, `sending`, `voted`, `settled`, `failed`). Choosing a chosen answer again clears it (legacy `toggle`).
- Multi-choice poll (#2018, legacy `PollView.swift:29-41, 230-254` @ 87fe0d1c): « N choix possibles » above the answers, checkboxes instead of radio buttons, and an answer beyond the maximum is ignored. All the checked answers leave in one vote; « Voir les résultats » is offered as on a single-choice poll.
- Vote = `PollVoting.vote` = engine `PollVoteFlow.vote(_:in:session:)` in the current account's session (`LivePollVoter`, from `ComposerServices.pollVoter`; nil logged out: answers shown, no button, "Connectez-vous pour voter.").
- The answers are numbered (« 1. … »), « Fermer » closes the sheet and what went wrong is an « Erreur » alert, as legacy (`PollView.swift:148-150, 218-225, 250` @ `87fe0d1c`, #2056).
- Outcomes: `PollVoteResult` → "voted", topic reloaded, the results shown and no sentence, as legacy (a page without them says so). `unconfirmed`, `alreadyVoted` → "settled", topic reloaded, no new vote. Everything else (`network`, `sessionNotConfirmed`, `loginChanged`, `missingToken`, `rejected`, `notLoggedIn`, `unsupportedPoll`, `invalidChoice`) → "failed", sheet stays, another try allowed; HFR's own sentence is shown for `rejected`.
- « Voir les résultats » (#684, legacy `PollView.swift:54-86, 167-174, 258` @ 87fe0d1c), the last row of the answers while the vote is open: it only raises legacy's question « Voir les résultats ? » (« Annuler » / destructive « Voir les résultats », « Le forum indique qu'après cette action, vous ne pourrez plus voter à ce sondage. »). The destructive button sends it once (`PollVoting.viewResults`), then the topic reloads and the sheet shows the results. HFR's vote sentence is not shown (no vote was cast); a page without results says legacy's « Action envoyée, mais les résultats n'ont pas pu être chargés. ». Its failures end as the vote's: `unconfirmed` and `alreadyVoted` settle the poll and nothing is sent again; after any other failure the user may ask again, through the question. Not offered when the vote is not (logged out, a form not captured).
- The reload is the reader's `refresh()` of the page on screen, not HFR's refresh URL (`PollVoteResult.refreshURL`, page 1 in `W42`; whether it echoes another form page is pending capture, LOT-054 spec).
- The held model follows every loaded page's poll (`TopicReaderModel` → `PollModel.pageDidReload`): after the reload it shows the results. The sheet cannot be closed while sending; a reopened sheet reuses the held model while it holds a vote (`sending`, `voted`, `settled`), so a possibly-counted vote is never offered from a fresh form.
- Cost: when the page has a poll, `PollParser` parses the page a second time (whether HFR prints the poll beyond page 1 is not asserted, so no page-1 shortcut); polls are rare, measured: not.

## Edge cases
Poll absent on later pages (the poll is read from each page; whether HFR prints it beyond page 1 is not asserted); poll on a page that fails to parse it; logged out; closed poll; poll voted with a linked pseudo (`R33b` notice); double tap on "Voter" (`sending` blocks it); a vote in flight (the sheet cannot be closed), a sheet reopened or a topic reselected after a vote that may have been counted (the model is held by `TopicReaderModel.pollModel`, keyed on the account: it is reused while it holds a vote, so no fresh form is offered; re-voting after an unconfirmed vote needs leaving the topic reader; a followed link to the same topic opens a new reader with no held model, whose page is fetched after the vote), another account (fresh model).

## Pending capture
- Multi-choice polls: the logged-in form, HFR's answer to a vote of several answers (LOT-054) and the results page (#111).
- Guest votes (LOT-054): not offered.
- The page HFR refreshes to after a vote from a form at `page` ≠ 1.

## Fixtures
Reused: `R32b` (voting form, logged in), `R33a` (closed), `R20` (no poll), read in `LiveTopicPageSourceTests`. Vote answers are engine fixtures (`W42`, `W43`, `W44`).

## Tests
`App/SwiftHFRTests/Polls/PollModelTests.swift` (every `PollVoteError` case (and the session-health variants), reload counts; reopen keeps a vote in flight or possibly counted (`holdsVote`, `TopicReaderModel.pollModel`), one send, reload counts, no account, results), `PollMultiChoiceTests` (#2018), `LiveTopicPageSourceTests` (poll reaches `ReaderPage`; none on `R20`).

`PollShowResultsTests` (#684: the button only asks, one send, never again, the results replace the form, the only caller is the confirm button).

## Intentional differences from legacy
Success only on HFR's confirmation and a body that is the captured form's (LOT-054).

## Learnings
- A write flow's `unconfirmed` must end in a reload of the page, not in a "retry" button.
