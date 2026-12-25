// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import Testing
@testable import HFRParsing

/// #1564: YouTube video links, which the reader opens in the YouTube app first. The LOT-035 embed rule is tested in
/// `MessageEmbedDetectorTests`; here the accepted URL forms and the exclusions.
@Suite("YouTube link detector")
struct YouTubeLinkDetectorTests {
    private static func video(_ link: String) throws -> YouTubeVideoLink? {
        YouTubeLinkDetector.video(for: try #require(URL(string: link)))
    }

    @Test(
        "Each video URL form gives its id and start time",
        arguments: [
            ("https://youtu.be/dQw4w9WgXcQ", "dQw4w9WgXcQ", nil as Int?),
            ("https://youtu.be/dQw4w9WgXcQ?t=90", "dQw4w9WgXcQ", 90),
            ("https://www.youtube.com/watch?v=dQw4w9WgXcQ", "dQw4w9WgXcQ", nil),
            ("https://youtube.com/watch?v=dQw4w9WgXcQ&t=1m5s", "dQw4w9WgXcQ", 65),
            ("https://m.youtube.com/watch?feature=share&v=a-b_c", "a-b_c", nil),
            ("https://www.youtube.com/watch?list=PL1&v=abc123&t=706", "abc123", 706),
            ("https://www.youtube.com/shorts/Ab_-12345xy", "Ab_-12345xy", nil),
            ("https://m.youtube.com/shorts/abc123", "abc123", nil),
            ("http://youtu.be/abc123", "abc123", nil),
            ("https://YOUTU.BE/abc123", "abc123", nil),
            ("https://WWW.YouTube.com/watch?v=abc123", "abc123", nil),
            ("https://gaming.youtube.com/watch?v=abc123", "abc123", nil)
        ]
    )
    func forms(link: String, id: String, start: Int?) throws {
        let video = try #require(try Self.video(link))
        #expect(video.videoID == id)
        #expect(video.startSeconds == start)
        #expect(video.sourceURL.absoluteString == link)
    }

    @Test("A video link is opened over https, whatever the posted scheme")
    func openURLIsHTTPS() throws {
        let video = try #require(try Self.video("http://youtu.be/abc123?t=5"))
        #expect(video.openURL.absoluteString == "https://youtu.be/abc123?t=5")
        let already = try #require(try Self.video("https://youtu.be/abc123"))
        #expect(already.openURL == already.sourceURL)
    }

    @Test(
        "A channel, a playlist, a look-alike or an unsafe id is no video",
        arguments: [
            "https://www.youtube.com/channel/UCabcdef", "https://www.youtube.com/@somechannel", "https://www.youtube.com/playlist?list=PL1",
            "https://www.youtube.com/user/someone", "https://www.youtube.com/watch", "https://www.youtube.com/watch?v=",
            "https://www.youtube.com/watch?v=a%20b", "https://www.youtube.com/watch?notv=abc", "https://www.youtube.com/results?v=abc",
            "https://www.youtube.com/embed/abc123", "https://www.youtube.com/shorts/", "https://www.youtube.com/shorts/a%20b",
            "https://youtu.be/", "https://youtu.be/a%20b", "https://youtube.com.example.org/watch?v=abc", "https://youtubeXcom/watch?v=abc",
            "https://example.org/?u=https://youtu.be/abc", "https://example.org/shorts/abc", "https://vimeo.com/123456",
            "ftp://youtu.be/abc123", "https://user@youtu.be/abc123", "https://www.youtube.com/watch?v=%C3%A9t%C3%A9",
            "https://www.youtube.com:8443/watch?v=abc123", "https://youtu.be:8080/abc123", "https://youtu.be/%C3%A9t%C3%A9"
        ]
    )
    func notVideos(link: String) throws {
        #expect(try Self.video(link) == nil)
    }
}
