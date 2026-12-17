import Foundation

// Port of HFRswift/Swift/Common.swift (AppHaptics.refreshStarted / refreshCompleted, lines 108-114) @ 87fe0d1c. Differences: the
// completion haptic is decided here, in one place, instead of by each list's `shouldTriggerHaptic`; the setting is read through
// `HapticFeedback`.
/// The two haptics legacy plays around a refresh the user asked for (#1790): a light impact when it starts and a second one
/// when the list has been updated. A failed, cancelled or superseded refresh plays no second one (a toolbar tap's
/// `completesOnFailure` apart), and a refresh nobody asked for (the auto-refresh of Favoris, a scene return) never goes through here.
/// The reader's refresh (`ReaderRefresh.run`, #1310) keeps
/// its own rule, legacy's: the second haptic also plays when the reader's load failed.
@MainActor
enum UserRefresh {
    /// Plays the start haptic (unless `startsWithHaptic` is false: legacy's pulls play the completion haptic only), runs `refresh`, and
    /// plays the completion haptic when it returns true (or whatever it returned, with `completesOnFailure`: the toolbar button of
    /// Catégories, the topic lists and Messages plays it after a failed load too, `MainWindow.swift:39-41`, `:99-101`,
    /// `MPListView.swift:296-297` @ 87fe0d1c; a cancelled tap plays none). Returns what `refresh` returned.
    @discardableResult
    static func run(
        haptics: HapticFeedback = .live, startsWithHaptic: Bool = true, completesOnFailure: Bool = false,
        _ refresh: () async -> Bool
    ) async -> Bool {
        if startsWithHaptic { haptics.impact(.light) }
        let succeeded = await refresh()
        if succeeded || (completesOnFailure && !Task.isCancelled) { haptics.impact(.light) }
        return succeeded
    }

    /// `run` for a refresh of a list held by `loader`: it succeeded when the loader took a new value.
    @discardableResult
    static func run<Value>(
        _ loader: ContentLoader<Value>, haptics: HapticFeedback = .live, startsWithHaptic: Bool = true,
        completesOnFailure: Bool = false, _ refresh: () async -> Void
    ) async -> Bool {
        await run(haptics: haptics, startsWithHaptic: startsWithHaptic, completesOnFailure: completesOnFailure) {
            await loader.didUpdate(during: refresh)
        }
    }
}
