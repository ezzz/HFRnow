import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// Issues #1568 and #1569: the reader's reply composer with « Composer moderne » on, in the real roots (`RootLayout`,
/// `DuoComposerHost`). On the iPhone Duo cover screen the page strip that keeps its height beside the system's column (#1419)
/// stayed under the docked bar, between it and the keyboard (#1569); on the inner screen in landscape (regular width) the
/// composer was a sheet: a card, the page behind it inert, the list column brought back (#1568). The window's bottom safe area
/// stands for the keyboard's top edge: the docked bar rides on both the same way (`safeAreaInset`).
@MainActor
@Suite(.serialized)
struct ReaderDuoDockedComposerHostedTests: ReaderWebTesting {
    nonisolated static var isAFoldable: Bool { PhoneDisplayPolicy.isFoldableModel(PhoneDisplayPolicy.currentModelIdentifier) }

    /// Where the reader is (the windows of `ReaderCoverRailHostedTests`).
    enum Layout: CaseIterable, Sendable {
        /// The cover screen: compact width, the tab bar root, the bars in the system's column on the right edge.
        case cover
        /// The inner screen in landscape: 890 × 626, regular in both dimensions, the split with the list beside the reader.
        case innerLandscape
        /// The inner screen in portrait: 1004 × 1427, regular in both dimensions, the topic alone (LOT-147).
        case innerPortrait
        /// A regular iPhone in portrait (402 × 874, compact width): only off a foldable.
        case regularIPhone
    }

    /// Opening the reply docks the bar on the keyboard in every layout: no sheet, nothing between the bar and the keyboard (the
    /// gap under the text card is the chrome's own, as on an iPhone), and the split's columns left as they were.
    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone), arguments: Layout.allCases)
    func theReplyIsDockedOnTheKeyboard(layout: Layout) async throws {
        guard layout != .regularIPhone || !Self.isAFoldable else { return }
        let hosted = try await DuoComposerHost.open(layout: layout)
        defer { hosted.window.isHidden = true }
        let window = hosted.window
        let split = DuoComposerHost.split(in: window)
        if let split {
            // The operator's state (#1568): the list column closed, the topic alone. Opening the composer must leave it closed.
            split.hide(.supplementary)
            split.hide(.primary)
            _ = await until({ window.layoutIfNeeded(); return !DuoComposerHost.columns(split).contains("true") }, timeout: .seconds(5))
        }
        let columnsBefore = split.map { DuoComposerHost.columns($0) }
        await hosted.reader.requestReply()
        let card = try await hosted.settledCard()
        let presented = DuoComposerHost.presented(in: window)
        let safeBottom = DuoComposerHost.safeBottom(of: window)
        let gap = safeBottom - (card.maxY + ComposerChrome.docked.cardInsets.bottom)
        let columnsAfter = split.map { DuoComposerHost.columns($0) }
        print("[1568] \(layout): card \(card), safe bottom \(safeBottom), gap \(gap), presented \(presented), "
            + "columns \(String(describing: columnsBefore)) -> \(String(describing: columnsAfter)), window \(window.frame)")
        #expect(presented.isEmpty, "\(layout): the composer is presented as \(presented), not docked")
        #expect(abs(gap) < 1, "\(layout): \(gap) pt between the bar and the keyboard (card \(card), safe bottom \(safeBottom))")
        #expect(columnsAfter == columnsBefore, "\(layout): the split's columns changed: \(String(describing: columnsAfter))")
    }

    /// #1568, inner screen in Favoris, sidebar and list shown: with a draft in the docked composer a touch on a row of either
    /// column reaches the shield, not the list; activating it asks the ✕'s question (« Garder ce texte ? »), and the topic on
    /// screen stays with its composer (`DockedComposerLeaveGuard`).
    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone))
    func aTapInTheListWithADraftAsksAndKeepsTheTopic() async throws {
        let hosted = try await DuoComposerHost.open(layout: .innerLandscape)
        defer { hosted.window.isHidden = true }
        let split = try #require(DuoComposerHost.split(in: hosted.window))
        split.show(.primary)
        split.show(.supplementary)
        let rows = { [hosted] in [hosted.rowCentre(of: .primary), hosted.rowCentre(of: .supplementary)] }
        try #require(await until { hosted.window.layoutIfNeeded(); return !rows().contains(nil) }, "rows in both columns")
        let before = rows().compactMap { $0 }
        #expect(before.allSatisfy(hosted.touchReachesTheColumn), "with no composer the rows take touches")
        try await openDraft(in: hosted)
        var reached = before
        _ = await until({
            hosted.window.layoutIfNeeded()
            reached = before.filter(hosted.touchReachesTheColumn)
            return reached.isEmpty
        }, timeout: .seconds(10))
        #expect(reached.isEmpty, "a row took a touch under the shield at \(reached)")
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let shields = { HostedAccessibility.elements(under: hosted.window).filter { $0.accessibilityLabel == "Réponse en cours" } }
        try #require(await until { shields().count >= 2 }, "both columns carry a shield: \(shields().count)")
        let topic = hosted.navigation.selectedTopic
        #expect(try #require(shields().first).accessibilityActivate())
        let asked = await until {
            DuoComposerHost.controllers(in: hosted.window).contains { ($0 as? UIAlertController)?.title == "Garder ce texte ?" }
        }
        #expect(asked, "the composer's close question: \(DuoComposerHost.presented(in: hosted.window))")
        #expect(hosted.navigation.selectedTopic == topic, "the topic on screen did not change")
        #expect(hosted.reader.suspendsPageInteractions, "its composer is still open")
    }

    /// #1568 (review of #1574): in Catégories the topic list is pushed over the forum list; its back button (or a back swipe)
    /// would clear the source, the topic and the reader with its draft. While the guard shields, the back button is hidden, a
    /// touch where it was reaches no control, neither back swipe (the edge's, the content's since iOS 26) would begin, and a
    /// row's touch reaches the shield; once the composer is sent and closed, the back button and both swipes are back.
    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone))
    func thePushedListsBackIsGoneWhileADraftIsOpen() async throws {
        let hosted = try await DuoComposerHost.open(layout: .innerLandscape, categories: true)
        defer { hosted.window.isHidden = true }
        let stack = try #require(await pushedStack(hosted), "the topic list is pushed over the forum list")
        let pushed = try #require(stack.topViewController)
        #expect(!pushed.navigationItem.hidesBackButton, "a back button with no composer")
        let controlsBefore = Self.barControls(stack)
        let swipesBefore = Self.swipes(stack)
        print("[1568] swipes with no composer \(swipesBefore)")
        try #require(swipesBefore.values.allSatisfy { $0 } && swipesBefore.count == 2, "both back swipes begin: \(swipesBefore)")
        try await openDraft(in: hosted)
        let hidden = await until({ hosted.window.layoutIfNeeded(); return pushed.navigationItem.hidesBackButton }, timeout: .seconds(10))
        #expect(hidden, "the pushed list's back button is hidden under a draft")
        // The back button is the bar's control that goes (the split's sidebar button, at the leading edge, stays).
        let gone = controlsBefore.filter { old in !Self.barControls(stack).contains { $0 === old } }
        let swipesLocked = Self.swipes(stack)
        print("[1568] bar controls \(controlsBefore.map(Self.label)), gone \(gone.map(Self.label)), swipes \(swipesLocked)")
        #expect(!gone.isEmpty, "every control of the bar still takes touches: \(controlsBefore.map(Self.label))")
        for back in gone {
            let centre = back.convert(CGPoint(x: back.bounds.midX, y: back.bounds.midY), to: hosted.window)
            #expect(Self.control(hosted, at: centre) !== back, "the back button still takes a touch")
        }
        #expect(!swipesLocked.values.contains(true), "a back swipe would still go back: \(swipesLocked)")
        let row = try #require(hosted.rowCentre(of: .supplementary), "a row of the topic list")
        #expect(!hosted.touchReachesTheColumn(at: row), "a row took a touch: \(String(describing: hit(hosted, row)))")
        #expect(hosted.navigation.selectedSource != nil && hosted.reader.suspendsPageInteractions)
        // Sent and closed: the guard lets go, and what it locked is as it was.
        try await send(hosted)
        let restored = await until({
            hosted.window.layoutIfNeeded()
            return !pushed.navigationItem.hidesBackButton && Self.swipes(stack) == swipesBefore
        }, timeout: .seconds(10))
        #expect(restored, "back button hidden \(pushed.navigationItem.hidesBackButton), swipes \(Self.swipes(stack))")
    }

    /// Review of #1574: a reader view rebuilt over its kept model (a fold or unfold swaps the roots) while its composer was open
    /// starts with none, and frees the composer slot: the page takes taps again, the bars come back.
    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone))
    func aRebuiltReaderFreesTheComposerSlot() async throws {
        let hosted = try await DuoComposerHost.open(layout: .innerLandscape)
        defer { hosted.window.isHidden = true }
        await hosted.reader.requestReply()
        _ = try await hosted.settledCard()
        #expect(hosted.reader.suspendsPageInteractions)
        // The detail column's reader is rebuilt over the same model, as the other root's would be after a fold.
        let rebuilt = TopicReaderView(model: hosted.reader, services: DuoComposerHost.readerServices())
        let controller = UIHostingController(rootView: NavigationStack { rebuilt })
        hosted.window.rootViewController = controller
        let freed = await until { hosted.window.layoutIfNeeded(); return !hosted.reader.suspendsPageInteractions }
        #expect(freed, "the composer slot stayed taken: \(hosted.reader.openComposers)")
    }
}

extension ReaderDuoDockedComposerHostedTests {
    /// Opens the reply on a stored draft and waits for the docked bar.
    private func openDraft(in hosted: DuoComposerHost) async throws {
        let target = try #require(hosted.reader.replyTarget)
        try await hosted.drafts.save("Un brouillon en cours.", for: target.draftContext, account: ComposerFixture.account)
        await hosted.reader.requestReply()
        _ = try await hosted.settledCard()
    }

    private func pushedStack(_ hosted: DuoComposerHost) async -> UINavigationController? {
        var stack: UINavigationController?
        _ = await until({
            hosted.window.layoutIfNeeded()
            stack = hosted.pushedStack(in: .supplementary) ?? hosted.pushedStack(in: .primary)
            return stack != nil
        }, timeout: .seconds(30))
        return stack
    }

    private func hit(_ hosted: DuoComposerHost, _ point: CGPoint) -> String? {
        hosted.window.hitTest(point, with: nil).map { "\(type(of: $0))" }
    }

    /// The bar's visible controls (the split's sidebar button, the back button, the trailing items).
    private static func barControls(_ stack: UINavigationController) -> [UIView] {
        DuoComposerHost.views(in: stack.navigationBar).filter { view in
            view is UIControl && view.window != nil && view.bounds.width > 10
                && sequence(first: view, next: \.superview).allSatisfy { !$0.isHidden && $0.alpha > 0.01 }
        }
    }

    private static func label(_ view: UIView) -> String { view.accessibilityLabel ?? "\(type(of: view))" }

    /// The control a touch at `point` reaches, if any.
    private static func control(_ hosted: DuoComposerHost, at point: CGPoint) -> UIView? {
        hosted.window.hitTest(point, with: nil).flatMap { hit in sequence(first: hit, next: \.superview).first { $0 is UIControl } }
    }

    /// Whether each of the stack's back swipes would start, by name: the edge's and, since iOS 26, the content's
    /// (`interactiveContentPopGestureRecognizer`). Off (`isEnabled` false) or refused by its delegate, it does not.
    private static func swipes(_ stack: UINavigationController) -> [String: Bool] {
        func begins(_ swipe: UIGestureRecognizer) -> Bool {
            swipe.isEnabled && (swipe.delegate?.gestureRecognizerShouldBegin?(swipe) ?? true)
        }
        var result: [String: Bool] = [:]
        if let edge = stack.interactivePopGestureRecognizer { result["edge"] = begins(edge) }
        if let content = stack.interactiveContentPopGestureRecognizer { result["content"] = begins(content) }
        return result
    }

    /// Sends the open reply with its « Envoyer » button (the host's poster confirms it), and waits for the composer to close.
    private func send(_ hosted: DuoComposerHost) async throws {
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let button = { HostedAccessibility.elements(under: hosted.window).first { $0.accessibilityLabel == "Envoyer" } }
        try #require(await until { button() != nil }, "the send button")
        #expect(try #require(button()).accessibilityActivate())
        try #require(await until { !hosted.reader.suspendsPageInteractions }, "the composer closed after the send")
    }
}
