import Foundation
import HFRNetwork
@testable import SwiftHFR
import Testing

private let rehostMedium = "https://img3.super-h.fr/images/2024/01/01/f0e1d2c3b4a5.md.jpg"
private let rehostFull = "https://img3.super-h.fr/images/2024/01/01/f0e1d2c3b4a5.jpg"

/// The long press on a link (#2029): nothing for a plain link, legacy's three entries for an image link.
@MainActor
@Suite(.serialized)
struct ReaderLinkMenuTests: ReaderWebTesting {
    private let image = URL(string: "https://example.org/a/photo.jpg")!

    private func quietTransport() -> MockTransport {
        MockTransport { request in HTTPResponse(statusCode: 404, url: request.url) }
    }

    /// Legacy answers nil for a link that is no image (`MessagesView.swift:1697-1700` @ 87fe0d1c): WebKit then shows no menu, no preview.
    @Test(arguments: [
        "https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_1.htm",
        "https://forum.hardware.fr/hfr/profil-910002.htm", "https://example.org/page", "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
        "https://example.org/photo.jpg.html", "mailto:a@b.c"
    ])
    func aPlainLinkHasNoMenu(link: String) throws {
        let url = try #require(URL(string: link))
        let (controller, _) = makeController(transport: quietTransport())
        #expect(ReaderLinkMenu.entries(for: url).isEmpty)
        #expect(controller.linkMenuConfiguration(for: url) == nil)
        #expect(controller.webView.allowsLinkPreview, "WebKit consults the delegate only with link previews on")
    }

    @Test(arguments: [
        "https://example.org/a/photo.jpg", "https://example.org/a/PHOTO.PNG?x=1", "https://forum-images.hardware.fr/a/b.gif",
        "https://reho.st/thumb/abc", "https://img3.super-h.fr/images/a.th.x", "https://rehost.diberie.com/Picture/Get/t/12"
    ])
    func anImageLinkGetsLegacysThreeEntries(link: String) throws {
        let url = try #require(URL(string: link))
        let entries = ReaderLinkMenu.entries(for: url)
        #expect(entries.map(\.title) == ["Ouvrir l'image", "Enregistrer dans Photos", "Copier le lien"])
        let (controller, _) = makeController(transport: quietTransport())
        #expect(controller.linkMenuConfiguration(for: url) != nil)
    }

    /// An address the image policy blocks is never fetched: only its copy is offered.
    @Test(arguments: ["http://192.168.1.1/a.jpg", "http://localhost/a.png"])
    func aBlockedImageLinkCanOnlyBeCopied(link: String) throws {
        let url = try #require(URL(string: link))
        #expect(ReaderLinkMenu.entries(for: url) == [.copy])
    }

    @Test func openImageOpensTheViewerOnThatImageWithoutRequestingIt() async {
        let transport = quietTransport()
        let (controller, recorder) = makeController(transport: transport)
        let image = URL(string: "https://example.org/a/photo.jpg")!
        controller.performLinkEntry(.openImage, url: image)
        #expect(recorder.viewers.count == 1)
        #expect(recorder.viewers.first?.shown == image)
        #expect(recorder.links.isEmpty)
        #expect(await transport.requests.isEmpty)
    }

    @Test func openImageRefusesABlockedHost() {
        let (controller, recorder) = makeController(transport: quietTransport())
        controller.performLinkEntry(.openImage, url: URL(string: "http://192.168.1.1/a.jpg")!)
        #expect(recorder.viewers.isEmpty)
    }

    @Test func saveImageDownloadsCookieLessThenSavesTheBytes() async throws {
        let bytes = Data([1, 2, 3])
        let transport = MockTransport { request in
            HTTPResponse(statusCode: 200, headers: ["Content-Type": "image/jpeg"], url: request.url, body: bytes)
        }
        let (controller, recorder) = makeController(transport: transport)
        let spy = EnvironmentSpy()
        controller.linkMenuEnvironment = spy.environment
        controller.performLinkEntry(.saveImage, url: URL(string: "https://example.org/a/photo.jpg")!)
        #expect(await until { !recorder.notices.isEmpty })
        #expect(spy.saved == [bytes])
        #expect(recorder.notices == ["Photo enregistrée"])
        let requests = await transport.requests
        #expect(requests.count == 1)
        #expect(requests.allSatisfy { $0.url.host() == "example.org" })
    }

    @Test func saveImageSaysWhenTheDownloadFails() async {
        let (controller, recorder) = makeController(transport: quietTransport())
        let spy = EnvironmentSpy()
        controller.linkMenuEnvironment = spy.environment
        controller.performLinkEntry(.saveImage, url: URL(string: "https://example.org/a/photo.jpg")!)
        #expect(await until { !recorder.notices.isEmpty })
        #expect(recorder.notices == ["Erreur réseau"])
        #expect(spy.saved.isEmpty)
    }

    @Test(arguments: [
        (ImageSaveError.permissionDenied, "Autorisez l'accès aux Photos pour enregistrer l'image."),
        (ImageSaveError.invalidImage, "Impossible d'enregistrer cette image."),
        (ImageSaveError.system, "L'enregistrement dans Photos a échoué.")
    ])
    func saveImageReportsWhyPhotosRefused(error: ImageSaveError, sentence: String) async {
        let transport = MockTransport { request in
            HTTPResponse(statusCode: 200, headers: ["Content-Type": "image/png"], url: request.url, body: Data([9]))
        }
        let (controller, recorder) = makeController(transport: transport)
        let spy = EnvironmentSpy(saveError: error)
        controller.linkMenuEnvironment = spy.environment
        controller.performLinkEntry(.saveImage, url: URL(string: "https://example.org/a/photo.png")!)
        #expect(await until { !recorder.notices.isEmpty })
        #expect(recorder.notices == [sentence])
    }

    @Test func saveImageNeverRequestsABlockedHost() async {
        let transport = quietTransport()
        let (controller, recorder) = makeController(transport: transport)
        controller.performLinkEntry(.saveImage, url: URL(string: "http://192.168.1.1/a.jpg")!)
        #expect(await until { !recorder.notices.isEmpty })
        #expect(recorder.notices == ["Impossible d'enregistrer cette image."])
        #expect(await transport.requests.isEmpty)
    }

    @Test func anElementThatIsNoLinkHasNoMenuOfOurs() {
        let (controller, _) = makeController(transport: quietTransport())
        #expect(controller.linkMenuConfiguration(for: nil) == nil)
    }

    @Test func copyPutsTheURLOnTheEnvironmentWithoutRouting() {
        let (controller, recorder) = makeController(transport: quietTransport())
        let spy = EnvironmentSpy()
        controller.linkMenuEnvironment = spy.environment
        controller.performLinkEntry(.copy, url: image)
        #expect(spy.copied == [image])
        #expect(recorder.links.isEmpty)
    }

    @Test func copyOfAnImageLinkGivesTheFullSizeAddress() throws {
        let (controller, _) = makeController(transport: quietTransport())
        let spy = EnvironmentSpy()
        controller.linkMenuEnvironment = spy.environment
        controller.performLinkEntry(.copy, url: try #require(URL(string: rehostMedium)))
        #expect(spy.copied.map(\.absoluteString) == [rehostFull])
    }
}

@MainActor
private final class EnvironmentSpy {
    var copied: [URL] = []
    /// The bytes handed to Photos; written from a `@Sendable` closure, hence the lock.
    private let savedBytes = Locked<[Data]>([])
    var saved: [Data] { savedBytes.value }
    private let saveError: ImageSaveError?

    init(saveError: ImageSaveError? = nil) {
        self.saveError = saveError
    }

    var environment: ReaderLinkMenu.Environment {
        ReaderLinkMenu.Environment(
            open: { _, _ in true },
            copy: { [self] url in copied.append(url) },
            savePhoto: { [saveError, savedBytes] data async throws(ImageSaveError) in
                if let saveError { throw saveError }
                savedBytes.set(savedBytes.value + [data])
            }
        )
    }
}
