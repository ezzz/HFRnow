import SwiftUI
import UIKit

// Port of HFRswift/Swift/AnswerView.swift (SmileyGridCell :2619-2631) @ 87fe0d1c: a cell on `tertiaryBackgroundColor` (:2629), over
// the sheet's own background (#545, which reverses the grouped page of #1683). Difference: an edge under Increase Contrast.
/// What the smiley picker's cells are drawn with. Pure: every colour is a dynamic `UIColor`, resolved by the trait collection that
/// draws it.
struct SmileyCellLook {
    /// The fill of a cell.
    let fill: UIColor
    /// The 1 pt edge of a cell; nil in the standard contrast. With Increase Contrast, the system's gray (its high-contrast variant).
    let edge: UIColor?

    /// The look in `contrast`.
    static func resolve(contrast: ColorSchemeContrast) -> SmileyCellLook {
        SmileyCellLook(fill: .tertiarySystemBackground, edge: contrast == .increased ? .systemGray : nil)
    }
}
