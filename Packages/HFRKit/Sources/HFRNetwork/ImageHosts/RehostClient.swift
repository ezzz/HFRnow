import Foundation
import HFRModels
/// Uploads an image to the Chevereto host and returns where it landed.
///
/// Replaces legacy `Img3ReplyImageUploadService` (`ReplyService.swift:1958` @ 2440d79).
///
/// The request carries no cookie: the default transport is `AnonymousTransport`, and an explicit `Cookie` header is
/// never set. Re-encoding to JPEG and downscaling (`RehostMaxDimension`) need UIKit and stay in the app, which passes
/// the JPEG bytes. A POST is never retried and a redirect is not followed: only the host's own confirmation counts as
/// success, so a lost answer is reported as an error and the user decides whether to upload again.
public struct RehostClient: Sendable {
    /// Idle limit of an upload, in seconds (legacy `ReplyService.swift:1992` @ 2440d79 sets `timeoutInterval`, an idle limit).
    public static let uploadTimeout: Double = 60
    /// Largest answer read, in bytes: the host's JSON is a few hundred bytes, so a bigger body is not its answer.
    public static let maximumResponseBytes = 65_536
    /// Form field that carries a caption; legacy sent this constant with every upload (`ReplyService.swift:2050` @ 2440d79).
    static let captionValue = "Some Caption"

    private let configuration: RehostConfiguration
    private let transport: any HTTPTransport
    private let now: @Sendable () -> Date
    private let makeFilename: @Sendable () -> String
    private let makeBoundary: @Sendable () -> String

    /// Creates a client. The closures are injection points for tests; the defaults are the production behaviour.
    public init(
        configuration: RehostConfiguration,
        transport: any HTTPTransport = AnonymousTransport.shared,
        now: @escaping @Sendable () -> Date = { Date() },
        makeFilename: @escaping @Sendable () -> String = { "snapshot_\(Int.random(in: 1...Int.max)).jpg" },
        makeBoundary: @escaping @Sendable () -> String = { "Boundary-\(UUID().uuidString)" }
    ) {
        self.configuration = configuration
        self.transport = transport
        self.now = now
        self.makeFilename = makeFilename
        self.makeBoundary = makeBoundary
    }

    /// Uploads JPEG bytes and returns the hosted image with its renditions.
    public func upload(jpeg: Data) async throws(RehostError) -> RehostedImage {
        try await upload(jpeg: jpeg, retention: .unlimited).image
    }

    /// Uploads JPEG bytes with a retention (#1754) and returns the hosted image and its delete link. The `expiration` field is
    /// sent only for a limit, after the image, as the host's own form orders it (`U05` `request_fields`): without one the body
    /// is the one `upload(jpeg:)` always sent.
    public func upload(jpeg: Data, retention: RehostRetention) async throws(RehostError) -> RehostUpload {
        guard !jpeg.isEmpty else { throw .emptyImage }
        var parts: [MultipartBody.Part] = [
            .text(name: "imageCaption", value: Self.captionValue),
            .file(name: "source", filename: makeFilename(), contentType: "image/jpeg", data: jpeg)
        ]
        if let code = retention.code { parts.append(.text(name: "expiration", value: code)) }
        let body = MultipartBody(boundary: makeBoundary(), parts: parts)
        let request = HTTPRequest(
            url: try configuration.uploadURL(), method: .post, headers: ["Content-Type": body.contentType],
            body: body.data, timeout: Self.uploadTimeout, redirectPolicy: .doNotFollow,
            maximumBodyBytes: Self.maximumResponseBytes
        )
        let response: HTTPResponse
        do {
            response = try await transport.perform(request)
        } catch {
            throw .network(Self.sanitized(error))
        }
        return try interpret(response, retention: retention)
    }

    /// Deletes an uploaded image through its delete link (#1754), after the user confirmed: one cookie-less GET of the link, its
    /// redirect not followed (FEAT-022 W3: 301, `U04c`), then one GET of the image, whose 404 (`U04f`) is the only proof. W3
    /// fetched both `?deleted` redirects before the image (`U04d`, `U04e`), so when the image is still served the redirects of
    /// the link are followed on the same host (at most `maximumDeleteRedirects`) and the image is checked once more (ADR 0013
    /// Amendment 8). Nothing is retried. The link and the image must be on the configured host.
    public func delete(_ link: RehostDeleteLink, of imageURL: URL) async -> RehostDeletion {
        let host = configuration.baseURL.host()?.lowercased()
        guard link.url.host()?.lowercased() == host, imageURL.host()?.lowercased() == host,
              imageURL.scheme?.lowercased() == "https" else { return .refused }
        // A failed GET may still have reached the host: the image check says what happened.
        let answer = try? await transport.perform(Self.probe(link.url))
        if await imageIsGone(imageURL) { return .deleted }
        var next = answer
        var hops = 0
        while hops < Self.maximumDeleteRedirects, !Task.isCancelled, let current = next, current.isRedirect,
              let location = current.redirectLocation, location.scheme?.lowercased() == "https",
              location.host()?.lowercased() == host {
            hops += 1
            next = try? await transport.perform(Self.probe(location))
        }
        guard hops > 0 else { return .unconfirmed }
        return await imageIsGone(imageURL) ? .deleted : .unconfirmed
    }

    /// How many redirects of a delete link are followed: the two W3 met (`U04c`, `U04d`).
    static let maximumDeleteRedirects = 2

    /// The image answers 404 (`U04f`); anything else, an error or a cancellation, is no proof.
    private func imageIsGone(_ imageURL: URL) async -> Bool {
        guard !Task.isCancelled, let check = try? await transport.perform(Self.probe(imageURL)) else { return false }
        return check.statusCode == 404
    }

    /// A cookie-less GET whose redirect is not followed and whose body is capped (the host's 404 is 236 bytes, `U04f`; an image
    /// still online exceeds the cap and fails, which is not a proof of deletion).
    private static func probe(_ url: URL) -> HTTPRequest {
        HTTPRequest(url: url, timeout: uploadTimeout, redirectPolicy: .doNotFollow, maximumBodyBytes: maximumResponseBytes)
    }

    /// The upload URL carries the key in its query and a transport's `reason` is free text: neither may reach the caller.
    private static func sanitized(_ error: NetworkError) -> NetworkError {
        switch error {
        case let .httpStatus(code, url):
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            components?.query = nil
            components?.user = nil
            components?.password = nil
            return .httpStatus(code: code, url: components?.url ?? url.deletingLastPathComponent())
        case .invalidRequest:
            return .invalidRequest(reason: "upload request refused")
        default:
            return error
        }
    }

    private func interpret(_ response: HTTPResponse, retention: RehostRetention) throws(RehostError) -> RehostUpload {
        let payload = RehostResponse.decode(response.body)
        let message = payload?.message.map { String(configuration.redacting($0).prefix(200)) }
        guard (200...299).contains(response.statusCode) else {
            throw .http(statusCode: response.statusCode, message: message)
        }
        guard let payload else { throw .invalidResponse }
        let status = payload.statusCode ?? response.statusCode
        guard status == 200 else { throw .rejected(statusCode: status, message: message) }
        guard let image = payload.hostedImage(uploadedAt: now(), retention: retention) else { throw .missingImageURL }
        return RehostUpload(image: image, deleteLink: configuration.baseURL.host().flatMap { payload.deleteLink(host: $0) })
    }
}

/// One upload's result (#1754): the image the history keeps, and the delete link the Keychain keeps (never the history).
public struct RehostUpload: Sendable {
    /// The hosted image, with its expiry when a limit was chosen.
    public let image: RehostedImage
    /// The host's delete link, nil when the answer had none or one that is not on the host.
    public let deleteLink: RehostDeleteLink?

    /// Creates a result; the client builds it, test doubles too.
    public init(image: RehostedImage, deleteLink: RehostDeleteLink?) {
        self.image = image
        self.deleteLink = deleteLink
    }
}

/// What a delete through the link did (#1754).
public enum RehostDeletion: Sendable, Equatable {
    /// The image answers 404: it is gone.
    case deleted
    /// The image could not be shown gone (still served, no answer, cancelled): it may still be online.
    case unconfirmed
    /// The link or the image is not on the configured host: nothing was sent.
    case refused
}
