import Foundation

// Port of the « Actualiser » button's state and action (`MainWindow.swift:206-218`, `:835-846`; `MainToolbar.swift:46-58`;
// `MPListView.swift:668-676` @ 87fe0d1c): the icon spins while the list loads, the button is disabled meanwhile, a tap plays
// legacy's start haptic (`AppHaptics.refreshStarted`), reloads, and plays the completion haptic when the list took new content,
// (`shouldTriggerHaptic: true`, #1790), also after a failed load on Catégories, a forum's topic list and Messages
// (`completesOnFailure`; Favoris and Drapeaux return before it, `Favorites.swift:265-277`). Kept on the models so the toggling and the
// reload are tested without a view.

extension ForumListModel {
    /// A load is running: the toolbar icon spins and the button is disabled.
    var isRefreshing: Bool { loader.isLoading }

    /// Catégories keeps the window tint (`MainWindow.swift:210-216` @ 87fe0d1c).
    var refreshUsesPrimaryStyle: Bool { false }

    /// The « Actualiser » tap. Does nothing while a load runs (the button is disabled then); true when the list took a new page.
    @discardableResult
    func refreshFromToolbar(haptics: HapticFeedback = .live) async -> Bool {
        guard !loader.isLoading else { return false }
        return await UserRefresh.run(loader, haptics: haptics, completesOnFailure: true) { await reload() }
    }
}

extension TopicListModel {
    /// A load is running: the toolbar icon spins and the button is disabled.
    var isRefreshing: Bool { loader.isLoading }

    /// Favoris and Drapeaux draw the icon in `.primary` (`MainToolbar.swift:51-56`, `Favorites.swift:799-806` @ 87fe0d1c); a
    /// forum's topic list keeps the window tint (`MainWindow.swift:381-392`).
    var refreshUsesPrimaryStyle: Bool { favorites != nil }

    /// The « Actualiser » tap. Loads the list's first page, as legacy's `load(shouldTriggerHaptic: true)` (`pageURL: nil`,
    /// `MainWindow.swift:72-79`, `:381-384` @ 87fe0d1c); does nothing while a load runs; true when the list took a new page.
    @discardableResult
    func refreshFromToolbar(haptics: HapticFeedback = .live) async -> Bool {
        guard !loader.isLoading else { return false }
        return await UserRefresh.run(loader, haptics: haptics, completesOnFailure: favorites == nil) {
            await loadPage(1, exact: true)
        }
    }
}

extension MessageListModel {
    /// A load is running: the toolbar icon spins and the button is disabled.
    var isRefreshing: Bool { loader.isLoading }

    /// Messages draws the icon in `.primary` (`MainToolbar.swift:51-56`, `MPListView.swift:669-676` @ 87fe0d1c).
    var refreshUsesPrimaryStyle: Bool { true }

    /// The « Actualiser » tap. Reloads the page on screen; does nothing while a load runs; true when the list took a new page.
    @discardableResult
    func refreshFromToolbar(haptics: HapticFeedback = .live) async -> Bool {
        guard !loader.isLoading else { return false }
        return await UserRefresh.run(loader, haptics: haptics, completesOnFailure: true) { await refresh() }
    }
}
