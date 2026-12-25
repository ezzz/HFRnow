# LOT-054 — Poll vote

- **Module:** HFRClient (classifier context in HFRParsing)
- **Difficulty / model:** medium · Opus (author) → Fable (reviewer)
- **Issue:** #80 (and the poll-vote part of #395)

## Legacy sources
- `HFRswift/Swift/PollData.swift:45-99` @ 2440d79 (`PollVoteSubmitter.submit`, `parseVoteResponse`): posts the poll's hidden fields from a `[String: String]` dictionary (random order, one `hash_check`) plus the chosen `reponse`, without `sondage_submit`, through `URLSession.shared`; any answer whose `.hop` has no `<a`/`<input`, **or with no `.hop` at all**, is a success.
- Poll form parsing: LOT-026 (`PollParser`, `docs/lots/LOT-026-poll-parser.md`).

## Behaviour
`PollVoteFlow.vote(_ choice: Int, in poll: Poll, session: HFRSession) async throws(PollVoteError) -> PollVoteResult`.

1. **Form check, nothing sent**: `poll.kind` must be `.votable` (else `notVotable`). The form must be the captured one (`R32a`, `R32b`, `R83`): hidden inputs exactly `cat, p, page, sondage, owntopic, subcat, numeropost, hash_check`, ASCII-digit values, `cat` and `numeropost` positive, every answer field `reponse` (else `unsupportedPoll`: a body would be guessed), or a multi-choice poll's ([below](#multi-choice-poll-2018)). `choice` must be an option id (else `invalidChoice`).
2. **Session check**: LOT-044 `SessionRefreshFlow` must say `.valid` (else `sessionNotConfirmed`; a failed check is `network`), as every flag write since #314. It also records a fresh token. Since #1424 a check HFR confirmed less than 60 s ago for the same login stands for it (`SessionRefreshFlow.checkBeforeWrite`): no GET, the token is the one that check recorded; a failed vote drops it. The session's identity and login generation are read before the check (#340): a login adopted after it, of another account or the same one, gives `loginChanged` and sends nothing. The comparison, the token read and the request build happen in one turn of the session actor (`PostingSession.send(since:)`), with a cancellation check, so no login lands between them. `URLSession` attaches the cookies later: a login adopted in that window sends the checked token with the new cookies (every send of the kit has that window). How the vote endpoint answers that pairing is pending capture, so the outcome is unverified.
3. **One POST** to `https://forum.hardware.fr/user/vote.php?config=hfr.inc` (the form action), redirects not followed, body exactly `W42`'s: `hash_check, cat, p, page, sondage, owntopic, subcat, numeropost, hash_check, reponse=<choice>, sondage_submit=Voter`. Both `hash_check` copies are the **session's** token (per-account, HFR-PROTOCOL §5), not the page's, so a poll read in another account's page or a stale page still posts this account's token. No token → `missingToken`, nothing sent.
4. **Answer** (LOT-037 `HopResponseParser`, new `Context.pollVote`):
   - success = link-less `.hop` whose whole text is "Votre vote a bien été pris en compte !" **and** a refresh to an `https` forum URL (`W42`: `/hfr/<cat>/<sub>/sujet_<post>_1.htm`) (with or without the sub-forum directory, as the list links of `R04`/`R27`) whose category slug is the forum `ForumCatalogue` maps to the form's `cat` and whose file name is `sujet_<the form's numeropost>_<page>.htm` (the sentence names no poll: the refresh is HFR's only tie to this vote, and a topic number is one category's) → `PollVoteResult(topic, choice, message, refreshURL)`; the app reloads `refreshURL` to show the results. A confirmation refreshing to another topic is `unconfirmed`.
   - `.hop` + back link "Désolé, vous avez déjà voté !" (`W43` same account, `W44` linked account) → `alreadyVoted`.
   - logged-out sentence → `notLoggedIn`; other link/input `.hop` or `W17b` plain text → `rejected(message)`.
   - a redirect, another write's "avec succès" confirmation, any other page → `unconfirmed(.unrecognizedAnswer)`; transport failure after sending (incl. HTTP status) → `unconfirmed(.transport)`; a request refused before leaving → `network`.

The vote sentence is a success under `.pollVote` only; under `.write` `W42` stays `unrecognized` and the write confirmations are `unrecognized` under `.pollVote` (corpus sweeps in `HopResponseParserTests` and `HopResponsePollVoteTests`).

### « Voir les résultats » (#684)
`PollVoteFlow.viewResults(of poll: Poll, session: HFRSession) async throws(PollVoteError) -> PollVoteResult` (legacy `PollVoteSubmitter.Action.viewResults`, `PollData.swift:48-51, 71-73` @ 87fe0d1c): the same four steps with the form's second submit. The body is exactly `W684`'s: the same fields, no `reponse`, `sondage_submit=Voir les résultats`. HFR answers with the vote's sentence, so the result's `choice` is nil and the client knows which submit it sent. It **forfeits the vote** (`R684a`, `R684b`): the app asks the user first, and nothing sends it again.

### Multi-choice poll (#2018)
`PollVoteFlow.vote(_ choices: Set<Int>, in poll: Poll, session: HFRSession)`; the one-answer `vote` calls it. When `poll.maxChoices` is above 1, the form must be `R111a`'s: the same hidden inputs, and the answer at position K named `reponseK`. The body is the vote's with one `reponseK=1` per chosen answer, in the form's order, instead of `reponse=<choice>` (legacy `PollData.swift:63-70` @ 87fe0d1c, and what a browser sends for checked boxes of value `1`). No answer, more than `maxChoices`, or one that is not an option: `invalidChoice`, nothing sent. The four steps, the single send and the answers are the vote's: only `W42`'s sentence and refresh to the topic are a success. `viewResults` works on it unchanged.

## Edge cases
- Cancelled task: `network(.cancelled)` before the check and before the POST; nothing sent.
- Results page (closed `R33a`, already voted `R33b`): `notVotable`.

## Pending capture
- Multi-choice polls: the logged-in form (assumed to be `R111a` with its token filled, as `R32a` and `R32b` differ; another hidden input gives `unsupportedPoll`) and HFR's answer to a vote of several answers (assumed to be `W42`'s or `W43`'s; anything else is `unconfirmed`), including to a body with more answers than the poll allows, which the flow never sends.
- The refresh page after a vote from a form whose `page` is not 1: `W42`'s form had `page=1` and refreshed to page 1; whether HFR echoes the form's page is not known, so the app reloads `refreshURL` as given and never assumes page 1.
- The refresh of a vote on a topic at a category's root: `W42`'s topic has a sub-forum; the shape without one comes from the list links (`R04`, `R27`).
- The category check reads `ForumCatalogue` (exact, case-sensitive, legacy `Forum.m:34-60`): a vote in a forum the table does not know is `unconfirmed` until the table is updated.
- The vote endpoint's answer to a token paired with another login's cookies (a login adopted after the fenced turn, before `URLSession` attaches the cookies): not captured, so the outcome of that window is unverified. `W17b` is the MP reply's bad-token answer, not the vote's.
- **Guest votes**: `R83` prints "Les invités peuvent voter" and `R32a` shows the form logged out with an empty `hash_check`, so HFR offers guest voting on some polls. The production flow sends no guest vote body and `W45` does not establish a guest-vote contract, so the flow does not offer it: without a confirmed account session the vote is `sessionNotConfirmed` (or `missingToken`). Not a bug: a later lot adds it once a capture shows the answer.
- The vote answer without cookies is captured (`W45`, one observation, one poll): HFR answered the confirmation page of `W42`, so `HopResponseParser` classifies it `success` under `.pollVote` (`HopResponsePollVoteTests`, `W45`); the page alone cannot separate it from a logged-in vote. This is why the flow checks the session before sending (`sessionNotConfirmed`) and never takes the answer as proof of one; the parser is unchanged. The answer to a bad token (a logged-in cookie, a wrong `hash_check`) is still not captured: classified by shape (`rejected`), never success.
- A vote on a closed poll by a stale form, a body without `sondage_submit`, another field order: not tried; the flow sends only `W42`'s body.

## Fixtures
`R83` (own topic, vote form, logged in), `R32b` (other poll, 10 answers), `R33a`/`R33b` (results), `W42` (vote accepted), `W43`/`W44` (already voted), `W45` (vote without cookies, same page as `W42`), `W17b`, `W17c`, `W20a`, `W30` (other answers), `R55-p1`/`W00` (session check), `R684a`/`W684`/`R684b` (« Voir les résultats »), `R111a` (multi-choice form). Tests: `PollVoteFlowTests`, `PollVoteSessionGateTests` and `PollViewResultsTests`, `PollMultiChoiceVoteTests` (extensions), `HopResponsePollVoteTests`.

## Intentional differences from legacy
- The body is `W42`'s (document order, both tokens, the "Voter" button `sondage_submit`) instead of a dictionary without the button.
- No `.hop`, a `.hop` without the vote sentence or without a forum refresh is no longer a success.
- "Déjà voté" is its own error; the session is checked before the vote; the session's transport (account cookies, `*.hardware.fr` only) replaces `URLSession.shared`.
