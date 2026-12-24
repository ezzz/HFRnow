import Foundation
@testable import SwiftHFR
import Testing

/// Records what the viewer asked its services for.
private actor Recorder {
    private(set) var loads: [String] = []
    func record(_ url: URL) { loads.append(url.absoluteString) }
}

/// The viewer's state: what it downloads and falls back to (LOT-109). No test waits on a clock: `settle()` is the signal.
@MainActor
struct ImageViewerModelTests {
    nonisolated private static let bytes = ViewerImage(data: Data([1, 2, 3]), mimeType: "image/png")

    private func image(_ number: Int = 0) throws -> GalleryImage {
        GalleryImage(
            shown: try #require(URL(string: "https://reho.st/thumb/\(number).jpg")),
            full: try #require(URL(string: "https://reho.st/\(number).jpg")), allowsThirdParty: true
        )
    }

    private func services(recorder: Recorder = Recorder(), failing: Set<String> = []) -> ImageViewerServices {
        ImageViewerServices(
            load: { url, _ in
                await recorder.record(url)
                if failing.contains(url.absoluteString) { throw URLError(.badServerResponse) }
                return Self.bytes
            }
        )
    }

    @Test func theFullSizeImageIsRequestedOnce() async throws {
        let recorder = Recorder()
        let model = ImageViewerModel(image: try image(), services: services(recorder: recorder))
        model.prefetch()
        model.prefetch()
        await model.settle()
        model.prefetch()
        #expect(await recorder.loads == ["https://reho.st/0.jpg"])
        #expect(model.state == .loaded(Self.bytes))
    }

    @Test func aLinkedAddressThatIsNoImageFallsBackToTheTablesFullSizeBeforeTheThumbnail() async throws {
        let recorder = Recorder()
        let shown = try #require(URL(string: "https://reho.st/thumb/9.jpg"))
        let page = try #require(URL(string: "https://reho.st/view/9"))
        let model = ImageViewerModel(
            image: GalleryImage(shown: shown, full: page, allowsThirdParty: true),
            services: services(recorder: recorder, failing: [page.absoluteString])
        )
        model.prefetch()
        await model.settle()
        #expect(await recorder.loads == ["https://reho.st/view/9", "https://reho.st/9.jpg"])
        #expect(model.state == .loaded(Self.bytes))
    }

    @Test func aMissingFullSizeImageFallsBackToTheThumbnailTheUserSaw() async throws {
        let recorder = Recorder()
        let model = ImageViewerModel(image: try image(), services: services(recorder: recorder, failing: ["https://reho.st/0.jpg"]))
        model.prefetch()
        await model.settle()
        #expect(await recorder.loads == ["https://reho.st/0.jpg", "https://reho.st/thumb/0.jpg"])
        #expect(model.state == .loaded(Self.bytes))
    }

    @Test func anImageWhoseEveryURLFailsCanBeRetried() async throws {
        let model = ImageViewerModel(
            image: try image(), services: services(failing: ["https://reho.st/0.jpg", "https://reho.st/thumb/0.jpg"])
        )
        model.prefetch()
        await model.settle()
        #expect(model.state == .failed)
        model.retry()
        #expect(model.state == .loading)
        await model.settle()
        #expect(model.state == .failed)
    }

    /// #678: an SVG whose page does not load is a failed load, with « Réessayer ».
    @Test func anSVGWhosePageDoesNotLoadIsAFailedLoad() async throws {
        let model = ImageViewerModel(image: try image(), services: services())
        model.renderingFailed()
        #expect(model.state == .idle)
        model.prefetch()
        await model.settle()
        model.renderingFailed()
        #expect(model.state == .failed)
    }

    @Test func closingTheViewerLeavesNoImageStuckOnTheSpinner() throws {
        let model = ImageViewerModel(image: try image(), services: services())
        model.prefetch()
        #expect(model.state == .loading)
        model.cancel()
        #expect(model.state == .idle)
    }
}
