import CoreGraphics
import SwiftUI

/// The size of one composer tool, from one source for the control row's tools and the top bar's close, drafts and send buttons
/// (#1126): the cell is the drawn cell (its hit region is at least the HIG's 44 pt, `ComposerControlRow.hitCell`), the diameter the
/// round shape drawn in it (the whole cell), the glyph its symbol's point size and `glyphWeight` its weight.
struct ComposerToolSize: Equatable {
    /// The cell's side.
    let cell: CGFloat
    /// The circle's diameter: the whole cell.
    let diameter: CGFloat
    /// The symbol's point size.
    let glyph: CGFloat

    /// The symbol's weight.
    static let glyphWeight: Font.Weight = .medium

    init(metrics: ComposerBarMetrics) {
        cell = metrics.cellSize
        diameter = cell
        glyph = metrics.glyphSize
    }
}
