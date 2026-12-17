// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import Testing
@testable import HFRModels

@Suite struct RehostedImageTests {
    private let full = URL(string: "https://img3.super-h.fr/i/full.jpg") ?? URL(fileURLWithPath: "/")
    private let medium = URL(string: "https://img3.super-h.fr/i/medium.jpg") ?? URL(fileURLWithPath: "/")
    private let mini = URL(string: "https://img3.super-h.fr/i/mini.jpg") ?? URL(fileURLWithPath: "/")
    private let date = Date(timeIntervalSince1970: 1_700_000_000)

    private func image(medium: Bool = true, mini: Bool = true) -> RehostedImage {
        RehostedImage(
            fullURL: full,
            mediumURL: medium ? self.medium : nil,
            miniURL: mini ? self.mini : nil,
            width: 1200,
            height: 800,
            uploadedAt: date
        )
    }

    @Test func roundTrips() throws {
        #expect(try roundTrip(image()) == image())
    }

    /// ADR 0013 Amendment 8: an upload without a limit is written exactly as before #1754 (no new key), older JSON still reads,
    /// and a limit round-trips.
    @Test func theLimitFieldsAreOptionalAndLeftOutWhenNil() throws {
        let json = try text(of: JSONEncoder().encode(image()))
        #expect(!json.contains("expiresAt") && !json.contains("expiration"))
        let old = #"{"fullURL":"https://img3.super-h.fr/i/full.jpg","uploadedAt":800000000}"#
        let decoded = try JSONDecoder().decode(RehostedImage.self, from: Data(old.utf8))
        #expect(decoded.expiresAt == nil && decoded.expiration == nil)
        var limited = image()
        limited.expiresAt = date.addingTimeInterval(3_600)
        limited.expiration = "PT1H"
        #expect(try roundTrip(limited) == limited)
        #expect(limited.id == image().id, "the limit is not part of the identity")
    }

    @Test func snippetFormatsMatchTheLegacyBBCode() {
        let image = image()
        #expect(image.snippet(variant: .full, mode: .linkOnly) == full.absoluteString)
        #expect(image.snippet(variant: .medium, mode: .imageNoLink) == "[img]\(medium.absoluteString)[/img]\n")
        #expect(image.snippet(variant: .mini, mode: .imageWithLink)
            == "[url=\(full.absoluteString)][img]\(mini.absoluteString)[/img][/url]\n")
    }

    @Test func missingRenditionsFallBackToLargerOnes() {
        #expect(image(mini: false).url(for: .mini) == medium)
        #expect(image(medium: false, mini: false).url(for: .mini) == full)
        #expect(image(medium: false).url(for: .medium) == full)
    }

    @Test func availableVariantsListWhatExists() {
        #expect(image().availableVariants == [.full, .medium, .mini])
        #expect(image(medium: false).availableVariants == [.full, .mini])
        #expect(image(medium: false, mini: false).availableVariants == [.full])
    }

    @Test func identityDistinguishesTwoUploadsOfTheSameImage() {
        let later = RehostedImage(fullURL: full, uploadedAt: date.addingTimeInterval(5))
        #expect(image().id != later.id)
        #expect(image().id == image().id)
    }

    @Test func modeRawValuesMatchTheLegacySetting() {
        #expect(RehostBBCodeMode.imageWithLink.rawValue == 0)
        #expect(RehostBBCodeMode.imageNoLink.rawValue == 1)
        #expect(RehostBBCodeMode.linkOnly.rawValue == 2)
    }
}
