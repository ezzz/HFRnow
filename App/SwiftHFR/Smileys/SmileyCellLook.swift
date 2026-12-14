import SwiftUI
import UIKit

// Port of HFRswift/Swift/AnswerView.swift (SmileyGridCell :2619-2631) @ 87fe0d1c. Differences (#1683, operator decision of
// 2026-12-07): legacy draws a cell on `themePalette.tertiaryBackgroundColor` (:2629); here the cells sit on the grouped background,
// with an edge under Increase Contrast.
/// What the smiley picker's cells are drawn with, and what they sit on: a cell on the system's elevated card (white on the
/// grouped background in light, the system's dark grey in dark), and an edge where the system asks for more (Increase Contrast).
/// Pure: every colour is a dynamic `UIColor`, resolved by the trait collection that draws it.
struct SmileyCellLook {
    /// The fill of a cell.
    let fill: UIColor
    /// What the cells sit on: the grouped background, which the picker paints itself.
    let page: UIColor
    /// The 1 pt edge of a cell; nil in the standard contrast. With Increase Contrast it holds 3:1 on the page (WCAG 1.4.11): the
    /// system's gray (its high-contrast variant).
    let edge: UIColor?

    /// The look in `contrast`.
    static func resolve(contrast: ColorSchemeContrast) -> SmileyCellLook {
        SmileyCellLook(
            fill: .secondarySystemGroupedBackground, page: .systemGroupedBackground,
            edge: contrast == .increased ? UIColor.systemGray : nil
        )
    }
}
