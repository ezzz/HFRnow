// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// The one check that a URL is an `https` page of the forum, wherever a link read from a page is followed with the session
/// (LESSONS 37, 43; #1552).
public enum ForumOrigin {
    /// The forum's host name.
    public static let host = "forum.hardware.fr"

    /// Whether `url` is an `https` page of the forum host on the scheme's default port (absent or 443) with no user info:
    /// where the session's cookies and token may go. The scheme and the host compare case-insensitively (URL syntax does);
    /// a percent-encoded host (`forum%2Ehardware.fr`), `http`, `:80` and any other port, a look-alike host
    /// (`forum.hardware.fr.example.net`) and `user@host` are refused.
    public static func isForumPage(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
            && url.host(percentEncoded: true)?.lowercased() == host
            && (url.port == nil || url.port == 443)
            && url.user() == nil && url.password() == nil
    }
}
