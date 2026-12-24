# Capture corpus (LOT-001)

Shared corpus of live HFR responses captured on 2026-10-26 with `tooling/fixtures/flows.py`, then published with
`tooling/fixtures/publish.py` (manifest `tooling/fixtures/corpus.json`): every member pseudo in every member position
and, when specific enough, in free text → `user1`/`user2` (operator accounts) and `userN` (consistent within a file;
personal smiley codes share the alias of the member they are named after), operator ids → `9000NN`, other members'
ids → `9100NN` (profile links, contact links, avatars, quote prefills), signatures and mood statuses → placeholders,
tokens and cookies → `REDACTED`. Each capture
has `<id>.meta.json`: URL template, requested and final URL, redirect hops, HTTP status, content type, server date,
account role (`anon`, `user1`, `user2`), names of the cookies set (never values) and, for POSTs, the anonymized request
body in field order, with the same aliases as its page. CI runs `anonymize.py check --corpus` on this folder.
Per-lot oracles (legacy parser output) are added next to these files by LOT-002..004.

Checklist: LOT-001 capture checklist (operator-approved 2026-10-26). Ids follow its rows; a suffix (`a`, `b`, `-1`)
splits a row into several captures. Public topics were picked from the anonymous lists R04-R07 (neutral subjects).

**Run status.** Run 1 (52 requests) did the read-only rows; user1's stored password was refused (W01), so the
"logged in" rows ran as `user2`, and it stopped at an HTTP 500 (R55 path check). Run 2 (52 requests, 104 in total) did
the write flows inside **one** throwaway MP thread `fixture-test-1` (user2 → user1, neutral text), the flag test P03
on a public topic (state restored), the searches, then user1 again with a corrected password (W01b). Private files
(`"private": true` in the meta) were anonymized with `--private`: MP bodies and the subjects of every MP that is not a
fixture thread (`fixture-test-N`) or the MPStorage thread are replaced, whatever their content (digits included).
Run 3 (follow-up, 11 requests, 115 in total, read-only) added R33a/R33b, R55-p5u1 and R56a/R56b. Run 4 (2026-10-27, P01 approved by the operator that day, 22 requests): user2 replied once in one public topic
(cat 13), edited and deleted that reply (W30-W33, R61b-R62b; the post is gone, `R61e`), and one empty-body reply was refused;
user1 also edited the first post of one of its own topics and restored it (R63a, R63b, R63e, W34, W35; the
edit forms read back after the edit and after the restore, R63c and R63d, were captured to verify the restore and are
not published). **Own
topics** (`own_topics` in the local config) are unlinked by the anonymizer: topic id → `9900001`, message ids →
`9910000001`… (one table for the batch), subject → `Own topic subject`, slug → `own-topic-subject`, message bodies,
the form review and the description → `Own topic text removed.`, each line of the edit text → `Text removed.` (line
breaks kept), related-topic links → `Related topic`, dates → `01-01-2000` / `00:00:00`, the meta date →
`Sat, 01 Jan 2000 00:00:00 GMT`.
Run 5 (2026-10-27, LOT-038 inputs, 4 requests: user1 login, MP list page 1 to locate the thread, R60a, R60b; read-only
on HFR, nothing submitted) opened user1's MPStorage thread, which marked it read for that account (its own storage
thread). Its first post is the storage JSON document: `--private` keeps that one body (thread header and page title
name the MPStorage thread, and the document holds only known keys and the strings `0.1` and `iOS`; anything else stops
the anonymizer), every other body is replaced as usual.
Run 6 (2026-10-28, LOT-051 inputs, ezzz/HFRnow#304 and #305, approved by the operator that day, 37 requests) used user2
only. It made 13 flag writes, at least 65 s apart: 7 `addflag`, 3 `manageaction.php` delflags and 3 `delflag`. Its
favourites were three public cat 13 topics that it had no flag on. It also sent one `addflag` GET without cookies. Before
the first write and after the last one, `forum1f.php?owntopic=0..3` was read (not published). Both reads show the same
topics with the same flag kinds and positions, so the state was restored. The topics read along the way lost their read
flag with their favourite. Public profile pages
(R56) keep their structure; the pseudo (title, header, pseudo cell, avatar `alt`, personal smileys, MP and
"all posts" links) is aliased, every personal row (e-mail, birth date, gender, city, job, hobbies, quote, signature)
gets `Profile field removed.` or, for dates, `01/01/2000`; post count → `100`, arrival and last-post dates →
`01/01/2000` / `01-01-2000 à 00:00`, transaction counts → `0`. Category link texts (`liste_sujet-N.htm`,
`forum1.php?…cat=`) are never rewritten, so a member named like a word of a category name leaves the category alone.

Run 7 (2026-11-02, `mac/capture-batch` batch 1, ezzz/HFRnow#168, #173, #109, #141, #281, #282, #283, 16 requests,
read-only apart from one tokenless `unlog.php` GET) logged user1 and user2 in and read their followed lists, then sent
user2's jar with its own `md_user`/`md_id` and a wrong 32-hex `md_passs` (a stale session; the jar was edited outside the
repository, nothing was sent to HFR beyond these GETs) to the home, `forum1f.php?owntopic=1` and profile pages 1 and 5.
`md_passs` was identical after a second login of user2 (compared locally, never printed). The `Set-Cookie` attributes
of `R74` are written in its meta `note` (values are never kept).

Run 8 (2026-11-02, `mac/capture-batch` public writes, ezzz/HFRnow#275, #265, #138, #135, #136, #137 and #302, approved by
the operator that day on #337, 27 HFR requests and 2 image-host uploads, one attempt per state): user1 created one
throwaway topic `fixture-test` in Programmation › iOS (`W40`), added a two-answer poll to it by editing its first post
(`W41`), voted (`W42`), voted again (`W43`); user2 sent the same vote (`W44`) and a moderator alert on the topic's first
post whose text says it is a test of the app's developers to ignore (`W46`), then reopened the alert page (`R88`); the
alert was also sent and opened without cookies (`W47`, `R89`). user1 then deleted the first post, which deleted the
topic (`W49`, `R92`). The topic is an **own topic** for the anonymizer (aliased as above); `publish.py` now also takes
the own topic from the request (URL, body, `numeropost=`) when a `.hop` answer does not name it. `U01`/`U02` are the
`img3.super-h.fr` upload answers (a 16×16 grey JPEG, legacy multipart layout, the legacy key and a wrong one): the
key, `delete_hash`, delete token and image id are redacted, the random file number is `1234567890`.

Run 9 (2026-11-02, `mac/capture-batch` batch 2, ezzz/HFRnow#169, #114, #333, #334, #172 and #171, private MP writes
between the operator's two accounts, 28 HFR requests including 3 static scripts of `forum-images.hardware.fr`, one attempt
per state): user2 opened a throwaway thread `fixture-test-2` to user1 whose first post holds every composer toolbar tag
(`W61`); user1 answered with BMP emoji (`W62`); user2 sent a multi-quote reply with the selection cookie written as the
site's `forum2.js` `quoter()` writes it (`escape()`d value, host-only, path `/`) on both the composer GET and the POST
(`R95g`, `W63`). The stored sources are the edit forms (`R95c`, `R95f`, `content_form` byte for byte what was sent); the
rendered HTML is HFR's own preview `POST /apercu.php` (`R95d`, `R95h`, the `apercu_form` of the composer, fields as
`editPost.js` `apercevoir()` sets them), because `--private` replaces the bodies of the thread pages. On the raw thread
pages, the preview equals the message body once whitespace is removed, apart from the opening `<p>` the preview lacks
(compared locally, not published). user2 then sent legacy's `manageaction.php` delete body (`MPListView.swift:131-150`) with a
wrong `hash_check`, which HFR refused (`W64x`), then deleted the thread with the right one (`W64`); user1 deleted it too
(`W65`, clean-up). Nothing of the thread is left on HFR. `flows.py form` gained `--cookie` (sent with the POST only).

Run 10 (2026-11-02, `mac/capture-batch` batch 3, ezzz/HFRnow#133, #174, #134, #301 and #127, read-only, no account, 20
requests: 4 to `forum.hardware.fr`, 16 to other hosts). `T` ids are third-party hosts. The Alertes Qualitaÿ feed and one
topic's alert list (`T01`, `T02`, `aq.super-h.fr`) are anonymized by position: every initiator and reporter → `userN`, and
the member-written alert titles and comments → one `x` per word, entities and punctuation kept (the encodings LOT-028 must
decode); public topic titles stay. Image hosts were asked cookie-less for one image URL each of `R20`/`R22a` over `https`,
then over `http` where `https` failed or redirected; a request that got no HTTP answer is recorded as status 0 with the
error in the note (`flows.py get --record-network-error`), and a `Referer` sent is recorded in the note (`--referer`).
Image bodies are not published (meta only). Three public topic pages were read only to look for a `reho.st` image and
are not published (none found).

Run 11 (2026-11-06, `mac/m2-lead` batch `m2-misc`, ezzz/HFRnow#117, #130 and #137, operator-ordered, 19 requests): user1's deep category
list page for the badge (`R117a`); one new MP user1 → user2 `fixture-test-3` whose body starts with a line break (`W130`) and its
thread, edit form and quote form read only (`R130a`-`R130c`); the mark-unread link of that thread sent twice without cookies
(`W137a`, `W137b`); user1 then deleted the thread (`W131`) and user2's list and thread were read (`R130d`, `R130e`; the thread was
already gone for user2). Nothing of the thread is left on HFR. One message, no edit POST, no retry.

Run 12 (2026-11-07, `mac/m2-lead` batch `m2-567`, ezzz/HFRnow#567, operator-ordered): one new MP user2 → user1 `fixture-test-4` (`W138`), which user1 never
opened; user1's MP list read before any reply (`R336`), after one user2 reply (`W139`, `R337`) and after a second one (`W140`, `R338`).
Both accounts then deleted the thread with `W64`'s and `W65`'s body (not published) and the lists were read again: nothing of the thread is left on HFR (run observation, as the answers and those lists are not published).
Three messages, no edit POST, no retry.

Run 17 (2026-11-10, `mac/m4-captures` batch `b610`, ezzz/HFRnow#610, private MP writes between the two kit accounts only, one request per minute):
user2 creates `fixture-test-5` for user1 (`W610a`), then user1 creates `fixture-test-6` for user2 (`W610b`), so the first thread sits lower in
user1's list (`R610a`). user2 then replies on `fixture-test-5` (`W610c`, list `R610b`) and on `fixture-test-6`, which it did not create (`W610d`,
user1's list `R610c`, user2's list `R610d`). Both accounts then deleted both threads with `W64`'s body (answers not published). Two new
messages and two replies, no retry. The composer pages read before each POST are not published (the `R47b` and `W138` shapes).

Run 18 (2026-11-10, `mac/m4-captures` batch `b610g`, ezzz/HFRnow#610 scope 2, operator go that day): a four-member group MP `fixture-test-7` from
user1 to user2 and two other members, as `W73` (`W610e`). Then a private MP user2 → user1 `fixture-test-8` (`W610f`), lists before (`R610e` user1,
`R610f` user2), one user2 reply in the group (`W610g`), and lists after (`R610g`, `R610h`). The two writes that reach the other members (`W610e`,
`W610g`) were sent by the main session; the rest by `mac/m4-captures`, one request per minute. Both kit accounts then deleted `fixture-test-8`
(answers not published); the group thread is kept.

Run 13 (2026-11-07, `mac/m2-lead` batch `m2-574`, ezzz/HFRnow#574): the AQ create's refusal answers, produced **only on a local instance** of the
published AQ server (`roger21/toyo@96c0aea`, folder `aq/`, run unmodified under PHP 8.5 and MariaDB 13 on the loopback address, schema tables only, empty
data), never on the live service. The files are marked `origin: local-instance` (meta field and the rows below); the loopback address of their URL is
replaced by `192.0.2.1` like any IP. They document what that code answers. Each meta keeps the status and `response_headers` (those of PHP's built-in server, not the live host's), and `body_length` when no file holds the
bytes. The requests were built with the legacy body of LOT-055 ("Create (left out)": fields in the legacy order, `A-Za-z0-9._-` kept,
other bytes `%XX`, no encoder exists in the repository yet), pseudos `user3`-`user7` and a forum URL that names no real topic.

Run 16 (2026-11-10, `mac/m4-captures` batch `b611`, ezzz/HFRnow#611): the refusals run 13 left out, on a **new local instance** set up the same
way (`roger21/toyo@96c0aea`, `aq/` unmodified, PHP 8.5.12, MariaDB 13.0.2, loopback address, the two tables of the published schema only, both
clocks in UTC), never on the live service. Same legacy body (UTF-8 bytes percent-encoded), same base values as run 13, one field changed per
state; the tables are emptied before each create, so every first AQ is `13636` and no flood is ever reached. `T72`-`T85` run under the
database's default `sql_mode` (`STRICT_TRANS_TABLES,ERROR_FOR_DIVISION_BY_ZERO,NO_AUTO_CREATE_USER,NO_ENGINE_SUBSTITUTION`), `T86`-`T90` with
an empty `sql_mode` (no strict mode): the live database's mode is not known, so both are recorded.

Run 14 (2026-11-07, `mac/cap-601-603`, ezzz/HFRnow#601 and #603, read-only, 22 requests): the two logins, then GETs only. The
personal smiley page of both accounts and without cookies (`R601a`-`R601d`); the filtered lists of one category, one sub-forum and
the favourites page (`R603a`-`R603e`); the REST `read` bucket of one category (`R603f`). Nothing was sent to the forum.

Run 15 (2026-11-10, `mac/m4-captures` batch `b716`, ezzz/HFRnow#716, read-only, 7 requests at one per minute): user1's login, its MP list
(read only to take a one-to-one row's `profilebdd.php` link as the page writes it; not published), then that link hop by hop with redirects
not followed, logged in and without cookies, and the same link with a pseudo that does not exist (`R716a`-`R716e`). Nothing was sent to the forum.

Run 19 (2026-11-10, `mac/m4-captures` batch `b440`, ezzz/HFRnow#440, operator decisions of that day): the MPStorage answers LOT-052 assumed.
The storage creation from user2 to `MultiMP` (`W440a`, legacy's body, `MPStorage.m:738-746` @ `87fe0d1c`) was sent by the main session, the one
exception to N01 for this run. Then, on that new storage thread, user2's edit POST with the document unchanged (`W440b`); user1's GET of user2's
storage edit form (`R440a`); user2's delete of its storage thread (`W64`'s body, answer "Action effectuée avec succès", not published) and the
same edit-form URL afterwards, by user2 (`R440b`) and by user1 (`R440c`); last, user2's edit POST of user1's first message in `fixture-test-9`
(`W440c`, user1's thread, both kit accounts). Kit accounts only, one request per minute. The list, thread and form pages read along the way are
not published (the `R13u1`, `R60a`, `R60b` shapes).

Run 20 (2026-11-10, `mac/m4-captures` batch `b267`, ezzz/HFRnow#267, wanted by #755, read-only): one public topic page, `R20`'s topic, read
anonymously at its canonical URL after HFR's two 301 hops (the hops are not published), for HFR's signature separator (`R267a`). The
anonymizer now keeps that separator and HFR's closing clear div inside `span.signature` (`tooling/fixtures/README.md`).

Run 21 (2026-11-10, `mac/m4-captures` batch `b333`, ezzz/HFRnow#333, operator go for kit-only writes): five new MPs between the two kit
accounts (`fixture-test-9` to `-13`, one per account per 60 minutes, as `W11x` allows) pushed user1's MPStorage row from row 47 of page 1 (seen in the
uncommitted list reads of the run; the committed `R95k`, of 2026-11-02, has it at row 42) to row 1 of page 2; then page 1 (`R333a`) and page 2 (`R333b`) of user1's list, read-only. The new-MP answers and lists read in between are not
published (`W10`, `R13` shapes). Clean-up with `W64`'s body (answers not published): user1 deleted the five threads; the two user1
had sent and user2 had never opened left user2's list with it (as `W131`); user2 deleted the other three.

Run 22 (2026-11-18, `mac/M1` sub-agent `mac/M1-c922-opus`, ezzz/HFRnow#922, operator go that day for exactly one image-host
upload, no HFR request): one upload to `img3.super-h.fr` of a **generated** 2400×1600 JPEG test pattern (colour bars, a grey
ramp and the text "SwiftHFR test pattern", no EXIF), legacy multipart layout and legacy key (`U03`), then six cookie-less
GETs of the three URLs its answer names, each without and with `Referer: https://forum.hardware.fr/` (`U03a`-`U03f`).
The key, `delete_hash`, delete token and image id are redacted, the random file number is `1234567890`, as in `U01`. Image
bodies are not published (meta only: dimensions and byte count in the note); the bytes with and without `Referer` were
identical. The test image is left on the host.

| Id | File | Covers | Row | Lots |
|---|---|---|---|---|
| R01 | `R01-home-anon.html` | Home, logged out: 19 categories (incl. `apple`, `ia`), moderator MP links, empty `hash_check` in `#fastsearch` | R01 | 021, 045 |
| R03 | `R03-home-logged-in-no-unread-mp.html` | Home, logged in (user2), no unread MP: MP row "Envoyer / lire des messages privés" without a count; 32-hex `hash_check` | R03 | 021, 023, 047 |
| R04 | `R04-list-cat13-p1-anon.html` | Topic list cat 13 page 1 via `forum1.php` → 301 to `/hfr/Discussions/liste_sujet-1.htm`: sticky, locked, poll rows, big page counts | R04 | 022, 002 |
| R05a | `R05a-list-cat13-p12-anon.html` | List page 12: pager links obfuscated (`md_cryptlink`) except page 1 | R05 | 022 |
| R05b | `R05b-list-cat13-p500-anon.html` | Deep list page 500 (not the last page: the pager goes on) | R05 | 022 |
| R06 | `R06-list-subcat-cuisine-anon.html` | Sub-forum list `/hfr/Discussions/Cuisine/liste_sujet-1.htm` | R06 | 022 |
| R07 | `R07-list-graphisme-anon.html` | Another forum's list page 1 (`/hfr/Graphisme/…`) | R07 | 021, 022 |
| R08-1 | `R08-1-list-cat13-owntopic1-empty.html` | `owntopic=1`, logged in, empty: `.hop` "Aucun sujet auquel vous avez participé n'est connu" | R08 | 022, 024 |
| R08-2 | `R08-2-list-cat13-owntopic2.html` | `owntopic=2` (read), cat 13: a sticky and two topics; rows aliased by position (topic ids `9800001`…, titles, counts and dates, [kit README](../../../../../../tooling/fixtures/README.md#list-rows)), `flag0` icons; re-captured 2026-11-06 | R08, R15/R58 | 022, 024, 045 |
| R08-3 | `R08-3-list-cat13-owntopic3-empty.html` | `owntopic=3`, empty: "Aucun favori n'est repertorié" | R08 | 022, 024 |
| R09 | `R09-list-cat13-owntopic3-anon.html` | `owntopic=3` logged out: 301 to the plain list, filter silently dropped | R09 | 022, 037 |
| R10 | `R10-favourites-owntopic1.html` | `forum1f.php?owntopic=1`, two topics in two categories, rows aliased by position (see R08-2), `favoris.gif`; re-captured 2026-11-06 | R10 | 024 |
| R11 | `R11-favourites-owntopic3-empty.html` | `forum1f.php?owntopic=3` with no favourite | R11 | 024 |
| R12 | `R12-favourites-anon.html` | `forum1f.php` logged out: `<body>` without `id`, `.hop` "Aucun sujet que vous avez lu n'est connu" | R12 | 024, 037 |
| R20 | `R20-topic-p1-anon.html` | Topic page 1, 40 posts, logged out: action links `message.php?…&numrep=N&ref=M…#formulaire` in `md_noclass_cryptlink` spans, ads | R20 | 030-033, 003 |
| R21 | `R21-topic-p1-logged-in.html` | Same page logged in: same action-link shape, `quoter(…)` JS, `addflag`/`delflag`/`modo.php` links, `#repondre_form`, fast-answer `hop` form, logout link (token redacted) | R21 | 030, 031, 033 |
| R22a | `R22a-topic-middle-page-anon.html` | Middle page (1100): "reprise du message précédent" block, 33 bodies | R22 | 030, 033 |
| R22b | `R22b-topic-last-page-anon.html` | Last page (2201), 10 posts | R22 | 030, 033 |
| R23 | `R23-topic-single-page-anon.html` | Single-page topic | R23 | 033 |
| R24 | `R24-topic-beyond-last-page-anon.html` | `page=max+1`: 301, 301, then 302 to the last page | R24 | 045, 033 |
| R25 | (meta only) | Permalink `…&numreponse=M`: 301 with relative `Location: …-sujet_<post>_<page>.htm#t<M>`, empty body | R25 | 045 |
| R388a | meta only (private) | #388 (2026-11-18, user2, a participant): a private conversation link naming a message, the `R25` shape `forum2.php?config=hfr.inc&cat=prive&post=<post>&page=1&numreponse=<M>` (`M` the second message of page 1; redirects not followed): **200 in place**, no `Location`, `md_user`/`md_passs` sent back. Unlike `R25` (public topic, 301), HFR serves the conversation itself; the body (not published: its system posts' author has no anonymizer position, see "Not captured") was page 1 whole, 14 messages, `body#unique__inside_topics__private_thread` (run observation) | R25 | 137, 095 |
| R1315a | `R1315a-mp-thread-page-2-of-4.html` | #1315 (2026-11-27, user1): page 2 of a 4-page one-to-one conversation with another member, `forum2.php?config=hfr.inc&cat=prive&post=<post>&page=2` (the « Page numéro… » URL of #1314): 200, no redirect; 41 message blocks, the first a copy of page 1's last (its « Reprise du message précédent » lead is replaced with every private body, and so are the raw page's edit trailers and quotes: the fixture shows none), pager 1-4 | R22 | 128, 126 |
| R1315b | `R1315b-mp-thread-page-3-of-4.html` | #1315: page 3 of the same conversation, 200 in place; its first block repeats `R1315a`'s last `numreponse`, no other is shared | R22 | 128, 126 |
| R1315c | meta only (private) | #1315: `…&cat=prive&post=<post>&page=1&numreponse=<M>`, `M` the second message of page 3 (redirects not followed): 200 in place, no `Location`; the body was page 3, byte for byte `R1315b` but for the connected count and generation time (run observation, not published: it repeats `R1315b`) | R25 | 095, 128 |
| W1203 | `W1203-mp-create-storage-subject-success.html` | #1203 (2026-11-27): new MP user2 → user1 with the MPStorage subject `a2bcc09b796b8c6fab77058ff8446c34` and a plain-text body: "Votre message a été posté avec succès !" (the `W138` answer); any member can send that subject | #1203 | 038, 052 |
| R1203a | `R1203a-mp-list-foreign-storage-row-unread.html` | #1203: user1's MP list before opening it: row 1 is user2's storage-subject thread (one-to-one, interlocutor user2, `closedbp.gif`, `sujetCase8` 0, no `[non lu]`); row 47 is user1's own storage thread (`R60a`), its recipient aliased `user107` here | #1203 | 038, 052 |
| R1203b | `R1203b-mp-thread-foreign-storage-subject-first-page.html` | #1203: that thread's first page as user1, at `privateThreadFirstPage` (the storage search's GET): 200, one message by user2, no edit span, no « Edition rapide »; the first post is plain text, so it is replaced like any private body (no storage document) | #1203 | 052 |
| R1203c | `R1203c-mp-list-foreign-storage-row-after-get.html` | #1203: user1's list right after `R1203b`: the row turned `closedp.gif` « Pas de nouveau message », `sujetCase8` 1: the GET alone marked it read (recipient alias `user106` in this file) | #1203 | 038, 052 |
| R26 | `R26-topic-quotes-smileys-anon.html` | Chatty page: quotes, many personal smileys, signatures | R26, R30 | 032, 034 |
| R27 | `R27-topic-spoilers-anon.html` | Spoilers, quotes, YouTube embeds, edited/cited trailers | R27 | 034 |
| R27b | `R27b-topic-code-blocks-anon.html` | Code blocks (cat 10, single page) | R27 | 034 |
| R27-list | `R27-list-list-programmation-anon.html` | Programmation list page 1 (used to pick R27b) | — | 022 |
| R28 | `R28-topic-images-videos-anon.html` | 42 images, quotes, spoiler, YouTube | R28, R29 | 034, 035, 056 |
| R31 | `R31-topic-locked-anon.html` | Locked, sticky, single-page topic | R31 | 033, 036 |
| R32a | `R32a-topic-poll-anon.html` | Poll topic logged out: vote form `/user/vote.php?config=hfr.inc` shown, radio `reponse` | R32 | 005, 026, 054 |
| R32b | `R32b-topic-poll-logged-in-not-voted.html` | Same, logged in, not voted | R32 | 005, 026, 033, 054 |
| R33a | `R33a-topic-poll-closed-anon.html` | Closed poll (locked topic), logged out: results only (bars, `N votes`, `Total`), no form, "Ce sondage est clos, vous ne pouvez plus voter" | R33 | 005, 026, 054 |
| R33b | `R33b-topic-poll-already-voted.html` | Poll already voted, logged in (user1): results only, no form, "(Multipseudo detecté, vous ne pourrez pas voter à ce sondage avec vos autres pseudos)" (user2 sees the same notice; the page does not tell which account voted) | R33 | 005, 026, 033, 054 |
| R40a | `R40a-reply-form-logged-in.html` | Reply composer (`message.php`), logged in: `hop` form to `/bddpost.php?config=hfr.inc`, `verifrequet=1100`, pseudo echoed, checkboxes | R40 | 036, 048 |
| R40b | `R40b-reply-form-anon.html` | Same composer logged out: empty `hash_check`, visible pseudo/password | R40 | 036, 048 |
| R41a | `R41a-quote-form.html` | Quote form (`numrep=<cited>&ref=1`): prefill `[quotemsg=<numreponse>,1,<author id>]` | R41 | 036, 049 |
| R41b | `R41b-quote-form-of-quoting-post.html` | Quote of a post that quotes (`ref=3`): second value 3 | R41 | 036, 049 |
| R42 | `R42-multiquote-form-cookie.html` | Composer with cookie `quoteshardwarefr-13-<post>=\|a\|b`: two `[quotemsg]` blocks prefilled | R42 | 049 |
| R45a | `R45a-new-topic-form.html` | New-topic form `/hfr/Discussions/nouveau_sujet.htm`: `sujet`, `toread1..5`, `subcat` select | R45 | 036, 048 |
| R45b | `R45b-new-mp-form.html` | New-MP form (`dest` prefilled), never submitted | R45 | 036, 048 |
| R170a | `R170a-new-poll-form.html` | New-poll form `/hfr/Discussions/nouveau_sondage.htm` (user1, never submitted, #170): the `R45a` form with hidden `sond=1` and the shown `div#sondagediv`: `textreponse0` (question), `textreponse1`-`10` (answers, 255 each), `allowvisitor`, `max_votes` 1-10, closing date `jour`/`mois`/`annee`/`heure`/`minute`; no `have_sondage` input | R45 | 100, 036 |
| R46 | `R46-modo-alert-form.html` | Moderator alert form, GET only, never submitted | R46 | 036, 050 |
| R53a | `R53a-smiley-search-no-result.html` | Smiley search, no result: 40-byte text "Désolé, aucune réponse n'a été trouvée !" | R53 | 005, 025, 053 |
| R53b | `R53b-smiley-search-one-word.html` | One word: 657 smileys | R53 | 005, 025, 053 |
| R53c | `R53c-smiley-search-two-words.html` | Two words: 1010 smileys (words are OR-ed, not AND-ed) | R53 | 005, 025, 053 |
| R54 | `R54-smiley-wiki-detail-anon.html` | Smiley wiki detail page | R54 | 005, 053 |
| R360a | `R360a-smiley-search-one-word-no-plus.html` | #360 (2026-11-18, user2): `findsmilies=chat` as the app sends one word (no `+`): 657 smileys, the count of `R53b` (`+chat`) | R53 | 053, 025 |
| R360b | `R360b-smiley-search-two-words-percent20.html` | `findsmilies=chat%20noir` (the app's and legacy's two-word request): 1010 smileys, the count of `R53c` (`+chat+noir`), every smiley of `R360a` included: `%20` ORs the words like a raw `+` | R53 | 053, 025 |
| R360c | `R360c-smiley-search-all-keywords-percent2b.html` | `findsmilies=%2Bchat%20%2Bnoir` (legacy "all keywords"): 25 smileys, all in `R360a` and `R360b`: a literal `+` before each word narrows the answer (AND; the `noir`-only set was not captured) | R53 | 053, 025 |
| R360d | `R360d-smiley-search-accent.html` | `findsmilies=%C3%A9clair` (UTF-8 percent-encoded accent): 200, 17 smileys; in the raw answer 2 image file names hold a raw space or apostrophe (aliased away here) | R53 | 053, 025 |
| R360e | `R360e-smiley-search-standard-name-love.html` | `findsmilies=love`, a word that names a standard smiley (`:love:`): 277 smileys, every one personal (`/images/perso/`), no standard smiley | R53 | 053, 025 |
| R360f | `R360f-smiley-search-one-word-anon.html` | `findsmilies=chat` without cookies: 200, no cookie set, the same bytes as `R360a` (raw files compared): the search needs no session | R53 | 053 |
| R360i | `R360i-smiley-search-standard-name-pt1cable.html` | `findsmilies=pt1cable`, the name of a standard smiley only: one personal smiley (a numbered slot `/images/perso/7/…`), no standard smiley (146 bytes) | R53 | 053, 025 |
| R360g | `R360g-smiley-wiki-unknown-code-anon.html` | `wikismilies.php?config=hfr.inc&detail=<code unknown to the wiki>` without cookies, redirects not followed (the code is a made-up one, aliased like any code): 200 in place, no cookie set, the wiki page without an entry: no `smiley0`, `keywords0`, `modif0` inputs (`R54` has them), no `.hop` | R54 | 053 |
| R360h | meta only | The wiki page of a personal code (the first hit of `R360a`) logged in (user2): 200 in place, `md_user`/`md_passs` sent back. Body not published: its keywords and edit log name members in free text, outside every alias position. Run observation on the raw body: the inputs of `R54` (`smiley0`, `keywords0`, `modif0`) with a filled `hash_check` (empty on `R54`) | R54 | 053 |
| R55-p1 | `R55-p1-profile-edit-page1.html` | `/user/editprofil.php?page=1`: personal fields (redacted, birth date and gender unselected) | R55 | 005, 025, 043, 044 |
| R55-p3 | `R55-p3-profile-edit-page3.html` | Page 3: display settings incl. `topicpp` (posts per page) | R55 | 005, 025, 044 |
| R55-p5 | `R55-p5-profile-edit-page5.html` | Page 5: `hash_check` only form | R55 | 005, 025, 043, 044 |
| R55-p5u1 | `R55-p5u1-profile-edit-page5-avatar.html` | Page 5 as user1, an account with an avatar: avatar `mesdiscussions-<id>.jpg`, "Effacer votre avatar" (`clearimage.php?…&codehex=`, redacted), personal smileys `[:code]`…`[:code:5]`, favourite smileys | R55 | 005, 025, 043, 044 |
| R56a | `R56a-profile-operator-anon.html` | Public profile `/hfr/profil-<id>.htm` of user2, logged out: no avatar, no personal smiley, e-mail "Vous n'avez pas accès à cette information", "Statut" | R56 | 005, 027 |
| R56b | `R56b-profile-other-member-anon.html` | Public profile of another member (a post author of R26), logged out: avatar, 4 personal smileys, "Configuration matérielle" link, transactions | R56 | 005, 027 |
| R124p1 | `R124p1-profile-super-admin-logged-in.html` | #124 (2026-11-18, user2): the public profile of the author of category 13's rules sticky, reached through `profilebdd.php?pseudo=` (301 to `/hfr/profil-<id>.htm`, as `R716a`), logged in: "Statut" **Super Administrateur**, avatar `mesdiscussions-<id>.gif` (not `jpg`), birth date and signature filled (replaced by the placeholders), 2 personal smileys | R56 | 027 |
| R57a | `R57a-rest-categories.json` | REST categories (20) | R57 | 057 |
| R57b | `R57b-rest-category-topics-last.json` | REST last topics of cat 13 (25 per page) | R57 | 057 |
| R57c | `R57c-rest-topic.json` | REST one topic | R57 | 057 |
| R57d | `R57d-rest-category-topics-last-page1.json` | REST last topics of cat 13, `&page=1`, anonymous (#355): 5 sticky + 25, taken a minute before `R57e` | R57 | 057 |
| R57e | `R57e-rest-category-topics-last-page2.json` | The same, `&page=2`: 25 rows, no sticky, `results_count` as page 1 | R57 | 057 |
| R57f | `R57f-rest-category-topics-last-per-page50.json` | The same, `&page=1&results_per_page=50`: 5 sticky + 50, the 50 topics of `R57d` and `R57e` | R57 | 057 |
| R57g | `R57g-rest-category-topics-last-past-last-page.json` | The same, a page past the last (⌈`results_count` / 25⌉ + 1): 200, `resources` empty, `page` echoed | R57 | 057 |
| R57h | `R57h-api-href-as-is-404.html` | An `/api/…` href requested as is (`/api/forums/hardwarefr/categories/`): Apache 404, `text/html` | R57 | 057 |
| R57i | `R57i-rest-error-unknown-category.json` | REST error, unknown category (`categories/999/topics/last/`): 200 JSON, `error_code` 403 | R57 | 057 |
| R57j | `R57j-rest-unknown-topic.json` | REST unknown topic (`categories/13/topics/999999999/`): 200, a topic resource with empty title, null date, closed and sticky, posts count 1 | R57 | 057 |
| R57k | `R57k-rest-error-unknown-resource.json` | REST error, unknown resource (`forums/hardwarefr/nothing/`): 200 JSON, `error_code` 404 | R57 | 057 |
| R285a | `R285a-rest-subcategories-cat1.json` | REST sub-categories of cat 1 (Hardware), anonymous (#285): 15, the legacy list of `R01` (home + injection), same order | R57 | 057, 021 |
| R285b | `R285b-rest-subcategories-cat2.json` | The same for cat 2 (Overclocking…): 7, legacy's 6 plus « Divers » (its injection is keyed on a sub-forum the home does not list) | R57 | 057, 021 |
| R285c | `R285c-rest-subcategories-cat10.json` | The same for cat 10 (Programmation): 27, against 14 in legacy's list of `R01` (13 in common, « PDA » gone) | R57 | 057, 021 |
| R929a | `R929a-rest-subcategories-cat14.json` | REST sub-categories of cat 14 (Photo numérique), anonymous, 2026-11-18 (#929): 10, « Divers » (457) included | R57 | 168 |
| R929b | `R929b-rest-subcategories-cat4.json` | The same for cat 4 (Windows & Software): 12, « Win 9x/Me » (504) included | R57 | 168 |
| R929c | `R929c-rest-subcategories-cat12.json` | The same for cat 12 (Graphisme): 10, « Concours » (229), « Ressources » (230), « Divers » (231) included | R57 | 168 |
| R929d | `R929d-rest-subcategories-cat6.json` | The same for cat 6 (Achats & Ventes): 11, « Divers » (174), « Règles et coutumes » (399) included | R57 | 168 |
| R728a | `R728a-stylesheet-default-skin.css` | The forum stylesheet of the default skin, anonymous, 2026-11-18 (#728): `GET /include/the_style1.php?color_key=FFFFFF/DEDFDF/…&abs_img_path=…&hide_bg_onglet=0&v=…`, the URL linked by the anonymous home page (its committed URL carries the redacted image-base field, #1090: do not replay it as is) | #728 | 193 |
| R728b | `R728b-stylesheet-static-the-style.css` | The static stylesheet every full forum page links, `https://forum-images.hardware.fr/compressed/the_style.css?v=11102781422`, anonymous, 2026-11-18 (#728) | #728 | 193 |
| R728c | `R728c-stylesheet-grey-skin.css` | The forum stylesheet of the grey skin, 2026-11-18 (#728): `GET /include/the_style1.php?color_key=666666/404550/FFFFFF/…&abs_img_path=…&hide_bg_onglet=0&v=…`, the URL a logged-in user1 topic list links, fetched without a session (its committed URL carries the redacted image-base field, #1090: do not replay it as is) | #728 | 193 |
| R1096a | `R1096a-setperso-colour-page-anonymous.html` | The forum colour page, anonymous, 2026-11-18 (#1096): `GET /setperso.php?config=hfr.inc`, 200, no redirect, no `Set-Cookie`; the form posting to `setperso_validation.php` (29 colour fields, « Utiliser les couleurs par défaut », « Désactiver les bordures 3d ») and the first page of members' themes (`util=` links and `initexemple<N>()` previews, aliased); the form also has a « Réinitialiser » button; `user31` is HFR's sample-table placeholder `par DernierPosteur` (aliased as a last-poster position), not a member | #1096 | 193 |
| R125a | `R125a-home-logged-in-unread-mp-row-without-id.html` | Home, user2 with one unread conversation, 2026-11-18 (#125): the 20 forum rows all carry `id="cat<N>"`; the only `tr.cat` without an id is the private-messages row (`ondblclick` and `a.cCatTopic.red` to `forum1.php?…&cat=prive…`, "Vous avez 1 nouveau message privé", icon `mpforum.gif`), as in `R02`/`R03`; no new category. The "full sub-forum lists" half of #125 is met by the REST captures `R285a`-`R285c`, `R929a`-`R929d` | R01 | 021, 023 |
| R120a | `R120a-topic-logged-in-unread-mp-badge.html` | A public topic page (the `R20` topic, page 702) seen by user2 with one unread conversation, 2026-11-18 (#120): in the header, `img newmp.gif` then `<a class="red">Vous avez 1 nouveau message privé</a>` linking the unread conversation (`forum2.php?…&cat=prive&post=<thread>…#bas`) | R21 | 023, 047 |
| R126a | `R126a-topic-quote-only-list-anon.html` | `quote_only=1` of one message (the `div.edited` link "Message cité 2 fois" of `R353a`), anonymous, 2026-11-18 (#126): 200 in place, `<title>` of the cited message's page ("Page : 700"), no pager, only the 2 messages that quote it, each with its quote of the cited one; no per-reader signal (HFR-PROTOCOL §7b B11) | R34 | FEAT-018 |
| R129a | `R129a-subforum-list-new-topic-link-logged-in.html` | Sub-forum list `/hfr/Discussions/Cuisine/liste_sujet-1.htm` (user2), 2026-11-18 (#129): `a#md_btn_new_topic` is `/message.php?config=hfr.inc&cat=13&sond=0&p=1&subcat=433&dest=&subcatgroup=0` (the category list's is `/hfr/Discussions/nouveau_sujet.htm`, `R278a`) | R02 | 022, 036 |
| R129b | `R129b-new-topic-form-from-subforum-link.html` | That link opened (user2): "Créer un nouveau sujet", the `R45a` form; its `select[name=subcat]` (16 options) has **no** `selected` option although the URL names `subcat=433` (the only `subcat=433` is the hidden input of the search form) | R45 | 036, 048 |
| R131a | `R131a-reply-form-locked-topic-logged-in.html` | Reply composer of the locked topic of `R31`/`R122a` (user2), 2026-11-18 (#131), URL built like `R40a` (a locked page has no answer link): 200, the ordinary composer ("Répondre / éditer un message", `form#hop` to `/bddpost.php`, `content_form`, `hash_check`), no notice | R40 | 036, 037, 084 |
| R131b | `R131b-new-topic-form-achats-ventes-logged-in.html` | The new-topic composer of the Achats & Ventes Hardware sub-forum (`md_btn_new_topic` of its list, `subcat=169`), user2: 200, the ordinary form, no notice; any restriction there is not shown before a POST | R45 | 036, 037 |
| R278a | `R278a-list-forum1-page2-logged-in-redirect.html` | Logged in (user2), 2026-11-18 (#278): `forum1.php?config=hfr.inc&cat=13&page=2&subcat=&owntopic=0` answers **301** to `/hfr/Discussions/liste_sujet-2.htm` (meta `redirects`), page 2 (`<title>` "… - Page : 2", 50 rows, current page `<b>2</b>`); a direct GET of that path (not published) answered 200 in place with the same shape | R2 | 022, 041, 082 |
| R278c | `R278c-list-liste-sujet-1-page-param-logged-in.html` | Logged in (user2): `/hfr/Discussions/liste_sujet-1.htm?page=2` answers 200 in place with **page 1** (`<title>` without "Page", 55 rows with the sticky ones, current page `<b>1</b>`): `?page=` is ignored | R2 | 022, 041 |
| R278d | `R278d-list-liste-sujet-1-page-param-anon.html` | The same URL anonymous: page 1 as well | R2 | 022, 041 |
| R283a | `R283a-home-stale-identity-cookies.html` | `GET /` without session but with an invented `md_user` and `md_passs` (no real value), 2026-11-18 (#283): 200, 1.5 KB `.hop` "Identifiants invalides !" with a 1 s refresh to `/unlog.php?config=hfr.inc`, no `Set-Cookie` | R1 | 044, 042 |
| R283b | `R283b-unlog-after-stale-identity.html` | That refresh followed with the same cookies: 200 `.hop` "Vous êtes à présent déconnecté du forum", refresh to `https://forum.hardware.fr/`; sets `md_user=deleted`, `md_passs=deleted`, `md_id=deleted` (expires 1970) on the host and on `.hardware.fr` (names in the meta; values `deleted` seen in the raw headers) plus a new `md_data` | R1 | 044, 042 |
| R353a | `R353a-topic-page-700-anon.html` | Topic `R20` page 700, anonymous, 2026-11-18 (#353, #266): 301 twice (slug, then sub-forum) like `R22a`; messages of 2013; 2 `hfr-rehost.net` links (`/preview/self/…`, `/view/self/…`) | R20 | 093, 034, 030 |
| R353b | `R353b-topic-page-701-anon.html` | The next page (701), anonymous: with `R353a`, two consecutive pages; holds an `<img src="http://hfr-rehost.net/preview/self/…">` and `hfr-rehost.net` links | R20 | 093, 034, 030 |
| R529a | `R529a-member-only-category-list-anon.html` | The topic list of the member-only category `/hfr/Blabla-Divers-back-to-life/liste_sujet-1.htm` (cat 24 of `Forum.m`, absent from the home page), anonymous, 2026-11-18 (#529): 200, 1.6 KB `.hop` "Désolé, vous ne faites pas partie des membres ayant accès à cette catégorie" with a "Retour à la page précédente" link; user2 got the same bytes (not published) | R2 | 139 |
| R529b | `R529b-member-only-category-topic-anon.html` | `forum2.php?config=hfr.inc&cat=24&post=1&page=1` without cookies: the same refusal page. Whether a topic 1 exists in cat 24 is **not known** (no topic id of the category is reachable without membership) | R20 | 139 |
| R529c | `R529c-rest-member-only-category-last-topics.json` | REST `categories/24/topics/last/`, anonymous: 200 JSON `error_code` 403 | R57 | 139, 057 |
| R335a | `R335a-rest-bucket-participated.json` | REST flag bucket `topics/participated/` (global, grouped by category), logged in (user1): 2 groups of 1 topic, aliased by position so fixtures stay stable and carry no live data (kit README, REST flag buckets) | R57 | 057 |
| R335b | `R335b-rest-bucket-read.json` | The same for `topics/read/` | R57 | 057 |
| R335c | `R335c-rest-bucket-favorites.json` | The same for `topics/favorites/` | R57 | 057 |
| R335d | `R335d-rest-bucket-participated-page2-per-page5.json` | Global `participated` asked with `&page=2&results_per_page=5`: answered like page 1 (`page` 1, the hrefs echo the request); paging is not served | R57 | 057 |
| R335e | `R335e-rest-bucket-participated-category-page2-per-page5.json` | Flat form `categories/<cat>/topics/participated/&page=2&results_per_page=5` (category aliased `101` in the file and its URL): a `topic` list with no `links`, `page` echoed as 2, every entry returned (2 kept) | R57 | 057 |
| R830t | `R830t-rest-bucket-participated-stale-session.html` | Global `participated` bucket with user1's `md_user` and `md_id` and a wrong `md_passs` (#830): 200 `text/html`, a `.hop` "Identifiants invalides !", no JSON, no `Set-Cookie` | R57 | 057 |
| W00 | `W00-login-form-anon.html` | Login page `login.php`: form `form1` fields | W01 (diagnosis) | 043 |
| W01 | `W01-login-failure.html` | Refused login (user1, stored credentials): `.hop` "Votre mot de passe ou nom d'utilisateur n'est pas valide", refresh to `/`, no cookie | W01 (stands in for W02) | 043 |
| W03 | `W03-login-success.html` | Login success (user2): "Vérification de votre identification...", refresh to `login_redirection.php`, cookies `md_user`, `md_passs`, `md_id` | W03 | 043, 042, 025 |
| W01b | `W01b-login-success-user1.html` | Login success (user1, corrected password) | W01 | 043 |
| R02 | `R02-home-logged-in-unread-mp.html` | Home, user1 with unread MPs: `a.cCatTopic.red` "Vous avez 10 nouveaux messages privés" (= number of unread conversations) | R02 | 021, 023, 047 |
| W10 | `W10-mp-create-crlf-success.html` | New MP user2 → user1 (CRLF body): "Votre message a été posté avec succès !", refresh to the MP list, no thread id | W10 | 048, 037, 036 |
| W11x | `W11x-mp-create-second-topic-flood.html` | Second new MP refused: "… plus de 1 nouveaux sujets consécutifs dans un intervalle de 60 minutes" | W11 | 037, 048 |
| R13a | `R13a-mp-list.html` | MP list (user2, one thread): read icon `closedp.gif`, `[non lu]` span = the **recipient** has not read it | R13 | 022, 023, 038 |
| RA1 | `RA1-mp-thread-after-create.html` | MP thread page after W10 (owner): edit link `message.php?…&numreponse=`, quote link `…&numrep=&ref=`, `nonlu.php` link | R43/R47 | 030, 058 |
| R43a | `R43a-mp-edit-form-first-post.html` | Edit form of the first post: action `/bdd.php`, `delete` checkbox "Effacer l'intégralité du sujet", CRLF stored as sent | R43 | 036, 048 |
| R47b | `R47b-mp-reply-composer.html` | MP reply composer (owner): no `newdest` field | R47 | 036, 058 |
| W11 | `W11-mp-reply-lf-legacy-success.html` | Reply with bare LF and legacy `"0"` checkboxes (also W13a): "Votre réponse a été postée avec succès !", refresh `…#bas` | W11, W13 | 048, 036 |
| W12 | `W12-mp-reply-nonbmp-success.html` | Reply with U+1F600 in the middle: success answered, text cut before the emoji (see R43c, RA2) | W12 | 048 |
| W20a | `W20a-mp-reply-flood.html` | Flood: "Afin de prevenir les tentatives de flood, vous ne pouvez poster plus de 3 réponses consécutives dans un intervalle de 10 minutes" | W20 | 037, 048 |
| W20b | `W20b-mp-reply-flood-again.html` | Same refusal 3 s later | W20 | 037 |
| RA2 | `RA2-mp-thread-crlf-lf-nonbmp.html` | Thread after W11/W12: smiley rendered with `smiley=0`, truncated non-BMP post | X11, X9 | 030, 048 |
| R43b | `R43b-mp-edit-form-lf-post.html` | Edit form of a non-first post: delete label "Effacer ce message", LF stored as sent | R43 | 036, 048 |
| R43c | `R43c-mp-edit-form-nonbmp-post.html` | Edit form of W12: stored text "fixture-test 3, before" | R43, X9 | 048 |
| W15 | `W15-mp-edit-success.html` | Edit (with `delete=0` sent): "Votre message a été édité avec succès !", refresh `…#t<numreponse>` | W15 | 048, 037 |
| R47a | `R47a-mp-quote-form.html` | MP quote form (`numrep=<cited>&ref=2`): `[quotemsg=<numreponse>,2,<author id>]` | R47 | 049, 058 |
| W18 | `W18-mp-mark-unread-success.html` | `nonlu.php`: "Le message a été marqué comme non lu avec succès", refresh to the MP list | W18 | 058, 023 |
| R13b | `R13b-mp-list-after-mark-unread.html` | MP list after W18: icon `closedbp.gif` (unread) | W18, R13 | 023 |
| P03a | `P03a-addflag-success.html` | `addflag.php`: "Favori positionné avec succès", refresh to the sub-forum list | P03 | 051, 024 |
| P03b | `P03b-addflag-again.html` | Same call again: same success text (idempotent) | P03 | 051 |
| P03c | `P03c-favourites-after-addflag.html` | Favourites list with the flagged topic | P03 | 024 (rows aliased by position, re-run through the kit on the published page 2026-11-06: not re-captured) |
| P03d | `P03d-delflag-favourite-success.html` | `delflag.php?…&owntopic=3`: "Drapeau effacé avec succès" | P03 | 051 |
| P03e | `P03e-favourites-after-delflag-empty.html` | Favourites empty again (state restored) | P03 | 024 |
| P03f | `P03f-list-owntopic2-after-delflag.html` | Read list after delflag: the topic's read flag is gone too | P03 | 024, 051 (rows aliased by position, re-run through the kit on the published page 2026-11-06: not re-captured) |
| P03g | `P03g-favourites-two-rows.html` | `forum1f.php?owntopic=3` with two favourites: `form1` with marker index 2 (Run 6) | P03 | 024, 051 (rows aliased by position, re-run through the kit on the published page 2026-11-06: not re-captured) |
| P03h | `P03h-manageaction-delflags-browser-one-of-two.html` | Browser body of `P03g`'s `form1`, first row checked (meta `request_body`): "Favoris supprimés avec succès", refresh `/forum1f.php?config=hfr.inc&owntopic=3&new=0&nojs=0` | P03 | 051, 037 |
| P03i | `P03i-favourites-after-browser-delflags.html` | The list after `P03h`: only the unchecked row is left | P03 | 024, 051 (rows aliased by position, re-run through the kit on the published page 2026-11-06: not re-captured) |
| P03j | `P03j-manageaction-delflags-legacy-body.html` | Legacy body (no `owntopic`, marker index 1, one topic): "Drapeaux effacés avec succès", refresh `/` | P03 | 051, 037 |
| P03k | `P03k-favourites-three-rows.html` | Three favourites: `form1` with marker index 3 | P03 | 024, 051 (rows aliased by position, re-run through the kit on the published page 2026-11-06: not re-captured) |
| P03l | `P03l-manageaction-delflags-browser-three-rows.html` | Browser body, all three rows checked: same answer as `P03h` | P03 | 051, 037 |
| P03m | `P03m-topic-p1-logged-in-favourite.html` | `R21`'s topic page 1, logged in (user2), topic in the favourites: header `delflag` link with `favorisn.gif` | P03 | 030, 033, 051 |
| P03n | `P03n-delflag-owntopic0-success.html` | `delflag.php` with `owntopic=0` (the `P03m` link): "Drapeau effacé avec succès", refresh to the sub-forum list | P03 | 051, 037 |
| P03o | `P03o-delflag-again.html` | Same request again, no flag left: the same bytes as `P03n` | P03 | 051, 037 |
| P03p | `P03p-delflag-owntopic1-success.html` | `delflag.php` with `owntopic=1`: same sentence, refresh to the sub-forum list with `owntopic=1` | P03 | 051, 037 |
| P03q | `P03q-addflag-logged-out.html` | `addflag.php` GET without cookies: the same bytes as the logged-in success `P03a` | P03 | 051, 037 |
| R50a | `R50a-search-post-waiting-page.html` | Global search POST: "Votre recherche est en cours…", refresh to `GET /forum1.php?recherches=1&…&config=hfr.inc` | R50 | 005, 025, 046 |
| R50b | `R50b-search-results-no-cookie.html` | That GET without cookies: 50 rows, `post_cat_list` | R50, R51 | 005, 022, 046 |
| R50c | `R50c-search-no-result-no-cookie.html` | No result: `.hop` "Désolé, aucune réponse n'a été trouvée !" | R50 | 005, 046 |
| R52a | (meta only) | `transsearch.php` match: **302**, `Location: /forum2.php?…&word=<UPPER>&currentnum=<n>#t<n>` | R52 | 046 |
| R52b | `R52b-transsearch-no-match.html` | No match: 200, `.hop` "Désolé aucune réponse n'a été trouvée" | R52 | 046 |
| W17a | `W17a-mp-reply-empty-body-rejected.html` | Empty body: "Vous devez remplir tous les champs avant de poster ce message" | W17 | 037 |
| W17c | `W17c-mp-reply-logged-out-rejected.html` | POST without cookies: "Désolé, vous devez être enregistré pour poster sur le forum" | W17 | 037, 044 |
| W17b | `W17b-mp-reply-bad-token-rejected.html` | Bad `hash_check`: 99-byte plain text "Une erreur est survenue lors de l'envoi des données…" | W17 | 037 |
| W13b | `W13b-mp-reply-browser-semantics-success.html` | Reply, browser semantics with `smiley=1`: smileys not rendered (see RA3) | W13 | 048, 036 |
| R47c | `R47c-mp-composer-multiquote-cookie.html` | MP composer with `quoteshardwarefr-prive-<post>` cookie: two `[quotemsg]` blocks | W14 | 049 |
| W14x | `W14x-mp-reply-flood-fourth-consecutive.html` | 4th consecutive post 23 s after the 3rd: flood | W14, W20 | 037 |
| W14 | `W14-mp-reply-multiquote-success.html` | Multi-quote reply, 10 min later: success | W14 | 049, 048 |
| W16a | `W16a-mp-delete-post-success.html` | Delete a non-first post (`delete=1`): "Message effacé avec succès !" | W16 | 048, 037 |
| W16b | `W16b-mp-delete-post-again.html` | Second delete of the same post: same success text | W16 | 037 |
| R13u1 | `R13u1-mp-list-recipient-unread.html` | user1's MP list (subjects of non-fixture MPs replaced): 50 rows, 7 pages, group rows, MPStorage row, pager obfuscated | R13, R14 | 022, 023, 038 |
| RU1 | `RU1-mp-thread-recipient-view.html` | Thread seen by the recipient: no edit link on the other account's posts | R43 | 030, 031 |
| R47u1 | `R47u1-mp-reply-composer-recipient.html` | Reply composer, recipient side | R47 | 036 |
| W13cx | `W13cx-mp-reply-flood-other-account.html` | user1's first reply refused by the flood rule (4th consecutive post in the thread, other account, same client) | W20 | 037 |
| RA3 | `RA3-mp-thread-before-cleanup.html` | Thread with edits, quotes, a deleted post | W15, W16 | 030, 048 |
| W13c | `W13c-mp-reply-recipient-success.html` | user1 → user2 reply after 10 min: success | W13 | 048 |
| RA4 | `RA4-mp-thread-both-accounts.html` | Thread with posts from both accounts (owner view) | R43 | 030 |
| R44 | `R44-mp-edit-form-other-account-message.html` | Edit form requested by the owner (user2) on user1's message: served (action `/bdd.php`, text prefilled, no delete box). Never submitted | R44 | 037, 048 |
| W19 | `W19-mp-delete-first-post-success.html` | Owner deletes the first post (`delete=1`): "Message effacé avec succès !", refresh to the MP list | W19 | 048 |
| RA5 | `RA5-mp-thread-after-delete-owner.html` | Owner afterwards: 200, `.hop` "Ce message ne vous est pas destiné, désolé" | W19, X1 | 037, 048 |
| R13c | `R13c-mp-list-empty-after-delete.html` | Owner's MP list: empty | W19 | 023 |
| R13u1b | `R13u1b-mp-list-recipient-after-owner-delete.html` | Recipient's list: the thread is **still there** | W19, X1 | 023 |
| RU2 | `RU2-mp-thread-recipient-after-owner-delete.html` | Recipient can still read the whole thread | W19, X1 | 030, 048 |
| R61b | `R61b-public-reply-composer.html` | Reply composer of a public topic (cat 13, `#repondre_form` action), user2: same 43-field `hop` form as `R40a`, action `/bddpost.php?config=hfr.inc` | P01 | 036, 048 |
| W30 | `W30-public-reply-success.html` | Public reply, browser semantics: "Votre réponse a été postée avec succès !", refresh to **page 1** `…sujet_<post>_1.htm#bas` (the post landed on the last page, 30) | P01 | 048, 037 |
| R61d | `R61d-public-topic-last-page-own-post.html` | Last page with the own reply: edit link `message.php?…&cat=13&…&numreponse=<n>&page=30…`, quote link | P01 | 030, 031, 033, 048 |
| R62a | `R62a-public-edit-form-later-post.html` | Edit form of the own later post of a public topic: action `/bdd.php?config=hfr.inc`, hidden `sujet`, `stickold` `0`, delete label "Effacer ce message" | P01, R43 | 036, 048 |
| W31 | `W31-public-edit-success.html` | Public edit (no `delete` sent): "Votre message a été édité avec succès !", refresh `…sujet_<post>_<page>.htm#t<numreponse>` | P01 | 048, 037 |
| R62b | `R62b-public-edit-form-after-edit.html` | Same edit form after `W31`: stored text with the edit | P01 | 036, 048 |
| W32 | `W32-public-delete-post-success.html` | Public delete of the later post (`delete=1`): "Message effacé avec succès !", refresh `/hfr/<cat>/<sub>/sujet_<post>_<page>.htm` (no slug, no anchor) | P01 | 048, 037 |
| R61e | `R61e-public-topic-after-delete.html` | Same last page afterwards: the post is gone | P01 | 033, 048 |
| R63a | `R63a-public-own-topic-first-page.html` | Page 1 of a public topic started by user1 (**own topic**: topic and message ids, subject, slug, texts, related topics and dates replaced, see below) | P01 | 030, 033, 048 |
| R63b | `R63b-public-edit-form-first-post.html` | Edit form of the own topic's first post: action `/bdd.php?config=hfr.inc`, visible `sujet` (maxlength 70), `subcat` select, poll fields, "Effacer l'intégralité du sujet". Never submitted with `delete` | P01, R43 | 036, 048 |
| W34 | `W34-public-first-post-edit-success.html` | First-post edit (one line appended): "Votre message a été édité avec succès !", refresh `…sujet_<post>_1.htm#t<numreponse>` | P01 | 048, 037 |
| W35 | `W35-public-first-post-restore-success.html` | Same edit sending the original fields back: same answer; the stored text and subject were then byte-identical to the original | P01 | 048 |
| R63e | `R63e-public-own-topic-after-restore.html` | Page 1 afterwards (same replacements) | P01 | 033, 048 |
| W33 | `W33-public-reply-empty-body-rejected.html` | Public reply with an empty body: "Vous devez remplir tous les champs avant de poster ce message" (as `W17a`), nothing posted | P01, W17 | 037, 048 |
| R60a | `R60a-mpstorage-thread-first-post.html` | user1's MPStorage thread (subject `MP_NAME`) opened with the legacy read URL (`MPStorage.m:766`): one post, `div#para<numreponse>` > `p` holding the JSON document (`"` as `&#034;`, a `div` clear inside the `p`); the live document is the empty structure the legacy app creates (three empty sections, `sourceName` `iOS`, 568 bytes); JSON body kept, see Run 5 | R13, X8 | 038, 052 |
| R60b | `R60b-mpstorage-edit-form-first-post.html` | Edit form of that first post (toolbar `edit-in` link of R60a), GET only: `hop` form to `/bdd.php?config=hfr.inc`, `numreponse` of the first post, `sujet` = `MP_NAME`, `content_form` = the same JSON as R60a's rendered text, recipient row (aliased) | X8, E23 | 038, 052, 036 |
| R70a | `R70a-home-stale-session.html` | Home with a stale session (user2's `md_user`/`md_id`, wrong `md_passs`): 200, 1569 bytes (anonymized), `.hop` "Identifiants invalides !", `Refresh: 1; url=/unlog.php?config=hfr.inc`, no `Set-Cookie` | R01 | 044, 047, 092 |
| R70b | `R70b-favourites-owntopic1-stale-session.html` | `forum1f.php?owntopic=1`, same stale jar: the same bytes as `R70a` | R10 | 024, 092 |
| R70c | `R70c-profile-edit-page1-stale-session.html` | `editprofil.php?page=1`, same stale jar: the same bytes as `R70a` (no redirect, no `Set-Cookie`) | R55 | 044 |
| R70d | `R70d-profile-edit-page5-stale-session.html` | Page 5, same stale jar: the same bytes as `R70a` | R55 | 043, 044 |
| R71a | `R71a-profile-edit-page5-anon.html` | Page 5 without cookies: 200, `.hop` "Mot de passe incorrect !", `Refresh: 1; url=../login.php?config=hfr.inc` | R55 | 043, 044 |
| R71b | `R71b-profile-edit-page1-anon.html` | Page 1 without cookies: the same `.hop` as `R71a` | R55 | 044 |
| R72a | (meta only) | `GET /unlog.php?config=hfr.inc` (the `R70a` refresh target, no `codehex`) with a valid jar: 200, empty body, no `Set-Cookie` | — | 044 |
| R72b | `R72b-home-after-unlog-without-token.html` | Home with the same jar right after `R72a`: still logged in, the same cookie values | R03 | 044 |
| R73a | `R73a-favourites-owntopic1-two-categories.html` | `forum1f.php?owntopic=1` (user2): two categories, two rows (aliased by position), a closed topic (`lock.gif`) and a poll (`sondage.gif`), `favoris.gif`; re-captured 2026-11-06 | R10 | 024, 092 |
| R73b | `R73b-favourites-owntopic1-thirteen-categories.html` | `forum1f.php?owntopic=1` (user1): 13 categories, 88 rows (26 polls) aliased by position, `favoris.gif` on 84 rows and `flag1.gif` on 4, theme images under `images/defaut/`; re-captured 2026-11-06 | R10 | 024, 092 |
| R74 | (meta only) | Profile page 1 logged in (as `R55-p1`): `md_user` and `md_passs` each set twice, a value for `.hardware.fr` (+30 days) and `deleted` for `.forum.hardware.fr` (expired 1970), see its `note` | R55 | 043, 044 |
| W40 | `W40-public-new-topic-success.html` | New topic (Programmation › iOS, browser semantics): "Votre message a été posté avec succès !", refresh to the **category** list `/hfr/<cat>/liste_sujet-1.htm`, no topic id; sets `md_data` | E14 | 048, 037 |
| W41 | `W41-public-first-post-edit-add-poll-success.html` | First-post edit adding a poll (`have_sondage=1`, `textreponse0..2`, legacy semantics): "Votre message a été édité avec succès !", refresh `…sujet_<post>_1.htm#t<numreponse>` | E11, P01 | 048, 054 |
| R83 | `R83-public-own-topic-poll-form-logged-in.html` | The own topic after `W41`, user1, not voted: vote form as `R32b` (`sondage=2`), the author's own first post | R32 | 026, 054 |
| W42 | `W42-poll-vote-success.html` | Vote (`reponse=1`, `sondage_submit=Voter`, form order): link-less `.hop` "Votre vote a bien été pris en compte !", refresh `/hfr/<cat>/<sub>/sujet_<post>_1.htm` (no slug), no "avec succès" | E10 | 037, 054 |
| W43 | `W43-poll-vote-already-voted.html` | Same body again: `.hop` "Désolé, vous avez déjà voté !" + back link, no refresh | E10 | 037, 054 |
| W44 | `W44-poll-vote-linked-account-already-voted.html` | Same body from user2 (linked account, multipseudo notice on its page): the same sentence | E10 | 037, 054 |
| W45 | `W45-poll-vote-logged-out.html` | Vote POST without cookies on an operator poll: the answer of `W42` (one observation); proves nothing about the session (#137) | W45 | 037, 054 |
| R684a | `R684a-topic-poll-logged-in-not-voted-before-results.html` | A public poll topic (not an operator topic), user2 not voted: vote form `/user/vote.php?config=hfr.inc` with two submits, `sondage_submit=Voter` and `sondage_submit=Voir les résultats`, radios `reponse` (#684) | #684 | 054 |
| W684 | `W684-poll-view-results-answer.html` | "Voir les résultats": `R684a`'s form in form order (`hash_check` twice, as `W42`), no `reponse`, `sondage_submit=Voir les résultats` (the field set of `PollData.swift:45-80` @ 2fe43da3, which sends each field once), from user2: link-less `.hop` "Votre vote a bien été pris en compte !", refresh `/hfr/<cat>/<sub>/sujet_<post>_1.htm` (no slug): the answer of a vote (`W42`) (#684) | #684 | 037, 054 |
| R684b | `R684b-topic-poll-after-view-results.html` | The same topic right after `W684`, user2: no vote form any more; the results block (`div.sondage`: per answer `div.sondageLeft` bar, percentage and vote count, `div.sondageRight` answer text), "Total : N votes (M votes blancs)", and the multipseudo notice (#684) | #684 | 054 |
| W46 | `W46-modo-alert-success.html` | Moderator alert submitted (user2, browser semantics): `.hop` "Un message a été envoyé avec succès aux modérateurs" **+ back link**, no refresh | R46 | 037, 050 |
| R88 | `R88-modo-alert-already-reported.html` | Alert page of the message just reported: `.hop` "Votre demande de modération sur ce message n'est pas encore traitée." + back link, no form | R46 | 037, 050 |
| W47 | `W47-modo-alert-logged-out-rejected.html` | Alert body without cookies, empty `hash_check`: `.hop` "Vous devez être identifié pour prévenir les modérateurs" + back link | R46, W17 | 037, 050 |
| R89 | `R89-modo-alert-page-logged-out.html` | Alert page without cookies: the same `.hop` as `W47` | R46 | 037, 050 |
| W49 | `W49-public-first-post-delete-topic-success.html` | First-post delete (`delete=1`, legacy semantics): "Message effacé avec succès !", refresh to the **sub-category** list `/hfr/<cat>/<sub>/liste_sujet-1.htm` | P01, X1 | 048, 037 |
| R92 | `R92-topic-after-first-post-delete-404.html` | The topic URL afterwards: **404**, `.hop` "Désolé, ce sujet n'existe pas" + back link | R20 | 030, 048 |
| U01 | `U01-rehost-upload-success.json` | `img3.super-h.fr` upload, legacy key: 200 JSON "file uploaded", `image.url`, `image.thumb.url` (`.th.`), `image.medium` all `null`, numbers as numbers; delete fields redacted | — | 056 |
| U02 | `U02-rehost-upload-wrong-key.json` | Same upload with a wrong key: 400 JSON "Invalid API key." code 100 | — | 056 |
| U03 | `U03-rehost-upload-large-medium.json` | `img3.super-h.fr` upload of a 2400×1600 JPEG, legacy key: 200 JSON "file uploaded"; the host stored it at **1200×800** (`image.width`/`height`, `size` 24603), `image.medium.url` `<name>.md.jpg`, `image.thumb.url` `<name>.th.jpg` (thumb `width`/`height` as strings `"120"`), `display_url` the medium, `display_width` a string; new key `sizes` `["image","medium","thumb"]`; delete fields and image id redacted | — | 056 |
| U03a, U03b | meta only | `U03`'s `.md.` URL, cookie-less: 200 `image/jpeg`, 400×267, 9449 bytes (= `medium.size`), without and with `Referer` | — | 056, 109 |
| U03c, U03d | meta only | `U03`'s full URL (`U03a` without `.md.`): 200 `image/jpeg`, 1200×800, 24603 bytes (= `image.size`), without and with `Referer` | — | 056, 109 |
| U03e, U03f | meta only | `U03`'s `.th.` URL: 200 `image/jpeg`, 120×120, 3075 bytes, `Content-Language: th`, without and with `Referer` | — | 056, 109 |
| U04 | `U04-rehost-upload-default-w3.json` | `img3.super-h.fr` upload with the app's key, no `expiration` (FEAT-022 W3, 2026-12-08): 200, `expiration_date_gmt` `null`, no `user` field; delete fields and image id redacted | — | FEAT-022 |
| U04a, U04b | meta only | `U04`'s `image.url` (200 `image/png`) and viewer page (200, no owner block shown to an anonymous visitor: W5 fallback) | — | FEAT-022 |
| U04c, U04d, U04e | meta only | `U04`'s `delete_url`, plain cookie-less GET: 301 to `<url_viewer>?deleted`, then 301 to `<url_viewer>/?deleted`, then a 404 page whose script shows « The content has been deleted. » (no form, no session) | — | FEAT-022, B12 |
| U04f, U04g | meta only | `U04`'s `image.url` and viewer page after `U04c`: both 404 (the GET deleted the image) | — | FEAT-022, B12 |
| U05 | `U05-rehost-upload-expiration-pt5m.json` | Upload with `expiration=PT5M` (key as query parameter, W1): 200, `expiration_date_gmt` = `date_gmt` + 5 min | — | FEAT-022 |
| U05a, U05b, U05c, U05d | meta only | `U05`'s `image.url` and viewer page at once (200; the viewer shows an « Expiration » row) and about 8 min later, expiry + 3 min (both 404) | — | FEAT-022 |
| U06 | meta only | Upload with the key in `X-API-Key` to `/api/1/upload/` (trailing slash, no query): 301 to `/api/1/upload`, empty body, no upload answer | — | FEAT-022 |
| U07, U07a | `U07-rehost-upload-header-pt5m.json` | Same as `U05` with the key in `X-API-Key` and `/api/1/upload`: 200, honoured; `image.url` 404 at expiry + 2½ min | — | FEAT-022 |
| U08, U08a, U09, U09a | `U08-rehost-upload-expiration-p1y.json`, `U09-rehost-upload-expiration-p2y.json` | `expiration` `P1Y` and `P2Y` (W6): both 200 with `expiration_date_gmt` = upload + 1 year (`P2Y` clamped); each `image.url` 404 after a GET of its `delete_url` | — | FEAT-022 |
| U10, U10a | `U10-rehost-upload-expiration-pt1s.json` | `expiration=PT1S` (W6): 200, `expiration_date_gmt` = upload + 5 min ; 404 about 8 min after the upload | — | FEAT-022 |
| U11, U11a | `U11-rehost-upload-expiration-invalid.json` | `expiration=X` (W6): 200, **no error**, `expiration_date_gmt` = upload + 5 min; 404 about 8 min after the upload | — | FEAT-022 |
| U12, U12a, U12b | `U12-rehost-upload-expiration-empty.json` | empty `expiration` (W6): 200, `expiration_date_gmt` `null`; still 200 about 8 min later; 404 after a GET of its `delete_url` | — | FEAT-022 |
| W61 | `W61-mp-create-bbcode-success.html` | New MP `fixture-test-2` (user2 → user1) whose first post holds b, i, u, strike, spoiler, quote, url (both forms), img, fixed, code, cpp, color, list, nested and unclosed tags, and raw `<b>`/`&`/`"`: "Votre message a été posté avec succès !", refresh to the MP list | W10 | 048, 097 |
| R95c | `R95c-mp-edit-form-bbcode-source.html` | Edit form of `W61` (owner): `content_form` = the CRLF source sent, byte for byte; the "Vue Rapide" review below holds the rendered post, `[img]` written as a link there | R43 | 097, 036 |
| R95d | `R95d-apercu-bbcode-preview.html` | `POST /apercu.php` (`hash_check`, `apercu_contenu` = the `W61` source, `apercu_smiley=0`, `config`): 200, the rendered BBCode in `body.reponse`, line breaks written `\r<br />` (the CR kept) | — | 097, 152 |
| R443a | `R443a-apercu-smileys-on.html` | `POST /apercu.php` (user1, preview only, #443): Standard and personal smileys, glued codes, codes next to `"` / `&`, in `[code]`, `[fixed]`, `[url]`, `[img]` and a bare URL; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443b | `R443b-apercu-smileys-off.html` | `POST /apercu.php` (user1, preview only, #443): The `R443a` source with `apercu_smiley=1`: no smiley substituted; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443c | `R443c-apercu-colour-email.html` | `POST /apercu.php` (user1, preview only, #443): Colour syntaxes (`[#RRGGBB]`, palette, 3-digit, `[color=red]`), `[email]` and a plain address; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443d | `R443d-apercu-bullets.html` | `POST /apercu.php` (user1, preview only, #443): `[*]` with and without `[list]`, mid-line, empty; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443e | `R443e-apercu-syntax-colours.html` | `POST /apercu.php` (user1, preview only, #443): `[cpp]` and `[code]` with keywords, a string and a comment; `[c]`, `[java]`, `[php]`, `[html]`; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443f | `R443f-apercu-url-schemes.html` | `POST /apercu.php` (user1, preview only, #443): `[url]` / `[img]` with `http`, `ftp`, `javascript:`, `tel:`, `mailto:`, `//host`, `www.`, a page, `&` and `"`; a bare forum URL; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443g | `R443g-apercu-whitespace.html` | `POST /apercu.php` (user1, preview only, #443): Space runs 1-6, a leading space, a tab, `[fixed]` and `[code]` spacing and breaks, empty lines, trailing breaks, a message starting with spaces; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443h | `R443h-apercu-nesting.html` | `POST /apercu.php` (user1, preview only, #443): Quote in quote, spoiler and code in quote, `[b]` in `[url=]`, `[url]` in `[b]`; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443i | `R443i-apercu-malformed-crossing.html` | `POST /apercu.php` (user1, preview only, #443): `[b]` across a line break, `[b][quote]x[/quote][/b]`, `[quote][b]x[/quote][/b]`; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443j | `R443j-apercu-malformed-misc.html` | `POST /apercu.php` (user1, preview only, #443): `[/quote]` alone, `[b][/b]`, `[b][b]x[/b][/b]`, `[b]` in `[code]`, `[quotemsg=1,1,1]`; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443k | `R443k-apercu-quote-never-closed.html` | `POST /apercu.php` (user1, preview only, #443): An unclosed `[quote]` between two lines; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443l | `R443l-apercu-quote-30-nested.html` | `POST /apercu.php` (user1, preview only, #443): 30 nested `[quote]`; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443m | `R443m-apercu-over-65535-chars.html` | `POST /apercu.php` (user1, preview only, #443): 70,000 `x`: rendered whole; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| R443n | `R443n-apercu-pending-defaults.html` | `POST /apercu.php` (user1, preview only, #443): Overlapping smiley codes, colour case and nesting, `www.host:8080`, `[/b]` alone, `[B]`, raw blocks inside raw blocks, spaces before a tag; the source is the meta's `request_body` (HFR-PROTOCOL §6b "BBCode preview, batch 2") | — | 097, 152 |
| W62 | `W62-mp-reply-bmp-emoji-success.html` | Reply (user1) with U+2764, U+2764 U+FE0F, U+2714, U+2605 and a lone U+FE0F: success | W12 | 048, 096, 151 |
| R95f | `R95f-mp-edit-form-bmp-emoji-source.html` | Edit form of `W62` (user1): `content_form` keeps every BMP emoji and both U+FE0F unchanged | R43, X9 | 096, 151, 036 |
| R95h | `R95h-apercu-bmp-emoji-preview.html` | Preview of the `W62` source: the emoji and U+FE0F written as UTF-8 characters, no `<img>` | — | 096, 151, 097 |
| R95g | `R95g-mp-composer-multiquote-cookie-escaped.html` | MP composer (user2) with `quoteshardwarefr-prive-<post>=%7C<a>%7C<b>` (the site JS's `escape()`d form): two `[quotemsg=<n>,1,<id>]` blocks prefilled, as `R47c` with the raw `\|` form | W14 | 049, 086 |
| W63 | `W63-mp-reply-multiquote-cookie-deleted.html` | Reply posted with that prefill and the cookie sent: success; the answer sets `quoteshardwarefr-prive-<post>=deleted; expires=Thu, 01-Jan-1970 00:00:01 GMT; path=/`, **no `Domain`** (host-only); `W62`, sent without the cookie, carries the same header | W14 | 049, 086 |
| W64x | `W64x-mp-thread-delete-bad-token-rejected.html` | Thread delete, legacy body, wrong `hash_check`: the 99-byte plain text of `W17b`, nothing deleted | X1 | 094, 037 |
| W64 | `W64-mp-thread-delete-owner-success.html` | Thread delete by the owner (`topic0=<post>`, `valuecat0=prive`, `valueforum0=hardwarefr`, `topic1=-1`, `topic_statusno1=-1`, `action_reaction=valid_eff_prive`, `type_page=forum1`): link-less `.hop` "Action effectuée avec succès", refresh 1 s to `/forum1.php?config=hfr.inc&cat=prive&page=1&subcat=&…`, no cookie set | X1 | 094, 037 |
| R95j | `R95j-mp-list-owner-after-thread-delete.html` | Owner's MP list afterwards: no row, no pager | R13 | 094, 023 |
| R95k | `R95k-mp-list-recipient-after-thread-delete.html` | Recipient's list (user1) afterwards: the thread is still there (row 1); 50 rows, 7 pages; the MPStorage row is row 42 of page 1 | R13, R14 | 094, 023, 038 |
| R96c | `R96c-mp-thread-owner-after-thread-delete.html` | Thread URL for the owner afterwards: 200, `.hop` "Ce message ne vous est pas destiné, désolé" (as `RA5`) | X1 | 094, 030 |
| W65 | `W65-mp-thread-delete-recipient-success.html` | The recipient deletes it too (same body, its own `hash_check`): the same `.hop` | X1 | 094, 037 |
| R96d | `R96d-mp-thread-recipient-after-thread-delete.html` | Thread URL for the recipient afterwards: the same "pas destiné" `.hop` | X1 | 094, 030 |
| R96a | `R96a-mp-list-past-last-page.html` | user1's MP list `page=8` of 7, with `MPStorage.m:694`'s query: 200, no redirect, no `.hop`, header row and no topic row; title "… - Page : 8"; the pager lists pages 1 to 7 as links (no current page), "Page Précédente" links page 7, no "Page Suivante" link | R14 | 023, 038, 047, 126 |
| R96b | `R96b-mpstorage-thread-other-account-not-addressed.html` | user2 opens user1's MPStorage thread with legacy's read URL (`MPStorage.m:766`, as `R60a`): 200, the "pas destiné" `.hop` legacy's `parseMPStorage` checks (`MPStorage.m:837`) | R60 | 038 |
| W70 | `W70-mp-create-group-success.html` | New MP to two recipients (#336, 2026-11-05): user1 posts `dest=<user2>,<third member>` (comma, no space), a neutral subject and body, to `bddpost.php`: "Votre message a été posté avec succès !", refresh to the MP list | N07 | 058 |
| R123k | `R123k-new-mp-form-recipients-comma-hint.html` | The new-MP form as the list link opens it (`dest=` empty, user1): the `dest` hint reads "Entrez le(s) pseudo(s) du ou des destinataires, séparés par des virgules." | R45 | 058, 036 |
| R123a | `R123a-mp-list-group-owner.html` | user1's MP list right after `W70`: the group row (`Interlocuteurs multiples` span with the roster as `title`, `[non lu]` "pas été lu par" with lower-cased names) and 12 older group threads (13 group rows in all) | N07, R13 | 058, 023, 171 |
| R123b | `R123b-mp-thread-group-owner.html` | The group thread seen by its owner (one message, no roster on the page) | N07 | 058, 030 |
| R123c | `R123c-mp-reply-composer-group-owner-newdest.html` | The owner's `message.php` reply form: the extra "Destinataires" row with `newdest` ("a, b", the members other than the owner) | N07, R47 | 058, 036 |
| R123d | `R123d-mp-thread-group-member.html` | The same thread seen by user2, a non-owner member (no roster) | N07 | 058, 030 |
| R123e | `R123e-mp-reply-composer-group-member-no-roster.html` | The member's reply form: no "Destinataires" row, no `newdest` (the roster is not read-only text here) | N07, R47 | 058, 036 |
| R123f | `R123f-mp-list-group-member.html` | user2's MP list with the group row (roster in the span `title`, only the third member left in "pas été lu par") | N07, R13 | 058, 023, 171 |
| R123g | `R123g-favourites-owntopic1-empty-after-delflag.html` | user2's `forum1f.php?owntopic=1` with nothing flagged (operator-run capture, #109): the list body with title "Vos sujets", no `.hop`, no topic row, marker `topic0`, the "Discussions" header and the placeholder row "Aucun nouveau message" | R73a, R12 | 024, 092 |
| W71 | `W71-mp-group-reply-roster-unchanged-old-thread.html` | Owner's reply on the #336 group thread, `newdest` as served (#507, 2026-11-06): "Votre réponse a été postée avec succès !", refresh to the thread `#bas` | R123c | 058, 048 |
| W72 | `W72-mp-group-reply-remove-member-to-two-person.html` | Same thread, owner's reply with `newdest` reduced to one member (user2 removed): the same success sentence; it leaves a two-person thread | R123c | 058 |
| R124 | `R124-mp-reply-composer-after-removal-no-newdest.html` | The owner's composer of that thread afterwards: no `newdest`, the row reads "Destinataire" with the one member as plain text | W72 | 058, 036 |
| R125 | `R125-mp-thread-after-removal-system-message.html` | The thread after `W72`: the reply, then a post by "Modération" ("<member> a été retiré de la conversation") (the "Modération" author and the quoted text were read on the raw page; the published file aliases the author and replaces the text, so they cannot be tested from it) | W72 | 058, 030 |
| R126 | `R126-mp-list-removed-member-no-row.html` | The removed member's MP list: no row for the thread | W72 | 058, 023 |
| W73 | `W73-mp-create-group-three-recipients-success.html` | New group MP to three recipients, `dest` comma-separated (#507): "Votre message a été posté avec succès !", refresh to the MP list | R123k, W70 | 058 |
| R127 | `R127-mp-reply-composer-group-owner-three-members.html` | The new group's owner composer: `newdest` with three members, in HFR's order (not the `dest` order) | W73 | 058, 036 |
| W74 | `W74-mp-group-reply-remove-member-success.html` | Owner's reply with `newdest` without user2 (two others kept): success sentence, refresh to the thread | R127 | 058, 048 |
| R128 | `R128-mp-reply-composer-group-owner-two-members.html` | The owner's composer after `W74`: `newdest` still served, two members | W74 | 058, 036 |
| R129 | `R129-mp-thread-group-after-removal-system-message.html` | The thread after `W74`: the reply, then a "Modération" post "<member> a été retiré de la conversation" (a post of its own, with its own message id) (the "Modération" author and the quoted text were read on the raw page; the published file aliases the author and replaces the text, so they cannot be tested from it) | W74 | 058, 030 |
| R130 | `R130-mp-list-group-removed-member-no-row.html` | user2's MP list after the removal: no row for the thread | W74 | 058, 023 |
| R131 | `R131-mp-thread-removed-member-not-addressed.html` | user2's GET of the thread after the removal: 200, "Ce message ne vous est pas destiné, désolé" | W74 | 058, 030 |
| W75 | `W75-mp-group-reply-add-member-success.html` | Owner's reply with user2 put back in `newdest`: success sentence | R128 | 058, 048 |
| R132 | `R132-mp-reply-composer-group-owner-roster-restored.html` | The owner's composer after `W75`: the roster is the original one (`R127`), same order | W75 | 058, 036 |
| R133 | `R133-mp-thread-group-after-add-system-message.html` | The owner's thread after `W75`: the reply, then a "Modération" post "<member> a été ajouté à la conversation" (the "Modération" author and the quoted text were read on the raw page; the published file aliases the author and replaces the text, so they cannot be tested from it) | W75 | 058, 030 |
| R134 | `R134-mp-thread-group-added-member-view.html` | The same thread as the re-added member sees it: every earlier post, including both system posts | W75 | 058, 030 |
| R135 | `R135-mp-list-group-added-member-row.html` | The re-added member's MP list: the group row is back (roster in the span `title`, "pas été lu par" tooltip) | W75 | 058, 023 |
| W76 | `W76-mp-group-reply-unknown-pseudo-refused.html` | Owner's reply with an unknown pseudo (random letters) appended to `newdest`: refusal "Désolé, le pseudo suivant n'existe pas : <pseudo>", nothing posted, no refresh | R135 | 058, 037 |
| R136 | `R136-mp-reply-composer-group-owner-after-refusal.html` | The owner's composer after `W76`: roster unchanged | W76 | 058, 036 |
| W77 | `W77-mp-group-reply-empty-newdest-success.html` | Owner's reply with `newdest=` empty: not refused, the same success sentence | R136 | 058, 048 |
| R137 | `R137-mp-reply-composer-group-owner-after-empty-newdest.html` | The owner's composer after `W77`: roster unchanged (three members) | W77 | 058, 036 |
| W78 | `W78-mp-group-reply-member-unserved-newdest-success.html` | A non-owner member's reply carrying a `newdest` (the owner's roster) its form did not serve, appended after the form's fields: success sentence | R138 | 058, 048 |
| R138 | `R138-mp-reply-composer-group-member-no-roster.html` | That member's composer, as served before `W78`: no `newdest` | W73 | 058, 036 |
| R139 | `R139-mp-reply-composer-group-owner-after-member-newdest.html` | The owner's composer after `W78`: roster unchanged | W78 | 058, 036 |
| R140 | `R140-mp-thread-group-after-all-steps.html` | The new group's thread at the end: no post for the refused `W76`, no system post after `W77` or `W78`, none for the unchanged roster | W71-W78 | 058, 030 |
| (oracles) | `../M2-writes/` | Legacy oracles of `R123a`-`R123g`, `R123k`, `R124`-`R140` and `W71`-`W78` (`run-oracle.sh`, legacy `2440d79`): `mp` for the lists, `favorites` (`R123g`), `topic` for `R123b`/`R123d`, `form` (`reply`, `mp`) for `R123c`/`R123e`/`R123k` and the composers `R124`, `R127`, `R128`, `R132`, `R136`-`R139`, `response` (`reply`) for `W71`-`W78`; own folder and map | R123a-R123g, R123k, R124-R140, W71-W78 | 058, 023, 024, 030, 036 |
| R117a | `R117a-forum-list-header-badge-n7.html` | user1's `/hfr/OSAlternatifs/liste_sujet-200.htm` (#117, 2026-11-06; a deep page, no flagged row): the header badge in `table.none` reads "Vous avez 7 nouveaux messages privés" in `a.red` linking the MP list; | R02, R13 | 023 |
| W130 | `W130-mp-create-leading-newline-success.html` | New MP user1 → user2 `fixture-test-3` (#130) whose body is `\r\n` + a word (meta `request_body` `content_form=%0D%0A…`): "Votre message a été posté avec succès !", refresh to the MP list | R45, W10 | 036, 048 |
| R130a | `R130a-mp-thread-leading-newline.html` | The thread of `W130` for its owner (body replaced by `--private`; on the raw page it renders `<p>\r<br />word`, a normal message `<p>word`) | R13, R43 | 036, 030 |
| R130b | `R130b-mp-edit-form-leading-newline.html` | Edit form of that message: the textarea holds the word **without** the leading break (HFR trims it itself); never submitted | R43 | 036, 048 |
| R130c | `R130c-mp-quote-form-leading-newline.html` | Quote form of that message: `[quotemsg=<cited>,1,<id>]\r\nword[/quotemsg]\n`, the leading break kept | R47 | 036, 049 |
| W137a | `W137a-mp-mark-unread-logged-out.html` | `nonlu.php` of the `W130` thread (link as the page serves it) sent **without any cookie**, no redirect followed: 200 `.hop` "Ce message ne vous est pas destiné, désolé" + back link, no refresh, no cookie set; byte for byte `R96c` (#137) | W18 | 058, 037, 044 |
| W137b | `W137b-mp-mark-unread-logged-out-again.html` | The same request again: identical to `W137a` to the byte | W18 | 058 |
| R298a | `R298a-topic-id-form-1711-logged-out.html` | Id form `forum2.php?config=hfr.inc&cat=25&post=1711&page=1` (an Apple topic), logged out: one 301 to the canonical `/hfr/apple/<slug>-sujet_1711_1.htm`, 200 | R5 | 095, 120 |
| R298b | `R298b-topic-id-form-1711-logged-in.html` | The same, logged in (user2): same 301 and final URL, 200, cookies refreshed | R5 | 095, 120 |
| R298c | `R298c-topic-id-form-subcat-8811-logged-out.html` | Id form with `subcat=528&post=8811`: one 301 to `/hfr/apple/<sub-category>/<slug>-sujet_8811_1.htm`, 200, logged out | R5 | 095, 120 |
| R298d | `R298d-topic-id-form-subcat-8811-logged-in.html` | The same, logged in (user2) | R5 | 095, 120 |
| R298e | `R298e-topic-stale-slug-1711-logged-out.html` | The stale slug of legacy `HFRDebugViewController.m:23` (`/hfr/apple/officiel-application-hfr-sujet_1711_1.htm`), logged out: 301 to the current slug, 200, same body id, final URL and message count as `R298a` | R5 | 095, 120 |
| R298f | (meta only) | The stale slug, logged in (user2): the same 301 and final URL, same body id and message count as `R298b` (body not re-published) | R5 | 095, 120 |
| W131 | `W131-mp-thread-delete-owner-unread-recipient-success.html` | user1 deletes `W130`'s thread with `W64`'s body (clean-up): link-less `.hop` "Action effectuée avec succès" | X1 | 094, 037 |
| R130d | `R130d-mp-thread-recipient-after-sender-delete-unread.html` | The thread URL for user2 afterwards: the "pas destiné" `.hop` (user2 had not opened it) | X1 | 094, 030 |
| R130e | `R130e-mp-list-recipient-after-sender-delete-unread.html` | user2's MP list afterwards: no row ("Aucun message posté"), so no second delete was sent | X1, R13 | 094, 023 |
| (oracles) | `../M2-misc/` | Legacy oracles (`run-oracle.sh`, legacy `2440d79`): `topics` for `R117a` (`needToUpdateMP` true, `sNewMPNumber` 7), `topic` for `R130a`, `form` (`edit`, `quote`) for `R130b`/`R130c`, `response` (`reply`) for `W130`; own folder and map. `W131`, `W137a`, `W137b`, `R130d`, `R130e` have no legacy parser to run | R117a, R130a-R130e, W130 | 023, 036 |
| W138 | `W138-mp-create-unread-conversation-success.html` | New MP user2 → user1 `fixture-test-4`: "Votre message a été posté avec succès !", refresh to the MP list (the `W10` shape) | #567 | 140, 048 |
| R336 | `R336-mp-list-recipient-unread-before-reply.html` | user1's MP list right after `W138`, thread never opened: row 1 is the new thread, icon `closedbp.gif` ("Nouveau message. Message privé pour user2"), no `[non lu]` span, `sujetCase7` 0, last post `07-11-2026 à 13:46` by user2; 50 rows, other conversations' subjects replaced, correspondents aliased | #567, R13 | 140, 023 |
| W139 | `W139-mp-reply-unread-conversation-success.html` | user2 replies once on that thread (a minute later): "Votre réponse a été postée avec succès !" | #567 | 140, 048 |
| R337 | `R337-mp-list-recipient-unread-after-reply.html` | user1's list after `W139`, thread still unopened: same row, same position and same icon; now a `[non lu]` span ("Ce message n'a pas été lu par : user2"), `sujetCase7` 1, last post `13:47` by user2 | #567, R13 | 140, 023 |
| W140 | `W140-mp-reply-unread-conversation-second-success.html` | user2's second reply (third message of the thread): same success answer | #567 | 140, 048 |
| R338 | `R338-mp-list-recipient-unread-after-second-reply.html` | user1's list after `W140`: same row, icon and `[non lu]` span as `R337`, `sujetCase7` 2, last post `13:48` by user2 | #567, R13 | 140, 023 |
| W610a | `W610a-mp-create-thread-a-success.html` | New MP user2 → user1 `fixture-test-5`: "Votre message a été posté avec succès !" (the `W138` shape) | #610 | 140, 048 |
| W610b | `W610b-mp-create-thread-b-success.html` | New MP user1 → user2 `fixture-test-6`, three minutes later: the same success answer | #610 | 140, 048 |
| R610a | `R610a-mp-list-recipient-before-reply-older-row.html` | user1's list before any reply: `fixture-test-6` row 1 (`closedp.gif`, `[non lu]` for user2), another conversation row 2, `fixture-test-5` row 3 (`closedp.gif` "Pas de nouveau message", no `[non lu]`, `sujetCase7` 0) | #610, R13 | 140, 023 |
| W610c | `W610c-mp-reply-older-row-success.html` | user2 replies on `fixture-test-5`: "Votre réponse a été postée avec succès !" | #610 | 140, 048 |
| R610b | `R610b-mp-list-recipient-after-reply-older-row.html` | user1's list after `W610c`: `fixture-test-5` moved from row 3 to row 1, `closedbp.gif` "Nouveau message", `[non lu]`, `sujetCase7` 1 | #610, R13 | 140, 023 |
| W610d | `W610d-mp-reply-by-non-creator-success.html` | user2 replies on `fixture-test-6`, which user1 created: the same success answer | #610 | 140, 048 |
| R610c | `R610c-mp-list-creator-after-non-creator-reply.html` | The creator's (user1's) list after `W610d`: `fixture-test-6` now above `fixture-test-5` (row 2, under a conversation posted the same minute), `closedbp.gif`, `sujetCase7` 1 | #610, R13 | 140, 023 |
| R610d | `R610d-mp-list-replier-after-own-replies.html` | user2's list after both replies (3 rows): both threads in last-post order, both `closedbp.gif` "Nouveau message" and `[non lu]` for user1, although user2 posted their last messages | #610, R13 | 140, 023 |
| W610e | `W610e-mp-create-group-four-members-success.html` | New group MP user1 → user2 + two members `fixture-test-7` (`dest` comma-separated, the `W73` body): "Votre message a été posté avec succès !" | #610 | 140, 058 |
| W610f | `W610f-mp-create-thread-c-success.html` | New MP user2 → user1 `fixture-test-8`, two minutes later: the same answer | #610 | 140 |
| R610e | `R610e-mp-list-group-creator-before-member-reply.html` | The creator's list before the reply: `fixture-test-8` row 1; the group row 2, `closedp.gif`, `[non lu]` naming the three others, roster in the `sujetCase6` span | #610, R13 | 140, 023 |
| R610f | `R610f-mp-list-group-member-before-own-reply.html` | user2's list before its reply (3 rows): the group row 2, `closedbp.gif` "Nouveau message", `[non lu]` naming the two other recipients | #610, R13 | 140, 023 |
| W610g | `W610g-mp-group-reply-by-member-success.html` | user2 (not the owner) replies once in the group: "Votre réponse a été postée avec succès !" | #610 | 140, 058 |
| R610g | `R610g-mp-list-group-creator-after-member-reply.html` | The creator's list after `W610g`: the group above `fixture-test-8` (row 2, under a conversation posted after it), `closedbp.gif`, `sujetCase7` 1, last poster user2 | #610, R13 | 140, 023 |
| R610h | `R610h-mp-list-group-member-after-own-reply.html` | user2's list after its reply: the group row 1, `closedbp.gif`, 1 reply | #610, R13 | 140, 023 |
| W440a | `W440a-mpstorage-create-success.html` | Storage creation: `bddpost.php` of the new-MP form with `dest=MultiMP` (aliased in the meta, as every pseudo), `sujet` = the storage subject and legacy's empty document, from user2 (no storage thread): "Votre message a été posté avec succès !", the `W10` answer | #440 | 052 |
| W440b | `W440b-mpstorage-write-unchanged-success.html` | Storage write: `bdd.php` of the storage first-post edit form (`R60b` shape), document unchanged: "Votre message a été édité avec succès !", the `W15` answer | #440 | 052 |
| R440a | `R440a-mpstorage-edit-form-other-account.html` | user1 GETs the edit-form URL of user2's storage first post (`R60b` URL), thread live: 200, no form, `.hop` "Ce message ne vous est pas destiné, désolé" (`RA5`) | #440 | 052 |
| R440b | `R440b-mpstorage-edit-form-deleted-owner.html` | The same URL by user2 after deleting its storage thread: 200, no form, the same "Ce message ne vous est pas destiné, désolé" | #440 | 052 |
| R440c | `R440c-mpstorage-edit-form-deleted-other-account.html` | The same URL by user1 after that delete: the same answer as `R440a` | #440 | 052 |
| W440c | `W440c-mp-edit-post-other-account-message-refused.html` | user2 POSTs `bdd.php` (its own `R60b`-shaped edit form with `post`/`numreponse` of user1's first message in `fixture-test-9`, `sujet` `fixture-test-9`): refused, "Vous n'avez pas les droits pour éditer ce message !", no success sentence | #440 | 037, 048, 052 |
| R267a | `R267a-topic-signature-separator-anon.html` | A public topic page, anonymous: 9 signatures, each `<span class="signature"> ---------------` + line break + `<br />` … `<div style="clear: both;"> </div></span>` (HFR's separator and clear div kept, the member's text replaced); no other fifteen-dash run on the page | #267, #755 | 034 |
| R333a | `R333a-mp-list-p1-storage-pushed-to-p2.html` | user1's MP list page 1 (50 rows) with no storage row: it was pushed to page 2; the pager links page 2 | #333 | 038, 052 |
| R333b | `R333b-mp-list-p2-storage-row-first.html` | user1's MP list page 2: the storage row at row 1 (the `R60a` thread), an older storage-subject thread at row 16. Fetched at the short `…cat=prive&page=2`, while the transport follows page 1's long next link (`…&page=2&subcat=0&sondage=0…`): that HFR serves the same page for both is not shown (only the short URL was captured) | #333 | 038, 052 |
| T01 | `T01-aq-rss-feed.xml` | `aq.super-h.fr/rss.php`: 200 `application/rss+xml;charset=utf-8`, 25 items; each description is CDATA HTML (topic title in `<b>`, count, one `<li>` per reporter "[le <date> à <time>] <b>X (initiateur)</b> : comment"); `&quot;`, `&#039;`, `&amp;` in titles and descriptions; legacy oracle `LOT-028/T01.oracle.json` | P08 | 028, 055 |
| T02 | `T02-aq-alerts-by-topic.xml` | `aq.super-h.fr/api/getAlertesByTopic.php?topic_id=<topic>` (a topic of `T01`): 200 `text/xml;charset=UTF-8`, `<alertes>` of 123 `<alerte id nom pseudoInitiateur date postsIds/>` (date `dd-mm-yyyy`), `&quot;` and `&amp;` in attributes | P08 | 028, 055 |
| T1071a | `T1071a-aq-rss-feed-reported-twice.xml` | #1071 (2026-12-15), cookie-less `aq.super-h.fr/rss.php?minimal_votes=2&entries=5&enable_smilies=false`: 200 `application/rss+xml;charset=utf-8`, 5 items reported 2, 2, 2, 4 and 2 times (« signalée <b>N fois</b> »), one message each; the reporters other than the initiator are printed without `<b>` (`[le …] userN : comment`, `toyo@96c0aea:rss.php:111-123`), one comment « (x x x) » (the server's « (pas de commentaire) », masked); smileys off, so no `<img>` in a comment | P08 | 028, 133 |
| T50 | `T50-aq-create-answer.txt` | `POST https://aq.super-h.fr/api/addAlerte.php` (legacy `MessagesView.swift:340-399`), operator-approved write on the operator's own topic, first post, #531: 200 `text/plain;charset=UTF-8`, body `1` (no newline), no cookie, no redirect. Request body (meta): `alerte_qualitay_id=-1`, `nom`, `topic_id`, `topic_titre`, `pseudo`, `post_id`, `post_url` (permalink with `#t<post>`), `commentaire` = `post de <author>`. The topic is the operator's own: ids, title, slug and dates aliased by `own_topics` logic (`topic_id=9900001`, `post_id=9910000001`). The alert title (`nom`) is a placeholder, and the permalink's category and sub-category directories are aliased (`own-category/own-subcategory`). A refusal is **not captured** (not approved) | E §6 | 055, 071, 134 |
| T51 | `T51-aq-alerts-after-create.xml` | `getAlertesByTopic.php?topic_id=<own topic>` read right after `T50`: 200 `text/xml;charset=UTF-8`, one `<alerte id nom pseudoInitiateur date postsIds/>`, the new alert (`postsIds` = the reported message, `pseudoInitiateur` = the `pseudo` sent, `date` the day); alert id, topic and message aliased, title masked as in `T02` | E §6 | 055, 071, 134 |
| T52 | `T52-aq-alerts-empty-local.xml` | `GET /api/getAlertesByTopic.php?topic_id=<n>` on an empty database: 200 `text/xml;charset=UTF-8`, `<alertes/>` (50 bytes). `origin: local-instance` | #574 | 055, 134 |
| T53 | `T53-aq-create-ok-local.txt` | Create on a new AQ (`alerte_qualitay_id=-1`): 200 `text/plain;charset=UTF-8`, body `1`, no cookie. `origin: local-instance` | #574 | 055, 134 |
| T54 | `T54-aq-alerts-after-create-local.xml` | The topic's list right after `T53`: one `<alerte id nom pseudoInitiateur date postsIds/>` (the `T51` shape). `origin: local-instance` | #574 | 055, 134 |
| T55 | `T55-aq-add-existing-ok-local.txt` | Add a message to the existing AQ (`alerte_qualitay_id=<id of T54>`, another pseudo and post): body `1` (same answer as a new AQ). `origin: local-instance` | #574 | 055, 134 |
| T56 | `T56-aq-alerts-after-add-local.xml` | The list after `T55`: the same AQ, `pseudoInitiateur` still the first reporter, `postsIds` `"<added>,<first>"` (newest first). `origin: local-instance` | #574 | 055, 134 |
| T57 | `T57-aq-create-unknown-aq-local.txt` | `alerte_qualitay_id` of no AQ: 200 `text/plain;charset=UTF-8`, body `-2`. `origin: local-instance` | #574 | 055, 134 |
| T58 | `T58-aq-create-missing-field-local.txt` | New AQ with an empty `nom`: body `-3`. `origin: local-instance` | #574 | 055, 134 |
| T59 | `T59-aq-create-duplicate-pseudo-aq-local.txt` | The same pseudo reporting a second message on the same AQ: body `-4`. `origin: local-instance` | #574 | 055, 134 |
| T60 | `T60-aq-create-duplicate-pseudo-url-local.txt` | A new AQ whose reporter pseudo and `post_url` already exist on another AQ: body `-4`. `origin: local-instance` | #574 | 055, 134 |
| T61 | `T61-aq-alerts-after-duplicate-local.xml` | The new AQ's topic list after `T60`: `<alertes/>` (the refused AQ is not listed). `origin: local-instance` | #574 | 055, 134 |
| T62 | (meta only) | `post_url` not under `https://forum.hardware.fr` (`http://`): status 403, `Content-Length: 0`, `text/html; charset=UTF-8`, `body_length` 0. `origin: local-instance` | #574 | 055, 134 |
| T67 | (meta only) | The 4th creation of one client within the minute (after three creations, not published, answered `1`): status 200, `body_length` 0, `text/html; charset=UTF-8`, no `Content-Length` in `response_headers`. `origin: local-instance` | #574 | 055, 134 |
| T68 | (meta only) | The next creation after `T67`: status 403, `Content-Length: 0`, `body_length` 0 (the client is blacklisted). `origin: local-instance` | #574 | 055, 134 |
| T69 | `T69-aq-alerts-after-flood-local.xml` | The list of the first of the three topics of the flood, read after `T68`: `<alertes/>`. That this topic held an AQ before is a run observation (its create is not published). `origin: local-instance` | #574 | 055, 134 |
| T71 | `T71-aq-alerts-no-topic-local.xml` | `GET /api/getAlertesByTopic.php` with no `topic_id`: `<alertes/>`. `origin: local-instance` | #574 | 055, 134 |
| T72 | `T72-aq-create-comment-over-length-local.txt` | `commentaire` of 1025 characters (column: 1024), strict mode: body `-1` (the reporter insert fails; the AQ row stays behind, run observation). `origin: local-instance` | #611 | 055, 134 |
| T73 | `T73-aq-alerts-after-comment-over-length-local.xml` | The topic's list after `T72`: `<alertes/>`. `origin: local-instance` | #611 | 055, 134 |
| T74 | `T74-aq-create-comment-at-length-local.txt` | `commentaire` of exactly 1024 characters: body `1`. `origin: local-instance` | #611 | 055, 134 |
| T75 | `T75-aq-create-accents-local.txt` | `nom`, `topic_titre` and `commentaire` with an accent (`é`, sent `%C3%A9`): body `1`. `origin: local-instance` | #611 | 055, 134 |
| T76 | `T76-aq-alerts-accents-local.xml` | The list after `T75`: `nom` in UTF-8, as sent (run observation; the committed file holds the redacted `nom` `x x x`). `origin: local-instance` | #611 | 055, 134 |
| T77 | `T77-aq-create-nom-non-bmp-local.txt` | `nom` with U+1F600 (outside the BMP), strict mode: body `-1`, nothing stored (run observation). `origin: local-instance` | #611 | 055, 134 |
| T78 | `T78-aq-create-comment-non-bmp-local.txt` | `commentaire` with U+1F600, strict mode: body `-1` (the AQ row stays behind, run observation). `origin: local-instance` | #611 | 055, 134 |
| T79 | `T79-aq-create-topic-id-not-numeric-local.txt` | `topic_id=abc`, strict mode: body `-1`. `origin: local-instance` | #611 | 055, 134 |
| T80 | `T80-aq-create-post-id-not-numeric-local.txt` | `post_id=abc`, strict mode: body `-1`. `origin: local-instance` | #611 | 055, 134 |
| T81 | `T81-aq-create-topic-id-out-of-range-local.txt` | `topic_id=99999999999` (over `int(11)`), strict mode: body `-1`. `origin: local-instance` | #611 | 055, 134 |
| T82 | `T82-aq-create-before-additions-local.txt` | The create `T83` and `T84` add to: body `1` (AQ `13636`). `origin: local-instance` | #611 | 055, 134 |
| T83 | `T83-aq-add-empty-pseudo-local.txt` | Addition to `13636` with an empty `pseudo`: body `-3`. `origin: local-instance` | #611 | 055, 134 |
| T84 | `T84-aq-add-empty-alert-fields-local.txt` | Addition to `13636` with empty `nom`, `topic_id` and `topic_titre` (another pseudo and post): body `1`. `origin: local-instance` | #611 | 055, 134 |
| T85 | `T85-aq-alerts-after-additions-local.xml` | The list after `T84`: one AQ, `nom` (redacted) and `pseudoInitiateur` of `T82`, `postsIds` `700101,700102`. `origin: local-instance` | #611 | 055, 134 |
| T86 | `T86-aq-create-comment-over-length-lax-local.txt` | `T72` with an empty `sql_mode`: body `1` (stored cut to 1024 characters, run observation). `origin: local-instance` | #611 | 055, 134 |
| T87 | `T87-aq-create-post-id-not-numeric-lax-local.txt` | `T80` with an empty `sql_mode`: body `1` (`post_id` stored `0`, run observation). `origin: local-instance` | #611 | 055, 134 |
| T88 | `T88-aq-create-topic-id-not-numeric-lax-local.txt` | `T79` with an empty `sql_mode`: body `1` (`topic_id` stored `0`, run observation). `origin: local-instance` | #611 | 055, 134 |
| T89 | `T89-aq-create-nom-non-bmp-lax-local.txt` | `T77` with an empty `sql_mode`: body `1`. `origin: local-instance` | #611 | 055, 134 |
| T90 | `T90-aq-alerts-nom-non-bmp-lax-local.xml` | The list after `T89`: `nom` `AQ local ????` in the run (committed redacted as `x x ????`), the character outside the BMP stored as four `?`. `origin: local-instance` | #611 | 055, 134 |
| R97a | `R97a-apple-app-site-association.json` | `/.well-known/apple-app-site-association`: 200 `application/json`, old-format `applinks` with one App ID and paths `/`, `/hfr/*`, `/forum2.php*`, the same App ID in `webcredentials` | — | 095, FEAT-020 |
| R98a | `R98a-hardware-fr-personal-data-page.html` | `www.hardware.fr/html/donnees_personnelles/` (footer link of every forum page): ISO-8859-1, GDPR rights incl. erasure, exercised by e-mail (address redacted) or by post to the DPO | — | 157 |
| T10 | meta only | `https://nsa34.casimages.com/…jpg`: no DNS answer (status 0) | — | 056, 083 |
| T11, T11h | meta only | `yelims.free.fr` image: `https` TCP refused (status 0); `http` 200 `image/gif` | — | 056, 083 |
| T12 | meta only | `https://img15.hostingpics.net/…jpg`: no DNS answer | — | 056, 083 |
| T13 | meta only | `https://si1.photorapide.com/…jpg`: 200 `image/jpeg` | — | 056, 083 |
| T14, T14h | meta only | `www.camif.fr` image: `https` 404 `text/html`; `http` 301 → the `https` URL, then 404 | — | 056, 083 |
| T15 | meta only | `https://bibi.hn.org/…`: no DNS answer | — | 056, 083 |
| T20, T21, T24 | meta only | `https://reho.st/`: 403 `text/html` without `Referer`; 200 `text/html`, empty body, with `Referer: https://forum.hardware.fr/` or `https://forum.hardware.fr` | E26 | 056, 083, 109 |
| T22, T23 | meta only | `https://reho.st/self/abc123.jpg` (legacy test path, no such image): 403 without `Referer`, 200 empty `text/html` with it | E26 | 056, 083, 109 |
| R122a | `R122a-topic-locked-logged-in.html` | The locked topic of `R31` seen by user2 (#122, 2026-11-05): 200, no `#repondre_form`, no `.hop`, no bottom answer link; the per-message quote links (`quote.gif`, `quote+.gif`/`quote-.gif`) are still there; header flag link `delflag` with `flagn0.gif` | R31 | 033, 031, 113 |
| R122c | `R122c-topic-search-filter-checked.html` | Intra-topic search result with the **filter** box checked: a plain GET of the `R52a` target plus `&filter=1` (user2): 200, only the 31 messages that contain the word (one page, no pager), `<input name="filter" … checked="checked">`, `word` prefilled, `currentnum` present without value, no `dep`/`firstnum` field | R52 | 033, 093, 113 |
| R122d | `R122d-topic-search-word-no-filter.html` | The same GET without `filter`: a normal page 1 (40 messages, pager), `word` prefilled, `filter` unchecked | R52 | 033, 113 |
| R121a | `R121a-mp-list-logged-out.html` | `forum1.php?config=hfr.inc&cat=prive&page=1` without cookies: 200, bare `<body>` with the `.hop` "Désolé, vous ne faites pas partie des membres ayant accès à cette catégorie" and a back link; no list | R13 | 022, 023 |
| R121b | `R121b-search-all-categories-first-category.html` | Global search with an empty `cat` ("Toutes les catégories", cookie-less GET of the `R50b` URL): **302** to `forum1.php?config=hfr.inc&cat=<first category with a hit>&post_cat_list=\|14*hfr\|5*hfr\|…&…&searchall=1`; the page lists that category's hits (1 row) under a form "Le moteur de recherche a trouvé des résultats dans les catégories suivantes" with a `cat` select | R50 | 022, 046, 115 |
| R121c | `R121c-search-all-categories-pivot-category-5.html` | The same results for another category of the pivot (`cat=5`, same `post_cat_list`, `searchall=1`): 4 rows, the pivot form again | R50 | 022, 046, 115 |
| R121d | `R121d-search-form-page.html` | `search.php?config=hardwarefr.inc&cat=13&subcat=0` without cookies: the search form (POST `/search.php?config=hfr.inc`), `cat` select whose first option is "Toutes les catégories" with the **empty** value | S1 | 046, 115 |
| R121e | `R121e-list-cat22-p1-logged-in.html` | Category list page 1 logged in (user1, 301 to the canonical `liste_sujet-1.htm`): 53 rows (3 sticky), 6 with a flag link in `sujetCase5` (4 `flag0.gif`, 2 `favoris.gif`) and 47 with the empty cell, 24 single-page topics; every row is aliased by position (rewritten link form, slug included, [kit README](../../../../../../tooling/fixtures/README.md#list-rows)) | R04 | 022, 024, 092 |
| R121f | `R121f-list-cat32-single-page-anon.html` | List of category 32 (Intelligence Artificielle), anonymous: 39 rows (1 sticky), a single page (no "Page Suivante") | R04 | 022 |
| (oracles) | `../M2-readonly/` | Legacy oracles of `R121a`, `R121b`, `R121c`, `R121e`, `R121f`, `R122a`, `R122c` and `R122d` (`run-oracle.sh`, legacy `2440d79`), in their own folder and map: the LOT-002/LOT-003 guard tests list every case of their maps, so wiring these into a differential test is a follow-up | — | 022, 023, 033 |
| T30, T31 | meta only | A real `reho.st` image (`https://reho.st/preview/self/<hash>.jpg`, cookie-less, #134): **403** `text/html` (nginx) without `Referer`; **200** `image/jpeg` (134 kB) with `Referer: https://forum.hardware.fr/` | E26 | 056, 083, 109 |
| T32, T33 | meta only | The same for an `http://reho.st/self/<hash>.jpg` image: 403 without `Referer`, 200 `image/jpeg` with it; no redirect to https | E26 | 056, 083, 109 |
| T40 | `T40-giphy-search.json` | Giphy REST `GET https://api.giphy.com/v1/gifs/search?q=hello&limit=3&offset=0&rating=r&lang=en&api_key=<key>` (source: Giphy's public API reference, developers.giphy.com/docs/api/endpoint; legacy has no REST call, #175), 2026-11-06, key stripped from URL and body (the body never held it): 200 `application/json`, `{data, meta, pagination}`; `meta` = `status`, `msg`, `response_id`; `pagination` = `total_count` 500, `count` 3, `offset` 0; each `data[]` item: `type` `gif`, `id`, `url`, `slug`, `title`, `rating` (`g` for all three although `rating=r` asked: it is a ceiling), `username` (empty when no channel), `alt_text`, `analytics_response_payload`, and `images` with 23 renditions (`original`, `fixed_height`, `fixed_width_small`, `preview_gif`, `original_mp4`…): `url`, `width`/`height`/`size` as **strings**, `mp4`/`webp` variants on the main ones; media URLs carry the tracking query `cid=<8 hex><response_id>&ep=v1_gifs_search&rid=giphy.gif&ct=g`, where the 8-hex prefix is derived from the API key and is replaced by `00000000` everywhere, including inside the Base64 `e=` values of `analytics_response_payload` and the `onload`/`onclick`/`onsent` URLs (decoded, replaced, re-encoded; rescanned decoded); in the `analytics.onload, onclick, onsent` URLs the whole `analytics_response_payload` query value is replaced by `REDACTED` (its percent-encoded Base64 holds the same prefix and no code needs it); `trending_datetime` is `0000-00-00 00:00:00` on one item. Anonymization: channel names and the `user` object of an item replaced (`channel`, `redacted`) | E §6 | 098, 155, 071 |
| T41 | `T41-giphy-trending.json` | `GET /v1/gifs/trending?limit=3&offset=0&rating=r&api_key=<key>`, same day: 200, same envelope (`total_count` 170), same item shape with `ep=v1_gifs_trending`, plus a `user` object (channel profile fields, all replaced by `redacted`; `is_verified` kept) on items that have a channel; `trending_datetime` set (`0000-00-00 00:00:00` on one item), the `cid` prefix replaced as in `T40` | E §6 | 098, 155, 071 |
| T560a | meta only | #560 (2026-11-18): a `T40` media URL with its query dropped, `GET https://media2.giphy.com/media/<id>/giphy.gif`: 200 `image/gif`, no redirect, no cookie set (body 966149 bytes, a GIF, not committed; headers `access-control-allow-origin: *`, `cache-control: max-age=604800`) | E §6 | 155, 098 |
| T560b | meta only | `GET /v1/gifs/search?q=hello&limit=3&offset=0&rating=r&api_key=<key>`, without `lang` (LOT-155's request; `T40` sent `lang=en`), key stripped: 200 `application/json`. Body not committed (its `cid` prefix is derived from the key and has no anonymizer position); run observation on the raw: the same 3 item ids as `T40`, in the same order, the same envelope and item keys (first item compared), `pagination.total_count` 500 | E §6 | 155, 098 |
| R601a | `R601a-profile-edit-page5-personal-smileys.html` | `/user/editprofil.php?config=hfr.inc&page=5` (user1): row "Smilies persos", 6 codes and images, then the link `uploadsmil.php?config=hfr.inc` "Gérer ses smilies personnalisés" | R55 | 025, 104 |
| R601b | `R601b-smiley-upload-page-owner.html` | `/user/uploadsmil.php?config=hfr.inc` (user1): `body#unique__user_page__manage_picture`, 11 slots `[:code]`, `[:code:1]`…`[:code:10]`, 6 with their image, 5 with a file input, one `keyword<N>` input per slot (values replaced); no pagination; the form is never sent | — | 104 |
| R601c | `R601c-smiley-upload-page-no-smiley.html` | The same page for user2, no personal smiley: the 11 slots with a file input, no `/images/perso/` image | — | 104 |
| R601d | meta only | The same page without cookies: 200 `text/html`, no redirect, no cookie set (empty body: run observation, a meta keeps no size) | — | 104 |
| R603a | `R603a-list-cat13-owntopic1.html` | `forum1.php?…&cat=13&page=1&subcat=&…&owntopic=1…` (user1, the header link form of `R10`): 200 in place, 57 rows: 43 `favoris.gif`, 1 `flag1.gif`, 13 with an empty flag cell (all `closed.gif` "Off"); pager `1` alone; rows aliased by position (see R08-2) | R08 | 022, 024 |
| R603b | `R603b-list-cat13-owntopic3.html` | The same with `owntopic=3`: 56 rows, 43 `favoris.gif`, 13 with an empty flag cell (all "Off"); pager `1` alone | R08 | 022, 024 |
| R603c | `R603c-list-cat13-owntopic3-page2.html` | `page=2` of `R603b`: 200 in place, 56 rows, `<title>` with "Page : 2", pager `1` as a cryptlink to page 1 and the current page not printed, "Page Suivante" disabled, "Page Précédente" a cryptlink to page 1. Run observation: the same topics in the same order as `R603b` (row aliases cannot show it) | R08 | 022, 167 |
| R603d | `R603d-list-subcat-owntopic3.html` | `owntopic=3` with `subcat=<s>`: 200 in place, 14 rows (12 `favoris.gif`, 2 with an empty flag cell), `<title>` "<sub-forum> - <category> - FORUM HardWare.fr", pager `1` alone | R08 | 022, 024 |
| R603e | `R603e-favourites-owntopic2.html` | `forum1f.php?…&owntopic=2&new=0&nojs=0` (user2): title "Vos sujets", 3 category headers linking `owntopic=2`, 5 topic rows, one sticky, all `flag0.gif`, and under the second header no topic, only the row "Aucun nouveau message" | R10 | 024 |
| R603f | `R603f-rest-bucket-read-category.json` | REST `read` bucket of one category (flat shape), 2 topics kept (kit README "REST flag buckets"); `tns3` can be absent | E1 | 057 |
| R716a | meta only | `/profilebdd.php?config=hfr.inc&pseudo=<pseudo>`, the `sujetCase6` link of a one-to-one MP row (user1, pseudo of user2): `301` with `Location: /hfr/profil-<id>.htm` (relative, the member's id), empty body, no cookie set | — | #714, 027, 126 |
| R716b | `R716b-profile-operator-user1.html` | The redirect target `/hfr/profil-<id>.htm`, logged in (user1 viewing user2): `200`, the public profile of `R56a` plus a row "Ajouter <pseudo> à votre liste de contacts" (`/user/contactlist.php?adduser=<id>`) and the account's own style sheets | R56 | #714, 027 |
| R716c | meta only | `R716a`'s link without cookies: the same `301` to the same `/hfr/profil-<id>.htm` (its target, logged out, is `R56a`) | — | #714, 027 |
| R716d | meta only | `profilebdd.php` with a pseudo that does not exist, logged in: `301` with `Location: /hfr/profil-.htm` (empty id) | — | #714 |
| R716e | `R716e-profile-empty-id-404.html` | `R716d`'s target `/hfr/profil-.htm`: the web server's `404 Not Found` page (`text/html; charset=iso-8859-1`, 213 bytes), not a forum page | — | #714 |
| R1363a | `R1363a-profile-anon-403.html` | #1363 (2026-11-27): user1's public profile `/hfr/profil-<id>.htm`, logged out: **403**, the web server's default page (`text/html; charset=iso-8859-1`), not a forum page; `R56a`/`R56b` (2026-10-26) predate the change | R56 | #1363, 116 |
| R1363b | `R1363b-profile-own-user1.html` | The same URL logged in (user1 viewing its own profile), 2026-11-27: `200`, no redirect, no cookie set; `h6` "(En ligne dans la catégorie … du forum …)", avatar, 6 personal smileys `[:code]`…`[:code:5]`, a "Couleurs personnalisées" row (`/setperso.php?config=hfr.inc&util=<pseudo>`, a value cell with `colspan=2`), two transaction rows, "Ajouter <pseudo> à votre liste de contacts" (on one's own profile too) and the session's grey-skin style sheets | R56 | #1363, 027, 116 |
| W1420a | `W1420a-login-legacy-fields-user2.html` | #1420 (2026-11-27): login POST with SwiftHFR's (legacy's) fields `pseudo, password, action, login` (user2): the success page of `W03`, cookies `md_user`, `md_passs`, `md_id` (each `expires` +30 days, `domain=.hardware.fr`) | W03 | #1420, 043 |
| W1420b | `W1420b-login-form1-fields-user2.html` | The same login with the fields of `login.php`'s `form1` (the set of legacy `5c0f10db`: `hash_check` empty, `pseudo`, `password`, `cat`, `page`, `config`, `p`, `sondage`, `owntopic`, `post`, `referer`, `Valider`), form read logged out: the same success page and the same three cookies | W03 | #1420, 043 |
| R1420a | `R1420a-profile-own-full-jar.html` | user2's own profile `/hfr/profil-<id>.htm` with `W1420a`'s jar (`md_user`, `md_passs`, `md_id`): `200`, no redirect, no cookie set | R56 | #1420, 116 |
| R1420c | `R1420c-profile-own-no-md-id-403.html` | The same URL with the same jar minus `md_id`: **403**, the web server's page of `R1363a` | R56 | #1420, 116 |
| R1420e | `R1420e-profile-other-md-id-only.html` | user1's profile with a jar holding `md_id` only (no `md_user`, no `md_passs`): `200`, the profile page | R56 | #1420, 116 |
| R1146a | `R1146a-list-cat32-past-last-page-anon.html` | #1146 (2026-11-27): `forum1.php?config=hfr.inc&cat=32&page=9999&subcat=&owntopic=0` (the app's request) far past the last page, logged out: **301** to `/hfr/ia/liste_sujet-9999.htm`, then **200** in place: `<title>` "… - Page : 9999", the list table with its header row and **no row**, no `.hop`; pager `1` and `1000` (both `span.md_cryptlink`, the current page not printed), "Page Suivante" disabled (`span.cFondu`), "Page Précédente" a cryptlink to page 9998 | R2 | 022, 167, #980 |
| R1146b | `R1146b-list-cat32-past-last-page-logged-in.html` | The same request logged in (user1): the same 301 and the same empty page and pager (plus the logged-in header) | R2 | 022, 167, #980 |
| R1146c | `R1146c-subforum-list-past-last-page-anon.html` | A sub-forum list (Cuisine, `subcat=433`, the app's longer query of `R603d`) at `page=9999`, logged out: **301** to `/hfr/Discussions/Cuisine/liste_sujet-9999.htm`, then 200, no row, the same pager `1` `1000` and disabled "Page Suivante" | R2 | 022, 167, #980 |
| R1146d | `R1146d-subforum-list-past-last-page-logged-in.html` | The same sub-forum request logged in (user1): the same 301, empty page and pager | R2 | 022, 167, #980 |
| R1233a | `R1233a-list-cat13-favoris-app-url.html` | #1233 (2026-11-27): the **Favoris** filter exactly as the app requests it, `forum1.php?config=hfr.inc&cat=13&page=1&subcat=&owntopic=3` (user1): 200 in place, 56 rows, pager `1` alone; rows aliased by position (kit README "List rows") | R08 | 022, 024, #870 |
| R1233b | `R1233b-list-cat13-suivis-app-url.html` | The **Suivis** filter, the same request with `owntopic=1` (user1): 200 in place, 57 rows, pager `1` alone; rows aliased by position | R08 | 022, 024, #870 |
| R1271a | `R1271a-quote-only-view-logged-in.html` | #1271 (2026-11-27): the `div.edited` link "Message cité 1 fois" of a public message (cat 13), requested **logged in** (user1): 200 in place, `md_user`/`md_passs` sent back, `<title>` of the cited message's page ("… - Page : 140"), no pager, one message (the quoting one), plus the logged-in function bar (flag links) and quick-reply form. The topic's read flag did not move (HFR-PROTOCOL §6c "Batch A", run observation) | R126a | #1039, #1271 |
| R1271b | `R1271b-quote-only-view-private-thread.html` | The same request shape on a private thread (`cat=prive`, user1, `--private`), for a message that later posts of its page quote: 200 in place, no pager, no "Page :" in `<title>`, 41 messages in ascending order ending with the requested one, none of them quoting it: not the quoting posts. No private page shows "Message cité N fois" (run observation) | R126a | #1039, #1271 |
| R1658a | `R1658a-topic-no-subcat-last-page-logged-in.html` | #1658 (2026-12-04): the last page (513) of an open topic with no sub-category (Apple forum, topic 1711, `subcat=0` in `hop`), requested at its canonical path logged in (user1): 200 in place, `#repondre_form` whose link is the rewritten `/hfr/apple/repondre-1711-513.htm#formulaire` (no `cat`, no `post`), quote links `citer-1711-<n>-513-<i>.htm` | R5 | 084, #1658 |
| R1658b | `R1658b-rewritten-reply-composer.html` | #1658 (2026-12-04): `R1658a`'s rewritten answer link `/hfr/apple/repondre-1711-513.htm` requested logged in (user1, read-only GET): 200 in place, no redirect; the reply composer of `R40a`/`R61b` (`hop` to `/bddpost.php?config=hfr.inc` with `cat=25`, `post=1711`, `subcat=0`, `page=513`, token and pseudo) | R5 | 084, #1658 |
| R1739a | `R1739a-topic-page-bbcode-nesting-tests.html` | #1739 (2026-12-07, anon): page 193 of topic 44688 (Programmation › Divers), holding two BBCode nesting test messages (`numreponse` 2489338, block 11; 2494690, block 20): the four quote kinds (`quote`, `citation` with ` X a écrit :` or `X :` headers, `oldcitation` without link whose colon follows the `b`), `fixed`, `[cpp]` and `[code=<lang>]` tables and spoilers nested up to 5 quotes / 6 containers deep; LOT-003 oracle `R1739a` | R5 | 030, 032, 034, 117, #1739 |
| R1739b, R1739c | meta only | #1739: `forum2.php?config=hfr.inc&cat=10&post=44688&page=1&numreponse=<M>` for the two messages (redirects not followed): 301 to `/hfr/Programmation/topic-outil-sauvegardez-sujet_44688_193.htm#t<M>` | R25 | 095, #1739 |
| R1739d | `R1739d-quote-form-nested-quotes-message.html` | #1739 (user1, read-only GET): the quote form of 2489338 (`ref=11`, page 193): `[quotemsg=2489338,7691,<id>]`, 7691 = (193 − 1) × 40 + 11 (`ref` chosen by the capture as the message's rank on the page); a 268-character prefill of unbalanced `[/quotemsg]` / `[/citation]` with no text (nested quotes dropped) | R5 | 049, #1739 |
| R1739e | `R1739e-quote-form-quotes-in-quotes-message.html` | #1739 (user1, read-only GET): the quote form of 2494690 (`ref=20`): `[quotemsg=2494690,7700,<id>]`; the text outside the nested quotes kept, 9 `[quotemsg=…]` for 17 `[/quotemsg]` and 4 `[/citation]` | R5 | 049, #1739 |
| T1280a | meta only | #1280 (2026-11-27), `reho.st` shapes of `R122c` links, cookie-less: `https://reho.st/view/self/<hash>.png` without `Referer`: **403** `text/html` (nginx). With `Referer: https://forum.hardware.fr/`, over `https` and `http`: **500**, empty `text/html; charset=UTF-8` body (run observation, twice over `https`; the kit records no 5xx) | E26 | 056, #912 |
| T1280c, T1280d | meta only | `https://reho.st/medium/self/<hash>.jpg`: **403** `text/html` without `Referer`; **200** `image/jpeg` (a 800×600 JPEG, 359907 bytes, not committed) with it | E26 | 056, #912 |
| T1280e, T1280f | meta only | The extension-less full path `https://reho.st/self/<hash>`: **403** without `Referer`; **200** `text/html; charset=UTF-8` with an **empty body** with it (as `T23`'s unknown path): not an image | E26 | 056, #912 |
| T1280g | meta only | The extension-less `https://reho.st/preview/self/<hash>`: **403** without `Referer`; with it **500**, empty body (run observation) | E26 | 056, #912 |
| R111a | `R111a-poll-multi-choice-vote-form-anon.html` | #111 (2026-11-27): a **multi-choice** poll's vote form, anonymous, page 1 of a cat 13 topic: after the question `b.s2`, `<br />Sondage à 7 choix possibles.<br /><br />`, then `<ol type="1">` with `<li><input class="checkbox" type="checkbox" value="1" id="sondN" name="reponseN" /><label for="sondN">…</label></li>` per answer (**value `1`, one field name per answer**), the two `sondage_submit` buttons and the warning line; same hidden inputs as `R32a`; no `sondageFooter` | R32 | 026, 054, 136 |

## Not captured

| Rows | Why |
|---|---|
| Thread pages of `fixture-test-2` (run 9) | Captured, not published: `--private` replaces their bodies; the render is published as the `/apercu.php` previews `R95d`, `R95h`. The site scripts read for the cookie and preview code (`forum2.js`, `editPost.js`, `message.js`) are not committed. |
| `forum1f.php?owntopic=0` (`new=0` and `new=1`, run 14) | Captured, not published: rows with live public titles, no filter of the account. What they show is in HFR-PROTOCOL `### Smiley page and filtered lists` as a run observation. |
| `owntopic=2` of cat 13, pages 1-3, `owntopic=1` of the `R603d` sub-forum, the `forum1f.php` `owntopic=1\|3` of user1, `owntopic=2` of user1 (run 14) | Captured, not published: 0.5 to 1.8 MB for `owntopic=2`, the others repeat a published shape; compared on the raw files only (HFR-PROTOCOL, labelled run observations). |
| W02 | Dropped: W01's refusal already gives the failure page; a second failed login was not worth the lockout risk. |
| R63c, R63d | Captured, not published: the own topic's edit form after the edit and after the restore, read back only to verify the restore byte for byte (R63d equals R63b apart from the connected-users count). |
| A second throwaway thread | HFR allows one new topic per 60 minutes (W11x); everything ran in one thread. |
| R34, R51, R58 | Dropped per the checklist (R51 covered by R50b, R58 by R08-2). |
| R33, poll voted by the account itself without the multipseudo notice | Searched, not found: four poll topics of a `forum1f.php?owntopic=1` list were opened page 1; one is R33b (with the multipseudo notice, also for user2), the three others still offer the vote form. A plain "already voted" page would need a vote (P05, out of scope): synthetic per checklist §C N06 if a lot needs it. |
| X10 cookie-less multi-quote | Out of the approved scope or not needed. |
| A cookie-less poll vote and the poll author's results view (run 8) | Captured, not published: held for an operator decision (see the run 8 PR). |
| A reply to a locked topic, a ban refusal (run 8) | The locked topic's composer is served (200) but its POST was not sent (not an operator topic); no banned account. |
| oldcitation, Streamable/Dailymotion/Twitch | Not present on the pages picked; synthetic or a later capture. (`reho.st` images: `T30`-`T33`.) |
| AQ comment with an entity (#438) | None in the live feed of run 10 (`T01`); an entity in a pseudo cannot survive the alias. |
| Capture batch B of 2026-11-18 (#337): multi-choice poll (#111), `div.sondageFooter` (#113) | Searched, not found: category 13 list page 1 (anonymous) has 18 poll rows; 8 of those topics and `R33b`'s were opened page 1 anonymously: 6 vote forms, all radio `reponse` inputs, 3 closed polls with results; no checkbox answer, no hint line, no `sondageFooter`. Multi-choice found on 2026-11-27 (`R111a`); `div.sondageFooter` (#113) still not found: 25 more poll topics of cat 13 opened page 1 anonymously, 17 vote forms (8 multi-choice) and 8 results (2 multi-choice), no element or class `sondageFooter` in any page. The two multi-choice results pages are not published: their posts list a real meetup's registrants by name (run observation of their poll block in HFR-PROTOCOL §6c LOT-026). |
| Batch B: poll already voted without the multipseudo notice (#112) | Skipped: needs a vote (a write). |
| Batch B: MP list rows of a banned or deleted interlocutor (#115), the other ignore icon `ignore1.gif` (#118), a pseudo with a comma (#119), a thread closed for the member (#276) | Not in user2's account: its MP list holds 2 rows, both group conversations (one page each), no ignore icon at all; producing any of these states needs a write or another account. |
| Batch B: rare list rows (#121) | Not found on the lists this batch read anyway (category 13 page 1, 55 rows; user2's `owntopic=1` and `owntopic=3`, 3 and 2 rows; user2's MP list): every row has its last-post link and `<b>` author, bare-digit counts, one link in the title cell, cryptlink pager. |
| Batch B: profile of a banned or deleted member, a profile smiley file name with a space or apostrophe (#124) | Banned or deleted: one probe of an old id (`/hfr/profil-2.htm`) is an ordinary member; no other lead without guessing. File name: the profile of a smiley owner found on `R360d` was read (user2): HFR prints the file name with **raw spaces** in the `img src` and the pseudo with raw spaces in `/hfr/recherche/pseudo-<pseudo>.htm` (run observation); not published, since the alias replaces the name and the space with it (the second fact made the kit alias that path, `test_posts_by_pseudo_path_raw_space`). |
| Batch B: an `owntopic=1` or `owntopic=3` list with a sticky row (#613 item 2), the 11-slot smiley page (#613 item 1) | user2's `forum1f.php?owntopic=1` (3 rows) and `owntopic=3` (2 rows) hold no sticky row; a sticky there needs a flag (a write). No account has 11 smileys. |
| Batch B: the page body of `R388a` (#388) | The body has the "Modération" system posts (no profile link) whose author the anonymizer does not alias (`check` refuses it): published as meta only. |
| Batch B: AQ feed with a `cat=25` item (#1002) or a reporter comment with an entity (#438) | Read twice on 2026-11-18, at the start and at the end of the batch: 25 items each, categories 5, 13, 22, 30 and canonical links, no `cat=25`, no entity in any reporter comment. Not published (no new state). |
| MPStorage document with other clients' namespaces, member pseudos (blacklist), near the 64 KiB cap or with a non-BMP character | None exists in the kit's accounts: user1's document is the empty legacy structure (R60a/R60b), user2 has no storage thread (R13a). Producing one needs a write to a document shared with the user's other clients: out of scope (pending capture [#272](https://github.com/ezzz/HFRnow/issues/272)). |
| Rare list rows (#121): a `sujetCase3` with a second link outside search results, reply counts with separators, a row without last-post link or without `<b>` author, a pager with a non-cryptlink "Page Suivante" | Searched, not found (2026-11-05): page 1 of 20 category lists (anonymous, plus `R121e` logged in) and the three global-search pages hold none of them: every row has its last-post link and author, counts are bare digits, the pager link is a cryptlink. Stays pending capture. |
| A message whose quote or edit link is printed in clear instead of `md_noclass_cryptlink` (#274) | Not seen in any page of the corpus (`R122a`-`R122d` included: 610 quote and 17 edit toolbar images, all inside `md_noclass_cryptlink` spans, 2026-11-05 scan); the multi-quote `quote+.gif` link and the "Edition rapide" link are plain `<a href>` but sit beside them (`R63a`). May not exist on today's HFR. |
| Batch A states searched on 2026-11-18 (#287, #288, #289, #274, #123, #277) | Searched, not found: 11 topic pages (`R353a`, `R353b`, `R120a` (user2), `R126a`, and 7 anonymous pages not published: the first pages of two topics from 2003, recent pages of 5 busy debate and chat topics), 267 authored quotes and 84 anonymous ones: no authored quote inside an authored quote, every authored header reads `<pseudo> a écrit :` with a `#t<n>` fragment, no `Profil supprimé` author (the words appear only in two message bodies), no `messagetabledel`, no quote or edit link in clear, and no pager has text after its last link (`..` on both sides of the current page is common: `R22a`, `R353a`). Stay pending capture |
| `oldcitation` on a public topic page (#290) | Needs user1 or a profile write: `table.oldcitation` is a reader preference, not a page state. The profile option "Afficher les citations de façon traditionnelle" (`select[name=quote]`, `R55-p3`, user2: Non) and every corpus page with `oldcitation` is user1's (`R33b`, `R47u1`, `R95f`, `R443j`); anonymous and user2 pages have `citation` only |
| `R278b`, the user2 list of cat 24, page 1 of an old topic over 700 KB | Captured, not published: `R278b` (direct `liste_sujet-2.htm`, user2) repeats `R278a`'s final page; the cat 24 list for user2 is byte-identical to `R529a`; the 700 KB page repeats known shapes |

## Legacy on-device samples (#347, for LOT-067 / #92)

Not HFR captures: the bytes the legacy app (`2440d79`) writes in its five small on-device stores, produced by the real legacy
code on synthetic data (`tooling/legacy-oracle/run-oracle.sh -s DIR`, exporter `OracleStores` in `hfrnow.patch`), in
`tooling/legacy-oracle/samples/legacy-stores/`. No HFR request, no account. Dates are fixed instants (2024-01-01 + offsets, the legacy code
stamps `Date()`); `defaults-export-typical.plist` is the real `defaults export` of the host app's domain restricted to the two keys.

| Store | Files | What they cover | Wanted by |
|---|---|---|---|
| `SuperFavoritesIds` + `CollapsedFavoriteSectionIDs` (UserDefaults arrays of integers / strings) | `defaults-absent`, `-empty`, `-typical`, `-boundary` (Int32 max, 1, a section id of every `sectionIdentifier` shape: `forum-id`, `forum-url`, `forum-title` lowercased, `favorite-order`, `favorite-first-post`, `favorite-unknown`), `-same-number-two-categories` (one number, no category), `-objc-insertion-order` (**transliterated**, not produced by running the legacy code: the Objective-C screen `FavoritesTableViewController.m:1639-1657` is not in the test host, so its `NSMutableArray` write is replayed through `UserDefaults`; unsorted, as inserted), `defaults-export-typical` (real `defaults export`, two keys only) `.plist` | empty, typical, boundary, ids by number alone | 067 |
| `smiley_favorites_cache2` (`NSKeyedArchiver` of `NSMutableDictionary<code, SmileyFavorite>`, binary plist) | `smiley-favorites-{empty,typical,boundary}.archive` + `.xml.plist` (plutil view) | empty dictionary (what a last removal writes), 3 favourites, codes differing by case, equal dates, non-ASCII code and URL, fractional and earlier date | 067 |
| `smileySearchHistory_v1` (JSON `Data` in **UserDefaults**, not a file) | `search-history-{typical,50-entries,50-entries-after-case-merge,51st-evicts-oldest,after-corrupt-rewrite}.json` (the value) + `defaults-search-history-<same>.plist` (the key as `<data>`), `defaults-search-history-absent.plist` (key never written: the empty state, `record` never writes `[]`), `search-history-corrupt-before.bin` (the first 40 bytes of the real typical value) | case-insensitive merge, ignored 2-character and zero-result queries, exactly 50, a 51st evicting the oldest, corrupt data rewritten as one entry | 067 |
| `rehostImagesSwiftUI.json` (JSON file in Documents) | `upload-history-{empty,typical,boundary,after-corrupt-rewrite}.json` (img3 URLs of the `U01` shape with synthetic hashes, `previewURL` nil as the only uploader writes it, `ReplyService.swift:1958-2035`), `upload-history-corrupt-before.bin` (the first 60 bytes of the real typical file) | `[]`, 3 images newest first, nil optionals omitted from the JSON, fractional instant, same URL twice, identical id twice, non-ASCII URL, a corrupt file rewritten as the next upload alone | 067 |
| `rehostImages.plist` (Documents, `NSKeyedArchiver` of an `NSMutableArray<RehostImage>`, binary plist; the **Objective-C** rehost history, #967) | `rehost-images.archive` + `rehost-images.xml.plist` (plutil view); `rehost-images-empty.archive` + `.xml.plist` (the same call on an empty `NSMutableArray`: what deleting the last image writes, `RehostImageViewController.m:292-297`) | 3 images, oldest first (legacy appends, `:160-166`): **1** the answer shape of `U01` (`full_width`/`full_height` archived as **numbers**, `link_medium`/`nolink_medium` an archived **`NSNull`** because the host's `medium.url` is `null`, `link_preview`/`nolink_preview` nil), the only image a legacy writer at `87fe0d1c` produces as is; **2** thumb and medium urls set, fractional `timeStamp`, plus `deleted` true (**synthetic**, see "Not produced"); **3** **synthetic**: all links strings, `full_width`/`full_height` nil, `nolink_preview` nil, `version` 2. Fake ids `aaaaaaaa`/`bbbbbbbb`/`cccccccc`, dates 2025-01-01 + 0, 1 d 0.5 s, 2 d | 067 / #967 |
| Not produced | | An array of numeric strings or other types under `SuperFavoritesIds` (the loader accepts them; no legacy writer produces them); a smiley favourite stamped by the real add (date is `Date()`, replaced by a fixed one). `search-history-corrupt-before.bin` and `upload-history-corrupt-before.bin` are cuts of real legacy output, not legacy output. | |

**#967** (Objective-C rehost history `Documents/rehostImages.plist`): produced by the legacy `RehostImage` class itself, `Classes/RehostImage.m` @ `87fe0d1c` (`encodeWithCoder:` 61-81: `NSString` keys `full_width`, `full_height`, `link_{full,miniature,preview,medium}`, `nolink_{full,miniature,preview,medium}` via `encodeObject:` (the width and height are archived as whatever `fetchContentCompleteChevereto:` stored, JSON numbers), `version` via `encodeInt:` (`int`), `deleted` via `encodeBool:` (`BOOL`), `timeStamp` via `encodeObject:` (`NSDate`); class name `RehostImage`, root `NSMutableArray`), archived exactly as `RehostImageViewController.m:165-166` @ `87fe0d1c` (`[NSKeyedArchiver archivedDataWithRootObject:rehostImagesArray]` then `writeToFile:atomically:`; file name `REHOST_IMAGE_FILE`, `Classes/Constants.h:88`). No network, no account. A throwaway harness outside the repo (`main.m` + empty-body stubs for `ASIFormDataRequest`, `HTMLParser`, `ThemeManager`, `HFRAlertView`, `UIImage+Resize`, `ThemeColors.h` (empty) and `api_keys.h`, none reached by the archive path) links the unmodified `RehostImage.m` for the iOS 27.0 simulator and runs there: `xcrun --sdk iphonesimulator clang -fobjc-arc -arch arm64 -target arm64-apple-ios27.0-simulator -isysroot $(xcrun --sdk iphonesimulator --show-sdk-path) -I stubs -I legacy/Classes legacy/Classes/RehostImage.m main.m -framework UIKit -framework Foundation -o harness`, then `xcrun simctl spawn <booted sim> harness rehostImages.plist` (a second argument, `harness out.plist empty`, archives an empty `NSMutableArray` instead). Images 1 and 2 are built by calling the legacy `-fetchContentCompleteChevereto:` (`RehostImage.m:279-393`) on a fake JSON answer, image 3 by the property setters. The harness is not kept; the sample is the artefact. The `.xml.plist` is `plutil -convert xml1` of the archive. **Not produced / synthetic** (robustness inputs set by property setters; no writer at `87fe0d1c` produces them, so step 2 must not derive behaviour from them): `deleted` true (only `init` sets it, `RehostImage.m:54`, `NO`; a delete removes the object, `RehostImageViewController.m:292-297`), `version` 2 (always 1, `RehostImage.m:55`), every link, preview ones included, as a string with nil width/height (only the dead reho.st path `fetchContentCompleteRehost:`, `RehostImage.m:237-277`, `:250-259`, sets them; `loadData:` calls `loadDataChevereto:`). Also not produced: any real upload.

**#709** (pseudo lists and drafts): produced by the legacy app at `origin/master` `21173e77`, not at `2440d79`, because `reply_active_drafts_by_topic_v1` does not exist there. The exporter is an XCTest of the `HFRswiftTests` host, `tooling/legacy-oracle/stores-709-master.patch`, applied to a local worktree, never pushed. It also carries the `AccountsStoreTests.swift` compile fix of `hfrnow.patch`. Run on an iOS 27.0 simulator with no account; `HFR_709_OUT` names the output folder. The real code: `BlackList.m` save/load/add/remove, called at runtime with `MultisManager -getCurrentPseudo` / `-getMainCompte` answering a fake account (the test host has none) and `mpstorage_active` off; `ReplyDraftStore.saveActiveText` (`AnswerView.swift:166-191`). `AddMessageViewController -modifyBrouillon:` is not in the `HFRswift` app (`SuperHFRplus` target only), so its one line (`AddMessageViewController.m:483`, `setObject:forKey:@"brouillon"`) is transliterated. Dates are the legacy code's own `Date()` of the run (2026-11-10), not rewritten. Synthetic pseudos and texts only.

| Store | Files | What they cover | Wanted by |
|---|---|---|---|
| `blackListDico.plist` (Documents, XML plist: account → `[{word, alias, mode}]`) | `lists-{typical,two-accounts,emptied,v0-after-load-and-add}-blackListDico.plist` | three entries (a space, accents; a case-only duplicate refused); a second account in the same file; every entry removed (empty arrays kept per account); the migrated v0 list after one add | LOT-067 |
| `whiteList.plist` (Documents, XML plist array, global) | `lists-{typical,two-accounts,emptied,v0-after-load-and-add}-whiteList.plist` | two entries; the same file whatever the account; emptied (an empty array) | LOT-067 |
| `blackList.plist` (v0, Documents, array) | `lists-v0-input-blackList.plist` | **synthetic input**, written with `NSArray -writeToFile:` in the `BlackList.m:43` shape, since no code at `21173e77` writes v0. The real `-load` then migrates it and leaves no list file on disk until the next save | LOT-067 |
| `brouillon` (UserDefaults string) | `defaults-brouillon-{absent,typical,erased}.plist` | no value; a two-line text with BBCode and an accent; `""` after a post that used it (`AddMessageViewController.m:600-602`) | LOT-067 |
| `reply_active_drafts_by_topic_v1` (JSON `Data` in UserDefaults) | `active-drafts-{typical,one-removed,51-topics}.json` + `defaults-active-drafts-{absent,typical,one-removed,emptied,51-topics}.plist` | two topics newest first (a blank text for a third is not stored, an update moves its topic to the front, spaces kept); one removed by a blank save; the last removed (key deleted); 51 topics capped at 50 (the oldest dropped). Keys in `JSONEncoder` order, `updatedAt` seconds since 2001 with fractions | LOT-067 |
