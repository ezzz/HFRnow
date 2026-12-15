import Foundation
import HFRModels
import Testing
@testable import HFRNetwork

/// The img3 retention and delete link (#1754; the app no longer offers them since #1898) against a scripted transport and the
/// W1/W3 captures (#1752).
struct RehostClientRetentionTests {
    private static let jpeg = Data([0xFF, 0xD8, 0xFF, 0xD9])
    private static let uploadedAt = Date(timeIntervalSince1970: 1_796_708_160) // 2026-12-08 05:36:00 UTC, `U05`'s date_gmt
    private static let captures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("HFRParsingTests/Fixtures/captures", isDirectory: true)

    private func client(_ transport: MockTransport, host: String = "img3.super-h.fr") throws -> RehostClient {
        let configuration = try RehostConfiguration(baseURL: #require(URL(string: "https://\(host)")), apiKey: "FAKEKEY")
        return RehostClient(
            configuration: configuration, transport: transport, now: { Self.uploadedAt },
            makeFilename: { "snapshot_1.jpg" }, makeBoundary: { "Boundary-TEST" }
        )
    }

    private static func answer(_ file: String) throws -> Result<HTTPResponse, NetworkError> {
        let url = try #require(URL(string: "https://img3.super-h.fr/api/1/upload/"))
        return .success(HTTPResponse(statusCode: 200, url: url, body: try Data(contentsOf: captures.appendingPathComponent(file))))
    }

    private static func status(_ code: Int, _ url: String) throws -> Result<HTTPResponse, NetworkError> {
        .success(HTTPResponse(statusCode: code, url: try #require(URL(string: url)), body: Data()))
    }

    @Test func aLimitAddsTheExpirationFieldAfterTheImage() async throws {
        let transport = MockTransport(replies: [try Self.answer("U05-rehost-upload-expiration-pt5m.json")])
        _ = try await client(transport).upload(jpeg: Self.jpeg, retention: .minutes5)
        let request = try #require(await transport.requests.first)
        let expected = MultipartBody(boundary: "Boundary-TEST", parts: [
            .text(name: "imageCaption", value: "Some Caption"),
            .file(name: "source", filename: "snapshot_1.jpg", contentType: "image/jpeg", data: Self.jpeg),
            .text(name: "expiration", value: "PT5M")
        ])
        #expect(request.body == expected.data)
    }

    /// « Sans limite » sends exactly the body of the default uploader: no `expiration` field at all.
    @Test func sansLimiteSendsNoExpirationField() async throws {
        let transport = MockTransport(replies: [try Self.answer("U01-rehost-upload-success.json")])
        _ = try await client(transport).upload(jpeg: Self.jpeg, retention: .unlimited)
        let body = try #require(await transport.requests.first?.body)
        let expected = MultipartBody(boundary: "Boundary-TEST", parts: [
            .text(name: "imageCaption", value: "Some Caption"),
            .file(name: "source", filename: "snapshot_1.jpg", contentType: "image/jpeg", data: Self.jpeg)
        ])
        #expect(body == expected.data)
        #expect(body.range(of: Data("expiration".utf8)) == nil)
    }

    /// `U05`: `expiration_date_gmt` 2026-12-08 05:41:00, the delete link on the host.
    @Test func theCapturedLimitGivesTheHostsExpiryAndTheDeleteLink() async throws {
        let transport = MockTransport(replies: [try Self.answer("U05-rehost-upload-expiration-pt5m.json")])
        let upload = try await client(transport).upload(jpeg: Self.jpeg, retention: .minutes5)
        #expect(upload.image.expiresAt == Self.uploadedAt.addingTimeInterval(300))
        #expect(upload.image.expiration == "PT5M")
        #expect(upload.deleteLink?.url.absoluteString == "https://img3.super-h.fr/image/AbCdF/delete/REDACTED")
    }

    @Test func theCapturedDefaultUploadHasNoExpiry() async throws {
        let transport = MockTransport(replies: [try Self.answer("U01-rehost-upload-success.json")])
        let upload = try await client(transport).upload(jpeg: Self.jpeg, retention: .unlimited)
        #expect(upload.image.expiresAt == nil && upload.image.expiration == nil)
        #expect(upload.image.lifetime(at: Self.uploadedAt) == .unlimited)
    }

    @Test func aDeleteLinkOnAnotherHostIsDropped() async throws {
        let transport = MockTransport(replies: [try Self.answer("U05-rehost-upload-expiration-pt5m.json")])
        let upload = try await client(transport, host: "img.example").upload(jpeg: Self.jpeg, retention: .minutes5)
        #expect(upload.deleteLink == nil)
    }

    @Test func aLimitTheAnswerDoesNotDateIsComputedFromTheRetention() async throws {
        let json = #"{"status_code":200,"image":{"url":"https://img3.super-h.fr/a.jpg","expiration_date_gmt":null}}"#
        let url = try #require(URL(string: "https://img3.super-h.fr/api/1/upload/"))
        let transport = MockTransport(replies: [.success(HTTPResponse(statusCode: 200, url: url, body: Data(json.utf8)))])
        let upload = try await client(transport).upload(jpeg: Self.jpeg, retention: .day1)
        #expect(upload.image.expiresAt == Self.uploadedAt.addingTimeInterval(86_400))
        #expect(upload.image.expiration == "P1D")
    }

    @Test func gmtDatesReadAsUTC() {
        let text = "2026-12-08 05:41:00"
        #expect(RehostResponse.gmtDate(text) == Self.uploadedAt.addingTimeInterval(300))
    }

    @Test func otherDateFormsAreNotRead() {
        for text in ["2026-12-08T05:41:00Z", "2026-13-08 05:41:00", "", "null"] { #expect(RehostResponse.gmtDate(text) == nil) }
        #expect(RehostResponse.gmtDate(nil) == nil)
    }

    // MARK: Delete

    private static let link = "https://img3.super-h.fr/image/AbCdF/delete/0123456789abcdef"
    private static let image = "https://img3.super-h.fr/images/2026/12/08/w1a.png"

    /// W3: 301 on the link (`U04c`), then the image answers 404 (`U04f`): deleted. Both GETs carry no cookie, follow no redirect.
    @Test func aDeleteIsProvedByTheImages404() async throws {
        let transport = MockTransport(replies: [try Self.status(301, Self.link), try Self.status(404, Self.image)])
        let link = try #require(RehostDeleteLink(Self.link, host: "img3.super-h.fr"))
        let result = try await client(transport).delete(link, of: try #require(URL(string: Self.image)))
        #expect(result == .deleted)
        let requests = await transport.requests
        #expect(requests.map(\.url.absoluteString) == [Self.link, Self.image])
        #expect(requests.allSatisfy { $0.method == .get && $0.redirectPolicy == .doNotFollow && $0.headers["Cookie"] == nil })
    }

    @Test func anImageStillServedIsNotADelete() async throws {
        // A 301 without a `Location`: nothing to follow.
        let transport = MockTransport(replies: [try Self.status(301, Self.link), try Self.status(200, Self.image)])
        let link = try #require(RehostDeleteLink(Self.link, host: "img3.super-h.fr"))
        #expect(try await client(transport).delete(link, of: try #require(URL(string: Self.image))) == .unconfirmed)
    }

    @Test func aFailedLinkRequestStillChecksTheImage() async throws {
        let transport = MockTransport(replies: [.failure(.timedOut), try Self.status(404, Self.image)])
        let link = try #require(RehostDeleteLink(Self.link, host: "img3.super-h.fr"))
        #expect(try await client(transport).delete(link, of: try #require(URL(string: Self.image))) == .deleted)
        let failing = MockTransport(replies: [.failure(.timedOut), .failure(.offline)])
        #expect(try await client(failing).delete(link, of: try #require(URL(string: Self.image))) == .unconfirmed)
    }

    /// W3 followed both `?deleted` redirects before the image check: when the image is still served, the client does too, on
    /// the same host only, then checks again.
    @Test func anImageStillServedFollowsTheLinksSameHostRedirectsThenChecksAgain() async throws {
        let viewer = "https://img3.super-h.fr/image/AbCdF?deleted"
        let viewerSlash = "https://img3.super-h.fr/image/AbCdF/?deleted"
        let transport = MockTransport(replies: [
            Self.redirect(Self.link, to: viewer), try Self.status(200, Self.image),
            Self.redirect(viewer, to: viewerSlash), try Self.status(404, viewerSlash), try Self.status(404, Self.image)
        ])
        let link = try #require(RehostDeleteLink(Self.link, host: "img3.super-h.fr"))
        #expect(try await client(transport).delete(link, of: try #require(URL(string: Self.image))) == .deleted)
        #expect(await transport.requests.map(\.url.absoluteString) == [Self.link, Self.image, viewer, viewerSlash, Self.image])
    }

    /// At most the two redirects W3 met: a third is not followed, and the image is checked after the second.
    @Test func aThirdRedirectIsNotFollowed() async throws {
        let first = "https://img3.super-h.fr/r1", second = "https://img3.super-h.fr/r2"
        let transport = MockTransport(replies: [
            Self.redirect(Self.link, to: first), try Self.status(200, Self.image),
            Self.redirect(first, to: second), Self.redirect(second, to: "https://img3.super-h.fr/r3"),
            try Self.status(200, Self.image)
        ])
        let link = try #require(RehostDeleteLink(Self.link, host: "img3.super-h.fr"))
        #expect(try await client(transport).delete(link, of: try #require(URL(string: Self.image))) == .unconfirmed)
        #expect(await transport.requests.map(\.url.absoluteString) == [Self.link, Self.image, first, second, Self.image])
    }

    @Test func aRedirectOffTheHostIsNotFollowed() async throws {
        let transport = MockTransport(replies: [
            Self.redirect(Self.link, to: "https://elsewhere.example/x"), try Self.status(200, Self.image)
        ])
        let link = try #require(RehostDeleteLink(Self.link, host: "img3.super-h.fr"))
        #expect(try await client(transport).delete(link, of: try #require(URL(string: Self.image))) == .unconfirmed)
        #expect(await transport.requests.count == 2)
    }

    private static func redirect(_ url: String, to location: String) -> Result<HTTPResponse, NetworkError> {
        .success(HTTPResponse(
            statusCode: 301, headers: ["Location": location], url: URL(string: url) ?? URL(fileURLWithPath: "/")
        ))
    }

    @Test func nothingIsSentOffTheConfiguredHost() async throws {
        let transport = MockTransport(replies: [])
        let link = try #require(RehostDeleteLink("https://img.example/image/A/delete/t", host: "img.example"))
        let result = try await client(transport).delete(link, of: try #require(URL(string: Self.image)))
        #expect(result == .refused)
        let offHostImage = try #require(URL(string: "https://img.example/a.png"))
        let ownLink = try #require(RehostDeleteLink(Self.link, host: "img3.super-h.fr"))
        #expect(try await client(transport).delete(ownLink, of: offHostImage) == .refused)
        #expect(await transport.requests.isEmpty)
    }
}
