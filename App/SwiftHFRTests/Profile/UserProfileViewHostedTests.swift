import HFRNetwork
import HFRParsing
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// The real `UserProfileView` in a window. Issue #1312 (operator, 2026-11-28): legacy's profile has no pull to refresh, so the
/// page carries no refresh control; the toolbar's « Actualiser » and the error's « Réessayer » stay the ways to reload.
@MainActor
struct UserProfileViewHostedTests {
    /// The scroll view of the page.
    private func scrollView(in view: UIView) -> UIScrollView? {
        if let scroll = view as? UIScrollView { return scroll }
        return view.subviews.lazy.compactMap { scrollView(in: $0) }.first
    }

    /// Legacy's screen (`UserProfileView.swift:533-556, 658-677, 926-963` @ 87fe0d1c, #2056): « Profil » and « Fermer » in the bar, three
    /// figures side by side, a field's value on the right of its title.
    @Test func theProfileIsLegacysCards() throws {
        #expect(UserProfileSummaryItem.Kind.messageCount.shortTitle == "Messages")
        #expect(UserProfileSummaryItem.Kind.joinDate.shortTitle == "Arrivée")
        #expect(UserProfileSummaryItem.Kind.lastMessageDate.shortTitle == "Dernier")
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "SwiftHFR/Profile")
        let view = try String(contentsOf: folder.appending(path: "UserProfileView.swift"), encoding: .utf8)
        #expect(view.contains(".navigationTitle(\"Profil\")"))
        #expect(view.contains("count: min(items.count, 3)"))
        #expect(view.contains(".profileHairline(radius: 12)"), "the avatar has legacy's border")
        #expect(!view.contains("List {"))
        let fields = try String(contentsOf: folder.appending(path: "ProfileFieldsSection.swift"), encoding: .utf8)
        #expect(fields.contains("HStack(alignment: .firstTextBaseline, spacing: 12)"))
        #expect(fields.contains(".frame(maxWidth: 130, alignment: .leading)"))
    }

    @Test func theProfileListHasNoPullToRefresh() async throws {
        let profile = try UserProfileModelTests.captured("R56a-profile-operator-anon.html")
        let model = UserProfileModel(memberID: 910_001, source: FakeUserProfiles([.success(profile)]))
        let services = ReaderServices(
            imageFetcher: ReaderImageFetcher(transport: MockTransport(replies: [])),
            settings: ReaderSettings(
                autoLoadsThirdPartyImages: { false }, renderOptions: { ReaderRenderOptions() }, swipesPages: { false }
            ),
            profiles: FakeUserProfiles([])
        )
        let controller = UIHostingController(rootView: UserProfileView(model: model, services: services))
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        await until(every: .milliseconds(100)) {
            controller.view.layoutIfNeeded()
            return model.profile != nil && scrollView(in: controller.view) != nil
        }
        controller.view.layoutIfNeeded()
        #expect(model.profile != nil)
        let page = try #require(scrollView(in: controller.view))
        #expect(page.refreshControl == nil)
    }
}
