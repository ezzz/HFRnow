# Illustration tooling (themes)

Generators that produced [`docs/assets/themes/`](../../docs/assets/themes/README.md) on 2026-10-28, kept so the lots can redraw a subject in the same style (style 1, « digital sketching », [THEMES.md](../../docs/THEMES.md) §4).

| File | Role |
|---|---|
| `art.py`, `build.py` | illustration library, board builder (headless Chrome): `theme-legacy`, `da-styles`, `da-closeup` |
| `contrast.py`, `contrast-report.txt` | WCAG contrast check of the token draft |
| `px.swift`, `cc.swift` | pixel and colour sampling helpers |
| `da2.py` | art-direction candidates (the `da-styles` and `da-closeup` boards) |

`style-charter.jpg` and `blender-closeup.jpg` are Blender renders whose scripts are not in this repository: scripts using Blender's Python API must be published under a GPL-compatible licence ([blender.org/about/license](https://www.blender.org/about/license/), read 2026-11-10) and this repository is PolyForm Noncommercial (operator, 2026-11-10). As committed, the scripts here expect the design session's folder layout (`tokens/`, `boards/`): adapt the paths first. The app ships rendered PNG or PDF only.
