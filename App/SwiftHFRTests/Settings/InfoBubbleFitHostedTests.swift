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

/// The placed bubble (#1457): `InfoBubbleOverlay` hosted over a whole window, as the ⓘ's cover hosts it, at the simulator's safe
/// area. The card opens under its ⓘ, trailing edges lined up, and scrolls only when its text is taller than the window.
@MainActor
@Suite(.serialized)
struct InfoBubbleOverlayHostedTests {
    /// The card's frame, and whether a scroll view lies inside it.
    struct Placed {
        let card: CGRect
        let scrolls: Bool
        let window: UIWindow
    }

    private func place(
        anchor: CGRect, in size: CGSize, dynamicType: DynamicTypeSize = .large
    ) async throws -> Placed {
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        var card = CGRect.zero
        let overlay = InfoBubbleOverlay(
            anchor: anchor, dismiss: {}, reportsCardFrame: { card = $0 }, content: { ReplyButtonInfoView() }
        )
            .appTypography(.standard, density: .regular)
            .environment(\.dynamicTypeSize, dynamicType)
        window.rootViewController = UIHostingController(rootView: overlay)
        window.isHidden = false
        for _ in 0..<40 where card.width == 0 {
            try await Task.sleep(for: .milliseconds(50))
            window.layoutIfNeeded()
        }
        try await Task.sleep(for: .milliseconds(300))
        window.layoutIfNeeded()
        let scrolls = Self.scrollViews(in: window).contains { scroll in
            let frame = scroll.convert(scroll.bounds, to: window)
            return frame.width > 0 && card.insetBy(dx: -1, dy: -1).contains(frame)
        }
        return Placed(card: card, scrolls: scrolls, window: window)
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { subview in
            (subview as? UIScrollView).map { [$0] + scrollViews(in: subview) } ?? scrollViews(in: subview)
        }
    }

    @Test func theCardOpensUnderItsInfoButtonWithoutScrolling() async throws {
        let anchor = CGRect(x: 352, y: 300, width: 20, height: 20)
        let placed = try await place(anchor: anchor, in: CGSize(width: 402, height: 874))
        defer { placed.window.isHidden = true }
        let insets = placed.window.safeAreaInsets
        #expect(abs(placed.card.minY - (anchor.maxY + InfoBubbleGeometry.margin)) <= 1, "card \(placed.card)")
        #expect(abs(placed.card.maxX - anchor.maxX) <= 1, "card \(placed.card)")
        #expect(placed.card.width <= 402 * 0.75 + 0.5, "card \(placed.card)")
        #expect(placed.card.maxY <= 874 - insets.bottom, "card \(placed.card), insets \(insets)")
        #expect(!placed.scrolls, "a scroll view in the card at the default size")
    }

    /// The only case that scrolls (documented on `InfoBubbleGeometry`): the longest text at the largest size in landscape.
    @Test func atTheLargestTextSizeInLandscapeTheCardTakesTheSafeHeightAndScrolls() async throws {
        let size = CGSize(width: 874, height: 402)
        let placed = try await place(anchor: CGRect(x: 820, y: 120, width: 20, height: 20), in: size, dynamicType: .accessibility5)
        defer { placed.window.isHidden = true }
        let insets = placed.window.safeAreaInsets
        let geometry = InfoBubbleGeometry(
            window: size,
            safeArea: EdgeInsets(top: insets.top, leading: insets.left, bottom: insets.bottom, trailing: insets.right)
        )
        #expect(abs(placed.card.height - geometry.maximumHeight) <= 1, "card \(placed.card), maximum \(geometry.maximumHeight)")
        #expect(placed.card.minY >= insets.top, "card \(placed.card)")
        #expect(placed.scrolls, "no scroll view in the card")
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
