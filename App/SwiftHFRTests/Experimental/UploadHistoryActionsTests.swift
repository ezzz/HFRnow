import Foundation
import HFRModels
@testable import HFRNetwork
@testable import SwiftHFR
import Testing
import UIKit

/// #1869: the history's swipe buttons say what they do, and, under Uploader v2, a thumbnail opens its image.
@MainActor
struct UploadHistoryActionsTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func image(expiresIn seconds: TimeInterval? = nil, mini: Bool = true) -> RehostedImage {
        RehostedImage(
            fullURL: URL(string: "https://img.example/images/a.jpg") ?? URL(fileURLWithPath: "/"),
            miniURL: mini ? URL(string: "https://img.example/mini/a.jpg") : nil, uploadedAt: start,
            expiresAt: seconds.map { start.addingTimeInterval($0) }
        )
    }

    @Test func noSwipeButtonReadsRetirerOrSupprimerAlone() {
        let titles = [
            UploadHistoryActions.removeTitle, UploadHistoryActions.removeAccessibilityLabel,
            UploaderV2.deleteActionTitle, UploaderV2.deleteActionAccessibilityLabel
        ]
        #expect(!titles.contains("Retirer") && !titles.contains("Supprimer"))
        #expect(UploadHistoryActions.removeTitle == "Retirer de la liste")
        #expect(UploaderV2.deleteActionTitle == "Supprimer de l’hébergeur")
    }

    @Test func removalSaysTheImageStaysOnline() {
        #expect(UploadHistoryActions.removalDialogTitle == "Retirer de la liste ?")
        #expect(UploadHistoryActions.removeAccessibilityLabel.contains("reste en ligne"))
        #expect(ImageUploadModel.removalMessage.contains("reste en ligne"))
        #expect(ImageUploadModel.removedNotice.contains("reste en ligne"))
    }

    @Test func aLiveThumbnailOpensItsImageFullSizeFromTheHostedURL() throws {
        let target = try #require(UploaderV2.viewerImage(for: image(), at: start))
        #expect(target.full.absoluteString == "https://img.example/images/a.jpg")
        #expect(target.shown.absoluteString == "https://img.example/mini/a.jpg", "the fallback when the full size fails")
        #expect(target.allowsThirdParty, "the upload host is a third party for policy C; a tap on one's own upload is the consent")
    }

    @Test func theThumbnailFallsBackToTheFullURLWhenTheHostSentNoMini() throws {
        let target = try #require(UploaderV2.viewerImage(for: image(mini: false), at: start))
        #expect(target.shown == target.full)
    }

    @Test func anExpiredImageOpensNothing() {
        #expect(UploaderV2.viewerImage(for: image(expiresIn: 60), at: start.addingTimeInterval(120)) == nil)
        #expect(UploaderV2.viewerImage(for: image(expiresIn: 60), at: start.addingTimeInterval(30)) != nil)
    }

    @Test func theCaptionGivesTheSizeAndTheLink() throws {
        var sized = image()
        sized.width = 1200
        sized.height = 800
        #expect(try #require(UploaderV2.viewerImage(for: sized, at: start)).caption
            == "1200 × 800 px · https://img.example/images/a.jpg")
        #expect(UploaderV2.viewerCaption(for: image()) == "https://img.example/images/a.jpg", "no size: the link alone")
    }

    private func pngBytes() throws -> Data {
        let square = CGRect(x: 0, y: 0, width: 4, height: 4)
        return try #require(UIGraphicsImageRenderer(bounds: square).pngData { $0.fill(square) })
    }

    /// The reviewer's case: a stub transport serves the image on the upload host, and the viewer ends `.loaded` (the host is a
    /// third party for policy C, which the first version refused).
    @Test func theViewerLoadsAnImageFromTheUploadHost() async throws {
        let body = try pngBytes()
        let transport = MockTransport { request throws(NetworkError) in
            HTTPResponse(statusCode: 200, headers: ["Content-Type": "image/png"], url: request.url, body: body)
        }
        let target = try #require(UploaderV2.viewerImage(for: image(), at: start))
        let services = ImageViewerServices.live(
            fetcher: ReaderImageFetcher(transport: transport), hostFilter: SmileyImageLoader.rehostHostFilter(host: "img.example")
        )
        let model = ImageViewerModel(images: [target], index: 0, services: services)
        model.prefetch()
        await model.settle()
        #expect(model.states == [.loaded(ViewerImage(data: body, mimeType: "image/png"))])
        #expect(model.currentCaption == target.caption)
    }

    @Test func theViewerRefusesAnyOtherHost() async throws {
        let body = try pngBytes()
        let transport = MockTransport { request throws(NetworkError) in
            HTTPResponse(statusCode: 200, headers: ["Content-Type": "image/png"], url: request.url, body: body)
        }
        let target = try #require(UploaderV2.viewerImage(for: image(), at: start))
        let services = ImageViewerServices.live(
            fetcher: ReaderImageFetcher(transport: transport), hostFilter: SmileyImageLoader.rehostHostFilter(host: "other.example")
        )
        let model = ImageViewerModel(images: [target], index: 0, services: services)
        model.prefetch()
        await model.settle()
        #expect(model.states == [.failed])
        #expect(await transport.requests.isEmpty)
    }

    @Test func theViewerIsBuiltOnThatOneImage() throws {
        let target = try #require(UploaderV2.viewerImage(for: image(), at: start))
        let model = ImageViewerModel(images: [target], index: 0, services: .live(fetcher: ReaderImageFetcher()))
        #expect(model.images == [target] && model.index == 0)
    }

    @Test func placeholderRule() {
        let live = image(expiresIn: 600)
        #expect(UploaderV2.placeholder(for: live, load: .loading, at: start) == nil)
        #expect(UploaderV2.placeholder(for: live, load: .loaded, at: start) == nil)
        #expect(UploaderV2.placeholder(for: live, load: .failed, at: start) == .unavailable)
        // An expired image says so even when the load is still running or failed: the reason is the expiry.
        for load in [UploaderV2.ThumbnailLoad.loading, .loaded, .failed] {
            #expect(UploaderV2.placeholder(for: live, load: load, at: start.addingTimeInterval(700)) == .expired)
        }
        #expect(UploaderV2.ThumbnailPlaceholder.expired.text == "Expirée")
        #expect(UploaderV2.ThumbnailPlaceholder.unavailable.text == "Indisponible")
    }
}
