import UIKit

extension ReaderWebController {
    /// Callbacks to the reader screen.
    struct Events {
        /// The document `token` reached DOMContentLoaded and its images were routed.
        var ready: @MainActor (Int) -> Void = { _ in }
        /// The document `token` could not be shown: its navigation failed twice (issue #566).
        var failed: @MainActor (Int) -> Void = { _ in }
        /// The user tapped a link.
        var link: @MainActor (URL) -> Void = { _ in }
        /// The user tapped the placeholder of video `index` of message `post` in document `token`.
        var video: @MainActor (_ post: Int, _ index: Int, _ token: Int) -> Void = { _, _, _ in }
        /// Scrolling paused with message `post` topmost in document `token` (LOT-111, recorded as the reading position).
        var position: @MainActor (_ post: Int, _ token: Int) -> Void = { _, _ in }
        /// The user tapped the menu button or the author of message `post` in document `token`; `anchor` is the button's
        /// rectangle in the web view's own coordinates (nil when the page gave none).
        var menu: @MainActor (_ post: Int, _ source: MessageMenuSource, _ anchor: CGRect?, _ token: Int) -> Void = { _, _, _, _ in }
        /// The user chose "Citer extrait" or "Citer gras" over `text`, selected in message `post` of document `token` (LOT-086).
        var quote: @MainActor (_ post: Int, _ text: String, _ bold: Bool, _ token: Int) -> Void = { _, _, _, _ in }
        /// The user tapped a posted picture; `images` are those the viewer may show (policy C applied here), opened on `index`.
        var image: @MainActor (_ images: [GalleryImage], _ index: Int, _ token: Int) -> Void = { _, _, _ in }
        /// The user tapped a picture inside a link that is not an image (#912): the app routes it, asking first when it leaves the app.
        var pictureLink: @MainActor (URL) -> Void = { _ in }
        /// The user tapped a personal smiley of document `token` (#1682); the controller already checked the claims.
        var smiley: @MainActor (_ smiley: PickerSmiley, _ token: Int) -> Void = { _, _ in }
        /// A short sentence for the reader's feedback line (the result of "Enregistrer dans Photos", #615).
        var notice: @MainActor (_ text: String) -> Void = { _ in }
        /// The reader left the screen: its web view left its window after SwiftUI's `onDisappear`, or no window came within
        /// `leaveGrace` of one that preceded it (`+Presence`, #750, #1590).
        var left: @MainActor () -> Void = {}
        /// The stopped reader is on screen again: its web view entered a window with no `onAppear` to say so (issue #750); also
        /// a never-stopped reader whose deferred leave a window cancelled (#1590).
        var returned: @MainActor () -> Void = {}
        /// The end of document `token` came on screen (true) or left it (false): the end-of-page bar (#820).
        var pageEnd: @MainActor (_ atEnd: Bool, _ token: Int) -> Void = { _, _ in }
        /// The user pulled past an end of document `token` until the icon was full: a refresh (#820, #1207).
        var pulled: @MainActor (_ edge: PullEdge, _ token: Int) -> Void = { _, _ in }
        /// How far, as the icons' scales (0 to 1), the page is pulled past its top and end (#1207); 0 at rest and under a composer.
        var pullProgress: @MainActor (_ top: CGFloat, _ bottom: CGFloat, _ token: Int) -> Void = { _, _, _ in }
    }

    /// A tap that opens something outside the page: a video (`openVideo`) or a personal smiley's sheet (#1682). The smiley's `alt`
    /// and `src` are claims: only a personal smiley of the forum's image host opens the sheet.
    func openTapped(_ message: ReaderBridgeMessage, token: Int) {
        guard case .smiley(let code, let src) = message else { return openVideo(message, token: token) }
        if let smiley = ReaderSmileyTap.checked(code: code, src: src) { events.smiley(smiley, token) }
    }

    /// `reader.js` says whether the page's end is on screen (#820); the page gets no answer.
    func pageEndReported(_ atEnd: Bool, token: Int) -> Any? {
        events.pageEnd(atEnd, token)
        return nil
    }

    /// The pull watcher saw a pull past an end: reported for the document on screen, never under an open composer (#653).
    func pulledPastEnd(_ edge: PullEdge) {
        guard let document, !ignoresPageTaps else { return }
        events.pulled(edge, document.token)
    }

    /// The pulls grew or shrank: the icons' scales for the document on screen; none under an open composer (#653).
    func pullProgressChanged(top: CGFloat, bottom: CGFloat) {
        guard let document else { return }
        events.pullProgress(ignoresPageTaps ? 0 : top, ignoresPageTaps ? 0 : bottom, document.token)
    }
}
