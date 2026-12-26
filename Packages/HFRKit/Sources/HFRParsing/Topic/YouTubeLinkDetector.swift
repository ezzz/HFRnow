// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// A link to one YouTube video (#1037): what the reader needs to open it.
public struct YouTubeVideoLink: Equatable, Sendable {
    /// The link as posted.
    public let sourceURL: URL
    /// The video id: ASCII letters, digits, `_` and `-` only.
    public let videoID: String
    /// The start offset of the link's `t` parameter (LOT-035 rules), nil without one.
    public let startSeconds: Int?

    init(sourceURL: URL, videoID: String, startSeconds: Int?) {
        self.sourceURL = sourceURL
        self.videoID = videoID
        self.startSeconds = startSeconds
    }

    /// The link to hand to the system: the posted one over `https` (a universal link needs it; YouTube serves every host over `https`).
    public var openURL: URL {
        guard sourceURL.scheme?.lowercased() == "http", var components = URLComponents(url: sourceURL, resolvingAgainstBaseURL: false)
        else { return sourceURL }
        components.scheme = "https"
        return components.url ?? sourceURL
    }
}

/// Recognises a YouTube video link, which the reader opens in the YouTube app first (#1564).
public enum YouTubeLinkDetector {
    /// The video of `url`: `youtu.be/<id>`, `youtube.com/watch?v=<id>` (also `www.`, `m.` and `gaming.`, as LOT-035) and
    /// `youtube.com/shorts/<id>`, over `http(s)`, without user info or port. A channel, a playlist, a handle or any other YouTube
    /// page is nil.
    public static func video(for url: URL) -> YouTubeVideoLink? {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.user() == nil, url.password() == nil, url.port == nil,
              let host = url.host(percentEncoded: true)?.lowercased() else { return nil }
        let id: Substring
        if host == "youtu.be" {
            guard let match = url.path(percentEncoded: true).wholeMatch(of: /\/([A-Za-z0-9_-]+)\/?/) else { return nil }
            id = match.output.1
        } else if host == "youtube.com" || host == "www.youtube.com" || host == "m.youtube.com" || host == "gaming.youtube.com" {
            let path = url.path(percentEncoded: true)
            if let match = path.wholeMatch(of: /\/shorts\/([A-Za-z0-9_-]+)\/?/) {
                id = match.output.1
            } else if path == "/watch" || path == "/watch/" {
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                guard let value = items.last(where: { $0.name == "v" })?.value, let match = value.wholeMatch(of: /[A-Za-z0-9_-]+/) else {
                    return nil
                }
                id = match.output
            } else {
                return nil
            }
        } else {
            return nil
        }
        return YouTubeVideoLink(sourceURL: url, videoID: String(id), startSeconds: MessageEmbedDetector.startSeconds(in: url))
    }
}
