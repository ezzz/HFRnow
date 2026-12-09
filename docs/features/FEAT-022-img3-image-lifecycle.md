# FEAT-022 — Lifecycle of images uploaded to img3 (retention, deletion)

- **Issue:** [#1747](https://github.com/ezzz/HFRnow/issues/1747) (study, M5) · **Split from:** [#1050](https://github.com/ezzz/HFRnow/issues/1050) (legacy half) · **Related:** [FEAT-019](FEAT-019.md) (local upload history), HFR-PROTOCOL §6c "LOT-056 — image hosts" and §7b **B12**
- **Status:** study (no code). Author model: Sonnet 5.5 (cloud/i1747-sonnet). Operator go for the read-only captures: 2026-12-07 (#1747).

## TL;DR

- 🟢 img3 **does offer a retention choice**: the public upload form has a « Suppression automatique » list (23 intervals, 5 min to 1 year, default « Don't auto delete »), and the host's own API page documents an optional `expiration` parameter (`PT5M`, `P3D`…). Both seen on img3 itself.
- 🟢 img3 **honours** `expiration` on a key upload (W1, 2026-12-08, `U05`, `U07`): a `PT5M` image is gone (404) about 8 min after the upload. `P2Y` came back as 1 year; `PT1S` and the invalid `X` both came back as 5 min, **without an error** (W6, `U09`-`U11`, one upload each). The app sends **no** `expiration` today, so every upload is the default (no auto-delete).
- 🟢 Deletion: the host's pages and docs show **no delete API**; the per-image `delete_url` deletes on a **plain cookie-less GET** (W3, `U04c`-`U04g`: 301, 301, 404, image gone). The app does not store it.
- 🟠 The host's CGU say guest uploads are deleted after a year and registered accounts' images are kept for life. A key upload's answer has no `user` field and its public page shows no owner (W5 fallback, `U04`, `U04b`): consistent with « guest », **not proven** (W4 needs the key account's login).
- Decision needed from the operator: [see Decisions](#decisions-for-the-operator).

## Sources and how facts are marked

Every fact below says where it comes from:

- **img3** = anonymous `GET` of a public page or asset of `img3.super-h.fr`, 2026-12-07, ≈ 8 requests spaced by 4 s, neutral User-Agent, no cookie sent back (the site's `PHPSESSID` was never replayed), no POST. Pages: `/`, `/upload`, `/api-v1`, `/page/cgu`, `/page/rgpd`, `/page/mentions-legales`, and the stylesheet-adjacent script `/content/legacy/themes/Peafowl/lib/chevereto-all.min.js` (public asset the pages load). Raw captures are **not** committed. No gallery or image page was opened, so no member name was seen or recorded.
- **docs** = Chevereto's official docs (secondary source, [ADR 0015](../adr/0015-third-party-source-as-protocol-source.md)): <https://v4-docs.chevereto.com/api/1/file-upload.html>, <https://v4-docs.chevereto.com/introduction/changelog/4.0.html>, read 2026-12-07. A docs fact is never marked verified here.
- **U01/U03** = our existing captures (HFR-PROTOCOL §6c).

## Findings

### Retention

| # | Fact | Source |
|---|---|---|
| R1 | Server identifies as Chevereto 4 (`<meta name="generator" content="Chevereto 4">`, header `x-powered-by: Chevereto 4`, Apache). The patch version is **not** shown (« v4.5.x » of #1747 comes from #1050, not re-observed). | img3 `/` |
| R2 | The upload form, shown to an anonymous visitor, has a select `upload-expiration` (« Suppression automatique ») and, for per-file edits, `form-expiration`. Values: empty (label « Don't auto delete », untranslated, selected), then ISO-8601 intervals `PT5M PT15M PT30M PT1H PT3H PT6H PT12H P1D P2D P3D P4D P5D P6D P1W P2W P3W P1M P2M P3M P4M P5M P6M P1Y` (23 + default). | img3 `/`, `/upload` |
| R3 | The page's script sends `expiration` (the select value, or null) with the web upload, next to `auth_token`, `nsfw`, `category_id`, `album_id`. That request is the browser flow (session + `auth_token`), **not** the API the app uses. | img3 `chevereto-all.min.js` |
| R4 | The host's own API page (`/api-v1`, « API version 1.1 ») lists an optional `expiration` parameter: « Expiration time to auto-delete the file in date interval format. For example, PT5M … P3D … ». Auth by `X-API-Key` header or `key` parameter. The same page lists `title`, `description`, `tags`, `album_id`, `category_id`, `width`, `nsfw`, `format`. | img3 `/api-v1` |
| R5 | The API page's **example** answer carries `expiration_date_gmt` and `delete_url`. It is the stock Chevereto sample (`localhost`, a video, dated 2024), not img3's answer. **img3's own answers** (`U01`, `U03`, default uploads with the legacy key, captures of 2026-11-02 and 2026-11-18) hold `"expiration_date_gmt":null` and `delete_url` = `https://img3.super-h.fr/image/<id_encoded>/delete/<token>` (token redacted): so a default upload has **no expiry date** (verified), and the delete link has that shape. | img3 `/api-v1`, docs, `U01`, `U03` |
| R6 | docs: `expiration` is « date interval format », no limits and no who-can-use-it stated; only `use_file_date` is marked admin-only. `delete_hash` is not documented. | docs file-upload |
| R7 | img3 CGU, « Stockage d'images »: « Toutes les images téléchargées par nos utilisateurs enregistrés dans leur compte sont stockées gratuitement à vie. Les images téléchargées en tant qu'invité seront supprimées au bout d'un an. » The wording reads like a generic Chevereto-site template; it is the only stated policy, and nothing on the page says how a key upload is classified. | img3 `/page/cgu` |
| R8 | img3 privacy page: user data is kept until the user asks for deletion, via the « Contactez-nous » page (`/page/contact`, not opened). | img3 `/page/rgpd` |
| R9 | Upload limits shown to the page: 10 MB per file, types jpg jpeg png bmp gif webp, 1200 px max width/height setting (`image.max_width/max_height`), captcha not needed (`isNeeded: false`). The 1200 px matches the 2400×1600 → 1200×800 of `U03`. | img3 `/` config block |
| R10 | The app: no `expiration`, `delete_url` or `delete_hash` in `App/SwiftHFR/Composer/ImageUpload/` or `Packages/HFRKit/Sources` (grep, 2026-12-07; only the fixtures `U01`/`U03` hold them, redacted); the upload answer carries them but the history store drops them. | repo |

### Deletion

| # | Fact | Source |
|---|---|---|
| D1 | No image-delete API endpoint is documented: API V1 is upload only. | docs (also #1050 reading of 2026-11-17) |
| D2 | « Image uploads include a unique delete link which on access will permanently remove the image » (Chevereto 4.0). Nothing on session, confirmation page or CSRF token. | docs changelog 4.0 |
| D3 | The page script has no handler built around a delete link (no `delete_url`, `delete_hash` or `/delete/` string); its delete actions are session-based (`action: "delete"` for categories, tags, ip bans; viewer key `Delete`). So the delete link is likely a server-rendered page, **not confirmed**. | img3 `chevereto-all.min.js` |
| D4 | `delete_url` without a session: a plain GET deletes the image at once: 301 to `<url_viewer>?deleted`, 301 to `<url_viewer>/?deleted`, 404 page; no form, no token, no cookie needed; `image.url` and the viewer answer 404 afterwards. | **verified**, W3, `U04c`-`U04g` (2026-12-08) |

## Options for the app

| Option | What it needs | Evidence today | Privacy | Abuse / risk | Cost |
|---|---|---|---|---|---|
| **A. Show retention in the history** (« conservée sans limite » / « expire le … ») | Default case needs no capture: `expiration_date_gmt` is `null` in `U01`/`U03` (R5), so the history can say « conservée sans limite connue ». A chosen expiry shows `expiration_date_gmt`, which W1 shows filled | R5 (default), W1 `U05`, `U07` (chosen expiry), verified | Positive: tells the poster | None | Low |
| **B. Choose retention at upload** (picker with R2's values, sends `expiration`) | New optional parameter in the multipart body; a French picker; default = « Sans limite » (today's behaviour, [UX principle](../FEATURES.md#ux-principles-operator): default keeps legacy) | R4 documents the parameter; **honoured** (W1, `U05`, `U07`); W6: send only R2's values, since an unrecognised one silently gave 5 min (`U11`) | Positive (self-destructing images) | A short expiry breaks posts that embed the image: needs a warning; the shared key's quota/abuse view is the host's | Medium |
| **C. Server-side delete from the app** | Keep `delete_url` with each upload, GET it, check the image URL answers 404 | D2, D4 (verified: one GET deletes, W3). A second GET of the same link was not captured | `delete_url` is a **secret** (holder deletes the image): keep it out of logs and out of iCloud KVS sync, or decide explicitly | Deleting an image breaks every post showing it; a leaked link = anyone can delete | Medium, blocked on decision 2 (#1754) |
| **D. « Gérer sur le site » link** | Open the image's viewer page / `delete_url` in Safari | Needs only the stored URL. Opening `delete_url` deletes **at once**, with no confirmation page (W3): the app must ask for confirmation itself before opening it | Same secret handling as C | A tap on the link deletes: never open it without the app's confirmation | Low, but still needs the `delete_url` stored |
| **E. Do nothing, say so** | Text in the upload panel: « L'image reste en ligne » (already shipped for removal, FEAT-019) | Done | Neutral | None | Zero |

Reading: **A (default case) and E have no unknown left; B is the real answer to the operator's question (a retention chosen at upload), and img3 honours it (W1); C/D need only the secret handling decision (#1754), W3 having shown one GET deletes.** B and D both need no extra account.

## Privacy and abuse notes

- `delete_url` and `delete_hash` are credentials for deletion. Never log them, never commit them (anonymize as `U01` does), keep them out of the iCloud KVS history sync unless an ADR 0013 amendment allows it (§1 rule 2 keeps secrets out of KVS).
- If the shared key's account owns the uploads (docs: `album_id` « must be owned by the API key user »; R7 « à vie » for registered accounts), then every image the app uploads may be kept **for life** by default, and the user's only handle is the retention choice (B) or a delete. That is the strongest argument for B.
- A retention choice is a request to the host, not a guarantee: img3's operator can delete or keep anything (R7, R8). The UI must not promise more than the host does.
- An image that expires or is deleted leaves a broken image in already-posted messages: the confirmation text of any delete/short expiry must say so.
- Abuse: `expiration` costs the host nothing; a delete needs the link, so only the uploader (or a link leak) can do it. Rate and quota of the shared key are the host's call; a retention picker does not widen them.
- Contacting the img3 operator (a delete endpoint, written guarantees) is a public action outside the repository: it waits for the operator (AGENTS.md §0, §8).

## Write captures needed (Mac, with the operator's go and the app's key)

Use a throwaway generated 16×16 image per step (as #302 did), **one upload per step unless noted**, anonymize before commit ([FIXTURES](../FIXTURES.md)), never record the key. Record each answer in full, then redact `delete_url`/`delete_hash`/ids.

| Id | Question | Steps | Records | Unblocks |
|---|---|---|---|---|
| W1 | Does a key upload honour `expiration`? | `POST /api/1/upload/?key=<key>` as `U01` plus a multipart field `expiration` = `PT5M` (also test once with the header `X-API-Key`). Read the JSON answer; GET `image.url` at once, after 6 min, then the viewer page. | Answer fields (`expiration_date_gmt` present? value), image GET status over time (200 then 404/410?), error answer for a bad value (`expiration` = `X`) | B, A |
| W2 | (dropped: a default upload's `expiration_date_gmt` is already `null`, `U01`/`U03`; W1 compares its answer with them) | | | |
| W3 | How does `delete_url` (`/image/<id_encoded>/delete/<token>`, `U01`) behave for a plain client? | Upload one image; GET its `delete_url` with no cookie, `curl -i` without `-L` first, then following redirects. Record each status, `Location`, body kind (page with a form + token, or immediate). GET `image.url` afterwards. If a confirmation form exists, record its fields (names only) and do **not** replay a POST unless the operator says so in the same go. | Status chain, whether the image is gone, whether a session is needed | C, D |
| W4 | Same, **with** a browser session of the key's account. **Precondition**: someone holds that account's login (`U01`'s meta only says « legacy key »; ask the operator who). If nobody does, fall back to opening the uploaded test image's public viewer page anonymously and record only « guest » or « user », never a name. | Upload; open `delete_url` and the image viewer page in a logged-in browser; note the owner label (user vs guest, viewer `owner` blocks) and what the page offers. | Owner shown? delete offered? | C/D, and R7 classification |
| W5 | Is a key upload « guest » or owned? | In W4, check the image's owner in the logged-in account's gallery (does it list the upload?). | Yes/no | R7, B's weight |
| W6 | Max `expiration` and invalid values | `P1Y`, `P2Y`, `PT1S`, `X`, empty: one upload each (5 tiny uploads, delete them after via W3's link if it works). | Accepted/clamped/refused, error code and message | B's picker values |

### Results of the write captures (2026-12-08, #1752)

The app's key, generated 16×16 flat-colour PNGs, 8 uploads, requests spaced by 3-4 s. Four test images expired (`U05`, `U07`, `U10`, `U11`) and four were deleted through their `delete_url` (`U04`, `U08`, `U09`, `U12`). Each answered 404 afterwards (`U04f`, `U05c`, `U07a`, `U08a`, `U09a`, `U10a`, `U11a`, `U12b`); none is left online.

| Id | Answer | Captures |
|---|---|---|
| W1 | **Honoured.** `expiration=PT5M` gives `expiration_date_gmt` = `date_gmt` + 5 min, with the key as `?key=` and as `X-API-Key`; the viewer shows an « Expiration » row; image and viewer 404 about 8 min after the upload (expiry + 2½–3 min). `X-API-Key` needs `/api/1/upload` without the trailing slash (with it: 301 with an empty body and no upload answer). No error for a bad value (see W6) | `U05`-`U05d`, `U06`, `U07`, `U07a` |
| W3 | A plain cookie-less GET of `delete_url` deletes at once (301, 301, then a 404 page whose script shows « The content has been deleted. »); no confirmation form, so no POST was needed. A second GET of the same link was not captured | `U04`-`U04g` |
| W4 | Not run: nobody named holds the key account's login (precondition) | — |
| W5 | Fallback: no `user` field in the answer, no owner shown on the anonymous viewer page: « guest » by appearance, not proven | `U04`, `U04b` |
| W6 | `P1Y` 1 year; `P2Y` **clamped** to 1 year; `PT1S` gave 5 min; `X` gave 5 min, **no error**; empty = no expiration (`null`). One upload each: whether 5 min is a floor or the answer to any unrecognised value is not told apart | `U08`-`U12b` |

Consequences for the options: **B** is feasible (send one of R2's values; the picker must never pass free text, since a typo silently becomes 5 minutes). **C** and **D** need only the stored `delete_url` (a GET), which makes the link a bearer credential: the secret-handling decision (#1754) still gates them.

The operator's questions are W1 (« is a retention chosen at upload? ») and, for « set on the site rather than in the app »: R2 shows the site's own form carries the choice per upload; no site-wide or per-account default was seen read-only (an account setting, if any, is behind a login: W4).

## Decisions for the operator

1. **Scope**: B (picker at upload, default « sans limite »)? Only A/E? Or stop at the study?
2. **Secrets**: may the app store `delete_url` (needed for C and D) on the device (Keychain-grade or the history file)? Syncing it through iCloud KVS is recommended **no**: ADR 0013 §1 rule 2 keeps secrets out of KVS, so a yes needs an ADR 0013 amendment, not only a decision. A new field in the persisted upload history must be optional with tolerant decoding (persistence rule). **Decided 2026-12-08** (#1754): yes, in the synchronizable iCloud Keychain, never in KVS or logs: [ADR 0013 Amendment 8](../adr/0013-storage-tiers.md#amendment-8--2026-12-08-the-delete-link-of-an-upload-is-a-secret-kept-in-the-icloud-keychain-1754).
3. ~~Go for W1–W6~~: given on 2026-12-07 (#1747), captures done on 2026-12-08 (#1752).
4. **Contact the img3 operator** about a delete endpoint or retention guarantee (a public action, only on the operator's go).

The decision is recorded on #1747; no code before it.
