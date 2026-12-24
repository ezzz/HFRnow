# LOT-085 — Composer formatting toolbar and insertion engine

> **Replaced in part by [#2033](https://github.com/ezzz/HFRnow/issues/2033) (operator, 2026-12-24: as legacy).** The clipboard question is legacy's alert: « Non » / « Oui » for a
> link on a selection, « Sans le presse-papiers » / « Insérer » for a text; the first button inserts the plain tags. No « Annuler »
> and no `[url=XXX]` choice.

- **Module:** App (`App/SwiftHFR/Composer/`)
- **Difficulty / model:** medium (Sonnet 5.5 → Opus)
- **Issue:** [#177](https://github.com/ezzz/HFRnow/issues/177) · **Depends on:** LOT-084 (#176)

As a poster, I want buttons for HFR's BBCode tags, so that I format without typing tags by hand.
Absorbs feedback 'BBCode toolbar' (p. 505), 'link paste helper' (p. 497) and cursor jumps (p. 506).

## Legacy counterpart

`BBCodeTag` (`ReplyComposer.swift:59-97`), `wrapWithBBCode` (`:103-135`), `splitQuote` (`:141-172`) and `insert` (`:176-196`) exist at `2440d79` (GAP-085; quote splitting: GAP-084); `textForEmptySelection`, `wrapSelectionWithURL`, the colours, the toolbar and the clipboard helper are newer: `origin/master` @ 21173e7.

| Legacy | Here |
|---|---|
| `ReplyComposer.swift` `BBCodeTag` (9 tags, labels, symbols) | `BBCodeTag` |
| `ReplyComposer.swift` `ReplyTextInsertionEngine` (`wrapWithBBCode`, `wrapSelectionWithURL`, `splitQuote`, `insert`) | `ReplyTextInsertionEngine` |
| `AnswerView.swift:54-86` @ 21173e7 `ReplyTextColor` (16 colours) | `ReplyTextColor` |
| `AnswerView.swift:1205-1320` @ 21173e7 `performFormatting`, clipboard candidates; `:530-565` alert | `ComposerFormattingModel` + alert in `ReplyComposerView` |
| `AnswerView.swift:1060-1135` @ 21173e7 toolbar and palette | `FormattingToolbar` |

**Legacy at `2fe43da3`** (catch-up of #655): the `21173e7` sources above are ancestors of the reference and still hold for the tags, colours and clipboard helpers. The later bar toggle, the "Lien" clipboard path and the caret fixes of legacy's `UITextView` bridge (`143ea5f0`, `6c0c23f3`, `7844a011`, `12f6c91b`, `c6e59bec`) are mapped in [LOT-174](LOT-174-formatting-toolbar.md) (M4).

## Behaviour (legacy parity)

- Selection: `[tag]sel[/tag]`, caret after. No selection: empty tags, caret between. Colours write `[<hex>]…[/<hex>]`.
- `url` with a selection and an http(s) clipboard URL: question "Utiliser le presse-papiers ?" (« Coller le lien » → `[url=<clip>]sel[/url]`,
  « Insérer sans le presse-papiers » → `[url]sel[/url]`, « Annuler » → nothing; legacy answered Oui / Non and its cancel button inserted the
  tag, #1180). Empty selection and non-blank clipboard text: the same question offering to wrap that text. A clipboard
  content already inserted (same `changeCount`) is not offered again; refusing does not mark it used (legacy).
- `splitQuote` (cursor strictly inside a `[quotemsg=…]` block) is ported and tested; the formatting bar's scissors button calls it since #1707 (legacy button
  is part of the quote lot).

## Differences

- Ranges are clamped in the engine (legacy: in the view). The caret is set from the engine's result after every edit
  (`cursorRevision`) through `TextEditor(text:selection:)`: the editor never jumps to the end.
- Buttons show legacy's letters and symbols since #2055 (`BBCodeTag.glyph`), named for VoiceOver by `BBCodeTag.label`; the colour label is "Couleur <nom>" (legacy adds the hex). Buttons are dimmed and disabled while the composer cannot edit. The caret goes to the end after the draft restore (legacy on appear). GAP-084's quote splitting now points here (engine only).
- Toolbar is a bar under the editor, above the keyboard, not the legacy floating capsule: layout only, no behaviour change.
- `insert` (smiley codes) is in the engine and model, not wired to a button here.

## Pending

Hand check on simulator/device (caret after each tag, palette, clipboard questions, Dynamic Type XL, dark mode).
