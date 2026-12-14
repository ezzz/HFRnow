import CoreGraphics

/// The gap between a floating control and what it sits next to (operator decision of 2026-11-16 on #820): the reader's page
/// ends this far above its floating bottom bar.
enum FloatingSpacing {
    /// The gap, in points (CSS pixels in the reader's page at zoom 1).
    static let gap: CGFloat = 8
}
