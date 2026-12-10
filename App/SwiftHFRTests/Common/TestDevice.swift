import UIKit

/// The idiom of the device a test runs on, for a test trait (#1371, #1740). A trait's condition closure is `Sendable` and
/// nonisolated, and `UIDevice` is main-actor state: read it in a trait as `.enabled { await TestDevice.isPhone }`, never as
/// `.enabled(if: UIDevice.current…)` (Xcode 26's Swift refuses that, `TestTraitSourceTests` holds the rule).
enum TestDevice {
    @MainActor static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }
    @MainActor static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
}
