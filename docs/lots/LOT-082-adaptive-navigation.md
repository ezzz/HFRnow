# LOT-082 — Adaptive navigation

- **Module:** App (`App/SwiftHFR/Navigation/`)
- **Difficulty / model:** medium (Sonnet 5.5 → Opus 5.5)
- **Issue:** [#100](https://github.com/ezzz/HFRnow/issues/100); old francoisgn/ios-app_SwiftHFR#96
- **Depends on:** LOT-080 (target), LOT-021, 022, 024 (parsers), LOT-045 (fetchers)

## Legacy sources
Read-only: the legacy forum, topic-list and favourites screens (`ObjCForumsLoaderWorker.m:20`, `ObjCForumTopicsLoaderWorker.m:36-89`, `ObjCFavoritesLoaderWorker.m:46-48`); App Review rule Q-7 ([audit](../audit/README.md)). No legacy view is copied: the layout is a new `NavigationSplitView`.

## Legacy counterpart (app lots)
- `App/SwiftHFR/Navigation/TopicRowView.swift` and `TopicRowCues.swift` port `HFRswift/Swift/Favorites.swift (TopicRowView)` @ 2440d79: the unread-pages capsule (`unreadCount`, lines 965-1090, shared row `Common.swift:2815-2839, 3122-3123`) and the "⚑ cur / max" footer (`pageLabel`) are back (GAP-026, #584).
- `App/SwiftHFR/Navigation/TopicListView.swift` (`rowTint`) ports the row tint of `MainWindow.swift:408-424` and `Common.swift:702-722` (flag colours) and `rowBackgroundTint` (super favourite): GAP-027, #584.

## Behaviour
Updated by LOT-170: the root is the legacy tab bar (iPhone) or sidebar (regular-width iPad), see [LOT-170](LOT-170-tab-bar.md). Each tab hosts a `NavigationSplitView` (forums, topics, reader) that collapses to a stack on compact widths by itself.

- **Catégories list:** (LOT-170: no "Drapeaux"/"Favoris" rows on top; they have the Favoris tab, `owntopic=1` and `owntopic=3`) restored by #427 as the legacy flat list: one row per category (28 pt template icon, title, "N sous-forums"); the category opens its topics, and the sub-forum picker and the persisted Tous / Favoris / Suivis / Lus filter sit at the top of the topic list. A category title in Favoris opens that category on Favoris (on a regular-width iPad it switches to the Catégories column), as legacy. A category opens by its id (`forum1.php`), a sub-forum from the forum-relative link the home page gives (`/hfr/<cat>/<sub>/liste_sujet-1.htm`, fetched with the session; `ForumCatalogue` has top-level categories only, and `topicListPath` sends an empty `subcat`). Page N of such a forum is `liste_sujet-N.htm` (HFR-PROTOCOL §7b B2); no engine change. Pull to refresh reloads the home page.
- **Apple category (Q-7):** `ForumVisibility` hides category 25 when logged out and for the review account (default `applereview`, configuration, case-insensitive). A logged-in session whose pseudo is unknown counts as logged out. Applied to the forum list only here; the AQ feed is LOT-046/055. Flags and favourites are not filtered (not in Q-7).
- **Topic list:** forum lists are paged with legacy's glass row, first / previous / « x / y » (page picker sheet) / next / last (#980, #1953, as the MP list): the pager is a window, so `y` is a lower bound shown « y+ », with « last » disabled, unless HFR gives the real last page or the page has no next one (LOTS issue #3 first showed only "a next page exists"). Flags and favourites are one page, favourites grouped by category in page order.
- **Refresh (LOTS issue #6):** reloads the page on screen, not page 1. Rows stay while it runs and after a failure; a banner offers "Réessayer".
- **Loads (LOTS issue #7, same rule for lists):** `ContentLoader` runs one load at a time; a newer load or `cancel()` supersedes the older, whose result is dropped. The work runs in its own task so a dismissed pull-to-refresh does not strand the screen.
- **Failures are actionable:** `ListLoadError` (offline, timeout, HTTP status, maintenance with HFR's message, unreadable page) has a title, a detail and Retry; the first load shows it full-screen, a reload as a banner. A message page instead of a list (R12) is "Connexion requise" when logged out, HFR's notice when logged in (the parser cannot tell them apart, LOT-024).
- **Detail:** a placeholder naming the chosen topic. It fetches nothing: an authenticated topic GET marks the flags read (E25). The reader is LOT-083.
- **Flags and favourites** reload each time they reappear, rows kept meanwhile; forum pages only on pull-to-refresh.
- **Login state of a list:** the last forum list, else the session (`AppEnvironment.isLoggedIn`), so a notice is not called a login wall before the home page loads. The single `ForumVisibility` (review account name) lives in `AppEnvironment` for LOT-055 to reuse.
- **Identity:** lists use the account session (`PageFetcher` defaults); the session is anonymous until the login lot (LOT-081) supplies `AppEnvironment.session` and `accountName`.
- UI strings are French (development region `fr`).

## Edge cases
- Selecting another source clears the chosen topic; reselecting the same keeps it. Each source keeps its model, so going back keeps rows and page.
- A superseded or cancelled load shows no error.
- Page past the end: the page HFR serves is shown (`navigation.current`).

## Fixtures
None: the models are tested with a scripted `ForumDataSource`; parsers are covered by their lots. Tests: `ForumVisibilityTests`, `ContentLoaderTests`, `TopicListModelTests`, `ForumListModelTests` (with `ListLoadErrorTests`), `NavigationModelTests` in `App/SwiftHFRTests/`.

**Pending capture:** HFR-PROTOCOL §7b B2 (does `forum1.php?…&page=N` reach page N when logged in? logged out it answers 301 to `liste_sujet-N.htm`; the `liste_sujet-N.htm` path used for sub-forums is not captured logged in either). Until settled, category paging relies on the LOT-041 builder and sub-forum paging on the path form.

## Intentional differences from legacy
- Refresh no longer jumps to page 1; no fake page total.
- Favourites are grouped by category, not merged and sorted by last post (`topicsByLastPost` stays available).
- **Reverted on purpose (operator, 2026-10-28):** the split-view-only navigation of this lot (no bottom tab bar, Drapeaux/Favoris at the top of the sidebar) is not kept. The legacy root tabs Catégories / Favoris / Messages / Plus come back with [LOT-170 (#296)](https://github.com/ezzz/HFRnow/issues/296): a tab bar on iPhone, the legacy sidebar on a regular-width iPad (legacy `HFRswift/Swift/MainWindow.swift:1353-1355`, `:1698-1725`, `:2205-2245`). See the UX principles in [FEATURES.md](../FEATURES.md#ux-principles-operator).

## UX evolutions (H.1)
Classification of directive H.1 (2026-11-01): the `H.1` column of [GAP-LEGACY-VS-SWIFT.md](../migration/GAP-LEGACY-VS-SWIFT.md#convergence-classification-h1). The decision of each UXD row (2026-11-02) is in [the decisions table](../migration/GAP-LEGACY-VS-SWIFT.md#ux-decisions-of-2026-11-02). The code names its legacy counterparts in `// Port of …` comments (AGENTS.md §4), added by [#378](https://github.com/ezzz/HFRnow/pull/378).
- GAP-020, 021, 022 Catégories as collapsible sections with sub-forum rows, no icons, no sub-forum picker: shipped, then restored by [#427](https://github.com/ezzz/HFRnow/issues/427) (flat list, template icons, "N sous-forums", sub-forum picker in the topic list), **UXD-05** (A).
- GAP-023 no Tous / Favoris / Suivis / Lus filter: restored by #427 (persisted, `HFRswiftGlobalTopicListFlag`), **UXD-06** (A).
- GAP-026, 027 topic row "author · replies · date", no "⚑ cur / max", capsule or tint: `b`, shipped, decided 2026-11-02, **UXD-07** (inside LOT-169); reversed by the operator on 2026-11-07: the capsule, the footer and the flag tint are back (#584).
- GAP-212 detail column on every regular iPad width: decided 2026-11-02, **UXD-24**. GAP-214 large iPhone in landscape: `a` since #431 (the reader full width, as legacy), **UXD-24**.
- GAP-024 paging: « page x / y » with its menu since #980 (`y+` while HFR gives only a lower bound, no « last » then); `b·needed` is the row's class until the steward reviews it. GAP-025, 038: `a`.

### Decisions of 2026-11-02 (UXD)

Operator decisions on [#379](https://github.com/ezzz/HFRnow/issues/379): every UXD row takes its recommendation. M4 is the validated legacy parity, M5 the evolutions.
- **UXD-05, UXD-06: A.** The legacy Catégories list (flat, icons, "N sous-forums", sub-forum picker in the topic list) and the persisted Tous / Favoris / Suivis / Lus filter come back in a restore lot ([#427](https://github.com/ezzz/HFRnow/issues/427), M2; M1 if TestFlight testers must find their list there, the orchestrator decides).
- **UXD-07: A.** The topic row is the legacy one (title, unread capsule, "⚑ cur / max", flag tint), inside LOT-169.
- **UXD-24:** B on iPad (detail column next to the list on every regular width, shipped); A on a large iPhone in landscape, the reader full width ([#431](https://github.com/ezzz/HFRnow/issues/431), M2): the tab root's splits get a compact width on an iPhone of compact height (`TabSplitWidth`, legacy `MainWindow.swift:1380-1388`, `:1792-1847` @ 87fe0d1c), so they collapse to legacy's stack and the reader hides the tab bar there; an iPhone regular in both dimensions (a foldable's inner screen) keeps the split.

## Learnings
- Typed-throws closures need an explicit `() async throws(E) -> T in` signature and `do throws(E)`, or the error type is inferred as `any Error`.
