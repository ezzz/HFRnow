import CoreGraphics

// Port of HFRswift/Swift/MessagesView.swift (`FullScreenPhotoViewer`, `:6661-6770`: `dismissDragOffset`, `dismissBackgroundOpacity`,
// `showsCloseButton`; `ZoomingImageScrollView.handleDismissPan`, `:7305-7323`) @ 87fe0d1c. Differences: « Fermer » is also shown
// while VoiceOver runs, which has no swipe down.
/// The viewer's swipe-down and close-button rules (#1927), apart from the view so they are tested.
struct ViewerChrome: Equatable {
    /// How far a swipe must go down to close the viewer, in points (`:6690`, `:7313`).
    static let dismissDistance: CGFloat = 140
    /// How fast a swipe on the picture must be to close it whatever its length, in points per second (`:7313`).
    static let dismissVelocity: CGFloat = 900

    /// How far down the picture is dragged; never negative, a drag up moves nothing.
    private(set) var dragOffset: CGFloat = 0
    /// A tap showed the close button; hidden at opening.
    private(set) var isCloseButtonToggled = false

    /// The black background's opacity: it fades with the drag, down to 0.65 at 260 pt (`:6674-6677`).
    var backgroundOpacity: Double {
        let progress = min(max(dragOffset / 260, 0), 1)
        return max(0.65, 1 - progress * 0.35)
    }

    /// Follows the finger, or goes back to rest with 0.
    mutating func drag(to translation: CGFloat) {
        dragOffset = max(0, translation)
    }

    /// Whether a swipe released at `translation` closes the viewer; `velocity` is 0 outside the picture (legacy's background only
    /// reads the distance, `:6690`).
    static func dismisses(translation: CGFloat, velocity: CGFloat = 0) -> Bool {
        translation > dismissDistance || velocity > dismissVelocity
    }

    /// A single tap on the picture or the background.
    mutating func toggleCloseButton() {
        isCloseButtonToggled.toggle()
    }

    /// Whether « Fermer » is shown: after a tap, when the picture could not be loaded or is an SVG (`:6749`:
    /// the web view that draws it takes the taps and the swipes), and always with VoiceOver.
    func showsCloseButton(for state: ViewerImageState, isVoiceOverRunning: Bool) -> Bool {
        if case .loaded(let image) = state, image.isSVG { return true }
        return isCloseButtonToggled || state == .failed || isVoiceOverRunning
    }
}
