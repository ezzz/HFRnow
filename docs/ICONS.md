# App icons

The app icon is legacy's: the same eight icons, with the same names, in the same picker. This file owns the **icon contract**; the picker's code and the legacy port are specified in [LOT-123](lots/LOT-123-alternate-icons-haptics.md) and not repeated. Themes are in [THEMES.md](THEMES.md).

## 1. Model

- Réglages › Icône is legacy's picker: a text menu (`Picker("Icône", …)`, `HFRswift/Swift/AppSettingsView.swift:411-416` @ `87fe0d1c`) listing the `AppIconOption`s by title, disabled where the system has no alternate icons. A choice calls `setAlternateIconName` (`:221-231`) and is stored under the legacy key `icon` once the system accepted it.
- The options, their raw values, titles, order and alternate icon names are legacy's (`AppSettingsView.swift:33-86`). A stored `icon` value that is no option reads as « Défaut »; it is ignored, never an error.
- Each icon is an Icon Composer file `App/SwiftHFR/Icon-<NAME>.icon`; the alternates are listed in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` in every build configuration. The primary icon is `Icon-RedFace3D` (`ASSETCATALOG_COMPILER_APPICON_NAME`), as in legacy (`SuperHFRplus.xcodeproj/project.pbxproj:6040`). The name lives only in `AppIconOption.alternateIconName`.
- Apple (HIG › App icons, read 2026-10-28, re-read before quoting): alternate icons need their own dark, clear and tinted variants and go through App Review; 1024 px masters; no baked highlights, shadows or bevels (<https://developer.apple.com/design/human-interface-guidelines/app-icons>).

| Name (UI) | Raw value `icon` | Icon file |
|---|---|---|
| Défaut | `superblue` | `Icon-RedFace3D` (primary) |
| Classique Yellow | `classic` | `Icon-CLASSIC` |
| Classique Red | `classic-red` | `Icon-CLASSIC-RED` |
| REDFACE | `redface` | `Icon-REDFACE` |
| REDFACE Blue | `redface-blue` | `Icon-REDFACEBLUE` |
| Beta | `beta` | `Icon-BETA` |
| Blue | `blue` | `Icon-BLUE` |
| White | `white` | `Icon-WHITE` |

## 2. `orange-hfr`

The orange of the forum logo, used as a fill (the OG themes, the « Orange HFR » accent preset), never as text (about 2.4:1 on white). Value: the colour of the logo square and « .FR » of `/img/forum_logo.gif`, **provisional `#F18F18`**: measured on 2026-10-28 by an exact pixel count of that GIF (fetched logged out, not committed), the value the boards and `tokens/themes.json` use; it becomes final once the capture of [#728](https://github.com/ezzz/HFRnow/issues/728) commits the file and confirms it.

## 3. Style rules

1. Readable at 29 pt (Settings) and 60 pt (Home Screen).
2. **One face for all**: the face icons derive from `App/SwiftHFR/Icon-REDFACE.icon/Assets/foreground.svg`, whose proportions match the legacy `SuperHFRplus/Assets/AlternativeIcons/Icon-REDFACE@3x.png` @ `87fe0d1c`. Never stretch it.
3. Flat colours and plain gradients, no baked highlight.
