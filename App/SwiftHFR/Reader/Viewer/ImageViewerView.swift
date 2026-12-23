import SwiftUI
import UIKit

// Port of HFRswift/Swift/MessagesView.swift (`FullScreenPhotoViewer` `:6660-6760`, `ZoomableRemoteAnimatedImageView`) @ 87fe0d1c:
// one picture per viewer, with pinch and double tap. Differences: a visible close button (reachable on iPad); no drag-to-dismiss
// (a full-screen cover has none): Fermer closes.
/// The full-screen image viewer: one zoomable image over black, with a close button.
struct ImageViewerView: View {
    let model: ImageViewerModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                switch model.state {
                case .loaded(let image):
                    ZoomableImage(data: image.data, label: "Image")
                        .ignoresSafeArea(edges: .bottom)
                case .failed:
                    VStack(spacing: 12) {
                        ContentUnavailableView("Impossible de charger la photo", systemImage: "exclamationmark.triangle")
                        Button("Réessayer") { model.retry() }.buttonStyle(.borderedProminent)
                    }
                case .idle, .loading:
                    ProgressView().tint(.white)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar { SheetCloseToolbarItem { dismiss() } }
        }
        .preferredColorScheme(.dark)
        .onAppear { model.prefetch() }
        .onDisappear { model.cancel() }
    }
}

/// A zoomable, pannable image: pinch and double tap, centred when smaller than the screen (legacy: a `UIScrollView`
/// with a 7.5x maximum, `ZoomingImageContainerView`).
private struct ZoomableImage: UIViewRepresentable {
    let data: Data
    /// VoiceOver's name for the picture.
    let label: String

    func makeUIView(context: Context) -> ZoomScrollView { ZoomScrollView() }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        view.imageLabel = label
        view.show(data)
    }
}

/// The scroll view behind `ZoomableImage`: the image view is sized to the image's aspect ratio and centred with insets, so
/// the letterbox bars neither zoom nor pan.
private final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    private let imageView = UIImageView()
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
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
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

    @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
        guard zoomScale == 1 else { return setZoomScale(1, animated: true) }
        let point = gesture.location(in: imageView)
        let size = CGSize(width: imageView.bounds.width / 3, height: imageView.bounds.height / 3)
        zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
    }
}
