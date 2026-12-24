# LOT-071 — Third-party services: inventory, data sent, notices, configuration

> **Replaced in part by [#2033](https://github.com/ezzz/HFRnow/issues/2033) (operator, 2026-12-24: as legacy).** The first-use notice N1 before the first image upload and the
> first GIF search is gone: legacy has none. What is sent, and to whom, does not change.

- **Module:** docs
- **Difficulty / model:** easy · Opus → Fable (author → reviewer)
- **Issue:** [#95](https://github.com/ezzz/HFRnow/issues/95); old [francoisgn/ios-app_SwiftHFR#91](https://github.com/francoisgn/ios-app_SwiftHFR/issues/91) (frozen history)
- **Inputs:** [audit README](../audit/README.md) Q-4, Q-7, Q-10 · [ADR 0007](../adr/0007-third-party-api-keys.md) ·
  [HFR-PROTOCOL §8](../HFR-PROTOCOL.md#8-third-party-services) · audit [D](../audit/D-posting.md) §2.7, §3.2, §5 and
  [E](../audit/E-storage-vendors.md) §5–6 · LOT-034 image hand-off ([PR #23](https://github.com/ezzz/HFRnow/pull/23))

Every host outside `*.hardware.fr` that the legacy app contacts or that SwiftHFR will contact, what each one receives, who runs it,
how it is configured and what the user is told. The lots that implement each service (LOT-028, 055, 056, 083, 098, 155) apply
the rules below; a PR that makes the app contact a new third-party host adds its row to the inventory first.

## Legacy sources

Legacy citations are files of <https://github.com/ezzz/HFRnow> @ `2440d79`, relative to `HFRswift/` unless they start with
`Classes/`, `SuperHFRplus` or `HFRplus/`. A path's folder does not tell its target: each row says when a file is **not** compiled into the
live Swift app (target HFRswift); `Classes/HFRplusAppDelegate.m`, `Wrapped/LinkItem.m` and `Wrapped/ParseMessagesOperation.m` are, while
`Wrapped/MessagesTableViewController.m` and `Classes/OnlineMessagesTableViewController.m` are not. Grep of every `http(s)://` literal of
`HFRswift/`, `Classes/` and `Extensions/`.

Drift: `origin/master` has moved past `2440d79`; its commit `d645f52` (2026-09-06) removed embedded videos from the live app (the
`embedded_videos` code of `ParseMessagesOperation.m`, `LinkItem.m` and the setting are gone). The video rows below describe `2440d79`.

| Service | Legacy code |
|---|---|
| AQ RSS badge, at launch | `Swift/MainWindow.swift:1178-1192` (3 s after the main window appears, once per process, logged out too; called from `:1422`, `:1448`), `Swift/AQPlusView.swift:39, 52-57, 69-90` |
| AQ "already reported" check | `Swift/MessagesView.swift:325-338` (`URLSession.shared`, body searched for the post id), called on the AQ action (`:2001`, `:3716`) |
| AQ create | `Swift/MessagesView.swift:340-399` (POST, 5 s, response `"1"` = success; the body is percent-encoded from UTF-8 before its ASCII conversion, `:389-396`, `:434-437`, so no accent is lost) |
| AQ, older host | `Classes/OnlineMessagesTableViewController.m:2307, 2443` (`http://alerte-qualitay.toyonos.info/…php5`): not in the HFRswift target, not carried over |
| Image rehost upload (Chevereto) | `Swift/ReplyService.swift:1970` (`img3.super-h.fr/api/1/upload/?key=…`), `:1984-1997` (JPEG quality 1.0, cookies off, file name `snapshot_<random>.jpg`), `:2045-2055` (multipart, constant `imageCaption`) |
| Rehost hosts in the viewer | `Swift/MessagesView.swift:2175, 2205-2210, 3301-3306` (`reho.st/thumb/` → full, `rehost.diberie.com/Picture/Get/t/` → `/f/`, `img3` thumbnails), `Wrapped/LinkItem.m:163` (`hfr-rehost.net` → `reho.st`); dead `reho.st/upload` code in `Classes/RehostImage.m:140-168` |
| Giphy | `Swift/HFRswiftApp.swift:9, 20` (SDK configured at launch with an embedded key; value deliberately not copied), `Swift/AnswerView.swift:533, 2305-2335` (picker, rating R, inserts `[img]<gif URL>[/img]`); binary `GiphyUISDK.xcframework` 2.1.7 (audit E §6) |
| Images in messages | `Wrapped/LinkItem.m:161-226` (`display_images` modes), forced to `yes` at every launch by `Classes/HFRplusAppDelegate.m:115-116` (audit C §1.3); topic page loaded from a file URL into a `WKWebView` that fetches every `img src` itself (`Swift/MessagesView.swift:976`) |
| Animated GIFs and remote smileys | `Swift/MessagesView.swift:5441-5547` (`MessageAnimatedGIFImageView` loads message GIFs) and `Swift/AnswerView.swift:1738-1742` (`loadRemoteGIF`, composer smileys): `URLSession.shared`, the jar that holds the forum cookies |
| App Transport Security | `HFRswift/Info.plist` has no `NSAppTransportSecurity` key; the Objective-C target allows everything (`SuperHFRplus-Info.plist:216-218`, `NSAllowsArbitraryLoads = true`). Input to D-071-1 point 4 |
| Photo viewer | `Swift/MessagesView.swift:2444-2447, 5749-5762`: `URLSession.shared` (the jar that holds the forum cookies, domain `.hardware.fr`, audit A §4.1), `Referer: https://forum.hardware.fr` for `reho.st` only |
| Video embeds | `Wrapped/ParseMessagesOperation.m:238-300` (`embedded_videos` `yes`/`both`: YouTube, Vimeo, Streamable links become players; Dailymotion, Coub, Twitch commented out), `Wrapped/LinkItem.m:149-158` (`<iframe src=…>`); setting default `yes` (`Swift/AppSettingsView.swift:104`) |
| External links | `Swift/MessagesView.swift:2492`, `Swift/UserProfileView.swift:623` (`SFSafariViewController`, on tap) |
| Hard-coded mail address | `Swift/MessagesView.swift:3774` (illegal-content report fallback), `Swift/PlusTab.swift:119` (account deletion request); `Wrapped/MessagesTableViewController.m:2606` (not in the HFRswift target) |
| Analytics, crash reporting | none: no Firebase, Crashlytics, Sentry, MetricKit or other SDK (audit E §6.2; grep of the three trees on 2026-10-27) |
| Legacy-only links | `Classes/PayViewController.m:77` (`apps.flkone.com` donation page), `HFRplus/HFRplus.plist:14` (ad-hoc IPA on `raw.githubusercontent.com`), `Classes/Constants.h:66` (unused URL constant), `LSApplicationQueriesSchemes` `itms-apps`, `googlechrome`, `youtube` (`SuperHFRplus-Info.plist:208-213`, to open those apps): Objective-C target only, not carried over |

## Inventory

"Data" lists what the request carries beyond what every request reveals (IP address, time, `User-Agent`).
Owner = who runs the host; none of them is this project or HFR.

| # | Service | Hosts | Trigger (legacy) | Data sent | Owner | SwiftHFR lot | Status |
|---|---|---|---|---|---|---|---|
| T1 | AQ RSS feed (badge "new since") | `aq.super-h.fr` | automatic, at launch | nothing else | community operator of `super-h.fr` | LOT-028 (parser), LOT-055 (client), FEAT-001 | kept as legacy: fetched at launch (D-071-3) |
| T2 | AQ per-topic check | `aq.super-h.fr` | user opens the AQ action | topic id (says which topic the user reads) | same | LOT-055 | kept (Q-4, D-071-3) |
| T3 | AQ create | `aq.super-h.fr` | user confirms an AQ | pseudo (lower case), topic id and title, post id and permalink, post author, free-text title, comment `post de <author>`, and a client name (`from=SwiftHFR`, decided on #573); unauthenticated, so anyone can post as anyone. The server stores a keyed hash of the IP address whose key is published, so an IPv4 address can be recovered, and tries to e-mail its operator after each insert attempt, even one that creates no AQ (`-1`, `-4`), and on each blacklisted or banned attempt (HFR-PROTOCOL §8, server source) | same | LOT-055 | kept; the notice before the first creation (Q-4, D-071-3) was removed by #1946, as in legacy |
| T4 | Image rehost (Chevereto) | `img3.super-h.fr` | user uploads an image in the composer | the image (re-encoded JPEG, downscaled to the user setting), the API key in the query; no cookie. The uploaded image becomes public; no delete API is evidenced (HFR-PROTOCOL §7b B12). Whether the re-encode strips EXIF/GPS is unverified (audit D §10 Q9) | community operator of `super-h.fr` (also owns the key, ADR 0007) | LOT-056 | kept, notice N1 |
| T5 | GIF search (Giphy) | Giphy API and CDN | user opens the GIF picker | search terms only (REST API, no SDK: the closed SDK of legacy may have sent more, not audited). The chosen GIF URL is posted, so every reader then loads it from Giphy's CDN (T6) | Giphy | LOT-098 (client), LOT-155 (picker) | kept: REST API, no SDK, notice N1, search terms only |
| T6 | Images in messages and signatures | any host a poster chose | displaying a page | an image request per URL; `Referer` and cookies depend on who fetches (see rules R3, R4) | the host's operator, unknown | LOT-034 (lists `MessageImage`), LOT-045 (cookie-less client), LOT-056 (host table), LOT-083 (loading) | **decided**: D-071-1 |
| T7 | Video players | `www.youtube.com`, `player.vimeo.com`, `streamable.com` (legacy active list) | displaying a page with a matching link (`embedded_videos`) | a player iframe: the provider's page, scripts and cookies, loaded without a tap | the provider | LOT-035 (detection), LOT-083 (display) | **decided**: D-071-2 (player on tap) |
| T8 | External links | any | user taps a link | normal browsing in `SFSafariViewController` (Safari's own data, not the app's) | the site | LOT-083 | unchanged, no notice (user-initiated navigation) |
| T9 | YouTube thumbnails of plain video links | `i.ytimg.com` | displaying a page with a plain YouTube link (#1037) | one image request per link, `GET https://i.ytimg.com/vi/<id>/hqdefault.jpg`, cookie-less, no `Referer` (R1, R3): YouTube learns the IP address, the time and which video a message links to | Google (YouTube) | #1037 (`YouTubeLinkDetector`, `reader.js`) | **decided**: operator, 2026-11-18, option 2 of #1037; under policy C like any image (`i.ytimg.com` is a third-party host: it loads by itself, #902, #1898) |

Seen in the captures: the `img` elements of the topic captures `R20`–`R28`, `RA*`, `RU*` reference 24 third-party hosts (for example
`i.imgur.com`, `rehost.diberie.com`, `i85.servimg.com`, `media.tenor.com`, `i.redd.it`, `casimages.com`, `hostingpics.net`); 10 of them
are `http://` only (`hostingpics.net`, `casimages.com`, `free.fr`, `photorapide.com`, `camif.fr`, `hn.org`), all in `R20`, `R21` and
`R22a`; the images of `R28` are all `https`. No capture holds a
`reho.st` or `img3.super-h.fr` image.

Not third-party services of the app:

- **HFR's own page chrome**: captured topic and list pages carry Google ad scripts (`securepubads.g.doubleclick.net`, 31 captured HTML
  pages) and a tracking pixel (`tracking.groupe-ldlc.com`, 65 pages). SwiftHFR never renders the chrome: parsers read the page and fetch nothing, the reader renders only the
  normalized `MessageContent` without remote scripts (LOT-034, LOT-083). Legacy did the same.
- **`marc@hardware.fr`** (Q-10): an HFR address used through the system mail composer, so the user sends the mail. It is a public contact address, not a key:
  committed as configuration in `Shared.xcconfig` (Q-10, operator, 2026-11-10, #751). The « Supprimer mon compte » mail uses the same address, as legacy, through its own setting (#1726).
- **Apple**: App Store crash reports and analytics are the device owner's choice in iOS settings; the app links no SDK for them.

## Rules for SwiftHFR

R1, R2 and R4 rest on decisions (cited); R3, R5 and R6 are **proposed** by this lot and applied unless the operator objects. Each lot
implementing a row of the inventory applies them and tests them.

- **R1 — No forum cookie leaves `*.hardware.fr`** (HFR-PROTOCOL §5 session isolation, LOT-042, LOT-045): account sessions contact only
  `*.hardware.fr`; every third-party request (T1–T6) goes through a cookie-less transport (`AnonymousTransport`). Legacy sent AQ and
  viewer, GIF and remote-smiley requests through `URLSession.shared`, so a `*.hardware.fr` URL opened there carried the session cookies.
- **R2 — Keys and base URLs are configuration** (ADR 0007, Q-10): engine clients take them as parameters; a build without a key disables
  the feature with a clear message. The configuration names are set by the first lot that needs each one (LOT-055, LOT-056), in the
  untracked key file of ADR 0007, and listed in that lot's spec. AQ's base URL is configuration too.
- **R3 (proposed) — No `Referer` to third parties**, except for a host that needs it in the LOT-056 host table (`reho.st`, reported by redface2,
  HFR-PROTOCOL §7 E26: **pending capture**). The reader document must not leak its own URL either (LOT-083: a `no-referrer` policy or
  images fetched by the cookie-less client).
  **Exception (operator, 2026-11-10, #752): the YouTube embed player.** Its request carries `Referer: https://<app id>/` (the app's bundle
  identifier lowercased, as YouTube's example does; a development build sends its own id; `VideoPlayerSheet.appReferer`), for the hosts of `VideoPlayerSheet.allowedHosts(for: .youtube)` only
  (`www.youtube.com`, `youtube.com`, `www.youtube-nocookie.com`; no wildcard, no other provider, no other host). Cause: YouTube's player
  answers "Erreur 153" to an embed that does not identify its client. Source: YouTube API Services, *Required Minimum Functionality*,
  "API Client Identity and Credentials" (developers.google.com/youtube/terms/required-minimum-functionality, read 2026-11-10: identify
  through the `HTTP Referer` header, protocol `HTTPS`, domain = the app ID, reversed domain name) and the IFrame Player API reference
  (developers.google.com/youtube/iframe_api_reference, read 2026-11-10: error 153, "The request does not include the HTTP Referer header
  or equivalent API Client identification"). Cost: YouTube learns the app id, which every YouTube client sends; it learns nothing about
  the forum (no forum URL, no cookie: R1 holds). Vimeo and Streamable keep R3.
- **R4 — Image loading** follows D-071-1, video players D-071-2.
- **R5 (proposed) — No analytics or crash-reporting SDK.** Adding one is a new dependency: ADR, maintainer approval (AGENTS.md §3.3) and a row here.
- **R6 (proposed) — The inventory is the allow-list**: the app contacts no third-party host for a feature that is not in it. Images (T6) and links
  (T8) are open by nature and governed by R4 and the user's tap.

### First-use notices

Q-4 and D-071-3 decided the AQ case: a notice before the first AQ creation. N1 to N3 extend it and are **proposed**, applied by
LOT-055, LOT-056 and the GIF lots (LOT-098, LOT-155) unless the operator objects. *Amended by #1946 (parity reset, #1911): the AQ
notice is gone; « AQ » asks the title with no notice first, as legacy does, and an `aq_notice_accepted` value already stored is never
read. N1 still applies to T4 and T5.*

- **N1 — Before the first request** that sends user data (T3, T4, T5), a notice says: the host and who runs it (not HFR, not this app),
  what is sent (the "Data sent" cell above, in plain words), that the result is public when it is (AQ, uploaded images), and that the
  operator's terms apply. Two choices: continue, or cancel (nothing is sent). Accepted once per service and per device; the choice is
  stored in the settings store (LOT-060) and can be reset in Settings. For AQ this is the decided notice of Q-4 / D-071-3; it also says that the AQ server keeps a recoverable hash of the IP address and e-mails its operator after each insert attempt, even one that creates no AQ (T3).
- **N2 — Read-only AQ requests** (T1 badge and feed, T2 check) need no notice and run as in legacy (D-071-3): they send no user data
  beyond the topic id.
- **N3 — Wording** stays factual and short; it is written in the app lot that shows it, and reviewed against this table.

## Decision D-071-1 — Image loading in the topic reader

**Decided by the operator (francoisgn), 2026-10-27:** option **C**.

Context: the parser (LOT-034) treats any `http(s)` `src` as an image, as legacy did, and leaves the policy to the reader. Legacy loaded
every image as soon as the page was shown (`display_images` forced to `yes`), so each reader's device requested any host a poster chose:
third parties learn the reader's IP and reading time, and a post can make every reader request a private address
(`http://192.168.1.1/…`, router or LAN pages) or a non-image forum URL (`https://forum.hardware.fr/user/logout.php`).

Options considered:

| Option | Rule | Outcome |
|---|---|---|
| A | Keep legacy: auto-load every `http(s)` image | rejected: private/LAN requests and IP leak to any host |
| B | Block private/LAN hosts and non-image `*.hardware.fr` paths; auto-load third-party images | rejected (was the orchestrator's recommendation) |
| C | B, and third-party images load only on tap or according to the image-loading setting | **chosen** |

A relay or image proxy run by the project was not offered, for the same reason ADR 0007 set aside an operated relay.

What C means, for LOT-083 (which applies it):

1. **Never loaded**, whatever the setting or a tap: IP literals in private, loopback, link-local or unique-local ranges (IPv4
   `10/8`, `172.16/12`, `192.168/16`, `127/8`, `169.254/16`, `100.64/10`; IPv6 `::1`, `fc00::/7`, `fe80::/10`, IPv4-mapped forms);
   **any host whose dot-separated labels are all numeric** (decimal, `0x` hex or leading-zero octal, e.g. `0xC0.0xA8.1.1`,
   `0300.0250.1.1`, `192.168.1`), unless it is a canonical dotted-quad of four decimal labels outside those ranges, because Foundation's
   `URL.host()` returns such text unchanged and the system resolver (`inet_aton`) reads it as an address; names without a dot (this is
   what catches a single-number host such as `3232235777`) and `.local` names; and `*.hardware.fr` URLs that are not an image path (the
   `forum-images.hardware.fr` smiley and avatar paths are images). The image shows as a link, which the user may still open in the browser
   (T8). The block happens before any request, in the reader, not in the parser.
2. **Third-party images** (*amended by #902 and #1898: they always load*) load on tap, unless the image-loading setting (`display_images`, `ImageDisplayMode`) allows
   automatic loading (`always`, or `wifiOnly` on Wi-Fi). Legacy's "never" mode becomes the tap-to-load placeholder. The setting
   defaults to `always`, legacy's forced value, and no screen changes it.
3. **HFR images** (smileys, avatars, `forum-images.hardware.fr` paths) are first-party and load normally.
4. Every image request follows R1 and R3: cookie-less, no `Referer` unless the host table says so. `http://`-only hosts (10 of 24 in
   the captures) need an App Transport Security decision in LOT-083 (exception for images vs. https upgrade vs. broken image); measure it
   on the Mac.

## Decision D-071-2 — Video players

**Decided by the operator (francoisgn), 2026-10-27:** a placeholder that loads the third-party player only on tap.

Options considered: (a) auto-loaded player iframes, as `2440d79` did with `embedded_videos=yes` by default: rejected, they load the
provider's scripts and cookies without a tap; (b) placeholder, player loaded on tap: **chosen**; (c) links only, opened in the browser:
rejected. The live legacy app has since dropped embeds altogether (`d645f52`, see Legacy sources). LOT-035 detects the links, LOT-083
shows the placeholder; the player request follows R1 and R3 (YouTube's player excepted, R3 exception, #752).

**Amendment (operator, 2026-11-18, #1037): thumbnails of plain YouTube links (T9).** A link whose text is the video's own address
(`youtu.be/<id>`, `youtube.com/watch?v=<id>`, `m.youtube.com`, `youtube.com/shorts/<id>`) outside a quote, a spoiler or code (a player candidate
included, since #1564 below), shows a card under the text: the thumbnail `https://i.ytimg.com/vi/<id>/hqdefault.jpg` (T9), or nothing (the link alone; no pill, #1564)
when the thumbnail is refused (images on tap, or on Wi-Fi without it), fails or times out
(`RequestTimeout.standard`, as every reader image, #683). The thumbnail is an ordinary image of the page: policy C, the cookie-less client, no
`Referer`, a 15 MB cap, one hop at a time. A tap on the card or the link opens the video as a universal link only (the YouTube app),
else through the ordinary link route, the browser Réglages chooses, in-app or default (#1564), never the player sheet; the long press stays the #596 menu. **Amendment (operator, 2026-11-30, #1564): one rule for YouTube.** LOT-108's player is gone for YouTube: a link LOT-035 would turn into a player (a `youtube.com/watch?v=` or `youtu.be` link alone in a top-level paragraph) gets the same card as any plain YouTube link, with no placeholder and no pill, whatever « Vidéos » says in « Intégrée »; the tap rule above applies to it. With « Vidéos: Lien » (no card, a plain link) a tap on a YouTube video link still tries the YouTube app first, then the browser Réglages chooses: `route(link:)` sends a link `YouTubeLinkDetector` recognises through the same decision as the card, wherever the link is (a quote, around a picture, including a loaded picture, opened with no confirmation since #1945). `YouTubeLinkDetector` accepts `gaming.youtube.com` like LOT-035, but not every `youtube.com/<path>?v=` that LOT-035 embeds (`/results?v=` and the like are no video): such a link has no card and its tap goes to the browser without the app. Vimeo and Streamable keep their LOT-108 placeholder and player. The reader drops a YouTube embed from the placeholders (`TopicHTMLBuilder.videos`) and refuses it as a player (`TopicReaderModel.video`). A Shorts link or an upper-case host gets the card as before. The link text counts as the address when it is the
address or HFR's shortened form `<start> [...] <last 10 characters>` (captures `R20`, `R21`, `R27`); the id is ASCII, and a link with a port is no video. The page tells
the app only the card's address; the app re-parses it (`YouTubeLinkDetector.video(for:)`) and opens it over `https`, start time kept.

**Amendment (#1941, parity reset #1911): no card, no player.** The thumbnail cards (T9), the player placeholder and `VideoPlayerSheet`
(T7, the R3 exception above) are removed: legacy shows a video link as a plain link. What stays of #1564 is the tap on a YouTube video
link: the YouTube app first (universal link only), else the browser Réglages chooses.

## Decision D-071-3 — AQ requests

**Decided by the operator (francoisgn), 2026-10-27:** keep the legacy behaviour. The AQ badge (RSS feed) is fetched at launch as legacy
does, and the per-topic check runs on the AQ action; the first-use notice of Q-4 is shown before the first AQ creation
(*that notice was removed by #1946: see First-use notices*).

Options considered: (a) legacy behaviour with the notice before the first creation: **chosen**; (b) no contact with `aq.super-h.fr`,
badge included, before the notice is accepted (proposed by this lot as N3 in the first draft): not adopted.

GIF search: kept by the operator on 2026-10-27 (REST API, no SDK), implemented by LOT-098 (client) and LOT-155 (picker).

## Edge cases

- A poster's image URL that redirects: the block rules of D-071-1 apply to every hop (a public host redirecting to a private address),
  as LESSONS 30 and 37 apply to sessions.
- An image inside a link: blocking the image does not follow the link; the link stays a tap-only navigation (T8).
- Numeric host spellings are **not** normalized by Foundation (`URL(string: "http://0xC0.0xA8.1.1/")?.host()` is the literal text) but
  are resolved as addresses by the system: point 1 rejects them by shape, never by matching the text against the ranges. LOT-083 tests
  `0xC0.0xA8.1.1`, `0300.0250.1.1`, `192.168.1`, `3232235777`, `[::ffff:192.168.1.1]` and `[::1]`.
- A user who accepted a notice and then switches account: notices are per device, not per account (the data sent includes the pseudo, so
  the notice names "your pseudo", not a specific one).

## Fixtures

No new fixture. Facts come from the legacy code above and from the topic captures `R20`–`R28`, `RA*`, `RU*` (image hosts, page chrome).

**Pending capture** (capture issue [#134](https://github.com/ezzz/HFRnow/issues/134)): a `reho.st` image fetched cookie-less with and without
`Referer: https://forum.hardware.fr/` (settles HFR-PROTOCOL §7 E26 for the LOT-056 host table), and one `http://`-only image host of
`R20`/`R21`/`R22a` requested over `https` (does it upgrade?). Plain GETs, no account, no upload. The AQ captures are [#133](https://github.com/ezzz/HFRnow/issues/133) (LOT-028).

**Giphy REST (captured, [#175](https://github.com/ezzz/HFRnow/issues/175), 2026-11-06).** Legacy only uses the closed SDK, so the source of these facts is Giphy's public API reference (developers.giphy.com/docs/api/endpoint, `search` and `trending`) plus the captures `T40` (`search`, `q=hello`) and `T41` (`trending`), both `limit=3&rating=r`, GET only, the key sent as the `api_key` query item and stripped from every stored URL and body. Settled: the Giphy key the operator supplied (an SDK-style key, ADR 0007) is accepted by the REST endpoints (200, no refusal); the envelope is `{data, meta, pagination}`; a GIF's insertable URL is `data[].images.original.url` (also `fixed_height`, `fixed_width`, `*_mp4`, `*_webp`; dimensions and sizes are strings); `rating` is a maximum (every item came back `g` with `rating=r`); media URLs carry tracking query items (`cid`, `ep`, `rid`, `ct`; the first 8 hex characters of `cid` derive from the API key, so the fixtures replace them with `00000000`, and the analytics payload is `REDACTED`) that a client may keep or drop (not tested: do not assume either). The key sits in the request URL, so T5 (search terms to Giphy) also puts the key in any proxy log; ADR 0007 applies. Not captured: error answers (bad key, rate limit), `lang` effect, stickers, rate-limit headers.

## Intentional differences from legacy

- AQ: badge and check unchanged (D-071-3); no notice before the first creation since #1946, as in legacy.
- No forum cookie on any image or third-party request (legacy viewer used the shared jar).
- Images: D-071-1 replaces automatic loading of every host; video players load on tap (D-071-2).
- Third-party keys and base URLs out of source (ADR 0007).
- Giphy SDK not carried over (AGENTS.md §3.3); GIF search is kept through Giphy's REST API (LOT-098), search terms only.

## Learnings

- The legacy app contacts a third party with no user action (AQ RSS at launch): an inventory must list triggers, not only endpoints.
- HFR's own pages embed ad and tracking scripts; rendering only normalized content is what keeps them out of the app.
