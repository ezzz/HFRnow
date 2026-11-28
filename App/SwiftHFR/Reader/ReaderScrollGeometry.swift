import CoreGraphics

/// The reader's scroll math with the page under the bars (LOT-186). The web view's content runs under the navigation bar,
/// its banners and the bottom bar; `obscuredTop` is what covers the top of the scroll view. What the reader sees first is the
/// content at the bar's lower edge (the "reading top"), not the content at the scroll view's own top: an offset is kept as
/// that reading top, so a page never reopens shifted by a bar or a banner that appeared meanwhile.
enum ReaderScrollGeometry {
    /// The content position at the lower edge of the top bars, for a scroll view at `offsetY` under `obscuredTop` points.
    static func readingTop(offsetY: CGFloat, obscuredTop: CGFloat) -> CGFloat {
        offsetY + obscuredTop
    }

    /// The offset that shows `readingTop` at the lower edge of `obscuredTop` points of bars, never above the content's top
    /// (an offset below `-obscuredTop` would leave a gap between the bar and the first message).
    static func offsetY(readingTop: CGFloat, obscuredTop: CGFloat) -> CGFloat {
        max(readingTop - obscuredTop, -obscuredTop)
    }

    /// The offset that keeps the same content at the bars' edge when the bars covering the top change from `old` to `new`
    /// points (a banner shown or hidden, the bar's height changing with the size class).
    static func offsetY(keeping offsetY: CGFloat, from old: CGFloat, to new: CGFloat) -> CGFloat {
        Self.offsetY(readingTop: readingTop(offsetY: offsetY, obscuredTop: old), obscuredTop: new)
    }

    /// The offset once the bars over the page change from `old` to `new` (top, bottom). A page shown at its end (within the 2
    /// points `reader.js` counts as the end) whose bottom bars alone change stays at its end (#1419): on the iPhone Duo cover
    /// screen the end-of-page "N / M" went to a bottom bar of its own, 24 points that moved the end off screen, which turned the
    /// end state off, which removed the bar, several times a second. A pull past the end is kept as it is. Anything else keeps
    /// the content at the top bar's edge (`offsetY(keeping:from:to:)`).
    static func offsetY(
        keeping offsetY: CGFloat, from old: (top: CGFloat, bottom: CGFloat), to new: (top: CGFloat, bottom: CGFloat),
        viewportHeight: CGFloat, contentHeight: CGFloat
    ) -> CGFloat {
        let scrolls = contentHeight + old.bottom - viewportHeight > -old.top
        let atEnd = pastEnd(
            offsetY: offsetY, viewportHeight: viewportHeight, contentHeight: contentHeight, insetTop: old.top, insetBottom: old.bottom
        ) >= -2
        guard old.top == new.top, old.bottom != new.bottom, scrolls, atEnd else {
            return Self.offsetY(keeping: offsetY, from: old.top, to: new.top)
        }
        return max(offsetY, contentHeight + new.bottom - viewportHeight)
    }

    /// The page position, in the page's own layout points (what `window.scrollTo` takes), of a `readingTop` measured in the
    /// scroll view's points: the scroll view counts them `zoomScale` times larger after a pinch zoom (issue #587).
    static func layoutY(readingTop: CGFloat, zoomScale: CGFloat) -> CGFloat {
        guard zoomScale.isFinite, zoomScale > 0 else { return readingTop }
        return readingTop / zoomScale
    }

    /// How far, in points, a scroll view at `offsetY` is pulled past the end of its content (zero or less when it is not): the
    /// last offset is the content's end above `insetBottom` points of bars, never above the top (a page shorter than the screen).
    static func pastEnd(
        offsetY: CGFloat, viewportHeight: CGFloat, contentHeight: CGFloat, insetTop: CGFloat, insetBottom: CGFloat
    ) -> CGFloat {
        offsetY - max(contentHeight + insetBottom - viewportHeight, -insetTop)
    }
}
