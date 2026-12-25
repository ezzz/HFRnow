// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import Testing
@testable import HFRModels

@Suite struct ForumOriginTests {
    @Test(arguments: [
        "https://forum.hardware.fr/forum2.php?config=hfr.inc",
        "https://forum.hardware.fr:443/forum2.php",
        "HTTPS://FORUM.HARDWARE.FR/forum2.php",
        "https://forum.hardware.fr"
    ])
    func accepts(link: String) throws {
        #expect(ForumOrigin.isForumPage(try #require(URL(string: link))))
    }

    @Test(arguments: [
        "http://forum.hardware.fr/forum2.php",
        "http://forum.hardware.fr:80/forum2.php",
        "https://forum.hardware.fr:8443/forum2.php",
        "https://user@forum.hardware.fr/forum2.php",
        "https://user:pw@forum.hardware.fr/forum2.php",
        "https://:pw@forum.hardware.fr/forum2.php",
        "https://forum.hardware.fr.example.net/forum2.php",
        "https://forum%2Ehardware.fr/forum2.php",
        "https://forum-images.hardware.fr/x.png",
        "https://example.com/forum.hardware.fr",
        "ftp://forum.hardware.fr/x",
        "/forum2.php"
    ])
    func refuses(link: String) throws {
        #expect(!ForumOrigin.isForumPage(try #require(URL(string: link))))
    }

    @Test func hostIsTheForumsOwn() {
        #expect(ForumOrigin.host == "forum.hardware.fr")
    }
}
