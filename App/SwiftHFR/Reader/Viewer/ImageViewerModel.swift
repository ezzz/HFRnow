import Foundation
import Observation

/// A downloaded image of the viewer.
struct ViewerImage: Equatable, Sendable {
    /// The bytes as received.
    let data: Data
    /// The `image/*` type.
    let mimeType: String
    /// Drawn by WebKit (`ViewerSVG`), not decoded as a bitmap.
    let isSVG: Bool

    /// The image of `data`, served as `mimeType`.
    init(data: Data, mimeType: String) {
        self.data = data
        self.mimeType = mimeType
        isSVG = ViewerSVG.isSVG(data: data, mimeType: mimeType)
    }
}

/// How the viewer downloads; the app wires the real one, tests stub it.
struct ImageViewerServices: Sendable {
    /// Downloads `url` (cookie-less, the host's `Referer` rule) or throws.
    var load: @Sendable (_ url: URL, _ allowsThirdParty: Bool) async throws -> ViewerImage
}

/// Why an image was not saved (legacy `MessageImagePhotoLibrarySaver.SaveError`); the long-press menu's « Enregistrer dans Photos ».
enum ImageSaveError: Error, Equatable, Sendable {
    /// The user refused access to Photos.
    case permissionDenied
    /// The bytes are not an image.
    case invalidImage
    /// The library refused the write.
    case system
}

/// Download state of the viewer's image.
enum ViewerImageState: Equatable, Sendable {
    /// Not requested yet.
    case idle
    /// Being downloaded.
    case loading
    /// Downloaded.
    case loaded(ViewerImage)
    /// Not available.
    case failed
}

// Port of HFRswift/Swift/MessagesView.swift (`FullScreenPhotoViewer(url:)`, `:6660-6760`) @ 87fe0d1c: one picture per viewer.
// Differences: every request through the cookie-less client (legacy used `URLSession.shared`), a failed full-size URL falls back to
// the thumbnail.
/// The full-screen viewer's state (LOT-109): the image and its download state.
@Observable @MainActor
final class ImageViewerModel: Identifiable {
    let image: GalleryImage
    /// The download state.
    private(set) var state: ViewerImageState = .idle
    @ObservationIgnored private let services: ImageViewerServices
    @ObservationIgnored private var task: Task<Void, Never>?

    /// Creates the viewer of `image`.
    init(image: GalleryImage, services: ImageViewerServices) {
        self.image = image
        self.services = services
    }

    /// Requests the image when it was not requested yet, or again when an earlier attempt failed.
    func prefetch() {
        guard state == .idle || state == .failed else { return }
        start()
    }

    /// Asks again for an image that failed.
    func retry() {
        guard state == .failed else { return }
        start()
    }

    /// The page of an SVG did not load, or its process ended. A file that is broken inside is no failure: it is a black picture, as legacy.
    func renderingFailed() {
        guard case .loaded = state else { return }
        state = .failed
    }

    /// Returns when the download started so far is over (a signal for callers that must not guess a delay).
    func settle() async {
        await task?.value
    }

    /// Stops the download (the viewer closes).
    func cancel() {
        task?.cancel()
        task = nil
        // A cancelled download never answers: the image is asked for again by the next `prefetch`.
        if state == .loading { state = .idle }
    }

    private func start() {
        state = .loading
        let item = image
        let services = services
        task = Task { [weak self] in
            let result = await Self.download(item, services: services)
            guard !Task.isCancelled, let self else { return }
            self.task = nil
            self.state = result.map { .loaded($0) } ?? .failed
        }
    }

    /// The full-size image, or the thumbnail the page showed when the host does not serve the full-size one.
    private static func download(_ item: GalleryImage, services: ImageViewerServices) async -> ViewerImage? {
        if let image = try? await services.load(item.full, item.allowsThirdParty) { return image }
        // A linked address that is no image falls back to the table's full size of the picture before its thumbnail.
        let tableFull = ImageGallery.fullSize(of: item.shown)
        if tableFull != item.full, tableFull != item.shown, !Task.isCancelled,
           let image = try? await services.load(tableFull, item.allowsThirdParty) { return image }
        guard item.full != item.shown, !Task.isCancelled,
              let image = try? await services.load(item.shown, item.allowsThirdParty) else { return nil }
        return image
    }
}
