// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Testing
@testable import HFRModels

@Suite struct CanonicalTopicPathTests {
    @Test func readsTopicAndPage() {
        #expect(CanonicalTopicPath(path: "/hfr/Discussions/Sujet-exemple-sujet_1711_450.htm") == CanonicalTopicPath(topic: 1711, page: 450))
        #expect(CanonicalTopicPath(path: "/hfr/Hardware/Sous/Sujet-sujet_42_1.htm") == CanonicalTopicPath(topic: 42, page: 1))
    }

    @Test(arguments: [
        "/hfr/Discussions/Sujet-sujet_0_3.htm",        // topic 0
        "/hfr/Discussions/Sujet-sujet_42_0.htm",       // page 0
        "/hfr/Discussions/Sujet-sujet_42.htm",         // missing page
        "/hfr/Discussions/Sujet-sujet_42_.htm",        // empty page
        "/hfr/Discussions/Sujet-sujet_\u{0664}\u{0662}_3.htm",  // Arabic-Indic digits
        "/hfr/Discussions/Sujet-sujet_042_3.htm",      // the number written otherwise
        "/hfr/Discussions/Sujet-SUJET_42_3.HTM",       // not as HFR writes it
        "/hfr/Discussions/sujet_42_3.htm",             // no slug
        "/hfr/Discussions/Sujet-sujet_42_3.html",
        "/hfr/Discussions/Sujet-sujet_42_3.htm/x",
        "/x/Sujet-sujet_42_3.htm"
    ])
    func refuses(path: String) {
        #expect(CanonicalTopicPath(path: path) == nil)
    }

    @Test func stemStopsAfterTheTopic() {
        let long = "/hfr/apple/unique-forum-released-sujet_1711_3.htm"
        #expect(CanonicalTopicPath.stem(ofPath: long) == "/hfr/apple/unique-forum-released-sujet_1711")
        #expect(CanonicalTopicPath.stem(ofPath: "/hfr/apple/x/unique-sujet_1711_3.htm") == "/hfr/apple/x/unique-sujet_1711")
        #expect(CanonicalTopicPath.stem(ofPath: "/forum2.php") == nil)
    }
}
