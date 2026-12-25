# LOT-109 — Image viewer

Issue [#200](https://github.com/ezzz/HFRnow/issues/200), feature [#158](https://github.com/ezzz/HFRnow/issues/158). Found by Bybifok (moust4ki), credit kept.

## Legacy counterpart
Repository <https://github.com/ezzz/HFRnow> at `2440d79`.

| Legacy | Replaced by |
|---|---|
| `HFRswift/Swift/MessagesView.swift:5643-5746` (`FullScreenPhotoViewer`: black, close button, drag to dismiss) | `ImageViewerView` (`App/SwiftHFR/Reader/Viewer/`) |
| `:5790-…` (`ZoomableRemoteAnimatedImageView`, max zoom 7.5) | `ZoomableImage` / `ZoomScrollView` |
| `Classes/SimplePhotoViewController.m` (older ObjC viewer: zoom to 4, double tap) | same |
| `:2430-2490` (`MessageImagePhotoLibrarySaver`, add-only Photos access) | `PhotoLibrarySaver` |
| `:1240-1275` (context menu: open, "Save to Photos", "Copier le lien") | the reader's long-press link menu (LOT-137) |
| `:3298-3312`, `:2202-2215` (`normalizeImageViewerURL`) | `ImageHostTable.fullSizeURL` (LOT-056) via `ImageGallery` |
| `:5748-5762` (`PhotoViewerNetworkRequestFactory`, `Referer` for `reho.st`) | `ReaderImageFetcher.image(at:allowsThirdParty:hostTable:)` |

**Legacy at `2fe43da3`** (catch-up of #655): the viewer opens the linked full image of a small `img3.super-h.fr` thumbnail (`c4172b4e`, see LOT-056: parity on the captured shapes through `ImageHostTable.fullSizeURL`), and renders SVG images (`9f15513d`, `isSVG`, `HFRswift/Swift/MessagesView.swift:6600, 6677` @ `2fe43da3`): SVG is ported since [#678](https://github.com/ezzz/HFRnow/issues/678) (below).

## Behaviour
- `reader.js` posts `image` (`urls`: the original `src` of the loaded `img.hfrplusimg`, `index`) on a tap; `ReaderBridgeMessage.image` decodes it whole or not at all (entry that is not a string, index outside the list, more than 5 000 entries: rejected).
- `ReaderWebController.openViewer` picks the tapped picture with `ImageGallery.build`: policy C and the consent set decide, not the page. `TopicReaderView` presents `ImageViewerView` full screen, on that one picture, as legacy (`FullScreenPhotoViewer(url:)`, `MessagesView.swift:6660-6760` @ 87fe0d1c).
- `ImageViewerModel` (`@Observable @MainActor`) holds the download state, falls back to the thumbnail, and retries through `ImageViewerServices.load` (stubbed in tests). The filtered posts are the reader (#2031), so the same viewer.
- Closing, as legacy (#1927; `FullScreenPhotoViewer`, `MessagesView.swift:6661-6770`, and `handleDismissPan`, `:7305-7323` @ 87fe0d1c): a swipe down moves the picture and fades the black, down to 65 %; past 140 pt, or faster than 900 pt/s on the picture, it closes the viewer, else the picture springs back. A zoomed picture pans instead. A tap on the picture or the background shows or hides the round « Fermer » button, hidden at opening and always there after a failed load. Escape on a hardware keyboard closes the viewer at any time. No bar; the status bar is hidden. The rules are `ViewerChrome`.
- **SVG** (#678; `PhotoViewerImageFormat.isSVG` and `display(svgData:)`, `MessagesView.swift:6788-6801, 7075-7120` @ 87fe0d1c): an image served as `image/svg+xml`, or whose first bytes are an SVG's, is drawn by WebKit (`ViewerSVG`, `ViewerSVGWebView`): the fitted `<img>` of a black page, pinched up to 7.5x. The web view takes the taps and the swipes, so « Fermer » is always shown, as legacy. A file WebKit cannot load is a failed load.
- **SVG** (#678; `PhotoViewerImageFormat.isSVG` and `display(svgData:)`, `MessagesView.swift:6788-6801, 7075-7120` @ 87fe0d1c): an image served as `image/svg+xml`, or whose first bytes are an SVG's, is drawn by WebKit (`ViewerSVG`, `ViewerSVGWebView`): the fitted `<img>` of a black page, pinched up to 7.5x. The web view takes the taps and the swipes, so « Fermer » is always shown, as legacy. A page that does not load, or whose process ends, is a failed load; a file broken inside is a black picture, as legacy.
- The viewer has no menu: saving and copying an image link are the long-press link menu's (LOT-137), as legacy. Paging between the page's pictures, the « Partager », « Enregistrer dans Photos » and « Copier le lien » menu and its feedback line went with #1938 (parity reset #1911).

## Intentional differences from legacy
1. Downloads go through the cookie-less client with redirect-by-redirect policy (legacy: `URLSession.shared`, default cookies and redirects).
2. « Fermer » is also shown while VoiceOver runs, which has no swipe down, and a failed load offers « Réessayer ».
3. Animated images are still in this lot (pending Mac check).

## Decoding
An SVG is untrusted content and is never decoded in the app or opened as a document: it is the base64 `data:` source of an `<img>`, which WebKit draws without running its scripts, loading its external resources or following its links. Around it: page JavaScript off, an ephemeral data store, a Content Security Policy that allows `data:` images and inline style only, and every navigation but the page's own refused. Its download is the bitmap's: cookie-less client, policy C on every hop, `image/*` type, 15 MB. A server that sends an SVG with a non-image type (`text/plain`) is refused, where legacy sniffed it.

For a bitmap, the viewer decodes in the app, not in WebKit's process: `ViewerImageCheck` refuses bytes that are not an image or that claim more than 100 million pixels, and the bitmap is sampled to 4096 px on its longest side.

## Tests (`App/SwiftHFRTests/Reader/`)
`ImageViewerCheckTests`, a real-`WKWebView` test of the `reader.js` tap (the tapped picture opens), `ImageGalleryTests`, `ImageViewerModelTests`, `ViewerChromeTests` (swipe, fade, close button), `ViewerSVGTests` and `ViewerSVGWebTests` (detection, page and policy, download, a synthetic SVG drawn, its script stopped by the configuration and by the policy each alone, no other navigation), `ReaderImageViewerBridgeTests` (decoder, controller filtering by consent, `Referer` per host and per hop).

## Pending capture / Mac check
Capture #134 is reviewed (#328): a real `reho.st` image answers 403 without `Referer` and 200 `image/jpeg` with `Referer: https://forum.hardware.fr/` (`T30`-`T33`, `https` and `http`, no redirect). The viewer's full-resolution fetch now sends that value (legacy sent no trailing slash, seen working only on a path naming no file, `T24`); `ReaderImageFetcherTests.theViewerFetchSendsTheRefererTheCaptureRequires` runs on the metas and fails with the no-slash value. Not observed: `https://reho.st/self/<hash>.jpg` (the app upgrades `http` to `https`; `https` was captured on `/preview/self/` only). Device look and behaviour: see the PR's "Mac check needed".
