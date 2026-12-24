# LOT-185 — Liquid Glass surfaces, buttons and bars outside the reader

- **Module:** App
- **Difficulty / model:** easy (Sonnet 5.5 → Opus 5.5 review)
- **Issue:** #548 (umbrella #545, M4; operator decision 2026-11-07: the HIG wins over legacy, every divergence is recorded)

## Legacy sources
- `HFRswift/Swift/LiquidGlass.swift` @ `2440d79` (the helpers `hfrGlassSurface`, `hfrGlassButton`, `hfrToastSurface`, `presentationGlassBackground`).
- List pagers: `MainWindow.swift` `ForumTopicsPaginationBar` `:926-981` (its glass modifiers at `:977-981`); search pager `ForumSearchView.swift:395-432`. The MP list has no legacy pager (`MPListView.swift` shows page 1 only). Filtered "Résultats suivants" bar: `MessagesView.swift:4728-4740`.

No `View` extension mirrors the helpers: every converted site is one modifier (`glassEffect`, `safeAreaBar`) and the minimum target was iOS 27 then (26 since #1688: Liquid Glass is iOS 26.0, so the same holds), so the helpers' `#available` fallbacks are dead code.

## Legacy counterpart (app lots)
| SwiftHFR | Legacy @ 2440d79 |
|---|---|
| `Navigation/PagerToolbar.swift` (new), `Navigation/TopicListView.swift` (`PageBar`) | `MainWindow.swift` (`ForumTopicsPaginationBar`, :926-981) |
| `Messages/MessageListView.swift` (`MessagePageBar`) | none @ 2440d79 (`MPListView.swift` shows page 1 only) |
| `Search/ForumSearchView.swift` (`pagerToolbar`) | `ForumSearchView.swift:395-432` (own glass capsule) |
| `FilteredPosts/FilteredPostsView.swift` (`NextBatchBar`, `FilteredPostsBanner`) | `MessagesView.swift:4728-4740`, `Favorites.swift` (`FavoritePostFilterProgressBanner`) |
| `Smileys/SmileyPickerView.swift`, `Reader/Viewer/ImageViewerView.swift`, `Root/RootTabsView.swift` | none @ 2440d79 (new screens), or toolbar of `MessagesView.swift` |

## UX evolutions (app lots)
GAP rows are written by the docs child of #545 (`ext/francoisgn-docs-545`); this lot lists its divergences here.

| Change | Class | Reason |
|---|---|---|
| List pagers (forum, MP, search) are system bottom-bar items, not a hand-built strip | `b·operator` (2026-11-07) | Legacy pagers were glass too (parity); on iPhone Duo's cover screen the system moves bottom bars to the side, a custom strip cannot. |
| Pager bar is the system's, not legacy's own glass capsule | `b·operator` | HIG Toolbars: [reduce toolbar backgrounds](https://developer.apple.com/design/human-interface-guidelines/toolbars). |
| Image viewer: black bar background dropped, `ellipsis` instead of `ellipsis.circle`, toast is glass | `b·operator` | HIG Toolbars: "Borders (like outlined circle symbols) aren't necessary". |
| Smiley "notice" capsule is glass | `b·operator` | Floating over scrolling content: [Materials](https://developer.apple.com/design/human-interface-guidelines/materials). |

## Behaviour
View-only. Model logic is unchanged (`TopicListModel`, `MessageListModel`, `ForumSearchModel`, `FilteredPostsModel` untouched). Enabled states and visibility conditions of each pager are the ones of the removed strips, now read in `.toolbar { … }`.

APIs used (verified on the live docs 2026-11-07, see #545): `glassEffect(_:in:)`, `safeAreaBar(edge:…)`, `ToolbarSpacer` (iOS 26.0+). `.buttonStyle(.glassProminent)` compiles on `xcode-27` (CI, a3c1d7b).

## Sites (every one converted or kept)
HIG: [Materials](https://developer.apple.com/design/human-interface-guidelines/materials) ("Don't use Liquid Glass in the content layer"; glass for floating elements), [Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars), [Layout](https://developer.apple.com/design/human-interface-guidelines/layout) (scroll edge effect instead of an opaque fill under controls), [Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons) (one prominent action per view).

| Site | Decision | Reason |
|---|---|---|
| `ImageViewerView` `toolbarBackground` ×2 | converted: removed, `toolbarColorScheme(.dark)` kept | Toolbars |
| `ImageViewerView` toast | converted: `glassEffect(in: .capsule)` | floats over the image |
| `ImageViewerView` "Réessayer" (`borderedProminent`) | **kept** | content of a failed page, not floating |
| `ImageViewerView` `ellipsis.circle` | converted: `ellipsis` | Toolbars |
| `TopicListView` pager | converted: `ToolbarItemGroup(.bottomBar)` via `PagerToolbar` | Duo, glass |
| `MessageListView` pager | converted, same | same |
| `ForumSearchView` pager (first/prev/next/last) | converted, same | same |
| `FilteredPostsView` `NextBatchBar` | converted to `safeAreaBar(edge: .bottom)`, fill dropped, button `.glassProminent` (the one primary action). **Not** a toolbar item (legacy used one) | the bar carries a state line, a hint and a Cancel while it runs; a toolbar item cannot hold them without losing information |
| `TopicListView` top strip (store problem) | converted: `safeAreaBar(edge: .top)`, fill dropped. The sent and failure banners moved to a separate `safeAreaInset(edge: .top)`, like `MessageListView` | Layout |
| `ReaderOfflineSave` top strip (removed, #1948) | converted, same | Layout |
| `FilteredPostsView` top banner (`bar` in rounded rect) | `safeAreaBar(edge: .top)` + `glassEffect(in: .rect(cornerRadius: 10))` | floats over the reader |
| `MessageListView` segment switch | converted: `safeAreaBar(edge: .top)`, fill dropped; superseded by #1013: a clear list row under the large title that scrolls away | Layout |
| `SmileyPickerView` search bar | converted: `safeAreaBar(edge: .bottom)`, fill dropped (a bottom bar, not a top strip as #548 says) | Layout |
| `SmileyPickerView` notice capsule | converted: `glassEffect(in: .capsule)` | floats over the grid |
| Notice cards `TopicSentBanner`, `MessageSentBanner` | **kept** `regularMaterial` | content layer: they push the list down. The failure card kept with them was removed by #1309: a failed load is a row of the list, as legacy |
| Cards of `ReaderReplyFlow`, `ReplyComposerView`, `TopicSearchSheet` | not touched | LOT-186 / LOT-174 |
| Buttons `LoadFailureView:15`, `SmileyPickerView:261`, `ImageUploadView:98,193`, `AccountsView:149` (removed by #1951) | **kept** | content-layer buttons, not floating |
| `RootTabsView` `ellipsis.circle` | converted: `ellipsis` | Toolbars |
| `FormattingToolbar` `.background(.bar)` | **kept** here (LOT-174), then legacy's glass capsule (below, #545) | composer bar |
| `LOT-115` glass buttons dropped without a UXD | reversed for the search pager only through the system bar | operator 2026-11-07 |

Acceptance grep: `.background(.bar)` appears nowhere in the app since #545 (`scripts/parity_guard.json`).

### Legacy's surfaces, 1:1 (#545, 2026-12-24)
Scope « Liquid Glass surfaces as legacy's » (#545, 2026-12-13), every glass use of legacy @ 87fe0d1c compared with the app. Brought back, each citation in `HFRswift/Swift/`:

| Site | Legacy |
|---|---|
| `FormattingToolbar`: a glass capsule, 16 pt from the sides | `AnswerView.swift:942-945, 1056-1062` |
| `ComposerSubjectRow`: the field in a glass rectangle (corner 10) | `AnswerView.swift:914-921` |
| `SmileySearchBar`: the field in a glass rectangle (corner 10), the way back a glass circle | `AnswerView.swift:2183-2213, 1763-1779` |
| `smileyChip()`: suggested searches and keywords in glass capsules | `AnswerView.swift:2154-2171, 2553-2566, 1786-1788` |
| `AccountMenuButton`: the avatar, or the person placeholder, on a glass circle | `MainToolbar.swift:74-112` |
| `TopicSearchSheet`: the progress panel at a 14-pt corner | `TopicSearchSheetView.swift:165` |
| `glassShadow`: the shadow under toasts, glass panels, the filter banner and the pager | `LiquidGlass.swift:31-44, 70-76` |

Then the sites GAP-222, GAP-223, GAP-226, #1830 and #1177 kept different (operator, 2026-12-24: glass as legacy everywhere):

| Site | Legacy |
|---|---|
| `LoginView`: the glass card (corner 24) with « Valider » on prominent glass | `AddAccountView.swift:27-97` |
| `ForumSearchStatusBanner`: the glass banner (corner 10), « Annuler » on glass | `ForumSearchView.swift:252-259, 362-381` |
| `PollSheet`: the dimmed sheet and the glass panel | `PollView.swift:210-216` |
| `glassSheetBackground`: the smiley panel, the image panel, the profile | `LiquidGlass.swift:20-29`; `AnswerView.swift:2145, 2936`; `MessagesView.swift:5228, 5739, 5946` |
| `ImageUploadView`: « Photos » and « Caméra » (prominent in light), « Insérer », the sizes | `AnswerView.swift:2810-2856, 2909-2913, 3012-3021` |
| `SmileyDetailLayer`, `SmileyDetailCard`: the glass card over the dimmed panel, no longer a pushed page (#1177) | `AnswerView.swift:2106-2142, 2458-2615` |
| `ReaderSmileySheet`: the favourite button | `MessagesView.swift:6177-6191` |
| `UserProfileView`: « MP », « Ajouter WL », « Ajouter BL », and the « Actions » grid | `UserProfileView.swift:692-741, 787-810` |
| `readerProminent`, `PollToolbarButton`: prominent glass with the system's label colour (#1830) | `MessagesView.swift:7371-7403`; `PollView.swift:89-107` |

## Edge cases
- A pager appears only when the old strip did (paged source with content; MP page > 1 or next; search with a previous or next path).
- Dynamic Type XL can overflow a 5-item bottom bar (search): to check on the Mac.

## Fixtures
None (view-only). Existing app tests unchanged.

## Mac check needed
Light, dark, Dynamic Type XL, Reduce Transparency, Increase Contrast; iPhone 18 Pro, iPad, iPhone Duo poses. Check in particular: on iPhone, in Catégories and Favoris, open a topic from a paged list (and a search result in Plus → Recherche): the list's bottom pager must not stay on the reader (own bottom inset, `TopicReaderView.swift:54`) and must come back on return; pagers over the tab bar, the toolbar item "Page N" contrast, the search bar above the keyboard in the smiley picker, glass banner contrast over the reader.

## Intentional differences from legacy
See "UX evolutions".

## Learnings
- A toolbar item cannot carry multi-line state: keep `safeAreaBar` for bars with text beyond a button.
