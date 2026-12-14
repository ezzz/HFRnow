# Themes

How SwiftHFR's theme looks and what governs it. This file owns the **theme contract**: lot specs link here instead of repeating it. App icons are in [ICONS.md](ICONS.md). What already ships is specified elsewhere and not repeated: appearance, accent hue and dark brightness in [LOT-121](lots/LOT-121-theme-parity.md), text size and density in LOT-169.

Source: the operator's requests of 2026-10-28 and the decisions taken that day, then the parity reset (#1911): since #1900 the app has one theme, legacy's. **Reference visuals**: the boards, icons and renders in [`docs/assets/themes/`](assets/themes/README.md), validated by the operator as the latest version (2026-11-10); where this text and a board differ, ask the operator. Items marked *(to confirm)* are rules or wordings not yet decided.

## 1. What the user sees

**Réglages › « Thème »** is legacy's section, inline in the Réglages form, not a screen of its own (#1900; `HFRswift/Swift/AppSettingsView.swift:421-466` @ `87fe0d1c`), with legacy's four rows, labels, ranges and value display:

- « Changement de thème »: « Automatique (iOS) » (the default) or « Manuel » (`auto_theme`, 3 or 0, `:140-143`);
- « Luminosité du thème »: « Clair » (the default) or « Sombre » (`theme`, 0 or 1, `:145-148`), shown only when « Manuel »;
- « Teinte d'accent »: the hue slider, 0 to 1, its value with two decimals (`:437-446`; default 190/360, `:16`), writing both accents;
- « Luminosité du thème sombre »: 0 to 150 %, shown as a percent (`theme_night_brightness`, default 1.0, `:17-18`, `:448-464`).

Legacy puts the section right after « Général » (`body`, `:587-589`); SwiftHFR puts it after « Affichage », the display rows #1686 moved out of « Général ». The sliders apply on release (#1211).

Removed by #1900 (parity reset, #1911): the theme gallery and its screen (Swift, Rétro 5250, OG clair, OG gris), the appearance tiles (#1213), « Style du thème sombre » (Standard / Plus sombre / Noir OLED, LOT-122) and « Style du thème clair » (Blanc / Doux, #1213; already hidden by #1842). Their keys, `theme_id`, `theme_dark_style` and `theme_light_style`, are no longer read: a store an earlier build wrote keeps them, nothing reads them, and the app shows legacy's look whatever they hold. The « OG clair » default of #1663 went with them.

**Apple's position** (read 2026-10-28; re-read before quoting it in a PR): the App Review Guidelines have no Dark Mode rule (<https://developer.apple.com/app-store/review/guidelines/>); the HIG advises against an app-specific appearance setting (<https://developer.apple.com/design/human-interface-guidelines/dark-mode>). SwiftHFR keeps it for legacy parity (LOT-121, operator 2026-10-28): a HIG deviation, not a rejection risk.

## 2. The theme

One theme, legacy's (« par Ezzz »): LOT-121's colours, the hue slider and the dark brightness. Legacy has a light and a dark theme only (`Classes/Constants.h:52-54` @ `87fe0d1c`), no other dark style.

## 3. Legacy's look, to the letter

The rule (operator, 2026-12-09, #1829, #1832): the app looks like ezzz's app at the parity reference (`87fe0d1c`), with that app's preferences. Its reader is legacy's single stylesheet, `SuperHFRplus/Assets/HTML/style-liste-light.css` (the only sheet legacy loads: `Classes/ObjCTopicHTMLRenderer.m:28`, `HFRswift/Swift/MessagesView.swift:1877-1880`), dark mode being legacy's variables on that sheet (`MessageWebLegacyThemeVariables`, `MessagesView.swift:2830-2866`), and the classic / modern switch legacy's own variables (`applyMessageStyleIfNeeded`, `MessagesView.swift:1822-1838`), ported as `reader-legacy.css` over `reader.css` (#1832; folding the two sheets is #1902). The Legacy reader sticks as close as possible to that original CSS: SwiftHFR adds nothing of its own to the look except a parity gap, a system accessibility requirement (Dynamic Type, the text size setting), and an operator-decided difference with its GAP row (today the « Cité N× » pill, GAP-1039, and the link contrast rule, which keeps the reader's links at 4.5:1, GAP-1374). A new difference needs the operator's decision and its GAP row.

- The topic rows' pin and unread-pages capsule take legacy's own colours and metrics even where less readable (pin `Common.swift:894-899`, `:3612-3616`; capsule `:3629-3638`, its colours `:906-915` @ `87fe0d1c`; operator, 2026-12-09, #1848, with the GAP-1848 row for the capsule's departure from #646's 4.5:1). Legacy's white pin and capsule on a selected row (`:3371-3384`) are not ported: legacy draws them over a solid dark fill, SwiftHFR's selected row is a 20 to 30 % accent tint (`ListLook.rowBackground`, #1347, #1679) where white cannot be read, so the selected row keeps the unselected colours (GAP-1848).
- The new-message line is legacy's plain 2 px line (`.separator1`, `style-liste-light.css:134-136`), with no « Nouveau » chip (GAP-807 / GAP-1681); an own post has legacy's own 2 px accent bar (`border-left: 2px solid var(--color-action)`, `:318`, `:611`); the ordinary modern header has no tint (#1829).
- The dark reader page is legacy's grey `#2E2F33` (`style-liste-dark.css:263-266`, #1210) and « Luminosité du thème sombre » scales it, the quotes, the placeholder and the separator; nothing lifts the page above its own value (`ThemeAppearance.readerSurfaces`).
- In dark, « Luminosité du thème sombre » also scales the background, cards and head rows of Catégories, Favoris and the category lists, as legacy's `AppThemePalette` does (floors 0 / 12 / 20, `Common.swift:833-843, 693-730` @ `87fe0d1c`; #1846; Plus, Réglages, Messages, search, Signets and quality alerts have no palette in legacy and stay the system's).
- The smiley picker's cells (#1683) are the system's card on the grouped background, with a 1 pt edge in the system's gray under Increase Contrast, which holds 3:1 on the page.

The reader receives the accents, the dark surfaces at the chosen brightness and the link colours as CSS variables on the root element (`ThemeAppearance.readerScript`, LOT-121). User colours of the reader (`theme_*_color_love`, `_superfavori`) remain user settings.

## 4. Decorations

None. The seasonal decorations (snow, crossing objects, arrival, packing and 14 July overlays, the drawn backdrops and title art) and the theme file's `decorations` key were removed by #1899 (parity reset, #1911): legacy @ `87fe0d1c` draws none (§5).

## 5. Seasons and events

None: the seasonal themes, their scheduler, alerts, « Thèmes de saison » section, toggles and `season.*` / `event.*` keys were removed by #1899 (parity reset, #1911). A store an earlier build wrote keeps those keys; nothing reads them, and and `theme_id` itself is no longer read since #1900. Legacy @ `87fe0d1c` has a Christmas mode in code (`Classes/HFRplusAppDelegate.m:629-657`, `Classes/ThemeManager.m:213-220`), but its window is hard-coded to 24/12/2022–09/01/2023 (`HFRplusAppDelegate.m:635-636`) and outside it the app sets `theme_noel_disabled` and clears `theme_noel_period` at every activation (`:654-656`; also at launch, `:103`, and in `setTheme:`, `:365`), so its Noël cell stays hidden (`Classes/PlusSettingsViewController.m:112-115`): today legacy shows nothing seasonal, and neither does SwiftHFR. A seasonal theme comes back only as an evolution discussed after the beta (#1911).

## 6. Illustration style

One family for every drawing (the app icons, the import worker and whatever comes next), so that a new one matches:

1. Style 1, « digital sketching » (operator's choice, 2026-10-28): flat colour areas, little worked shading (« aplats de couleurs sans ombrage vraiment travaillé », his references: statues); contours as on the boards (`style-charter.jpg`, `blender-closeup.jpg`); the same level of realism for every subject (the Marianne bust is the reference) *(details to confirm with the operator's latest artwork)*.
2. Each family has a small palette, written in its spec; a new family adds its own.
3. Readable at 64 pt; silhouettes still clear on both variants.
4. **Original work only**: no copyrighted character, mascot, font or logo, no downloaded model or texture; generic public symbols only (never the French government's Marianne logo). Say in the PR how the art was made; scripts that make it are committed with it.

**Menus.** The accent never recolours a menu (#897): the icons of every context menu, `Menu` and « ⋯ » item take the label colour (white in dark), whatever the accent, and only a destructive entry is red, icon and label (`menuItemsInLabelColor()`, `destructiveMenuItem()`, `Common/MenuStyle.swift`).

## 7. Layouts to check

A change of the look: iPhone (standard and Pro Max, portrait and landscape), iPad (split view, every column, Stage Manager resize), iPhone Duo inner and outer screens, Dynamic Type XL and AX5, light and dark.

## 8. Submitting a theme

Not open: the theme gallery and the theme files were removed by #1900 (parity reset, #1911). A theme comes back only as an evolution discussed after the beta.
