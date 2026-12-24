# LOT-114 — Filter posts view

- **Module:** App (`App/SwiftHFR/FilteredPosts/`, entries in `Navigation/`, `Root/`, `Reader/`, `Settings/`); the engine gains public initialisers on the LOT-093 result types
- **Difficulty / model:** medium (Sonnet 5.5 → Opus 5.5)
- **Issue:** [#205](https://github.com/ezzz/HFRnow/issues/205), GAP-036
- **Depends on:** LOT-093 (the flow, merged), LOT-083 (reader, merged), LOT-061 (pseudo lists, merged)

## Legacy sources
Read-only, `2440d79`.

| Legacy | Used for |
|---|---|
| `HFRswift/Swift/Favorites.swift:887-960` | start a run (progress at the row's page), cancel, "Aucun post n'a été trouvé" (3 s), error to an alert |
| `Favorites.swift:1045-1060` | the favourite row's menu entry "Filtrer les posts" |
| `Favorites.swift:1099-1135` | progress banner: spinner, text, "Annuler" / "OK" |
| `HFRswift/Swift/FavoritePostFilterService.swift:10-49` | progress text "N posts \| page X/Y", result subtitle "N posts \| A" or "A à B" |
| `HFRswift/Swift/MessagesView.swift:3946-3995` | next batch from `endPage + 1`; nothing found: finished plus "Aucun autre post trouvé"; failure: alert "Filtre impossible" |
| `MessagesView.swift:4727-4741` | bottom button "Résultats suivants" (arrow.forward), "Filtrage…" while it runs, disabled once finished |
| `Classes/FilterPostsQuotes.m:219-243` | start page = the favourite's current page; messages up to the `#t<id>` of its link are skipped |
| `HFRswift/Swift/AppSettingsView.swift:157-169, 443-452` | section "Filtrer les posts": minimum 3, 4, 5, 7, 10; toggle "Inclure les pseudos whitelistés" (`wl_pseudo` / `pseudo`) |

## Legacy counterpart
`Favorites.swift` (`FavoritePostFilterProgressBanner`, `FavoritePostFilterNavigationTarget`) and `MessagesView.swift` (filter mode) for the screens; `FilteredPostsFlow` (LOT-093) replaces `FilterPostsQuotes` and the ObjC renderer.

## Behaviour
- **`FilteredPostsModel`** (`@Observable @MainActor`, one per `NavigationModel`, so a run survives a change of column) drives everything; `FilteredPostsSource` (protocol, live: `FilteredPostsFlow`) reads the pages, cookie-less (LOT-093: no read flag moves, E25).
- **Entry:** long press on a favourites row (`TopicListView`, source `.favorites` only, as legacy, `Favorites.swift:1169-1176` @ 87fe0d1c); the reader's menu entry was removed by #1940 (parity reset #1911). It calls `start(opening:)`: start page = the row's resume page, `after` = the message of its resume link (`#t<id>`), as legacy. A `numreponse` link names no page (issue #106): the row's `currentPage` is used and its message is `after`.
- **Run:** banner "N posts \| page X/Y" with "Annuler" (bottom inset of the split view). One run at a time. Cancelling shows nothing and no error. Nothing kept: the banner says "Aucun post n'a été trouvé" for 3 s ("OK" dismisses). A failure is an alert "Filtre impossible" with a French sentence per `FilteredPostsError`.
- **Result:** a sheet with the kept posts of the batch in the reader's web view (same document builder, normalizer and image policy, so the settings of LOT-106/107 apply), title = the topic, subtitle "N posts \| A à B". Read-only: no reply, no page bar.
- **« Voir dans le sujet non filtré - page N »** (#1701, legacy `filteredpostlink`, `LinkItem.m:243-250`, `style-liste-light.css:493-504` @ 87fe0d1c): above the text of each kept post, with the page it was read on. A tap opens the topic in a reader above the posts, in the same sheet, at that page and message (`FilteredPostsModel.follow(link:)`, legacy `openInternalTopic`, `MessagesView.swift:3996-4027`); any other topic link of a post does the same, everything else goes to the browser. Back finds the batch as it was left. That reader is the usual one: it reads with the account's session.
- **"Résultats suivants":** reads from `endPage + 1` and **replaces** the batch (legacy). The button says what it does ("Lit les pages suivantes à partir de la page N et affiche les prochains posts retenus."). While it runs the bar shows "Filtrage des pages suivantes…" with "Annuler"; **cancelling or failing leaves the batch shown** and the button usable. A batch that keeps nothing marks the topic finished ("Aucun autre post trouvé", the button is replaced by "Fin du sujet"). `isFinished` from the engine also ends it.
- **Settings** ("Filtrer les posts" section of Réglages): minimum quotes (legacy choices plus a migrated stored value), "Inclure les pseudos whitelistés". Read when a run starts, so a change applies to the next run. Keys and shapes are legacy's (`filter_posts_min_quotes`, `filter_posts_quotes` `wl_pseudo` / `pseudo`).

- **Where it starts:** from the topic row's resume position (page and message of its flag link), as legacy's favourites entry.
- **Links in kept messages** are resolved against the forum root, not the page they came from (the batch spans pages); a fragment-only link is not followed from the sheet anyway.
- **Off the main actor:** the normalisation of the kept messages (up to 40) runs in a `@concurrent` function.

## Edge cases
- A private conversation or a row without a `TopicID`: no menu entry on the list; the model answers "Ce sujet ne peut pas être filtré." if started anyway; the engine refuses a non-forum topic before any request.
- A stale run (cancelled, or superseded by `closeResult`) never delivers.
- Closing the sheet stops a running "Résultats suivants".

## Pending
- **Allowlist source:** since LOT-117 the app reads the stored lists through `PseudoListsSnapshot` (one `PseudoListStore` over `Application Support/PseudoLists/lists.json`): `AppEnvironment` passes `FilteredPostsServices.live(allowlist:)` the allowlist minus the blocklist (`PseudoLists.allowlistWithoutBlocked`) and a `prepare` hook that refreshes the snapshot at the start of every run (`FilteredPostsModel.read`), since a run can start from a topic list row with no reader load before it. The lists are empty until LOT-118 (editors) or LOT-067 (import) write them.
- **Links inside the filtered view**: a topic link opens a reader pushed in the sheet (#1701), where legacy pushes it on the list's stack; a profile link and every web link open in the in-app or default browser (setting `open_links_in_default_browser`); legacy hands every `/hfr/…` link, a profile's included, to `openInternalTopic` (`Common.swift:2560-2567` @ 87fe0d1c).
- **Dynamic Type XL, light/dark, iPad layouts:** Mac check (see the PR).

## Fixtures
None: the model is tested with a scripted `FilteredPostsSource`; the engine reads are LOT-093's fixtures.

## Intentional differences from legacy
1. The result is a sheet, not a pushed screen.
2. "Résultats suivants" can be cancelled and explains itself (acceptance criteria of #205).
3. Page 1's opening post, long pseudos and `after` by number: LOT-093's differences apply.
