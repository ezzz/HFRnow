import UIKit

extension ReaderWebController {
    /// Callbacks to the reader screen.
    struct Events {
        /// The document `token` reached DOMContentLoaded and its images were routed.
        var ready: @MainActor (Int) -> Void = { _ in }
        /// Every picture of the document `token` has loaded or failed, or their 10 s are over: the spinner beside the title ends (#2030).
        var loaded: @MainActor (Int) -> Void = { _ in }
        /// The document `token` could not be shown: its navigation failed twice (issue #566).
        var failed: @MainActor (Int) -> Void = { _ in }
        /// The user tapped a link.
        var link: @MainActor (URL) -> Void = { _ in }
        /// Scrolling paused with message `post` topmost in document `token` (LOT-111; ends `WebKitResetWatch`).
        var position: @MainActor (_ post: Int, _ token: Int) -> Void = { _, _ in }
        /// The user tapped the menu button or the author of message `post` in document `token`; `anchor` is the button's
        /// rectangle in the web view's own coordinates (nil when the page gave none).
        var menu: @MainActor (_ post: Int, _ source: MessageMenuSource, _ anchor: CGRect?, _ token: Int) -> Void = { _, _, _, _ in }
        /// The user chose "Citer extrait" or "Citer gras" over `text`, selected in message `post` of document `token` (LOT-086).
        var quote: @MainActor (_ post: Int, _ text: String, _ bold: Bool, _ token: Int) -> Void = { _, _, _, _ in }
        /// The user tapped a posted picture; `image` is the one the viewer may show (policy C applied here).
        var image: @MainActor (_ image: GalleryImage, _ token: Int) -> Void = { _, _ in }
        /// The user tapped a personal smiley of document `token` (#1682); the controller already checked the claims.
        var smiley: @MainActor (_ smiley: PickerSmiley, _ token: Int) -> Void = { _, _ in }
        /// A short sentence for the reader's feedback line (the result of "Enregistrer dans Photos", #615).
        var notice: @MainActor (_ text: String) -> Void = { _ in }
        /// The share sheet of a message's link opened or closed over the page (#2031).
        var sharing: @MainActor (_ isOpen: Bool) -> Void = { _ in }
        /// The reader left the screen: its web view left its window after SwiftUI's `onDisappear`, or no window came within
        /// `leaveGrace` of one that preceded it (`+Presence`, #750, #1590).
        var left: @MainActor () -> Void = {}
        /// The stopped reader is on screen again: its web view entered a window with no `onAppear` to say so (issue #750); also
        /// a never-stopped reader whose deferred leave a window cancelled (#1590).
        var returned: @MainActor () -> Void = {}
        /// The end of document `token` came on screen (true) or left it (false): the end-of-page bar (#820).
        var pageEnd: @MainActor (_ atEnd: Bool, _ token: Int) -> Void = { _, _ in }
    }

    /// A tap that opens something outside the page: a personal smiley's sheet (#1682). The smiley's `alt` and `src` are claims:
    /// only a personal smiley of the forum's image host opens the sheet.
    func openTapped(_ message: ReaderBridgeMessage, token: Int) {
        guard case .smiley(let code, let src) = message else { return }
        if let smiley = ReaderSmileyTap.checked(code: code, src: src) { events.smiley(smiley, token) }
    }

    /// A drag now belongs to what is under the finger, not to the page swipe: a block that scrolls sideways (#672), a text
    /// selection (#534).
    var contentOwnsDrag: Bool { touchStartedInScroller || isSelectingText }

    /// `reader.js` says whether the page's end is on screen (#820); the page gets no answer.
    func pageEndReported(_ atEnd: Bool, token: Int) -> Any? {
        events.pageEnd(atEnd, token)
        return nil
    }
}
