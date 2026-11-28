@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1457 (B): the ⓘ bubble is at most 75 % of the window wide and shows every current help text whole, without scrolling, at
/// the default text size, on an iPhone 18 Pro in portrait and landscape and on the iPhone Duo cover screen. The help texts are
/// hosted and measured at the bubble's width, as the bubble lays them out.
@MainActor
@Suite(.serialized)
struct InfoBubbleFitHostedTests {
    /// A window and its safe area. iPhone 18 Pro portrait: 62/34 pt, read from a window of the iOS 27.2 simulator (#1457);
    /// landscape: the same notch and home indicator turned to the sides (62 pt each side, 21 pt at the bottom, not measured);
    /// the Duo cover: the window of `DuoLayoutTests.fold`, its side chrome counted as a 62 pt trailing inset (not measured; a
    /// larger inset only narrows the safe width, which the 75 % cap stays under on that screen).
    struct Screen: CustomTestStringConvertible, Sendable {
        let name: String
        let size: CGSize
        let top: CGFloat
        let bottom: CGFloat
        let leading: CGFloat
        let trailing: CGFloat

        var testDescription: String { name }
        var safeArea: EdgeInsets { EdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing) }
    }

    nonisolated static let screens = [
        Screen(name: "iPhone 18 Pro portrait", size: CGSize(width: 402, height: 874), top: 62, bottom: 34, leading: 0, trailing: 0),
        Screen(name: "iPhone 18 Pro landscape", size: CGSize(width: 874, height: 402), top: 0, bottom: 21, leading: 62, trailing: 62),
        Screen(name: "iPhone Duo cover", size: CGSize(width: 466, height: 678), top: 20, bottom: 20, leading: 0, trailing: 62)
    ]

    /// Every help text an ⓘ of Réglages opens, as its row builds it.
    static func helpTexts() -> [(String, AnyView)] {
        [
            ("Bouton +", AnyView(ReplyButtonInfoView())),
            ("Navigateur par défaut", AnyView(InfoBubbleText(DefaultBrowserMessages.explanation))),
            ("Minimum de citations", AnyView(InfoBubbleText(FilteredPostsMessages.explanation))),
            ("Synchro iCloud", AnyView(InfoBubbleText([AccountSyncMessages.explanation])))
        ]
    }

    /// The size the card takes for `content` in `screen`, hosted at the default text size.
    private func cardSize(_ content: AnyView, in screen: Screen) -> CGSize {
        let geometry = InfoBubbleGeometry(window: screen.size, safeArea: screen.safeArea)
        let card = InfoBubbleCard(geometry: geometry) { content }
            .appTypography(.standard, density: .regular)
            .environment(\.dynamicTypeSize, .large)
        let host = UIHostingController(rootView: card)
        return host.sizeThatFits(in: screen.size)
    }

    /// The height the content wants at the card's width: more than the card's height means it scrolls.
    private func contentHeight(_ content: AnyView, in screen: Screen) -> CGFloat {
        let geometry = InfoBubbleGeometry(window: screen.size, safeArea: screen.safeArea)
        let host = UIHostingController(rootView: content
            .appTypography(.standard, density: .regular)
            .environment(\.dynamicTypeSize, .large))
        return host.sizeThatFits(in: CGSize(width: geometry.width, height: .greatestFiniteMagnitude)).height
    }

    @Test(arguments: screens)
    func theBubbleIsAtMostThreeQuartersOfTheWindowWide(screen: Screen) {
        for (name, content) in Self.helpTexts() {
            let size = cardSize(content, in: screen)
            #expect(size.width <= screen.size.width * 0.75 + 0.5, "\(name): \(size.width) pt in \(screen.size.width) pt")
        }
    }

    @Test(arguments: screens)
    func everyHelpTextFitsWithoutScrollingAtTheDefaultSize(screen: Screen) {
        for (name, content) in Self.helpTexts() {
            let size = cardSize(content, in: screen)
            let wanted = contentHeight(content, in: screen)
            #expect(wanted <= size.height + 0.5, "\(name): the text needs \(wanted) pt, the bubble is \(size.height) pt")
        }
    }

    /// The shape follows the orientation: the longest text is taller than wide in portrait and wider than tall in landscape.
    @Test func theShapeFollowsTheOrientation() {
        let portrait = cardSize(AnyView(ReplyButtonInfoView()), in: Self.screens[0])
        let landscape = cardSize(AnyView(ReplyButtonInfoView()), in: Self.screens[1])
        #expect(portrait.height > portrait.width, "portrait \(portrait)")
        #expect(landscape.width > landscape.height, "landscape \(landscape)")
    }
}

/// The ⓘ opens a layer over the whole window, not a sheet (#1457; #1341 opened a page sheet on compact width).
@MainActor
@Suite(.serialized)
struct InfoBubblePresentationHostedTests {
    @Test func theBubbleCoversTheWindowInsteadOfOpeningASheet() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        let host = UIHostingController(rootView: InfoBubbleButton(label: "Info", isShown: true) { InfoBubbleText(["Texte"]) })
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            host.dismiss(animated: false)
            window.isHidden = true
        }
        for _ in 0..<40 where host.presentedViewController == nil {
            try await Task.sleep(for: .milliseconds(50))
        }
        let presented = try #require(host.presentedViewController, "nothing presented")
        #expect(![.pageSheet, .formSheet, .popover].contains(presented.modalPresentationStyle),
                "style \(presented.modalPresentationStyle.rawValue)")
        #expect(presented.view.frame.size == window.bounds.size, "covers \(presented.view.frame.size)")
    }
}
