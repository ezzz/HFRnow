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
- **`FilteredPostsModel`** (`@Observable @MainActor`, one per `NavigationModel`, so a run survives a change of column) is the first run; `FilteredPostsSource` (protocol, live: `FilteredPostsFlow`) reads the pages, cookie-less (LOT-093: no read flag moves, E25). It hands the batch over as a `ReaderPostFilter`, the filter mode of the reader that opens on it.
- **Entry:** long press on a favourites row (`TopicListView`, source `.favorites` only, as legacy, `Favorites.swift:1169-1176` @ 87fe0d1c); the reader's menu entry was removed by #1940 (parity reset #1911). It calls `start(opening:)`: start page = the row's resume page, `after` = the message of its resume link (`#t<id>`), as legacy. A `numreponse` link names no page (issue #106): the row's `currentPage` is used and its message is `after`.
- **Run:** banner "N posts \| page X/Y" with "Annuler" (bottom inset of the split view). One run at a time. Cancelling shows nothing and no error. Nothing kept: the banner says "Aucun post n'a été trouvé" for 3 s ("OK" dismisses). A failure is an alert "Filtre impossible" with a French sentence per `FilteredPostsError`.
- **Result** (#2031, as legacy, `Favorites.swift:1012-1036, 879-898` @ 87fe0d1c): the topic's reader in a filter mode, in the detail column of an iPad or of the Duo's inner screen, pushed over the list on a phone. `NavigationModel.openFiltered` puts it in the row's `ReaderSlot` and selects the row, as a row menu's page does; the row stays unread (nothing was read with the account). `TopicReaderModel.postFilter` is the mode: the batch is shown as a page already read, without a request. The line under the title is "N posts \| A à B". Going back, choosing another topic, or a tap on the same row leaves the mode.
- **What the mode changes** (`MessagesView.swift:3457-3464, 5401, 5610-5626` @ 87fe0d1c): "Résultats suivants" is alone in the bottom bar; no swipe between pages, no "Actualiser", no reply button. The "…" menu keeps "Rechercher" and the page items: a page picked there is the topic's own, read with the account, under the same title line and over the same "Résultats suivants"; the batch's own page only scrolls. The message menus are the reader's, on the links a visitor's page gives (`FilteredPost.actions`): the author's profile, "Link", "Alerter" (the mail), AQ, Bookmark, the lists.
- **"Citer"** (and "Citer extrait" / "Citer gras"): the page has no answer form, so the reply goes through the post's own quote link, as legacy (`submitURL: topicAnswerURL ?? url`, `MessagesView.swift:4279-4283` @ 87fe0d1c). HFR serves there the topic's ordinary reply form (`R41a`) with the account's session; it is fetched again at the send and posted once by LOT-048's flow, with its rules. The link must name the topic filtered; a rewritten one (`citer-…htm`, #1661) is checked against the page the post was read on (`FilteredPost.servedAt`). No "Répondre" nor "Citer ☐/☑": both need the page's own form. After the send the filtered posts stay, unless they end the topic (`:5120-5121`). Tested with doubles only: **to check on a device**.
- **A run that ends while something is being written** in the column waits: its batch would replace the reader and destroy what covers it (`NavigationModel.openHeldBatch`, `TopicReaderModel.holdsColumn`). It waits for the reader and for those its links pushed, while:
  - a composer is open or being prepared, or the author's profile, which leads to one;
  - an edit form, a delete, an action of a message menu, a vote or « Marquer comme non lu » has not ended, or the failure of an edit, a delete or an alert is still to read;
  - the moderator alert, the AQ or the bookmark is asked, typed or sent (`isIdle`);
  - another sheet is open: the poll, the search, the page number, the login, a smiley, an image, the in-app browser, the share sheet.

  It opens half a second after the last of these ends, and shows what the replaced reader was saying: HFR's sentence, or the end of an alert, an AQ, a bookmark, a private message.
- **After an unconfirmed reply, edit, delete or vote** the topic stays, for the member to check. Back to the list opens the batch. Two columns have no such way back, so the list says « Posts filtrés prêts. Pour les ouvrir : « Filtrer les posts ». »; that entry, on the same row, opens the batch without reading the pages again. The same is said when another topic or another list is chosen while a batch waits: it no longer opens by itself. Another run, or a new session, drops it.
- **« Voir dans le sujet non filtré - page N »** (#1701, legacy `filteredpostlink`, `LinkItem.m:243-250`, `style-liste-light.css:493-504` @ 87fe0d1c): above the text of each kept post, with the page it was read on. A tap opens the topic in a reader above the filtered one, on the same stack, at that page and message (`TopicReaderModel.follow`, legacy `openInternalTopic`, `MessagesView.swift:3996-4027`), as any other topic link. Back finds the batch as it was left. That reader is the usual one: it reads with the account's session.
- **"Résultats suivants"** (`ReaderPostFilter.advance`, `MessagesView.swift:4794-4818` @ 87fe0d1c): reads from `endPage + 1` and **replaces** the batch, at its top. "Filtrage..." and greyed while it runs. A batch that keeps nothing marks the topic finished: the toast "Aucun autre post trouvé" and the button greyed. A failure is the alert "Filtre impossible"; the batch stays and the button can be tapped again. The reader going away stops the run.
- **Settings** ("Filtrer les posts" section of Réglages): minimum quotes (legacy choices plus a migrated stored value), "Inclure les pseudos whitelistés". Read when a run starts, so a change applies to the next run. Keys and shapes are legacy's (`filter_posts_min_quotes`, `filter_posts_quotes` `wl_pseudo` / `pseudo`).

- **Where it starts:** from the topic row's resume position (page and message of its flag link), as legacy's favourites entry.
- **Links in kept messages** are resolved against the forum root, not the page they came from (the batch spans pages); a fragment-only link is not followed.
- **Off the main actor:** the normalisation of the kept messages (up to 40) runs in a `@concurrent` function.

## Edge cases
- A private conversation or a row without a `TopicID`: no menu entry on the list; the model answers "Ce sujet ne peut pas être filtré." if started anyway; the engine refuses a non-forum topic before any request.
- A stale run (cancelled, or whose reader is gone) never delivers.
- The batch counts as the page it ends on, but a link to one of its posts never scrolls it: it opens the topic.

## Pending
- **Allowlist source:** since LOT-117 the app reads the stored lists through `PseudoListsSnapshot` (one `PseudoListStore` over `Application Support/PseudoLists/lists.json`): `AppEnvironment` passes `FilteredPostsServices.live(allowlist:)` the allowlist minus the blocklist (`PseudoLists.allowlistWithoutBlocked`) and a `prepare` hook that refreshes the snapshot at the start of every run (`FilteredPostsServices.read`), since a run can start from a topic list row with no reader load before it. The lists are empty until LOT-118 (editors) or LOT-067 (import) write them.
- **Dynamic Type XL, light/dark, iPad layouts:** Mac check (see the PR).

## Fixtures
None: the model is tested with a scripted `FilteredPostsSource`; the engine reads are LOT-093's fixtures.

## Intentional differences from legacy
1. The member's own posts, known by their author, get neither "Alerter" nor the lists (LOT-159); legacy knows them by the edit link, which a visitor's page lacks, and offers them.
2. Page 1's opening post, long pseudos and `after` by number: LOT-093's differences apply.
