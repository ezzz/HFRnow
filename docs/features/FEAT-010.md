# FEAT-010 — Appearance

- **Issue:** [#154](https://github.com/ezzz/HFRnow/issues/154) · **Proposed by:** Bybifok (credit kept, see [CREDITS.md](../../CREDITS.md))
- **Lots:** [LOT-122](../lots/LOT-122-appearance.md) (darker dark, OLED black, separators; #213; the dark styles removed by #1900, parity reset #1911), LOT-166 (seasonal themes, #256; removed by #1899, parity reset #1911), LOT-180 (accent presets with a live preview, #420), LOT-169 (compact mode, done); the one-line message header is LOT-106

## What and why
The dark theme gets a choice of depth: the colours the app always had, a near-black (#0B0B0C) that is softer than pure black, and pure OLED black. Readers on OLED screens and at night want a darker app; the legacy dark was a fixed #17181A.

## Screens and states
- (Removed by #1900: legacy has no dark style.) Réglages › Thème › **Style du thème sombre**: Standard (default) / Plus sombre / Noir OLED, with a sample of the chosen surfaces (message, quote, accent, separator) drawn in the dark colours whatever the current theme.
- (Removed by #1900, with the style.) Only the dark theme changes. In light mode, every colour is what it was before this lot; **Standard** keeps the reader's palette of that time until #1210 gave it legacy's grey (#2E2F33).
- (Removed by #1900, with the style.) Plus sombre / Noir OLED painted the screen background of every list and form (iPad split-view columns included, and the reader's page, quotes and image placeholders) in #0B0B0C / #000000. Rows and cards keep the system's raised colour.
- The brightness slider (LOT-121) still scales the reader's dark surfaces (on top of the chosen style until #1900); at 0 % they are black.
- (Removed by #1902: #568's derived rule below each message, `--separator-strong`.) Separators: the reader's message rule is legacy's, the header's own 1 px top border in `--color-text2` (`style-liste-light.css:153-160` @ 87fe0d1c); there is no second separator setting. Native list separators are the system's hairline.
- Live: a change applies at once to every screen and to the open reader, no reload.

## HFR facts
None.

## Edge cases
- (Removed by #1900, with the style.) No stored value, or an unknown one, read as Standard; creating the model wrote nothing.
- (Removed by #1900, with the style.) Following iOS ("Automatique") showed the style only while iOS was dark.

## Legacy settings kept
`theme_night_brightness`, `auto_theme`, `theme` and the accent keys keep their meaning. The key this feature added, `theme_dark_style` (device-only: black is a screen property), was removed by #1900: a stored value is left in the store and ignored (ADR 0013, appendix).
