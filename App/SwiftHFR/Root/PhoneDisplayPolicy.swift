import Foundation
import SwiftUI

// Port of HFRswift/Swift/PhoneDisplayPolicy.swift (PhoneDisplayKind, WindowShape, PhoneDisplayPolicy, `:1-70, 85-89`) and
// HFRswift/Swift/Common.swift (`hfrPhoneDisplayKind`, `:351-360`) @ 87fe0d1c. Differences: `usesInlineRootTitle` (`:72-83`) is not
// ported, SwiftHFR does not hang (#681, #1083); the kind is measured by `RootLayout`, which outlives a fold (GAP-713, LOT-147).
/// Which iPhone display the scene is on, as far as the iPhone Duo cover-screen rules care.
enum PhoneDisplayKind: Equatable, Sendable {
    /// An iPad, or a regular iPhone: no Duo rule applies.
    case other
    /// The iPhone Duo unfolded (inner display): `.phone` idiom, regular in both dimensions, the split root.
    case duoInner
    /// The iPhone Duo folded (cover display): `.phone` idiom, compact width, the tab bar root.
    case duoCover
}

/// The window's orientation and side inset, read in one geometry pass so they never disagree mid-rotation.
struct WindowShape: Equatable, Sendable {
    /// The window is taller than wide.
    var isPortrait = false
    /// The larger of the window's leading and trailing safe-area insets.
    var horizontalSafeAreaInset: CGFloat = 0
    /// Only one side has a safe-area inset: the system's chrome is a column on that edge (the iPhone Duo's screens), not the
    /// sensor housing of an iPhone in landscape, which insets both sides.
    var hasOneSidedInset = false

    /// The system's chrome is a vertical strip on a side edge in portrait: a side safe-area inset no other iPhone has in portrait.
    /// It recognises the cover screen (`PhoneDisplayPolicy.displayKind`) only in portrait, where it holds whatever the sides:
    /// `hasOneSidedInset` (what `barsInSideColumn` reads) is the same strip in any orientation, but it needs the *other* side to
    /// be free, so the two differ in landscape (a one-sided inset is not « in portrait », and the sensor housing's two-sided one
    /// is neither) and in a portrait window inset on both sides. #1549 keeps both, side by side, pinned by `PhoneDisplayPolicyTests`.
    var hasSideChromeInPortrait: Bool { isPortrait && horizontalSafeAreaInset > 0 }
}

/// The pure rules behind the iPhone Duo cover-screen behaviour, kept out of the views so they can be tested.
enum PhoneDisplayPolicy {
    /// The model identifiers of the iPhone Duo (the simulator reports `iPhone19,4`, Mac check of `87fe0d1c` on #372).
    static let foldableModelIdentifiers: Set<String> = ["iPhone19,4"]

    /// Whether `identifier` (`hw.machine`, or the simulator's model) is a known foldable iPhone.
    static func isFoldableModel(_ identifier: String) -> Bool {
        foldableModelIdentifiers.contains(identifier)
    }

    /// The device's model identifier: `SIMULATOR_MODEL_IDENTIFIER` in the simulator, `hw.machine` on a device.
    static var currentModelIdentifier: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { bytes in
            String(bytes: bytes.prefix { $0 != 0 }, encoding: .utf8) ?? ""
        }
    }

    /// Classifies the scene. Without the split root, a `.phone` is the Duo cover display when any of these holds, so the rule
    /// does not depend on a single signal: its model identifier is a known Duo; its system chrome lives in a vertical strip on
    /// the right edge in portrait (a side safe-area inset no other iPhone has in portrait; Mac check on #372, iOS 27.2); it was
    /// seen unfolded since launch (`hasShownExpandedLayoutThisLaunch`, kept in memory only, so a backup restored on another
    /// iPhone carries nothing).
    static func displayKind(
        isPhone: Bool, usesSidebarRoot: Bool, isFoldableModel: Bool, window: WindowShape, hasShownExpandedLayoutThisLaunch: Bool
    ) -> PhoneDisplayKind {
        guard isPhone else { return .other }
        if usesSidebarRoot { return .duoInner }
        return isFoldableModel || window.hasSideChromeInPortrait || hasShownExpandedLayoutThisLaunch ? .duoCover : .other
    }

    /// Whether the toolbar items are laid out for the cover screen's column on the right edge, where only the bottom is within
    /// thumb reach (beta feedback on #372): legacy moves its lists' « Actualiser » there (#1309) and adds a « Retour »
    /// (`showsBottomBackButton`, #1928). `AccountMenuButton.placement(on:)` reads it too.
    ///
    /// Cover-only, not `barsInSideColumn`, by the operator's decision of 2026-12-08 (option A on #1549, which replaces the
    /// decision form's B of the same day). On the inner screen in landscape the account button stays at the top: the sidebar is
    /// shown on the left there, so legacy's « Retour » has no use (it would only empty the right column). A window of another kind
    /// with a one-sided inset stays as it is too, until a reproducible scenario exists.
    static func placesThumbActionsAtBottom(kind: PhoneDisplayKind) -> Bool {
        kind == .duoCover
    }

    /// Whether a screen gets the « Retour » at the bottom of the column (`CoverScreenThumbActions.swift:26` @ 87fe0d1c): on the
    /// cover screen only, and only a pushed one, which has somewhere to go back to.
    static func showsBottomBackButton(kind: PhoneDisplayKind, isPushed: Bool) -> Bool {
        isPushed && placesThumbActionsAtBottom(kind: kind)
    }

    /// Whether iOS lays the bars' items in a column on the side of the window (#1419): the cover screen, the inner screen in
    /// landscape (operator's device check of 2026-11-29: a right-edge column beside the split), or any `.phone` window whose only
    /// side inset is the system's column. The reader's controls then must not depend on what that column does with them.
    static func barsInSideColumn(isPhone: Bool, kind: PhoneDisplayKind, window: WindowShape) -> Bool {
        guard isPhone else { return false }
        return kind == .duoCover || (kind == .duoInner && !window.isPortrait) || window.hasOneSidedInset
    }
}

extension EnvironmentValues {
    /// Set by `RootLayout`: which iPhone Duo display the scene is on (`.other` elsewhere, and outside the roots).
    @Entry var phoneDisplayKind: PhoneDisplayKind = .other
    /// Set by `RootLayout`: the bars' items are laid in a column on the side (`PhoneDisplayPolicy.barsInSideColumn`).
    @Entry var barsInSideColumn = false
    /// The model identifier `RootLayout` classifies; nil is the device's. Tests set it: the Duo simulator reports `iPhone19,4` to
    /// every process, a regular one never does, so the other signals could not be checked alone.
    @Entry var rootLayoutModelIdentifier: String?
}
