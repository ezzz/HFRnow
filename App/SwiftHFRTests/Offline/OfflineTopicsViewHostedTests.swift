import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// The real `OfflineTopicsView` in a window. Issue #1448 (operator, 2026-11-28): legacy has no offline topic list, so no pull
/// to refresh on this one either; the list loads when it appears and after each delete, which are its only reloads.
@MainActor
struct OfflineTopicsViewHostedTests {
    /// The `List`'s own collection view, as `ListDensityLayoutTests` finds it.
    private func collectionView(in view: UIView) -> UICollectionView? {
        if let collection = view as? UICollectionView { return collection }
        return view.subviews.lazy.compactMap { collectionView(in: $0) }.first
    }

    @Test func theOfflineTopicsListHasNoPullToRefresh() async throws {
        let cache = try OfflineTempCache()
        defer { cache.cleanUp() }
        let offline = OfflineServices(
            store: LiveOfflineStore(store: OfflineTopicStore(cache: cache.cache)),
            fetcher: FakeOfflineFetcher { _ throws(ListLoadError) in throw .other },
            normalizer: LiveContentNormalizer()
        )
        let services = ReaderServices(
            imageFetcher: ReaderImageFetcher(transport: MockTransport(replies: [])),
            settings: ReaderSettings(
                autoLoadsThirdPartyImages: { false }, renderOptions: { ReaderRenderOptions() }, swipesPages: { false }
            ),
            profiles: FakeUserProfiles([])
        )
        let controller = UIHostingController(rootView: NavigationStack { OfflineTopicsView(offline: offline, services: services) })
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        for _ in 0..<100 where collectionView(in: controller.view) == nil {
            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(100))
        }
        controller.view.layoutIfNeeded()
        let list = try #require(collectionView(in: controller.view))
        #expect(list.refreshControl == nil)
    }
}
