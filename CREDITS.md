# Credits

SwiftHFR exists because several generations of community developers built and maintained an iOS app for the HFR forum.
Code and knowledge from these projects are reused with gratitude.

## Lineage

| Project | Repository | Notes |
|---|---|---|
| HFR+ / SuperHFR+ | <https://github.com/FLKone/SuperHFRplus> | Original app by FLKone and contributors |
| HFRnow | <https://github.com/ezzz/HFRnow> | Continuation; introduced the SwiftUI layer reused here |
| SwiftHFR | this repository | Full Swift rewrite |

**App icon.** The main icon art (`App/SwiftHFR/Icon-RedFace3D.icon`) comes unchanged from the legacy HFR+ app (ezzz/HFRnow `master` @ `2440d79`, `SuperHFRplus/Assets/`): credit to FLKone and the HFR+ contributors, and to ezzz and the HFRnow contributors. The alternate icons are credited under [AlternativeIcons](#alternativeicons).

> Maintainers: complete this table with every fork in the chain and the names of their main contributors.

### AlternativeIcons

Alternate app icons, `App/SwiftHFR/Icon-*.icon`. The legacy art lives in `SuperHFRplus/Assets/AlternativeIcons/` (ezzz/HFRnow `master` @ `2440d79`).

| Icon | Source | Credit |
|---|---|---|
| `Icon-RedFace3DBig` | Legacy art, unchanged | FLKone and the HFR+ contributors, ezzz and the HFRnow contributors |
| `Icon-BLUE`, `Icon-WHITE` | Legacy 1024 px image, unchanged, in a one-layer `.icon` | FLKone and the HFR+ contributors, ezzz and the HFRnow contributors |
| `Icon-CLASSIC`, `Icon-CLASSIC-RED`, `Icon-REDFACE`, `Icon-REDFACEBLUE`, `Icon-BETA` | Legacy designs redrawn as SVG for SwiftHFR (the legacy images stop at 180 px), under this repository's licence | Designs by FLKone (`Icon-CLASSIC`, `Icon-REDFACE`, `Icon-BETA`, 2017) and by Bruno / ezzz (`Icon-CLASSIC-RED`, `Icon-REDFACEBLUE`, 2025), in the legacy history |
| `Icon-CLASSIC-BLUE` | Legacy 1024 px image, unchanged (`HFRswift/Swift/Assets.xcassets/Classic-Blue.appiconset`, ezzz/HFRnow `legacy/duo-inner-cover` @ `87fe0d1c`), in a one-layer `.icon` | FLKone and the HFR+ contributors, ezzz and the HFRnow contributors |
| `Icon-ORANGE`, `Icon-BETA-RED`, `Icon-XFACE`, `Icon-XFACE-*` (11 variations), `Icon-HALLOWEEN-JACK`, `Icon-HALLOWEEN-HFR`, `Icon-SPRING`, `Icon-SUMMER`, `Icon-WINTER` | Original art (#731, drawings validated by the operator 2026-11-10): the redface of `Icon-REDFACE` and the legacy Beta drawing (`Icon-BETA`) recoloured, the HFR letters on `orange-hfr`, generic Pride flag and season items; style 1 « digital sketching » ([THEMES.md](docs/THEMES.md) §6); masters in `docs/assets/themes/icons/`, under this repository's licence | The redface and Beta designs are credited on the rows above (FLKone, 2017); the new drawings by Claude Code for the operator |
| `Icon-NOEL-REDFACE`, `Icon-NOEL-HFR` | Original seasonal art (#730, drawing validated by the operator 2026-11-10): the redface of `Icon-REDFACE` (the legacy design above) with a Santa hat, fir tree and gifts; the HFR letters on `orange-hfr` with snow, garland, snowman and gift. Style 1 « digital sketching » ([THEMES.md](docs/THEMES.md) §6), masters in `docs/assets/themes/icons/`, under this repository's licence | The redface design is credited on the row above (FLKone, 2017); the seasonal drawing by Claude Code for the operator |
| `Icon-GLASS-H`, `Icon-GLASS-FACE-RING`, `Icon-GLASS-FACE-DISC` | Icon Composer glass versions (#1409, direction validated by the operator 2026-11-27): the H of `Icon-CLASSIC` and the face of `Icon-REDFACE` (same geometry, split into layers), under this repository's licence | The H and face designs are credited on the rows above (FLKone, 2017); the glass layering by Claude Code for the operator |
| `Icon-GLASS-DEFAULT`, `Icon-GLASS-REDFACE-BLUE`, `Icon-GLASS-BETA`, `Icon-GLASS-XFACE-PRIDE`, `Icon-GLASS-XFACE-GRADIENT-LIGHT`, `Icon-GLASS-XFACE-GRADIENT-DARK`, `Icon-GLASS-XFACE-GOLD-ON-BLACK` | Icon Composer glass versions (#1618, pack v2 decided by the operator 2026-11-28): the layers of `Icon-RedFace3D` unchanged, the face of `Icon-REDFACEBLUE`, the Beta drawing of `Icon-BETA` (strokes thicker) and the X-face masters of `docs/assets/themes/icons/`, split into layers, under this repository's licence | The source art is credited above: `Icon-RedFace3D` under App icon (FLKone and the HFR+ contributors, ezzz and the HFRnow contributors), `Icon-REDFACEBLUE` (Bruno / ezzz, 2025) and `Icon-BETA` (FLKone, 2017) on the SVG row, the X-face drawings on the LOT-190 row; the glass layering by Claude Code for the operator |

**Category icons.** The icons of the Catégories list (`App/SwiftHFR/Assets.xcassets/CategoryIcons/`) are the legacy HFR+ images, unchanged (ezzz/HFRnow `legacy/duo-inner-cover` @ `87fe0d1c`, `SuperHFRplus/Assets/UI/`, `*Filled-40`, `Debian-40`, `cat-apple`): credit to FLKone and the HFR+ contributors, ezzz and the HFRnow contributors; the legacy README and credits page thank [icons8](https://icons8.com/) for its icons.

### Import worker

The construction worker shown while the first-launch import runs (#754, `App/SwiftHFR/Assets.xcassets/ImportWorker*.imageset`). Original drawing in the style 1 « digital sketching » ([THEMES.md](docs/THEMES.md) §6), generated from the committed script `tooling/art/import-worker/make.py` (hand-placed vector shapes, standard library only; no traced, downloaded or existing character), under this repository's licence. Made by Claude Code (Sonnet 5.5) for the operator; the previews are rendered by `tooling/art/import-worker/render.mjs`.

### Seasonal art

The Noël images (LOT-166, `App/SwiftHFR/Assets.xcassets/Noel/`): the sleigh with its reindeer, the star, the gifts, the ornament, the snowflake, the snow pile, the packing elf, and Noël abusé's tree and garland. Original procedural renders made for SwiftHFR on 2026-10-28 from the operator's requests and validated by him on 2026-11-10 ([`docs/assets/themes/`](docs/assets/themes/README.md); no downloaded mesh, texture or image), under this repository's licence; the app's copies are those renders trimmed and scaled by `tooling/art/noel-crossings/derive.swift`, no pixel redrawn (the elf, the tree and the garland, made in a session without a Mac, were trimmed and scaled the same way with PIL; a later run of the script rewrites them).

The Samain images (LOT-191, `App/SwiftHFR/Assets.xcassets/Samain/`): the witch on her broom, the packing witch, the ghost, the bat, the vampire, the lightning, the web, the candelabra, the moon and the two pumpkins. Same origin and licence as the Noël ones (the operator's validated renders of 2026-11-10), trimmed and scaled by `tooling/art/noel-crossings/derive.swift samain` (CoreGraphics, no pixel redrawn).

The 14 July images (LOT-194, `App/SwiftHFR/Assets.xcassets/Fete/`): the bust of Marianne (a generic statue-style bust, not the government's « Marianne » logo) and the three fireworks. Original procedural renders made for SwiftHFR on 2026-10-28 from the operator's requests and validated by him on 2026-11-10 ([`docs/assets/themes/`](docs/assets/themes/README.md); no downloaded mesh, texture or image), under this repository's licence; the app's copies are those renders trimmed and scaled by `tooling/art/fete-nationale/derive.swift`, no pixel redrawn.

### Themes

Spooktober soft and Spooktober abusé (LOT-191, `App/SwiftHFR/Themes/spooktober-soft/`, `App/SwiftHFR/Themes/spooktober-abuse/`): colour tokens from the same draft, soft's adjusted where §3 required. Made by Claude Code (Sonnet 5.5) for the operator, under this repository's licence.

Swift and Rétro 5250 (LOT-192, `App/SwiftHFR/Themes/swift/`, `App/SwiftHFR/Themes/retro-5250/`): colour tokens only, drawn from the operator's token draft of 2026-10-28 (`docs/assets/themes/tokens/themes.json`), adjusted where [THEMES.md](docs/THEMES.md) §3's contrast rules required. No code or asset copied from another app; « 5250 » only evokes the green-screen terminals, no trademark or logo is used. Made by Claude Code (Sonnet 5.5) for the operator, under this repository's licence.

OG clair (LOT-193, `App/SwiftHFR/Themes/og-clair/`): colour tokens only, taken from the colours of the HFR forum's own stylesheet (captured as `R728a`, [HFR-PROTOCOL.md](docs/HFR-PROTOCOL.md) « LOT-193 — Styles »), adjusted where [THEMES.md](docs/THEMES.md) §3 required; credit « d'après le forum HFR (thème web) ». No logo bitmap, image or code of the forum is used. Made by Claude Code (Sonnet 5.5) for the operator, under this repository's licence.

OG gris (LOT-193, `App/SwiftHFR/Themes/og-gris/`): colour tokens only, from the colours of the HFR forum's grey skin stylesheet (captured as `R728c`, [HFR-PROTOCOL.md](docs/HFR-PROTOCOL.md) « LOT-193 — Styles of OG gris »), with the page and rows lightened to an accessible light grey by the operator's decision of 2026-11-28 (#1436); credit « d'après le forum HFR (thème web) ». No logo bitmap, image or code of the forum is used. Made by Claude Code (Sonnet 5.5) for the operator, under this repository's licence.

## Contributors

Everyone who contributed to the projects above, and every contributor listed in this repository's history.

| Contributor | Contribution |
|---|---|
| Bybifok ([`moust4ki`](https://github.com/moust4ki)) | Feature proposals, design boards, protocol findings and prototype [Ultra HFR](https://github.com/moust4ki/ultra-hfr): [FEATURES.md](docs/FEATURES.md), [research/bybifok-proposals.md](docs/research/bybifok-proposals.md), [HFR-PROTOCOL.md §7b](docs/HFR-PROTOCOL.md#7b-reported-by-bybifok-to-verify-with-our-fixtures) |

## Third-party software

| Component | License | Use |
|---|---|---|
| [SwiftSoup](https://github.com/scinfu/SwiftSoup) | MIT | HTML parsing in `HFRParsing` |

The legacy apps also credited Giphy, SDWebImage, ASIHTTPRequest, Objective-C-HTML-Parser, InAppSettingsKit, MBProgressHUD, MKStoreKit, RegexKitLite and icons8. None of them is used by SwiftHFR.
