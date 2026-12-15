import Foundation
import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1510: the search field's text and what derives from it lived in the same body as the results, so each keystroke rebuilt
/// every result row. The form is its own view now.
@MainActor
@Suite(.serialized)
struct ForumSearchKeystrokeHostedTests {
    private static func readerServices() -> ReaderServices {
        ReaderServices(
            imageFetcher: ReaderImageFetcher(transport: MockTransport(replies: [])),
            settings: ReaderSettings(
                autoLoadsThirdPartyImages: { false }, renderOptions: { ReaderRenderOptions() }, swipesPages: { false }
            ),
            profiles: FakeUserProfiles([])
        )
    }

    private static func settle(frames: Int = 10) async {
        for _ in 0..<frames { try? await Task.sleep(for: .milliseconds(17)) }
    }

    @Test("Typing a character rebuilds no result row (#1510)")
    func typingRebuildsNoResultRow() async throws {
        let model = ForumSearchModel(source: FakeSearchSource())
        let forums = ForumListModel(dataSource: FakeDataSource())
        let root = NavigationStack {
            ForumSearchView(model: model, forums: forums, reader: Self.readerServices(), composer: nil)
        }
        .environment(AccountsModel.preview())
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = UIHostingController(rootView: root)
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        model.text = "pâtes"
        await model.search()
        let resultID = searchPage(1).topics[0].id
        let deadline = ContinuousClock.now + .seconds(30)
        while ContinuousClock.now < deadline, SearchResultRow.builds[resultID] == nil {
            await Self.settle(frames: 1)
            window.layoutIfNeeded()
        }
        await Self.settle(frames: 20)
        #expect(SearchResultRow.builds[resultID] != nil, "the result never reached the screen")
        let before = SearchResultRow.builds[resultID] ?? 0
        for text in ["pâtes ", "pâtes c", "pâtes ca"] {
            model.text = text
            await Self.settle(frames: 5)
            window.layoutIfNeeded()
        }
        #expect(SearchResultRow.builds[resultID] == before)
    }
}
