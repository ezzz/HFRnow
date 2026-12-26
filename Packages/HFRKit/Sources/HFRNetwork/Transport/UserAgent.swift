// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization

/// The one `User-Agent` every request of the app sends to the forum (#1059).
///
/// The forum's admin asked for it for the tests on the new platform; HFR β sends it everywhere (HFR-PROTOCOL §5.1).
/// The app builds the string (bundle values are not HFRKit's to read) and hands it over once at launch with `use(_:)`.
///
/// Why a process-wide value rather than a parameter: `HFRSession`, its probes, `AnonymousTransport` and the bare
/// `URLSessionTransport` are built in many places (`HFRSession()` alone has dozens of call sites), each from its own
/// `URLSessionConfiguration`; a parameter on each would be a wide refactor for a value that never changes during a run.
/// The storage is a `Mutex` (Swift 6 strict concurrency, no unchecked global), written at launch and read at every
/// request. `URLSessionTransport` reads it **per request**, so a transport created before `use(_:)` ran (a `static let`
/// such as `AnonymousTransport.shared`) still sends it, and a header a caller sets on one request never replaces it; the
/// configuration gets it too (`apply(to:)`) for anything built from that configuration.
public enum UserAgent {
    private static let storage = Mutex<String?>(nil)

    /// The value requests carry, or nil while the app has not handed one over (URLSession's own default then applies).
    public static var current: String? { storage.withLock { $0 } }

    /// Makes `value` the User-Agent of every later request. Returns false and changes nothing when `value` is not usable:
    /// empty, or holding anything but printable ASCII (an HTTP header value must not carry « β », a control character
    /// or a line break).
    @discardableResult
    public static func use(_ value: String) -> Bool {
        guard isValid(value) else { return false }
        storage.withLock { $0 = value }
        return true
    }

    /// Whether `value` is a non-empty run of printable ASCII (0x20...0x7E), without leading or trailing space.
    public static func isValid(_ value: String) -> Bool {
        guard !value.isEmpty, value == value.trimmingCharacters(in: .whitespaces) else { return false }
        return value.utf8.allSatisfy { (0x20...0x7E).contains($0) }
    }

    /// `configuration` with the current User-Agent in its additional headers (nothing changes while none is set).
    @discardableResult
    static func apply(to configuration: URLSessionConfiguration) -> URLSessionConfiguration {
        guard let value = current else { return configuration }
        var headers = configuration.httpAdditionalHeaders ?? [:]
        headers["User-Agent"] = value
        configuration.httpAdditionalHeaders = headers
        return configuration
    }
}
