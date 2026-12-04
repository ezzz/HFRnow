import CoreGraphics
@testable import SwiftHFR
import SwiftUI

/// The screens of `NoelFirShotTests` as measured on the iOS 27.2 simulator (#1652), for `NoelFirTests`: the geometry each screen
/// reports (`NoelFirAnchors.reports`: its safe-area frame and the insets beyond it) and the frames of the controls along its
/// bottom (bar buttons, tab buttons and their platter, the page bubble), in window points. The Duo's inner screen and the iPad
/// are windows of those sizes on an iPhone 18 Pro simulator, with its 62 pt top and 34 pt bottom insets.
nonisolated enum NoelFirMeasurements {
    static let all: [NoelFirTests.Measured] = [
        phoneList, phoneReader, padReader, nativePadReader, duoInnerPortraitReader, duoInnerLandscapeReader, duoCoverList,
        duoCoverReader
    ]

    private static func screen(_ frame: CGRect, bottom: CGFloat, trailing: CGFloat = 0) -> NoelFirAnchor.Screen {
        NoelFirAnchor.Screen(frame: frame, insets: EdgeInsets(top: frame.minY, leading: 0, bottom: bottom, trailing: trailing))
    }

    /// iPhone 18 Pro, Favoris: the floating tab bar (platter x 21-381, y 791-853; « Plus » at x 282-377).
    static let phoneList = NoelFirTests.Measured(
        name: "iPhone 18 Pro list", role: .list, window: CGSize(width: 402, height: 874),
        screen: screen(CGRect(x: 0, y: 116, width: 402, height: 675), bottom: 83),
        controls: [
            CGRect(x: 25, y: 795, width: 95, height: 54), CGRect(x: 110, y: 795, width: 95, height: 54),
            CGRect(x: 196, y: 795, width: 95, height: 54), CGRect(x: 282, y: 795, width: 95, height: 54),
            CGRect(x: 21, y: 791, width: 360, height: 62)
        ],
        glassTop: 791,
        trailingTab: CGRect(x: 282, y: 795, width: 95, height: 54)
    )

    /// iPhone 18 Pro, the reader at the end of a page, a reply form on it: ‹, ›, refresh (x 213-252), reply (x 266-309) and the
    /// « … » that took the « N / M » bubble (x 331-369): the bar is full, so the reply is not its trailing item here and the fir
    /// stands above it (no reply check).
    static let phoneReader = NoelFirTests.Measured(
        name: "iPhone 18 Pro reader, page end", role: .readerBottomBar, window: CGSize(width: 402, height: 874),
        screen: screen(CGRect(x: 0, y: 116, width: 402, height: 672), bottom: 86),
        controls: [
            CGRect(x: 33, y: 803, width: 38, height: 38), CGRect(x: 93, y: 803, width: 38, height: 38),
            CGRect(x: 213, y: 803, width: 39, height: 38), CGRect(x: 266, y: 803, width: 43, height: 38),
            CGRect(x: 331, y: 803, width: 38, height: 38)
        ],
        glassTop: 798
    )

    /// iPad (820 x 1180), the reader in the detail column beside the list, at the end of a page: ‹, ›, the bubble, refresh and
    /// reply (x 744-786, the trailing item).
    static let padReader = NoelFirTests.Measured(
        name: "iPad reader", role: .readerBottomBar, window: CGSize(width: 820, height: 1180),
        screen: screen(CGRect(x: 372, y: 116, width: 448, height: 978), bottom: 86),
        controls: [
            CGRect(x: 387, y: 1109, width: 38, height: 38), CGRect(x: 447, y: 1109, width: 38, height: 38),
            CGRect(x: 526, y: 1110, width: 121, height: 36), CGRect(x: 691, y: 1109, width: 39, height: 38),
            CGRect(x: 744, y: 1109, width: 42, height: 38)
        ],
        glassTop: 1104,
        reply: CGRect(x: 744, y: 1109, width: 42, height: 38)
    )

    /// iPad Pro 11" (M5) simulator, its own 834 x 1210 window: the reader beside the list, its bar's margins 14 pt (reply x 779-820);
    /// the glass top is taken 5 pt above the buttons, as measured on the iPhone (798 against 803).
    static let nativePadReader = NoelFirTests.Measured(
        name: "iPad Pro 11 reader", role: .readerBottomBar, window: CGSize(width: 834, height: 1210),
        screen: screen(CGRect(x: 381, y: 86, width: 453, height: 1050), bottom: 74),
        controls: [
            CGRect(x: 395, y: 1150, width: 36, height: 36), CGRect(x: 451, y: 1150, width: 36, height: 36),
            CGRect(x: 545, y: 1150, width: 124, height: 36), CGRect(x: 726, y: 1150, width: 37, height: 36),
            CGRect(x: 779, y: 1150, width: 41, height: 36)
        ],
        glassTop: 1145,
        reply: CGRect(x: 779, y: 1150, width: 41, height: 36),
        pad: true
    )

    /// The Duo's inner screen in portrait (1004 x 1427): the topic alone, its bottom bar at the end of a page, reply x 928-970.
    static let duoInnerPortraitReader = NoelFirTests.Measured(
        name: "Duo inner portrait reader", role: .readerBottomBar, window: CGSize(width: 1004, height: 1427),
        screen: screen(CGRect(x: 0, y: 116, width: 1004, height: 1225), bottom: 86),
        controls: [
            CGRect(x: 33, y: 1356, width: 38, height: 38), CGRect(x: 93, y: 1356, width: 38, height: 38),
            CGRect(x: 441, y: 1357, width: 122, height: 36), CGRect(x: 875, y: 1356, width: 39, height: 38),
            CGRect(x: 928, y: 1356, width: 42, height: 38)
        ],
        glassTop: 1351,
        reply: CGRect(x: 928, y: 1356, width: 42, height: 38)
    )

    /// The Duo's inner screen in landscape (890 x 626): the list beside the reader, whose controls are in the side column; the
    /// emulated window leaves its buttons at the bottom of the reader's column.
    static let duoInnerLandscapeReader = NoelFirTests.Measured(
        name: "Duo inner landscape reader", role: .readerRail, window: CGSize(width: 890, height: 626),
        screen: screen(CGRect(x: 381, y: 116, width: 509, height: 372), bottom: 138),
        controls: [
            CGRect(x: 396, y: 555, width: 38, height: 38), CGRect(x: 448, y: 555, width: 38, height: 38),
            CGRect(x: 819, y: 555, width: 38, height: 38)
        ]
    )

    /// The Duo's cover screen (466 x 678, the Duo simulator's own): the tab bar in the side column on the right (x 394-466).
    static let duoCoverList = NoelFirTests.Measured(
        name: "Duo cover list", role: .list, window: CGSize(width: 466, height: 678),
        screen: screen(CGRect(x: 0, y: 82, width: 382, height: 562), bottom: 34, trailing: 84),
        controls: [
            CGRect(x: 396, y: 444, width: 44, height: 58), CGRect(x: 396, y: 494, width: 44, height: 58),
            CGRect(x: 396, y: 544, width: 44, height: 58), CGRect(x: 396, y: 594, width: 44, height: 58)
        ]
    )

    /// The Duo's cover screen, the reader: its controls in the side column (x 399-437), the page bubble's strip at the bottom.
    static let duoCoverReader = NoelFirTests.Measured(
        name: "Duo cover reader", role: .readerRail, window: CGSize(width: 466, height: 678),
        screen: screen(CGRect(x: 0, y: 82, width: 382, height: 510), bottom: 86, trailing: 84),
        controls: [
            CGRect(x: 399, y: 559, width: 38, height: 38), CGRect(x: 399, y: 611, width: 38, height: 38),
            CGRect(x: 420, y: 447, width: 44, height: 58), CGRect(x: 420, y: 597, width: 44, height: 58)
        ]
    )
}
