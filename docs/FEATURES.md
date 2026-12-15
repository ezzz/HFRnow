# App features

The app-level features, alongside the lots of [LOTS.md](LOTS.md); each entry has its issue (`type: feature`). The first beta is the legacy app @ `87fe0d1c` 1:1 ([#1911](https://github.com/ezzz/HFRnow/issues/1911)): a new feature waits for the beta and follows [ADR 0011](adr/0011-contribution-model-and-feature-intake.md) §2 (idea → spec `docs/features/FEAT-XXX.md` → lots → app PRs).
FEAT issues are **umbrellas** and are never claimed: work is claimed on the lot issues derived from a feature. An entry names who proposed it; the credit stays with the proposer, whoever implements it (spec, PR and [CREDITS.md](../CREDITS.md)).

## UX principles (operator)

Every feature and lot follows these; a proposal that breaks one needs the operator's approval and, for navigation, the community's support recorded on its issue.

- **Preserve what works** (operator, 2026-10-28). "If it ain't broken, don't fix it": the legacy bottom bar *Catégories / Favoris / Messages / Plus*, the Catégories list and the Plus menu (Réglages, Rechercher sur le forum, Bookmarks, Alertes Qualitay, Crédits, Charte du forum, Supprimer mon compte) stay as they are ([LOT-170, #296](https://github.com/ezzz/HFRnow/issues/296)). Drapeaux / Favoris are not put on top of the home page.
- **Dense by default, sized by the reader** (operator, 2026-10-28). The text size is legacy's « Taille du texte » picker (Standard to +30 %) over Dynamic Type, accessibility sizes included, and a compact density shows more rows per screen; the reference is the legacy Favoris list, not a zoomed-in render ([LOT-169, #295](https://github.com/ezzz/HFRnow/issues/295)).
- **Defaults keep the legacy UX; changes are opt-in settings** (operator, 2026-10-28). Example: one-to-one and group MPs in one list by default, two lists with a switch as a setting ([LOT-171, #297](https://github.com/ezzz/HFRnow/issues/297)).
- **HFR links stay in the app** (operator, 2026-10-28). A link to a forum page, including the app's own topics in About, opens in the app's reader, not in Safari ([LOT-095, #187](https://github.com/ezzz/HFRnow/issues/187) routes the link, [LOT-137, #227](https://github.com/ezzz/HFRnow/issues/227) opens it in the reader; About: [LOT-120, #211](https://github.com/ezzz/HFRnow/issues/211)).

## Shipped

Proposed by Bybifok (2026-10-26; inventory and evidence: [research/bybifok-proposals.md](research/bybifok-proposals.md)).

| Id | Feature | Engine dependencies | Open questions | Phase | Priority | Status | Issue |
|---|---|---|---|---|---|---|---|
| FEAT-003 | **Honest list paging**: "Page N" without a fake total in forum lists, "Dernière page" disabled when unknown; exact page count per topic row kept | 022, 167 (`PageNavigation` exactness flag) | B1 settled (HFR-PROTOCOL §7b): assert the `sujetCase4` count in LOT-022 tests | 3–4 | high | spec ([FEAT-003](features/FEAT-003.md)) | [#147](https://github.com/ezzz/HFRnow/issues/147) |
| FEAT-014 | **HD gallery** with swipe between images | 034, 056 | — | 4 | medium | done | [#158](https://github.com/ezzz/HFRnow/issues/158) |
| FEAT-019 | **Upload history** on reho.st (local removal; server-side delete not evidenced) | 056, 071 | No delete API evidenced for guest uploads: local removal only, [spec](features/FEAT-019.md) | 4+ | low | done | [#163](https://github.com/ezzz/HFRnow/issues/163) |

## Not to lose (legacy features missing from the proposals)

Checked in the legacy code; they stay in scope even if no proposal mentions them: multi-account, blacklist / whitelist, MPStorage sync, bookmarks, post filter, MP actions (new, mark unread, delete), new topic, edit / delete own posts, moderator alert, AQ creation, poll vote and poll draft, archived drafts, "+" button modes, Giphy, **account deletion** (App Store 5.1.1(v)), start-screen setting, multi-window. Details: [research/bybifok-proposals.md §5](research/bybifok-proposals.md#5-legacy-features-the-proposals-do-not-mention).
