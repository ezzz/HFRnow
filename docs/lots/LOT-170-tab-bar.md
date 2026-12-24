# LOT-170 — Root tab bar Catégories / Favoris / Messages / Plus

- **Module:** App (`App/SwiftHFR/Root/`)
- **Difficulty / model:** medium (Sonnet 5.5 → Opus 5.5)
- **Issue:** [#296](https://github.com/ezzz/HFRnow/issues/296)
- **Depends on:** LOT-080 to 083 (done), LOT-119 (#210, start-screen setting and the tab-bar row)

## Legacy sources
Read-only, `origin/master`: `HFRswift/Swift/Common.swift:25-45` (`RootTabIdentifier`, `AppStartupScreen`), `HFRswift/Swift/MainWindow.swift:1275-1420` (`RootTabView`), `:1353-1355` (`usesSidebarRoot`), `:1698-1725` (tab items and badge), `:2205-2245` (iPad sidebar sections, titles, icons), `HFRswift/Swift/PlusTab.swift:11-60` (Plus menu), `HFRswift/Swift/AppSettingsView.swift:130-138` (favourites tab mode "Drapeaux & Favoris" / "Favoris uniquement", start tab values), `:1365-1376` (`defaultIPadDestination`), `:1305-1311`, `:1744-1755`, `:1876-1891` (iPad Plus entries), `:1509-1512` (app-icon badge).

**Legacy at `2fe43da3`** (catch-up of #655; the `origin/master` lines above are `21173e77`, an ancestor of the reference):
- `138fb986` start-screen setting and iPad sidebar state kept: parity (GAP-002, LOT-119).
- `03e5e225` completes the iPad split: Catégories, Favoris, Messages, Bookmarks and Alertes Qualitay open their topic in the detail column (`IPadSidebarDestination.usesTopicList`, `HFRswift/Swift/MainWindow.swift:1307-1313`, `iPadSidebarRoot` `:1796-1821` @ `2fe43da3`); sections "Forum", "Outils", "Plus", title "Hardware.fr" (`:1824-1851`). This lot kept Bookmarks and Alertes Qualitay in a two-column split; [#685](https://github.com/ezzz/HFRnow/issues/685) (M4) moves them to three columns, with the section titles and "Hardware.fr" (#1089). The Favoris selection bug of #512 is tracked there.
- The split condition is wider: regular in both dimensions, or an iPad in regular width, so the unfolded iPhone Duo gets the split (`usesSidebarRoot`, `:1357-1365`); this lot's iPad-only condition is the `2440d79` one. The Duo part, with the fold / unfold handoff, is LOT-147 (M4, the whole lot, operator 2026-11-09 on #659 and #655).
- `c1e14244` (iOS 27 tab selection drift) is a legacy-only fix (N/A in the #655 sweep).

## Behaviour
- **iPhone, or compact-width iPad (Slide Over):** `TabView` Catégories (`folder.fill`), Favoris (`star.fill`), Messages (`envelope`), Plus (`ellipsis`), in that order. The start tab is the LOT-119 start-screen setting (`HFRswiftStartupScreen`, default Favoris). Each tab owns its navigation (a collapsed `NavigationSplitView` is a stack) and the reader opens inside the tab. `tabbar_minimize_on_scroll` (default on) maps to `tabBarMinimizeBehavior(.onScrollDown / .never)`, refreshed on `UserDefaults.didChangeNotification` (`RootModel.reloadSettings()`), so a change in Réglages shows without a relaunch.
- **Catégories:** the category list only (`ForumListView`, "Drapeaux" and "Favoris" rows removed), then the topic list, then the reader.
- **Favoris:** the favourites list, with a toolbar picker "Favoris / Drapeaux" so the flags stay reachable where legacy lists them (legacy shows "Drapeaux & Favoris" together, mode setting `AppSettingsView.swift:130-131`; the merged mode and the "Favoris uniquement" option belong to LOT-124).
- **Messages:** the private message list of LOT-126, behind `MessagesRootView(model:environment:)` (tab) and `MessagesListColumn(model:)` + `MessageReaderColumn` (iPad content and detail columns, like Favoris); `RootModel.messages` is the one list model both layouts share. The legacy app-icon badge (`MainWindow.swift:1509-1512`) is out of scope. The tab badge is the unread private-message count of the home page (`ForumListPage.unreadPrivateMessages`, LOT-023), hidden when 0, logged out, or when `mp_badge_enabled` is off (legacy `MainWindow.swift:1349`). The home page is loaded at launch whatever the start tab (`RootNavigationView.task`), so the badge does not wait for a visit to Catégories. Legacy read an `nb_mp` counter in defaults; this port reads the page count and does not poll (refresh = pull to refresh on Catégories).
- **Plus:** seven rows in legacy order: Réglages, Rechercher sur le forum, Bookmarks, Alertes Qualitay, Crédits, Charte du forum, Supprimer mon compte. Réglages opens the LOT-119 screen; the others show a placeholder, never a dead row (owning lots: LOT-115, 132, 133, 120 for Crédits and Charte, 157). The settings gear of the sidebar toolbar (LOT-119) is gone. The account menu sits in the Plus and Catégories toolbars. The Alertes Qualitay badge on Plus waits for LOT-133.
- **Regular-width iPad:** a sidebar root replaces the tab bar (legacy `usesSidebarRoot`): sections [Catégories, Favoris, Messages], [Bookmarks, Alertes Qualitay], [Réglages, Rechercher, Crédits, Charte, Supprimer mon compte], in the system's sidebar style with legacy's red counts (#2056). Catégories shows the category list and pushes the topic list in the same column, the reader keeps the detail column; Favoris shows the favourites in the content column. A Plus entry uses a two-column split with the entry in a `NavigationStack` in the detail column (legacy `MainWindow.swift:1305-1311`, `:1744-1755`, `:1876-1891`), except Bookmarks and Alertes Qualitay: three columns since #685 (#1089), the entry in the content column and the topic a row opens in the detail column. On iPad the Plus tab opens Réglages (`defaultIPadDestination`, `:1365-1376`).

## Edge cases
- Selecting another category clears the chosen topic (`NavigationModel`), per tab.
- Deselecting in the sidebar keeps the current destination.
- One selection feeds both layouts (`RootModel.selectedDestination`; `selectedTab` is derived from it, a Plus entry being the Plus tab), so Slide Over or Split View keeps the user where they were. Re-selecting Plus in the tab bar keeps the sidebar's open entry, and the Plus stack shows it (`RootModel.plusEntry`, an optional item, not a typed path, so Réglages > Icône and Thème still push): Back returns to the Plus menu. Leaving the Plus tab and coming back reopens the entry left open, as the other tabs keep their stacks; a screen the entry itself pushed (Réglages > Icône) is not kept, a known limit while those screens are placeholders (LOT-121, LOT-123).
- A new session generation rebuilds the whole root (`RootView.id`), so no account keeps another's badge or lists; the selected destination is kept (`RootView` passes it to `RootModel(initial:)`, legacy `MainWindow.swift:1276-1278`, `:1357-1362`) and the start-screen setting applies to the first creation only.

## Fixtures
None: view-model logic only (`RootModelTests`: tab order, titles, icons; start tab per setting and default; badge count, 0, logged out, setting off; minimize setting and `reloadSettings()`; kept destination across rebuilds; Plus entries, symbols and owning lots; iPad sections, symbols and Plus-to-Réglages mapping).

**Pending capture:** none. Checked in the simulator (launch only, no tap automation available): tab bar on iPhone, start tab from the setting, Dynamic Type accessibility XL on Catégories, iPad Pro 11" portrait (sidebar behind the toggle, as a three-column split does in portrait). Not verified: the "sidebar filter never blocks opening a topic" criterion on iPad (a tapped topic sets the reader's selection; check in the Xcode build), and the home-screen quick actions.

## Intentional differences from legacy
- No `nb_mp` counter: the badge is the home page count, refreshed with the home page.
- Flags reachable by a picker in Favoris instead of the merged list (until LOT-124).
- iPad: Catégories opens topics in a pushed list in the content column (legacy used a forum picker).

iPad columns: saved as legacy since #2036 (two at the first launch, `MainWindow.swift:1336-1342, 1489-1562` @ `87fe0d1c`).

## Follow-ups (not in this lot)
- Home-screen quick actions (Catégories, Favoris, Messages; legacy `SuperHFRplus-Info.plist:235-255`, `HFRplusAppDelegate.m:314`): **dropped on record** (UXD-23, 2026-11-02): they are declared in the legacy Info.plist but the handler is commented out, so they never worked.

## UX evolutions (H.1)
Classification of directive H.1 (2026-11-01): the `H.1` column of [GAP-LEGACY-VS-SWIFT.md](../migration/GAP-LEGACY-VS-SWIFT.md#convergence-classification-h1). The decision of each UXD row (2026-11-02) is in [the decisions table](../migration/GAP-LEGACY-VS-SWIFT.md#ux-decisions-of-2026-11-02). The code names its legacy counterparts in `// Port of …` comments (AGENTS.md §4), added by [#378](https://github.com/ezzz/HFRnow/pull/378).
- GAP-211, 218 sectioned iPad sidebar and Plus opening Réglages come from `master`, not `2440d79` (four plain tabs there): `a·master` / `b`, decided 2026-11-02, **UXD-01** and **UXD-24**.
- GAP-002 start tab: `a·master` (**UXD-01**). GAP-004 MP badge from the home-page count: `a`.
- GAP-007 tab reselect refreshes: not ported, decided 2026-11-02, **UXD-04**. GAP-009 account menu placement: **UXD-03**.

### Decisions of 2026-11-02 (UXD)

Operator decisions on [#379](https://github.com/ezzz/HFRnow/issues/379): every UXD row takes its recommendation. M4 is the validated legacy parity, M5 the evolutions.
- **UXD-01: B.** The start tab, the sectioned iPad sidebar and the default browser come from `master` and count as ezzz's Swift layer (`a·master`), defaults unchanged.
- **UXD-02: A** ([#424](https://github.com/ezzz/HFRnow/issues/424), M1): the tab bar is hidden in the reader. **UXD-03: A** ([#425](https://github.com/ezzz/HFRnow/issues/425), M2): the avatar menu in every list toolbar. **UXD-04: A** ([#426](https://github.com/ezzz/HFRnow/issues/426), M2): reselecting a tab refreshes it, with a haptic.
- **UXD-24:** see LOT-082 (#431).

## Learnings
- `List(selection:)` in a sidebar needs an optional selection on iOS; wrap a non-optional model value in a binding that ignores nil.
