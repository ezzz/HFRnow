import SwiftUI

// Port of HFRswift/Swift/MainWindow.swift (`startColdLaunchPrefetchIfNeeded`, `cancelColdLaunchPrefetch`, `:1569-1594`; its calls,
// `:2516`, `:2535-2538`, `:2590`) @ 87fe0d1c. Differences: the wait for Favoris is the load itself, not a poll every 100 ms; a run
// stopped before its end (the window left the screen, #1404, or the session changed) starts again, as nothing is sent meanwhile;
// the MP list loaded this way is not recorded as seen for the notifications (#1712).
/// The background load of Favoris, then of the MP list, once per launch with a current account, so both tabs are filled on their
/// first tap. Kept by the window above its roots: another account does not start it again, a logout does (legacy
/// `hasScheduledColdLaunchPrefetch`).
@MainActor
final class LaunchPrefetch {
    private var isDone = false
    /// Tells a run from the one that replaced or stopped it.
    private var runs = 0

    /// Loads what `model` does not hold yet. Returns when both lists answered, or at once when there is nothing to do.
    func run(_ model: RootModel, hasAccount: Bool) async {
        runs += 1
        let mine = runs
        guard hasAccount else {
            isDone = false
            return
        }
        guard !isDone else { return }
        await model.favorites.prefetchSelectedTopicList()
        guard mine == runs, !Task.isCancelled else { return }
        await model.messages.prefetch()
        guard mine == runs, !Task.isCancelled else { return }
        isDone = true
    }

    /// The window left the screen: what the run was loading stops (iOS would freeze the request, #1404).
    func stop(_ model: RootModel) {
        runs += 1
        guard !isDone else { return }
        model.favorites.suspendSelectedTopicList()
        _ = model.messages.suspendLoad()
    }
}

/// Runs `prefetch` over a root while its window is on screen; under `tracksSceneAway`, which says when it is not.
struct LaunchPrefetchTask: ViewModifier {
    let prefetch: LaunchPrefetch
    let model: RootModel
    let hasAccount: Bool
    @Environment(\.sceneIsAway) private var isAway

    func body(content: Content) -> some View {
        content
            .task(id: isAway) {
                if !isAway { await prefetch.run(model, hasAccount: hasAccount) }
            }
            .onChange(of: isAway) { _, away in
                if away { prefetch.stop(model) }
            }
    }
}

extension NavigationModel {
    /// Loads the list the tab opens on when nothing was loaded, and waits for the load in flight, its own or the screen's (legacy
    /// `ensureLoaded`, `Favorites.swift:286-290` @ 87fe0d1c, then the wait of `startColdLaunchPrefetchIfNeeded`).
    func prefetchSelectedTopicList() async {
        guard let source = selectedSource else { return }
        let list = topicList(for: source)
        // As the list's first appearance does: the page is laid out with the super-favourites (#869).
        await list.superFavoriteOptions?.reload()
        await list.loadIfNeeded()
        await list.loader.loadInFlight()
    }

    func suspendSelectedTopicList() {
        guard let source = selectedSource else { return }
        _ = topicList(for: source).suspendLoad()
    }
}
