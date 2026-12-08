import Foundation

/// The host's delete link of one upload (`delete_url`, `/image/<id_encoded>/delete/<token>`, `U01`, `U05`). One cookie-less GET
/// of it deletes the image at once (FEAT-022 D4, `U04c`-`U04g`): a secret, kept in the Keychain only (ADR 0013 Amendment 8).
///
/// It never describes itself: `description`, `debugDescription`, string interpolation and `dump` show « [redacted] », so a
/// log, an `#expect` message or a crash report cannot carry it. `url` is read only to send the delete.
public struct RehostDeleteLink: Sendable, Hashable {
    /// The link itself; read only by the delete request.
    public let url: URL

    /// A link the host gave for an upload it answered from `host`: `https`, that host (any case), the default port, no user,
    /// query or fragment, and exactly the path `/image/<segment>/delete/<segment>`. Anything else is dropped, never kept.
    public init?(_ text: String?, host: String) {
        guard let text, let url = URL(string: text), let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "https", parts.port == nil || parts.port == 443,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              let linkHost = parts.host, !host.isEmpty, linkHost.lowercased() == host.lowercased() else { return nil }
        let segments = parts.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
        guard parts.percentEncodedPath.hasPrefix("/"), segments.count == 4,
              segments[segments.startIndex] == "image", segments[segments.startIndex + 2] == "delete",
              !segments[segments.startIndex + 1].isEmpty, !segments[segments.startIndex + 3].isEmpty,
              !segments.contains("."), !segments.contains("..") else { return nil }
        self.url = url
    }
}

extension RehostDeleteLink: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Never the link.
    public var description: String { "RehostDeleteLink([redacted])" }
    /// Never the link.
    public var debugDescription: String { description }
    /// Never the link, for `dump` and the debugger.
    public var customMirror: Mirror { Mirror(self, children: ["url": "[redacted]"]) }
}
