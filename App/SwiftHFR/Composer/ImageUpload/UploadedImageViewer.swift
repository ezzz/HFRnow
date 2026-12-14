import Foundation
import HFRModels

// Port of HFRswift/Swift/AnswerView.swift (ReplyUploadedImageRow, `:2969-3002`: the thumbnail is a button that opens the image full
// size, presented at `:2933-2935`) @ 87fe0d1c. Differences: the viewer is the reader's (`ImageViewerModel`), restricted to the
// upload host (#1869).
/// What a tap on an uploaded image's thumbnail opens: the image full size, from the upload host only.
enum UploadedImageViewer {
    /// The viewer's image: the full-size URL, the mini rendition as the fallback (the full URL when the host sent no mini), and the
    /// upload host let through policy C's third-party rule, since a tap on one's own upload is the consent.
    static func target(for image: RehostedImage) -> GalleryImage {
        GalleryImage(shown: image.url(for: .mini), full: image.fullURL, allowsThirdParty: true)
    }

    /// The viewer of `image`: every request and redirect hop stays on `host`, the upload host (`rehostHostFilter`), through the same
    /// cookie-less fetcher as the thumbnails.
    @MainActor static func model(
        for image: RehostedImage, host: String?, fetcher: ReaderImageFetcher = ReaderImageFetcher()
    ) -> ImageViewerModel {
        ImageViewerModel(
            images: [target(for: image)], index: 0,
            services: .live(fetcher: fetcher, hostFilter: SmileyImageLoader.rehostHostFilter(host: host))
        )
    }
}
