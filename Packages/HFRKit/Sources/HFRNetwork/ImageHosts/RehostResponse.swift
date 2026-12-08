import Foundation
import HFRModels
/// Keys of the `image` object; a file-level type keeps `RehostResponse` within the nesting limit.
private enum RehostImageKey: String, CodingKey {
    case url, width, height, medium, thumb
    case expirationDateGMT = "expiration_date_gmt"
    case deleteURL = "delete_url"
}

/// The JSON the Chevereto v1 upload endpoint answers, read as legacy did (`ReplyService.swift:2002-2093` @ 2440d79).
struct RehostResponse: Decodable, Sendable {
    struct Rendition: Decodable, Sendable {
        let url: String?
    }

    struct Image: Decodable, Sendable {
        let url: String?
        let width: Int?
        let height: Int?
        let medium: Rendition?
        let thumb: Rendition?
        /// `expiration_date_gmt`, `yyyy-MM-dd HH:mm:ss` in UTC (`U05`, `U08`); `null` without a limit (`U01`).
        let expirationDateGMT: String?
        /// `delete_url`: a secret, never kept outside the Keychain (ADR 0013 Amendment 8).
        let deleteURL: String?

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: RehostImageKey.self)
            url = try? container.decode(String.self, forKey: .url)
            width = Self.lenientInt(container, .width)
            height = Self.lenientInt(container, .height)
            medium = try? container.decode(Rendition.self, forKey: .medium)
            thumb = try? container.decode(Rendition.self, forKey: .thumb)
            expirationDateGMT = try? container.decode(String.self, forKey: .expirationDateGMT)
            deleteURL = try? container.decode(String.self, forKey: .deleteURL)
        }

        /// A number written as a JSON number or as a string, as legacy accepted both.
        fileprivate static func lenientInt<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> Int? {
            if let number = try? container.decode(Int.self, forKey: key) { return number }
            if let text = try? container.decode(String.self, forKey: key) { return Int(text) }
            return nil
        }
    }

    struct Message: Decodable, Sendable {
        let message: String?
    }

    let statusCode: Int?
    let error: Message?
    let success: Message?
    let image: Image?

    private enum CodingKeys: String, CodingKey {
        case statusCode = "status_code"
        case error, success, image
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if container.contains(.statusCode) {
            // Present but unreadable is a malformed answer, not a reason to fall back to the HTTP status.
            guard let status = Image.lenientInt(container, .statusCode) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .statusCode, in: container, debugDescription: "status_code must be an integer or numeric string"
                )
            }
            statusCode = status
        } else {
            statusCode = nil
        }
        error = try? container.decode(Message.self, forKey: .error)
        success = try? container.decode(Message.self, forKey: .success)
        image = try? container.decode(Image.self, forKey: .image)
    }

    /// The host's own explanation: the error message first, then the success message, empty ones ignored.
    var message: String? {
        [error?.message, success?.message].compactMap { $0 }.first { !$0.isEmpty }
    }

    /// Reads a body; `nil` when it is not a JSON object.
    static func decode(_ data: Data) -> RehostResponse? {
        try? JSONDecoder().decode(RehostResponse.self, from: data)
    }

    /// The hosted image, or `nil` when the payload holds no usable full URL. Renditions with a bad URL are dropped. The expiry is
    /// the host's `expiration_date_gmt`; when a limit was asked and the answer lacks a readable one, it is computed from the
    /// retention (#1754).
    func hostedImage(uploadedAt: Date, retention: RehostRetention = .unlimited) -> RehostedImage? {
        guard let full = Self.webURL(image?.url) else { return nil }
        let expiresAt = Self.gmtDate(image?.expirationDateGMT) ?? retention.expiry(after: uploadedAt)
        return RehostedImage(
            fullURL: full, mediumURL: Self.webURL(image?.medium?.url), miniURL: Self.webURL(image?.thumb?.url),
            width: image?.width, height: image?.height, uploadedAt: uploadedAt,
            expiresAt: expiresAt, expiration: expiresAt == nil ? nil : retention.code
        )
    }

    /// The delete link, when it is one on `host` (`RehostDeleteLink` drops anything else).
    func deleteLink(host: String) -> RehostDeleteLink? {
        RehostDeleteLink(image?.deleteURL, host: host)
    }

    /// A Chevereto GMT date (`2026-12-08 05:41:00`), nil when absent or in another form.
    static func gmtDate(_ text: String?) -> Date? {
        guard let text else { return nil }
        let pattern = /(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2}):(\d{2})/
        guard let match = text.wholeMatch(of: pattern) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        guard let utc = TimeZone(identifier: "UTC") else { return nil }
        calendar.timeZone = utc
        let parts = DateComponents(
            year: Int(match.1), month: Int(match.2), day: Int(match.3), hour: Int(match.4), minute: Int(match.5), second: Int(match.6)
        )
        guard parts.isValidDate(in: calendar) else { return nil }
        return calendar.date(from: parts)
    }

    /// An absolute `http(s)` URL with a host; the text goes into a post, so nothing else is accepted.
    private static func webURL(_ text: String?) -> URL? {
        guard let text, !text.isEmpty, let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", url.host?.isEmpty == false else { return nil }
        return url
    }
}
