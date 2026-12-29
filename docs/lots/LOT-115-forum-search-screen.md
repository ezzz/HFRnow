# LOT-115 — Forum search screen

- **Module:** App (`App/SwiftHFR/Search/`), no engine change
- **Difficulty / model:** medium (Sonnet → Opus)
- **Issue:** [#206](https://github.com/ezzz/HFRnow/issues/206)
- **Depends on:** LOT-046 (`GlobalSearchFlow`, results as a `TopicListPage`), LOT-082 (list loading rules, `ContentLoader`)

## Legacy counterpart

Legacy citations name `2440d79` of <https://github.com/ezzz/HFRnow>.

| Legacy | Ported as |
|---|---|
| `HFRswift/Swift/ForumSearchView.swift` `ForumSearchViewModel` (`search`, `fetchPage`, `cancel`, request-id guard) | `ForumSearchModel` (`ContentLoader` gives the one-load-at-a-time and superseded-load rules) |
| `ForumSearchView.swift` `ForumSearchView` (form, results, status banner, pagination bar) | `ForumSearchView` (GAP-131, GAP-134) |
| `ForumSearchService.swift:10-127` `ForumSearchParams` (`SearchType`, `SearchScope`, `DateRange`, `legacyDictionary`) | `GlobalSearchQuery` (LOT-041) built by `ForumSearchModel.dateRange()` (GAP-132) |
| `ObjCForumSearchWorker.m:150-156` banned words | `ForumSearchModel.sentText`: replaced by legacy's text (GAP-133, #2037) |
| `PlusTab.swift:26-28` entry "Rechercher sur le forum" | `PlusEntry.search` opens the screen (GAP-130) |
| `recherche_categorie` | `SettingKey.searchCategory`, written on every change of the picker |

## Behaviour

- **Entry:** Plus tab and iPad sidebar (`PlusEntryView`). The model lives in `RootModel.search`, so a change of layout keeps the form and the results.
- **Form:** words, forum, "Type" (tous les mots / au moins un mot / avancé), "Dans" (titre et contenu / titre / contenu), "Période" (début / 5 ans / 1 an), all three segmented, as legacy (`ForumSearchView.swift:176-200` @ 87fe0d1c, #1957). The period is a start date from today (`since(day:month:year:)`, calendar injected). Forums come from the home page list, so the Apple category is already filtered (Q-7, `ForumVisibility`); the choice falls back to Discussions (13) when it is no longer offered.
- **Submit:** blank text sends nothing. A text holding a banned word (`GlobalSearchFlow.bannedWords`, same test as the engine) is replaced by legacy's fixed text, without a word (#2037, operator 2026-12-24; it was a refusal). The magnifier of the bar submits too. Accented text is passed as typed: the engine lower-cases and percent-encodes it in UTF-8 (LOT-046).
- **Short words:** sent as typed, with no hint: legacy shows none (#1957, parity reset). HFR's behaviour is *unsettled* (HFR-PROTOCOL §7b B3).
- **Result row** (#1716, legacy `ForumSearchTopicRow`, `ForumSearchView.swift:288-360` @ 87fe0d1c): `SearchResultRow` over the shared `TitledInfoRow`: the title; « Dernier message correspondant » (caption, tertiary) over the excerpt (footnote, 3 lines), both absent without an excerpt; « author - date » on the left, « N pages » / « 1 page » on the right. A result HFR gives as read, or opened from the screen (`openedIDs`, kept across its searches, legacy `visitedURLs`), has a regular grey title and a grey excerpt.
- **Results:** the page's rows with the excerpt (`SearchHit.snippet`), the page number, HFR's sentence when nothing matched (`R50c`). First / previous / next pagination follows the pager paths of `TopicListPage.navigation` (`GlobalSearchFlow.page(atPath:)`); the pager says « 1 / 12 » between the arrows, the last page HFR's pager links to, as legacy (`ForumSearchView.swift:390-412` @ `87fe0d1c`, #2056).
- **Open a result:** pushed in the Plus stack; the reader opens at the matching message (`SearchHit.postPath` through `ReaderTarget(link:)`), else as a topic row does.
- **Failures:** legacy's row (#1553, `ForumSearchView.swift:224-226` @ `87fe0d1c`), drawn by `ListStateRowView`: one red text in the results section, above the rows; no icon, detail or button. Any load that starts drops the last one. Legacy's « Aucune page de résultats n'a été trouvée. » (`ObjCForumSearchWorker.m:40-52`) is said for a waiting page without results link, an HTTP error of a new search, and an unreadable page; other failures say their `ListLoadError` title (see the intentional differences).
- "Annuler" (the glass banner, and the bar's button in place of the magnifier) stops the search in flight. Leaving the screen stops it too, a result opened over the list included, as legacy (`ForumSearchView.swift:135-151, 160-162` @ `87fe0d1c`, #2037).
- The category sent is the stored one only once the forum list vouches for it (Q-7), else Discussions.

## Edge cases

Blank text; banned word inside another word (`penguin`, as legacy and LOT-046); search while one runs (ignored); a new search drops the open result; a failed new query clears the old rows, a failed page keeps the one on screen, and the pager asks again; empty result keeps HFR's sentence.

## Pending capture / Mac check

- Pages after the first of a search are not captured (LOT-046): the pager is read as the first page.
- Whether HFR ignores words under 4 letters (B3).
- Whether `SearchHit.postPath` opens the matching message in the reader on a device; the row shape of the rare results (#121).
- Light, dark and Dynamic Type XL; iPhone and iPad layouts.

## Intentional differences from legacy

- A new query keeps the previous rows while it runs and when it is stopped, and drops them when it fails, as legacy (`ForumSearchView.swift:78-99`, #2037).
- A failed page keeps its rows (`ContentLoader`); legacy cleared them on any failure.
- A network failure (offline, timeout, transport) says the app's short title, where legacy showed the system's `URLSession` message (`ForumSearchView.swift:95-99`); an invalid results address, « Chargement impossible » instead of « L'URL de résultats est invalide. » (#1553, pending the operator's word).
- An error after the search's POST: legacy never read the status and parsed whatever came, so « Aucun résultat ». Here a page load's HTTP error says « Erreur du forum », maintenance « Forum en maintenance », and an HTTP error of the results' GET in a new search says the « Aucune page de résultats » sentence, the engine not saying which of the two requests failed.
- No haptic. The glass banner, its « Annuler » and the pager's glass are legacy's (#1953, #545).
- The reviewer-account rule hides the Apple *category* only; hiding the entry point itself (research note P450-510 #3) is not in the issue's scope and stays open.

## Tests

`App/SwiftHFRTests/Search/ForumSearchModelTests.swift`: accents, blank text, form to query, period dates, short-word hint, paging, failed page, no result, failed search, the error row's text, categories, Apple category hidden (logged out, review account), private-messages id fallback, stored category, result target, new search drops the selection.

`App/SwiftHFRTests/Search/ForumSearchLegacyTests.swift` (#2037): banned words replaced, a cancelled load, the error row, the bar's button and the exit.

`App/SwiftHFRTests/Search/ForumSearchErrorRowTests.swift` (#1553): the red row's text and when it goes.

`App/SwiftHFRTests/Search/SearchResultRowTests.swift` (#1716): the caption, the excerpt, the footer, the visited state, and « N pages » whole beside a long pseudo.

## Learnings

None yet.
