import CoreGraphics
import Foundation
@testable import SwiftHFR
import Testing

/// #1927: the viewer's swipe down and its close button, as legacy (`FullScreenPhotoViewer`, `MessagesView.swift:6661-6770`, and
/// `handleDismissPan`, `:7305-7323` @ 87fe0d1c).
struct ViewerChromeTests {
    @Test func aSwipePast140PointsClosesTheViewerAndAShorterOneDoesNot() {
        #expect(!ViewerChrome.dismisses(translation: 0))
        #expect(!ViewerChrome.dismisses(translation: 140))
        #expect(ViewerChrome.dismisses(translation: 141))
        #expect(!ViewerChrome.dismisses(translation: -300))
    }

    @Test func aFlickClosesTheViewerWhateverItsLength() {
        #expect(!ViewerChrome.dismisses(translation: 20, velocity: 900))
        #expect(ViewerChrome.dismisses(translation: 20, velocity: 901))
        // A flick back up is no dismissal.
        #expect(!ViewerChrome.dismisses(translation: 20, velocity: -2000))
    }

    @Test(arguments: [(0.0, 1.0), (130, 0.825), (260, 0.65), (900, 0.65)] as [(CGFloat, Double)])
    func theBlackFadesWithTheSwipeDownTo65Percent(offset: CGFloat, opacity: Double) {
        var chrome = ViewerChrome()
        chrome.drag(to: offset)
        #expect(chrome.dragOffset == offset)
        #expect(abs(chrome.backgroundOpacity - opacity) < 0.0001)
    }

    @Test func aSwipeUpMovesNothingAndGoingBackRestoresTheBlack() {
        var chrome = ViewerChrome()
        chrome.drag(to: -80)
        #expect(chrome.dragOffset == 0 && chrome.backgroundOpacity == 1)
        chrome.drag(to: 100)
        chrome.drag(to: 0)
        #expect(chrome == ViewerChrome())
    }

    @Test func theCloseButtonIsHiddenAtOpeningAndATapTogglesIt() {
        var chrome = ViewerChrome()
        let loaded = ViewerImageState.loaded(ViewerImage(data: Data([1]), mimeType: "image/png"))
        for state in [ViewerImageState.idle, .loading, loaded] {
            #expect(!chrome.showsCloseButton(for: state, isVoiceOverRunning: false))
        }
        chrome.toggleCloseButton()
        #expect(chrome.showsCloseButton(for: loaded, isVoiceOverRunning: false))
        chrome.toggleCloseButton()
        #expect(!chrome.showsCloseButton(for: loaded, isVoiceOverRunning: false))
    }

    /// The web view of an SVG takes the taps, so the button is there from the start (`:6749`, #678).
    @Test func anSVGAlwaysShowsTheCloseButton() {
        let image = ViewerImage(data: Data("<svg/>".utf8), mimeType: "image/svg+xml")
        #expect(ViewerChrome().showsCloseButton(for: .loaded(image), isVoiceOverRunning: false))
    }

    @Test func aFailedLoadAndVoiceOverAlwaysShowTheCloseButton() {
        let chrome = ViewerChrome()
        #expect(chrome.showsCloseButton(for: .failed, isVoiceOverRunning: false))
        #expect(chrome.showsCloseButton(for: .loading, isVoiceOverRunning: true))
    }
}
