# App Store visuals (#1381)

The art direction and the composition sources of the App Store screenshots. **State: art direction and templates only.** No capture exists yet (they come from the Debug capture mode, #1826), so no screenshot is here; `art-direction.jpg` shows the iPhone large frames with placeholders. The two creative assets (below) need no capture: their final images are in `creative/`, and `creative-direction.jpg` shows them with the art safe area drawn (written by `--guides`, below).

![The two creative assets with their safe area](creative-direction.jpg)

![The phone frames with placeholders](art-direction.jpg)

## Art direction (language confirmed by the operator, 2026-12-09)

The language of the `:o` social preview (#1380), not the README hero's: an App Store page is a row of small portrait cards, where a flat poster reads better than a perspective scene, and the screenshot itself already is « the app on a phone ».

| Element | Rule |
|---|---|
| Background | Three flat inks in turn: HFR orange `#F2691C`, paper `#F3EEE4`, ink `#16130F`. No gradient, no texture |
| Caption | French, two short lines, Inter 900, tight; the second line (or its key words) in the accent colour. At most about 15 characters per line: `render.js` refuses a line wider than 94 % of the column at any rendered size |
| Kicker | One monospace line above a rule: `02/07 · CATÉGORIES` (`/08` on the wide sizes), and the `:o` signature on the right |
| Screenshot | The whole capture, never cropped (the two picker captures of the panorama share one slab that the seam cuts, see below), in a plain dark slab with rounded corners: no maker's detail (no island, button or lens), no device name |
| Hero card | Card 1 only (`layout: hero`): 13 units of type against 12, each sentence wraps on its own, at most 3 lines a sentence and 5 in all; `render.js` refuses more |
| Panorama | Cards 6 and 7 (`span`, operator 2026-12-09): one dark slab holds both captures side by side and straddles the seam, centred on it, so card 6 shows the theme picker and card 7 the icon picker as the two halves of one object. Each capture stays whole; only the slab around them is cut by the seam, through the gap between the two. Each card keeps its own caption. Drop `span` from `screens.json` to give each card its own slab |
| Tone | The forum's own voice: short, concrete, no superlative. A caption says only what its capture shows and the default build does |

## Screens and captions (operator decisions of 2026-12-09, #1381)

The list is `source/screens.json` (`*word*` = accent colour, `|` = line break). The Mac session takes the captures with the Debug capture mode of #1826 (anonymized fixtures, no network).

| # | Capture | Kicker | Caption |
|---|---|---|---|
| 1 | `01-hero` | Forum HFR | Le forum de 1997, après 30 ans… / l'app en Swift, en 2027. (hero layout; the operator accepted the date as is) |
| 2 | `02-categories` | Catégories | HFR en / Swift natif. |
| 3 | `03-topic` | Lecture | Lisibilité revue, / parité gardée. (« conservée » is too wide for the two-line rule at 12 units; same meaning) |
| 4 | `04-messages` | Messages privés | Ergonomie / repensée. |
| 5 | `05-retro-5250` | Thème Rétro 5250 | Rétro / 5250. (the app shown in that theme) |
| 6 | `06-theme-picker` | Thèmes | Nouveaux / thèmes. (panorama, left) |
| 7 | `07-icon-picker` | Icônes | Nouvelles / icônes. (panorama, right) |
| 8 | `08-large-screen` | Grand écran | Grand écran, / deux colonnes. Only at `ipad-13` and `duo-inner`: a phone in portrait shows one column |

Removed by the operator: the composer card and the offline card (offline reading is not in the app).

## Sizes

From Apple's App Store Connect Help, « Screenshot specifications », read 2026-12-09, values unchanged since 2026-11-27: <https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications/>. Re-read it before the final render: these values are Apple's and change. All five sizes are rendered by default (operator, 2026-12-09).

| Size id (`screens.json`) | Pixels (portrait) | Row of Apple's page | Rendered by default |
|---|---|---|---|
| `iphone-large` | 1320 × 2868 | iPhone with Dynamic Island (large display) | yes |
| `iphone-medium` | 1206 × 2622 | iPhone with Dynamic Island (medium display). « Required device sizes »: « iPhone: At least one screenshot for iPhone with Dynamic Island (medium display) » | yes |
| `ipad-13` | 2064 × 2752 | iPad 13" display: « Required if app runs on iPad » (the app target is `TARGETED_DEVICE_FAMILY = "1,2"`, so it applies unless the listing drops iPad) | yes |
| `duo-outer`, `duo-inner` | 1398 × 2034, 2007 × 2853 | iPhone Duo: « Starting in April 2027, screenshots will be required for any app using the iOS 27.1 SDK or later » | yes |

Also from that page: `.jpeg`, `.jpg` or `.png`; at least one and up to 10 screenshots per device size; « Images can't include alpha channels or transparencies » (`render.js` writes opaque RGB PNGs); « you only need to provide screenshots for the highest required resolution. App Store Connect automatically scales them down for smaller device sizes ».

## Creative assets: product page header and search results (iOS and iPadOS 27 and later)

From Apple's App Store Connect Help, « Creative assets specifications », read 2026-12-09: <https://developer.apple.com/help/app-store-connect/reference/app-information/creative-assets-specifications>; announced in « Showcase your apps with new assets on the App Store », 2026-10-05: <https://developer.apple.com/news/?id=ljpl7kyn>. The product page and search pages of developer.apple.com give no size. The pages read for this section do not name an OS version for these placements; « 27 and later » is the operator's brief. Images only for now: the same page lists a video for each placement (5 to 30 seconds), not made.

| Asset id (`screens.json`, `creative`) | Apple's row | Rendered size | Art safe area (centred) |
|---|---|---|---|
| `product-page-header` | 21:9, 3840 × 1646, `.png` only | 3840 × 1646 | 1646 × 661 at (1097, 493) |
| `search-results` | 3:2, 1920 × 1280 to 3840 × 2560, `.jpeg`, `.jpg` or `.png` | 3840 × 2560, the maximum | « Max: 2168 × 1030 at (836, 765) », which is the centred area of the maximum size |

Also from that page: no alpha channel (`render.js` writes opaque RGB PNGs); « keep key artwork within the safe area of each template »; the page names no rule for text beyond that (« key characters and primary talent » in the safe area, atmospheric art across the whole canvas), and links downloadable templates that I did not fetch. The page has a third image row, « Universal asset » (16:9, 5244 × 2950, `.png`, safe area 1402 × 962 at (1921, 660)), a single image for both placements: not made, since the operator asked for the two others; it can be added the same way. Apple says: « Preview assets to confirm key artwork displays within the safe area on all supported devices » (preview tool of App Store Connect): to do with the final files.

**Artwork only, no capture**: the spec asks for artwork, so these are final images, in `creative/`. They carry the hero tagline of card 1, in the same language as the cards (`:o` poster, orange): the headline and the kicker sit inside the safe area (`render.js` stops if text crosses its edge, or a line wraps), and the `:o` mark is split around it, the colon on the left and the `o` on the right, in the auxiliary area only (`render.js` stops if it enters the safe area). `source/creative.html` is the template.

```sh
node render.js product-page-header search-results            # into ../creative/ (committed: artwork only)
node render.js product-page-header search-results --guides   # previews with the safe area drawn, into ../preview/creative/, and, when both assets are rendered, rewrites ../creative-direction.jpg
```

A plain `node render.js` renders the screenshot sizes and these two assets in the same run.

## Captures (Mac session)

One PNG per screen and per size, at the simulator's native resolution, in `source/captures/<size id>/<capture>.png` (for example `source/captures/iphone-large/03-topic.png`).

- The current `dev-swift` build, default theme except screen 5 (screen 5 is the Rétro 5250 theme, screens 6 and 7 the pickers), a test account only.
- Invented or anonymized content: no real member name, avatar, signature or post. A capture is reviewed like a fixture before it is committed ([FIXTURES](../../FIXTURES.md)).
- Status bar cleaned with `xcrun simctl status_bar <device> override` (9:41, full signal and battery; see `xcrun simctl status_bar --help` for the flags).
- The capture's pixel size is the one the simulator gives; the frame adapts to its aspect ratio.

## Render

```sh
cd docs/assets/appstore/source
curl -fo inter.woff2 https://fonts.gstatic.com/s/inter/v20/UcCo3FwrK3iLTcviYwY.woff2                                 # Inter, SIL OFL 1.1
curl -fo jetbrains-mono.woff2 https://fonts.gstatic.com/s/jetbrainsmono/v24/tDbV2o-flEEny0FZhsfKu5WU4xD7OwE.woff2   # JetBrains Mono, SIL OFL 1.1
node render.js                       # the default sizes, into ../<size id>/<capture>.png
node render.js ipad-13 duo-inner     # named sizes
node render.js --allow-placeholders  # previews while captures are missing, into ../preview/ (git-ignored)
node render.js iphone-large --allow-placeholders --sheet   # also rewrites ../art-direction.jpg
```

Node and Playwright with Chromium. If a capture is missing, nothing is written and the run fails with the list. With `--allow-placeholders` the whole run goes to `../preview/<size id>/` with labelled placeholders, so a placeholder never sits where a store image is expected. Images are rendered into a staging folder and replace the previous ones only when the whole run passed, so a failed run changes nothing; each output folder then holds that run only. The run also stops on a caption line too long for a size, on a pair of picker captures too different in aspect ratio for the shared slab to stay inside its card, and on a font that did not load. `frame.html` is the single template (its query parameters are listed at its top). `art-direction.jpg` is the contact sheet of the first size rendered (the first default size when none is named), written by `--sheet`. Today it shows placeholders: when it is rewritten from real captures, update the first paragraph and the image's alt text of this file.

Not checked yet (Mac session): whether simulator captures carry a Display P3 profile. Chromium would convert them to sRGB, and the output PNG carries no colour chunk.

Fonts are downloaded, not committed. Everything else in the frames is drawn in `frame.html`, under this repository's licence; no third-party logo or device artwork.

## Left to do (#1381)

1. The operator approves the captions as fitted (« parité gardée »).
2. The Mac session captures the screens with the capture mode (#1826) and commits them after review.
3. Final render at the sizes the listing needs, checked against Apple's page that day.
4. Handoff to ezzz, recorded on #1381 (link or channel, and date).
