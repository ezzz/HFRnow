# App feature backlog

The **backlog** of app-level features (Phase 4–5), alongside the engine lots of [LOTS.md](LOTS.md); each entry has its issue (`type: feature`). How an entry moves ([ADR 0011](adr/0011-contribution-model-and-feature-intake.md) §2): idea (its issue) → spec `docs/features/FEAT-XXX.md` → engine lots (an issue each, planned in [LOTS.md](LOTS.md)) when `HFRKit` lacks a capability → app PRs, one feature slice each.
This file holds the list and the stage; the feature issue holds the discussion and the stage, the derived lot issues hold the claims, the spec the detail. An entry names who proposed it; the credit stays with the proposer, whoever implements it (spec, PR and [CREDITS.md](../CREDITS.md)).
FEAT issues are **umbrellas** and are never claimed: work is claimed on the lot issues derived from a feature ([LOTS.md](LOTS.md), Phases 3–5). Each such lot says "Implements FEAT-xxx (#N)"; its PR says `Closes #<lot issue>` and `Refs #N`, and the PR of the feature's last lot also closes #N. Lots implementing Bybifok's proposals carry the label `moust4ki aka bybifok finding` and credit Bybifok in the spec, the PR and [CREDITS.md](../CREDITS.md). The PR that moves a feature's stage edits its Status cell.

Statuses: `proposed` (idea recorded) · `spec` (spec being written) · `ready` (spec merged into `dev-swift`, engine dependencies done or planned as lots) · `in-progress` · `done` · `dropped` (with the reason).
Engine dependencies point to [LOTS.md](LOTS.md); `new` means a lot still to create. Priorities follow [AGENTS.md §7](../AGENTS.md#7-labels-and-prioritization).

## UX principles (operator)

Every feature and lot follows these; a proposal that breaks one needs the operator's approval and, for navigation, the community's support recorded on its issue.

- **Preserve what works** (operator, 2026-10-28). "If it ain't broken, don't fix it": the legacy bottom bar *Catégories / Favoris / Messages / Plus*, the Catégories list and the Plus menu (Réglages, Rechercher sur le forum, Bookmarks, Alertes Qualitay, Crédits, Charte du forum, Supprimer mon compte) stay as they are ([LOT-170, #296](https://github.com/ezzz/HFRnow/issues/296)). Drapeaux / Favoris are not put on top of the home page; a Home that does it (FEAT-001) comes only as an opt-in community feature, never the default.
- **Dense by default, sized by the reader** (operator, 2026-10-28). The text size is legacy's « Taille du texte » picker (Standard to +30 %) over Dynamic Type, accessibility sizes included (the slider of LOT-169 went with #1903), and a compact density shows more rows per screen; the reference is the legacy Favoris list, not a zoomed-in render ([LOT-169, #295](https://github.com/ezzz/HFRnow/issues/295)).
- **Defaults keep the legacy UX; changes are opt-in settings** (operator, 2026-10-28). Example: one-to-one and group MPs in one list by default, two lists with a switch as a setting ([LOT-171, #297](https://github.com/ezzz/HFRnow/issues/297)).
- **HFR links stay in the app** (operator, 2026-10-28). A link to a forum page, including the app's own topics in About, opens in the app's reader, not in Safari ([LOT-095, #187](https://github.com/ezzz/HFRnow/issues/187) routes the link, [LOT-137, #227](https://github.com/ezzz/HFRnow/issues/227) opens it in the reader; About: [LOT-120, #211](https://github.com/ezzz/HFRnow/issues/211)).

**Classification (directive H.1, 2026-11-01; decided 2026-11-02).** Every FEAT is a UX evolution (b). Those that parity does not need are in milestone M5 ([#379](https://github.com/ezzz/HFRnow/issues/379)), never dropped; the decisions of the A/B choices are in [GAP-LEGACY-VS-SWIFT.md](migration/GAP-LEGACY-VS-SWIFT.md#ux-decisions-of-2026-11-02). The Phase and Status columns below are unchanged: the milestone of each lot is in [LOTS.md](LOTS.md#m5--ux-evolutions) and on the boards.

**Milestone of each FEAT (2026-11-02, derived from the Audit column of [LOTS.md](LOTS.md)):** a FEAT in M5 is an evolution kept for later, never dropped; the lots that stay in M1–M4 are the engine or the legacy part.
- FEAT-001: LOT-090 (M3), LOT-092 (M3), LOT-143 (M5), LOT-144 (M5)
- FEAT-002: LOT-110 (M5)
- FEAT-003: LOT-167 (M3)
- FEAT-004: LOT-112 (M5)
- FEAT-005: LOT-091 (M3), LOT-092 (M3), LOT-141 (M5)
- FEAT-006: LOT-153 (M5)
- FEAT-007: LOT-090 (M3), LOT-111 (M2), LOT-178 (M5)
- FEAT-008: LOT-125 (M2), LOT-177 (M5)
- FEAT-009: LOT-142 (M5)
- FEAT-010: LOT-122 (M4), LOT-166 (M4), LOT-169 (M1), LOT-180 (M5)
- FEAT-011: LOT-107 (M2)
- FEAT-012: LOT-096 (M3), LOT-151 (M5)
- FEAT-013: LOT-097 (M3), LOT-152 (M5), LOT-184 (M5)
- FEAT-014: LOT-109 (M2), shipped with the HD gallery (#472); LOT-176 (M5) has nothing left
- FEAT-015: LOT-090 (M3), LOT-145 (M5), LOT-172 (M3)
- FEAT-016: LOT-147 (M4: the iPhone Duo layout legacy has at `2fe43da3`, #655); the additions (the cover-screen tab bar kept while reading, the three-mode sidebar picker) in M5, on hold (operator 2026-11-19, #237; the tab rail is declined, not a HIG pattern), carried by #160
- FEAT-017: LOT-148 (M5)
- FEAT-018: LOT-154 (M5)
- FEAT-019: LOT-103 (M2)
- FEAT-020: LOT-095 (M3), LOT-138 (M5)
- FEAT-021: LOT-149 (M5), LOT-150 (M5)
- FEAT-022: study (#1747, M5); no lot until the operator decides

## Proposed by Bybifok (2026-10-26)

Source: Bybifok's proposal message, PRs [ezzz/HFRnow#3–#6](https://github.com/ezzz/HFRnow/pulls) and prototype [moust4ki/ultra-hfr](https://github.com/moust4ki/ultra-hfr). Inventory and evidence: [research/bybifok-proposals.md](research/bybifok-proposals.md).

| Id | Feature | Engine dependencies | Open questions | Phase | Priority | Status | Issue |
|---|---|---|---|---|---|---|---|
| FEAT-001 | **Home / "À suivre"**: resume last reading, unread MPs, super favourites, favourites, flags with news grouped by category, Alertes Qualitaÿ; first sidebar entry on iPad. As proposed it replaced the Favoris tab; per the UX principles above it is opt-in only, never the default | 023, 024, 055, 064, **new** reading-position store (HFRStorage) | Migration of the legacy "start screen" and "favourites mode" settings (LOT-060/067); community support to record on the issue before work starts (operator 2026-10-28) | 4 | high | proposed | [#145](https://github.com/ezzz/HFRnow/issues/145) |
| FEAT-002 | **Page navigator** from the page number in the topic title: "Aller à la page…", first/last, ±5 around current, blocks of 50; all pages listed up to 30 | 033 | — | 4 | high | proposed | [#146](https://github.com/ezzz/HFRnow/issues/146) |
| FEAT-003 | **Honest list paging**: "Page N" without a fake total in forum lists, "Dernière page" disabled when unknown; exact page count per topic row kept | 022, 167 (`PageNavigation` exactness flag) | B1 settled (HFR-PROTOCOL §7b): assert the `sujetCase4` count in LOT-022 tests | 3–4 | high | spec ([FEAT-003](features/FEAT-003.md)) | [#147](https://github.com/ezzz/HFRnow/issues/147) |
| FEAT-004 | **Page scrubber** on the right of a topic: bubble "p. N", jump on release, dot and snap at first-unread page, haptic every 100 pages | 022/024 (flag page), 033 | Accessibility (VoiceOver adjustable action) | 4 | medium | proposed | [#148](https://github.com/ezzz/HFRnow/issues/148) |
| FEAT-005 | **"Vérifier HFR" App Intent**: background check of MPs and flags, local notification, run by Shortcuts automations | 044, 047, 065, **new** "check updates" flow (HFRClient) + "already notified" state (HFRStorage) | Minimum interval (politeness), never GET a topic page (flags), keep the legacy BGTask (LOT-047) | 4 | medium | proposed | [#149](https://github.com/ezzz/HFRnow/issues/149) |
| FEAT-006 | **Quote tray and quick-reply bar**: count of checked quotes, reply takes them in topic order, tray emptied after a confirmed send | 042, 048, 049 | — | 4 | high | proposed | [#150](https://github.com/ezzz/HFRnow/issues/150) |
| FEAT-007 | **"Nouveau" banner** at the first unread message; stable position while images load and after a network error | 022, 030 | — | 4 | high | in progress ([spec](features/FEAT-007.md)) | [#151](https://github.com/ezzz/HFRnow/issues/151) |
| FEAT-008 | **Uniform swipes** in every list: Lu (with "Annuler", stays until refresh), Dernière page, Super favori, Retirer | 045, 051, 064 | "Annuler" needs the previous flag URL | 4 | high | in progress ([spec](features/FEAT-008.md)) | [#152](https://github.com/ezzz/HFRnow/issues/152) |
| FEAT-009 | **Session expiry sheet**: draft kept, resent after re-login only when the server confirmed it was not posted | 037, 044, 048, 063 | Double-post risk | 4 | high | proposed | [#153](https://github.com/ezzz/HFRnow/issues/153) |
| FEAT-010 | **Appearance**: darker dark (#0B0B0C), OLED black (removed by #1900, parity reset), 1 pt separators, compact mode (now [LOT-169, #295](https://github.com/ezzz/HFRnow/issues/295)), one-line message header, single accent colour, live preview in settings, seasonal themes ([LOT-166, #256](https://github.com/ezzz/HFRnow/issues/256), removed by #1899, parity reset) | 060 | Keep the legacy brightness and accent settings or migrate them | 4–5 | medium | proposed | [#154](https://github.com/ezzz/HFRnow/issues/154) |
| FEAT-011 | **Image loading setting**: never / Wi-Fi / always | 060 (`ImageDisplayMode` exists) | — | 4 | medium | dropped (#1898, parity reset: images always load, as legacy) | [#155](https://github.com/ezzz/HFRnow/issues/155) |
| FEAT-012 | **Emoji refusal with smiley suggestion** | 012, 048, **new** emoji→smiley table | HFR truncates at the first non-BMP character, BMP emoji untested | 3–4 | medium | proposed | [#156](https://github.com/ezzz/HFRnow/issues/156) |
| FEAT-013 | **Preview before send** (BBCode rendering as HFR's; "exact" per the operator's choice O-1) | LOT-097 (BBCode renderer), LOT-152, LOT-184 | [ADR 0014](adr/0014-bbcode-preview-renderer.md) (accepted): local renderer in HFRParsing through the LOT-034 normalizer, measured against HFR's own rendering; O-1 = (b) decided 2026-11-02 on #189: local preview (LOT-097, LOT-152) plus on-demand `/apercu.php` (LOT-184, M5) | 4 | medium | proposed | [#157](https://github.com/ezzz/HFRnow/issues/157) |
| FEAT-014 | **HD gallery** with swipe between images | 034, 056 | — | 4 | medium | done | [#158](https://github.com/ezzz/HFRnow/issues/158) |
| FEAT-015 | **State restoration**: forum, topic, page, position on return, fold, multi-window | **new** reading-position store | — | 4–5 | medium | proposed | [#159](https://github.com/ezzz/HFRnow/issues/159) |
| FEAT-016 | **iPhone Duo / iPad columns**: two columns unfolded, tabs in a rail folded, sidebar pinned or on demand | LOT-147 (legacy part, M4); the additions: M5, carried by #160 | decided on #237 (2026-11-19): tab rail declined (not a HIG pattern), the cover-screen tab bar kept while reading (toggle, off) and the sidebar picker (Automatique / Épinglée / À la demande) in M5, on hold; starting point in the LOT-147 spec appendix | 4–5 | high | spec | [#160](https://github.com/ezzz/HFRnow/issues/160) |
| FEAT-017 | **Continuous scrolling** (option, off by default, haptic per page) | 045, 030–034 | 🔴 Flag semantics: an authenticated GET moves the flag; prefetch without session then reload — two requests per page | 5 | low | proposed | [#161](https://github.com/ezzz/HFRnow/issues/161) |
| FEAT-018 | **"On t'a cité"** in Home and in the FEAT-005 notification | capture of `quote_only=1` first ([#126](https://github.com/ezzz/HFRnow/issues/126)) | Unverified: no server signal known (HFR-PROTOCOL §7b B11); stays `proposed` until the capture settles feasibility | 5+ | low | proposed | [#162](https://github.com/ezzz/HFRnow/issues/162) |
| FEAT-019 | **Upload history** on reho.st (local removal; server-side delete not evidenced) | 056, 071 | No delete API evidenced for guest uploads: local removal only, [spec](features/FEAT-019.md) | 4+ | low | done | [#163](https://github.com/ezzz/HFRnow/issues/163) |
| FEAT-020 | **Opening HFR links in the app** (share, clipboard, universal links) | 020 | Q-1 decided (update of `hfrplus.red.super`); the site's AASA was reported to name this App ID (live check 2026-10-26, not captured): capture it, then verify on device | 4 | high | proposed | [#164](https://github.com/ezzz/HFRnow/issues/164) |
| FEAT-021 | **iPad keyboard shortcuts** (J, K, Q, R, ⌘F) and **Spotlight** for read topics (from ultra-hfr) | — | — | 5 | low | proposed | [#165](https://github.com/ezzz/HFRnow/issues/165) |
| FEAT-022 | **Lifecycle of uploaded images on img3** (study): retention shown or chosen at upload (`expiration`), deletion through `delete_url`, « gérer sur le site » | 056, 071, 103 | 🟠 `expiration` honoured? `delete_url` behaviour for a plain client? shared key's uploads kept for life? (write captures W1–W6) | 5 | low | spec ([spec](features/FEAT-022-img3-image-lifecycle.md)) | [#1747](https://github.com/ezzz/HFRnow/issues/1747) |

## Not to lose (legacy features missing from the proposals)

Checked in the legacy code; they stay in scope even if no proposal mentions them: multi-account, blacklist / whitelist, MPStorage sync, bookmarks, post filter, MP actions (new, mark unread, delete), new topic, edit / delete own posts, moderator alert, AQ creation, poll vote and poll draft, archived drafts, "+" button modes, Giphy, **account deletion** (App Store 5.1.1(v)), start-screen setting, multi-window. Details: [research/bybifok-proposals.md §5](research/bybifok-proposals.md#5-legacy-features-the-proposals-do-not-mention).
