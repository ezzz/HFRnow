import HFRModels
import UIKit

/// The colours resolved for the appearance last asked (#1501). Every row of a themed list reads them at each evaluation, and a
/// build is 8 to 13 `themeColor` calls (two `UIColor` and a provider each): one slot keyed by what they derive from
/// (`themeVariants`, `themeListStyle`) is enough, since the screen shows one theme at a time and the colours are dynamic (a
/// light/dark flip changes no key).
final class ThemedListColorsCache: @unchecked Sendable {
    static let shared = ThemedListColorsCache()
    private struct Key: Equatable {
        var variants: ThemeDefinition.Variants?
        var listStyle: ThemeDefinition.ListStyle
    }

    private let lock = NSLock()
    private var slot: (key: Key, colors: ThemedListColors?)?
    private var builds = 0

    func colors(for appearance: ThemeAppearance) -> ThemedListColors? {
        let key = Key(variants: appearance.themeVariants, listStyle: appearance.themeListStyle)
        lock.lock()
        defer { lock.unlock() }
        if let slot, slot.key == key { return slot.colors }
        let colors = appearance.buildListColors()
        slot = (key, colors)
        builds += 1
        return colors
    }

    #if DEBUG
    /// Test seam: how many times the colours were built rather than read.
    var buildCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return builds
    }
    #endif
}

#if DEBUG
extension ThemeAppearance {
    /// How many times `listColors` was built rather than read (#1501 test seam).
    static var listColorsBuildCount: Int { ThemedListColorsCache.shared.buildCount }
}
#endif
