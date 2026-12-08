import HFRModels
import SwiftUI
import UIKit

// Port of HFRswift/Swift/AnswerView.swift (SmileyGridCell :2619-2631) @ 87fe0d1c. Differences (#1683, operator decision of
// 2026-12-07): legacy draws a cell on `themePalette.tertiaryBackgroundColor` (:2629); here the cells sit on a distinct background
// coloured by the theme, with an edge where the colour alone does not tell them apart.
/// What the smiley picker's cells are drawn with, and what they sit on: a cell on the card colour of the look (white on the
/// grouped background in Legacy's light, the system's elevated colour in its dark, « Doux »'s warm card, a theme's `surface`
/// on its `background`), and an edge where the cell would not stand out by its colour alone (a flat theme) or the system asks for
/// more (Increase Contrast). Pure: every colour is a dynamic `UIColor`, resolved by the trait collection that draws it.
struct SmileyCellLook {
    /// The fill of a cell: never white in a dark or coloured theme.
    let fill: UIColor
    /// What the cells sit on: the screen's own fill, or the grouped background where the screen paints none.
    let page: UIColor
    /// Whether the picker fills `page` itself: the screen paints nothing for Legacy in its standard look.
    let paintsPage: Bool
    /// The 1 pt edge of a cell; nil for Legacy and « Doux » in the standard contrast. A theme whose card does not stand out from
    /// its page draws its `groupOutline` (#1456; clear where the card stands out); with Increase Contrast every look draws one that
    /// holds 3:1 on the page (WCAG 1.4.11): the theme's `textSecondary` (4.6:1 or more on every bundled `background`), the system's
    /// gray (its high-contrast variant) for Legacy.
    let edge: UIColor?

    /// The look of `appearance` in `scheme` and `contrast`.
    static func resolve(_ appearance: ThemeAppearance, scheme: ColorScheme, contrast: ColorSchemeContrast) -> SmileyCellLook {
        let increased = contrast == .increased
        let fill: UIColor
        let edge: UIColor?
        if let colors = appearance.listColors {
            fill = colors.row
            // Not the separator: it ignores contrast and is 1.08:1 on Swift light's page. `textSecondary` holds 4.5:1 on `surface`.
            edge = increased ? appearance.themeColor(\.textSecondary) : appearance.groupOutlineColor
        } else {
            // « Doux »'s card in light (the lists' rule, `lightCardFill`, as a UIColor here), the system's elevated card otherwise:
            // white on the grouped background in light, the system's dark grey in dark.
            fill = scheme == .light && appearance.lightListColors != nil
                ? ThemeAppearance.douxRow.uiColor : .secondarySystemGroupedBackground
            edge = increased ? UIColor.systemGray : nil
        }
        return SmileyCellLook(
            fill: fill, page: page(of: appearance, scheme: scheme),
            paintsPage: !appearance.screenFill.paintsLists(in: scheme), edge: edge
        )
    }

    /// The colour the screen shows behind the grid: what `appScreenBackground()` paints (`ScreenFillCarrier` is the other reader of
    /// `screenFill`: keep the two in step), else the grouped background.
    private static func page(of appearance: ThemeAppearance, scheme: ColorScheme) -> UIColor {
        switch appearance.screenFill {
        case .theme: appearance.listColors?.screen ?? .systemGroupedBackground
        case .softLight(let light, let dark): scheme == .light ? light.uiColor : (dark?.uiColor ?? .systemBackground)
        case .darkOnly(let color): scheme == .dark ? color.uiColor : .systemGroupedBackground
        case .system: .systemGroupedBackground
        }
    }
}
