# Fixtures

Fixtures are real HFR pages used to test parsers, paired with the **oracle**: the output of the legacy parser on the same page.

## Layout
- **Shared capture corpus** (LOT-001): `Packages/HFRKit/Tests/HFRParsingTests/Fixtures/captures/<id>-<slug>.html`
  (`.json` for REST answers) plus `<id>.meta.json` (URL template, requested and final URL, redirect hops, status,
  content type, date, account role `anon`/`user1`/`user2`, names of cookies set, anonymized POST body). Ids follow the
  capture checklist rows; [`captures/MANIFEST.md`](../Packages/HFRKit/Tests/HFRParsingTests/Fixtures/captures/MANIFEST.md)
  lists what each file covers and which lots consume it. Captures are never edited by hand: re-capture and re-anonymize.
- **Per-lot oracles** (LOT-002..004 onwards): `Fixtures/<lot>/<case>.oracle.json`, the legacy parser output on a
  corpus file; `<case>` names the corpus id it was computed from. Hand-built synthetic pages for states that cannot be
  captured safely live next to them as `Fixtures/<lot>/<case>.synthetic.html`.

## Anonymization (mandatory before commit)
Replace, consistently within a fixture:
- pseudos of real members, wherever HFR prints them (post headers, quotes, lists, MP list titles, smiley codes, REST authors…) → `user1`, `user2`, …; member ids → `9000NN` / `9100NN`
- cookies, session IDs, `hash_check` and any form token → `REDACTED`
- private message content, signatures and mood statuses → placeholder text
- e-mail addresses, IPs → placeholders

Public forum post content may stay when needed for the test; prefer neutral excerpts.

**Policy** (operator decision, 2026-10-26):
- Names in **member positions** (wherever HFR prints a member: post headers, quotes, lists, MP list titles, smiley
  codes, REST authors, URL parameters…) are **always** aliased; the corpus check fails otherwise.
- Names in **public prose and titles** are aliased best-effort: member names seen anywhere in the corpus, plus an
  operator-local `extra_pseudos` list in the git-ignored `local.json` (names spotted by review in prose or titles;
  never committed). Signatures and mood statuses are always replaced by placeholders.
- Collateral rewrites are expected: an ordinary word that is also a pseudo (or listed) becomes `userN` in prose too.
- Topic slugs follow the titles: a name aliased in a file is also rewritten in its slug form in every URL of that file
  and its meta, word by word since HFR keeps only 3 title words in a slug
  ([HFR-PROTOCOL](HFR-PROTOCOL.md) "Topic slug", measured on the R04-R07, R09, R27-list and R50b lists).
- MP subjects of private files are replaced by `Private subject`, except the operator's fixture threads
  (`fixture-test-N`) and `a2bcc09b796b8c6fab77058ff8446c34`. That one is **not** a leak: it is the fixed title of the
  MPStorage thread, a public constant of the legacy app (`Classes/MPStorage.m:23`, `MP_NAME`, the same for every
  user), kept so LOT-038 can test locating the storage MP (also in the hidden `sujet` of the thread's fast-reply form).
  The storage MP's recipient `MultiMP` (`MP_SENDTO`, `Classes/MPStorage.m:24`), printed `multimp` in the edit form's
  recipient row (R60b), is a member position and is aliased on purpose, although it is a constant too.
- The first post of that thread is the MPStorage JSON document LOT-038 parses: `--private` keeps its structure, and only
  its, when the page is the storage thread (R60a). The document is the first `<p>` of the message (legacy `MPStorage.m:882`;
  HFR's trailer after it, a closed grammar of the corpus's own shapes on both sides, is not part of it: clear div, `</p>`,
  `div.edited`, a signature after `<br />`; tooling/fixtures/README.md) and is rewritten in place (`tooling/fixtures/mpstorage_doc.py`):
  blacklist pseudos and bookmark authors become `userN` (the page's own table), other clients' namespaces `nsN` with
  `keyN` keys, `textN` strings and fake ids inside, a foreign `sourceName` `clientN`, post and message ids fake (9100NN),
  tombstone ids the aliases of their item's storage key. Plausible timestamps (10 or 13 digits), small page and category
  numbers, booleans and null are kept; a `textN` alias keeps whether its original held a U+00A0 (written as the `\u00a0`
  escape, since the parser removes raw ones) or a non-BMP character (member aliases do not). No value is kept because it
  looks like an alias. **Limits**: a *rendered* copy (the post's `<p>`, the review cell) is re-encoded from its
  tag-stripped text, so rendered smileys or tags inside the document and its byte length are not preserved, and an alias
  is shorter than what it replaces: a fixture does not show a document near 64 KiB nor how HFR renders markup inside it;
  the `content_form` copy keeps the structure, and any such property is stated in the capture's MANIFEST row. A document
  that is not JSON or repeats a key stops the anonymizer. A storage-subject thread whose first post holds no `{` at all is
  not a storage document (another member's MP with the subject, `R1203b`): that post is replaced like any private body.
- Dates and times of private pages (message toolbars, list rows, edit trailers) are kept: once pseudos, member ids and
  bodies are aliased they carry no identity (operator decision, 2026-11-27, on #1367).
- List rows (rows linking with `owntopic=1|2|3`, or showing a flag, in the `forum2.php` or the rewritten link form) are aliased **row by row** by position (topic and message ids, title and slug, categories, page numbers, counts, dates), so fixtures stay stable and carry no live data. `check` fails on any number of such a row that is not an alias ([kit README](../tooling/fixtures/README.md#list-rows)).
- The personal smiley page (`uploadsmil.php`) goes through the same member aliasing, and each filled `keyword<N>` input becomes `Keywords removed.`; `check` fails otherwise, on any page ([kit README](../tooling/fixtures/README.md#what-is-replaced)).
- REST flag buckets (logged-in `topics/{participated,read,favorites}` answers) are aliased by position and cut to a fixed size, like list rows; `check` fails on any key outside the exact set of its dict kind, and on any id, title, date, count, offset, size, type word, avatar or href of a bucket that is not exactly the alias of its position (also when the capture's request, not the body, says it is a bucket), and on a category of a bucket URL in a meta that is not an alias ([kit README](../tooling/fixtures/README.md#rest-flag-buckets)).
- Answers of a local AQ instance (`origin: local-instance`, #574) hold fake values only: `check` fails on any position that is not one of the run's own forms, and their metas keep status, response headers and, with no file, the body length ([kit README](../tooling/fixtures/README.md)).
A reviewer must check anonymization; `check --corpus` and gitleaks run on every push to a pull request as safety nets.

## Capture
Run on the maintainer's Mac with [`tooling/fixtures/flows.py`](../tooling/fixtures/flows.py) (one step per
invocation, shared 3 s delay and request budget, persistent per-account jars in the work folder outside the repo),
then [`publish.py`](../tooling/fixtures/publish.py) (anonymizes every capture listed in the `corpus.d/` fragments into the corpus
folder, `--private` for MP pages, and refuses a file that still leaks), `anonymize.py check --corpus` (no config
needed; CI runs it on every push) and `check --config` (operator pseudos and ids; also the only check that finds a page of an operator-owned topic left unaliased, so it is mandatory when a batch holds one: `own_topics`, [kit README](../tooling/fixtures/README.md#local-config-localjson)). Before committing, also run an
independent grep: collect the member names from the **raw** files' member positions with your own patterns and
assert none appears in the anonymized set, plus the cookie values, tokens and passwords. Raw captures stay in the
work folder and are deleted once the anonymized files are merged.

What to capture: the operator-approved [LOT-001 capture checklist](lots/LOT-001-capture-checklist.md) (read GETs, write flows limited to private messages between the two operator accounts, and what is covered by synthetic pages instead). Any new capture needs the operator's go first.

Tooling (Python 3 stdlib): [`tooling/fixtures/`](../tooling/fixtures/README.md) — `capture.py` (polite raw capture, outside the repo), `anonymize.py` (redaction, obfuscated-link decode and re-encode, `check` verifiers), `publish.py` (raw → corpus). CI runs its unit tests (synthetic HTML only) and `check --corpus` on the committed corpus.
