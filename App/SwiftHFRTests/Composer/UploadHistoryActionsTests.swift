import Foundation
import HFRModels
@testable import HFRNetwork
@testable import SwiftHFR
import Testing
import UIKit

/// #1869: the history's swipe says what it does, and a thumbnail opens its image full size from the upload host only (legacy
/// `AnswerView.swift:2933-2935, 2989-3002` @ 87fe0d1c).
@MainActor
struct UploadHistoryActionsTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func image(mini: Bool = true) -> RehostedImage {
        RehostedImage(
            fullURL: URL(string: "https://img.example/images/a.jpg") ?? URL(fileURLWithPath: "/"),
            miniURL: mini ? URL(string: "https://img.example/mini/a.jpg") : nil, uploadedAt: start
        )
    }

    @Test func theSwipeButtonSaysOnlyTheListEntryGoes() {
        #expect(UploadHistoryActions.removeTitle == "Retirer de la liste")
        #expect(UploadHistoryActions.removeTitle != "Retirer" && UploadHistoryActions.removeTitle != "Supprimer")
        #expect(UploadHistoryActions.removeAccessibilityLabel.contains("reste en ligne"))
    }

    @Test func removalSaysTheImageStaysOnline() {
        #expect(UploadHistoryActions.removalDialogTitle == "Retirer de la liste ?")
        #expect(ImageUploadModel.removalMessage.contains("reste en ligne"))
        #expect(ImageUploadModel.removedNotice.contains("reste en ligne"))
    }

    @Test func aThumbnailOpensItsImageFullSizeFromTheHostedURL() {
        let target = UploadedImageViewer.target(for: image())
        #expect(target.full.absoluteString == "https://img.example/images/a.jpg")
        #expect(target.shown.absoluteString == "https://img.example/mini/a.jpg", "the fallback when the full size fails")
        #expect(target.allowsThirdParty, "the upload host is a third party for policy C; a tap on one's own upload is the consent")
    }

    @Test func theThumbnailFallsBackToTheFullURLWhenTheHostSentNoMini() {
        let target = UploadedImageViewer.target(for: image(mini: false))
        #expect(target.shown == target.full)
    }

    private func pngBytes() -> Data {
        let square = CGRect(x: 0, y: 0, width: 4, height: 4)
        return UIGraphicsImageRenderer(bounds: square).pngData { $0.fill(square) }
    }

    private func transport(serving body: Data) -> MockTransport {
        MockTransport { request throws(NetworkError) in
            HTTPResponse(statusCode: 200, headers: ["Content-Type": "image/png"], url: request.url, body: body)
        }
    }

    /// The upload host serves the image and the viewer ends `.loaded`: the host is a third party for policy C, let through.
    @Test func theViewerLoadsAnImageFromTheUploadHost() async {
        let body = pngBytes()
        let model = UploadedImageViewer.model(
            for: image(), host: "img.example", fetcher: ReaderImageFetcher(transport: transport(serving: body))
        )
        #expect(model.images == [UploadedImageViewer.target(for: image())] && model.index == 0)
        model.prefetch()
        await model.settle()
        #expect(model.states == [.loaded(ViewerImage(data: body, mimeType: "image/png"))])
    }

    /// Any other host is refused before a request leaves.
    @Test func theViewerRefusesAnyOtherHost() async {
        let mock = transport(serving: pngBytes())
        let model = UploadedImageViewer.model(for: image(), host: "other.example", fetcher: ReaderImageFetcher(transport: mock))
        model.prefetch()
        await model.settle()
        #expect(model.states == [.failed])
        #expect(await mock.requests.isEmpty)
    }
}
