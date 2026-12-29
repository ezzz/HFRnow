import SwiftUI
import UIKit

// Port of HFRswift/Swift/MessagesView.swift (`FullScreenPhotoViewer` `:6660-6770`, `ZoomableRemoteAnimatedImageView`) @ 87fe0d1c:
// one picture per viewer, with pinch and double tap (`handleDoubleTap` `:7289-7303`, `zoomRect(for:centeredAt:)` `:7325-7335`); a
// swipe down closes it, a tap shows or hides the close button. Differences:
// « Réessayer » after a failed load; « Fermer » stays reachable with VoiceOver (`ViewerChrome`).
/// The full-screen image viewer: one zoomable image over black.
struct ImageViewerView: View {
    private static let spring = Animation.spring(response: 0.26, dampingFraction: 0.84)

    let model: ImageViewerModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var chrome = ViewerChrome()

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // The gestures of the background are the ones of a picture not there yet, or of a failed one: the picture covers it.
            Color.black
                .opacity(chrome.backgroundOpacity)
                .ignoresSafeArea()
                .gesture(
                    DragGesture()
                        .onChanged { chrome.drag(to: $0.translation.height) }
                        .onEnded { release(translation: $0.translation.height, velocity: 0) }
                )
                // Not a `Button`: the background is no control, and a button would take the swipe.
                .onTapGesture(perform: toggleCloseButton)
                .accessibilityHidden(true)

            switch model.state {
            case .loaded(let image) where image.isSVG:
                SVGImage(data: image.data, onFailure: model.renderingFailed)
                    .ignoresSafeArea()
            case .loaded(let image):
                ZoomableImage(
                    data: image.data, label: "Image", onTap: toggleCloseButton, onDrag: { chrome.drag(to: $0) },
                    onRelease: release(translation:velocity:)
                )
                .offset(y: chrome.dragOffset)
                .ignoresSafeArea()
            case .failed:
                ViewerFailureView(retry: model.retry)
            case .idle, .loading:
                ProgressView()
                    .tint(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
            }

            if chrome.showsCloseButton(for: model.state, isVoiceOverRunning: voiceOver) {
                ViewerCloseButton { dismiss() }
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background { ViewerEscapeKey { dismiss() } }
        .statusBarHidden()
        .accessibilityAction(.escape) { dismiss() }
        .onAppear { model.prefetch() }
        .onDisappear { model.cancel() }
    }

    private func toggleCloseButton() {
        withAnimation(.easeInOut(duration: 0.18)) { chrome.toggleCloseButton() }
    }

    /// The end of a swipe: the viewer closes, or the picture springs back.
    private func release(translation: CGFloat, velocity: CGFloat) {
        if ViewerChrome.dismisses(translation: translation, velocity: velocity) {
            dismiss()
        } else {
            withAnimation(Self.spring) { chrome.drag(to: 0) }
        }
    }
}

/// The failed load, over black in light and dark (legacy `:6735-6747`), with « Réessayer ». Only the button takes touches: a tap or a
/// swipe elsewhere is the background's.
private struct ViewerFailureView: View {
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle").font(.title2)
                Text("Impossible de charger la photo").font(.footnote)
            }
            .foregroundStyle(.white)
            .accessibilityElement(children: .combine)
            .allowsHitTesting(false)
            Button("Réessayer", action: retry).buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Escape on a hardware keyboard closes the viewer whether or not the close button is shown (#1927): a shortcut needs a button in the
/// view, this one is invisible and takes no touch. VoiceOver has its own escape gesture and « Fermer ».
private struct ViewerEscapeKey: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) { Text("Fermer") }
            .keyboardShortcut(.cancelAction)
            .opacity(0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Legacy's round close button at the top right (`:6749-6766`). Not `SheetCloseToolbarItem`: the viewer has no bar to put it in.
private struct ViewerCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Fermer", systemImage: "xmark")
                .labelStyle(.iconOnly)
                .font(.subheadline.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.circle)
        .accessibilityLabel("Fermer")
        .padding(.top, 14)
        .padding(.trailing, 14)
    }
}

/// An SVG drawn by WebKit, which pinches it itself (`ViewerSVG`); the swipe down is the bitmap's only, as legacy.
private struct SVGImage: UIViewRepresentable {
    let data: Data
    let onFailure: () -> Void

    func makeUIView(context: Context) -> ViewerSVGWebView { ViewerSVGWebView() }

    func updateUIView(_ view: ViewerSVGWebView, context: Context) {
        view.onFailure = onFailure
        view.show(data)
    }

    static func dismantleUIView(_ view: ViewerSVGWebView, coordinator: ()) {
        view.onFailure = {}
        view.stopLoading()
    }
}

/// A zoomable, pannable image: pinch and double tap, centred when smaller than the screen (legacy: a `UIScrollView`
/// with a 7.5x maximum, `ZoomingImageContainerView`).
private struct ZoomableImage: UIViewRepresentable {
    let data: Data
    /// VoiceOver's name for the picture.
    let label: String
    /// A single tap.
    let onTap: () -> Void
    /// A swipe down of a picture that is not zoomed: how far it is.
    let onDrag: (CGFloat) -> Void
    /// The end of that swipe: its length and its speed, 0 when the system cancelled it.
    let onRelease: (_ translation: CGFloat, _ velocity: CGFloat) -> Void

    func makeUIView(context: Context) -> ZoomScrollView { ZoomScrollView() }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        view.imageLabel = label
        view.onTap = onTap
        view.onDrag = onDrag
        view.onRelease = onRelease
        view.show(data)
    }
}

/// The scroll view behind `ZoomableImage`: the image view is sized to the image's aspect ratio and centred with insets, so
/// the letterbox bars neither zoom nor pan.
final class ZoomScrollView: UIScrollView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    var onTap: () -> Void = {}
    var onDrag: (CGFloat) -> Void = { _ in }
    var onRelease: (_ translation: CGFloat, _ velocity: CGFloat) -> Void = { _, _ in }

    private let imageView = UIImageView()
    private let dismissPan = UIPanGestureRecognizer()
    private var shownData: Data?
    private var laidOutSize = CGSize.zero

    /// The picture's accessibility label.
    var imageLabel: String {
        get { imageView.accessibilityLabel ?? "Image" }
        set { imageView.accessibilityLabel = newValue }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 7.5
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        imageView.contentMode = .scaleToFill
        imageView.isAccessibilityElement = true
        imageView.accessibilityLabel = "Image"
        addSubview(imageView)
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        singleTap.require(toFail: doubleTap)
        addGestureRecognizer(singleTap)
        dismissPan.addTarget(self, action: #selector(dismissPanned(_:)))
        dismissPan.delegate = self
        dismissPan.cancelsTouchesInView = false
        addGestureRecognizer(dismissPan)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ data: Data) {
        guard data.count != shownData?.count || data != shownData else { return }
        shownData = data
        imageView.image = ViewerImageCheck.displayImage(data)
        zoomScale = 1
        laidOutSize = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // A new size (rotation, split view) starts again from the fitted image.
        if bounds.size != laidOutSize {
            laidOutSize = bounds.size
            zoomScale = 1
            imageView.frame = CGRect(origin: .zero, size: fittedSize())
            contentSize = imageView.frame.size
            centre()
            // At zoom 1 the only valid offset is the one that shows the insets: without it a wide picture sits at the top.
            contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top)
        } else {
            centre()
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { centre() }

    /// The swipe down starts on a picture that is not zoomed, and only vertically; a zoomed one pans (legacy `:7337-7342`).
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === dismissPan else { return super.gestureRecognizerShouldBegin(gestureRecognizer) }
        guard zoomScale <= minimumZoomScale + 0.01 else { return false }
        let velocity = dismissPan.velocity(in: self)
        return abs(velocity.y) > abs(velocity.x)
    }

    /// Beside the scroll view's own pan, which has nothing to scroll at that scale.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        gestureRecognizer === dismissPan && otherGestureRecognizer === panGestureRecognizer
    }

    @objc private func tapped() { onTap() }

    @objc private func dismissPanned(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .changed: onDrag(gesture.translation(in: nil).y)
        case .ended: onRelease(gesture.translation(in: nil).y, gesture.velocity(in: nil).y)
        case .cancelled, .failed: onRelease(0, 0)
        default: break
        }
    }

    /// The image scaled to fit the bounds.
    private func fittedSize() -> CGSize {
        guard let size = imageView.image?.size, size.width > 0, size.height > 0, bounds.width > 0, bounds.height > 0 else {
            return bounds.size
        }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    /// Centres what is smaller than the screen on each axis.
    private func centre() {
        let horizontal = max(0, (bounds.width - contentSize.width) / 2)
        let vertical = max(0, (bounds.height - contentSize.height) / 2)
        let insets = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
        if contentInset != insets { contentInset = insets }
    }

    @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
        toggleZoom(at: gesture.location(in: imageView))
    }

    /// Legacy's double tap: back to the fitted picture when zoomed at all, else 2.5x around `point` (in the image view).
    ///
    /// The scale and the offset are set here rather than by `zoom(to:)`: legacy's scroll view had no inset, and this one
    /// centres with `contentInset`, which may change the area that call fits a rect in.
    func toggleZoom(at point: CGPoint, animated: Bool = true) {
        if zoomScale > minimumZoomScale + 0.01 {
            setZoomScale(minimumZoomScale, animated: animated)
            return
        }
        let scale = min(maximumZoomScale, 2.5)
        let apply = {
            self.zoomScale = scale
            let content = self.imageView.frame.size
            self.contentOffset = CGPoint(
                x: Self.offset(centring: point.x * scale, in: self.bounds.width, content: content.width),
                y: Self.offset(centring: point.y * scale, in: self.bounds.height, content: content.height)
            )
        }
        if animated { UIView.animate(withDuration: 0.3, animations: apply) } else { apply() }
    }

    /// One axis of legacy's zoomed rect: `position` in the middle of the screen, without leaving the picture; a picture
    /// smaller than the screen stays centred.
    private static func offset(centring position: CGFloat, in screen: CGFloat, content: CGFloat) -> CGFloat {
        guard content > screen else { return (content - screen) / 2 }
        return min(max(position - screen / 2, 0), content - screen)
    }
}
