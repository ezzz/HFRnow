import Foundation
import Testing
@testable import HFRModels

/// The img3 retention choice (#1754; the app no longer offers it since #1898).
struct RehostRetentionTests {
    /// FEAT-022 R2: the 23 intervals of img3's own upload form, in its order, after « Sans limite ».
    @Test func theChoicesAreTheHostFormsIntervalsInItsOrder() {
        let codes = RehostRetention.allCases.map(\.rawValue)
        #expect(codes == [
            "", "PT5M", "PT15M", "PT30M", "PT1H", "PT3H", "PT6H", "PT12H", "P1D", "P2D", "P3D", "P4D", "P5D", "P6D",
            "P1W", "P2W", "P3W", "P1M", "P2M", "P3M", "P4M", "P5M", "P6M", "P1Y"
        ])
        #expect(RehostRetention.allCases.first == .unlimited, "the default is first: « Sans limite »")
    }

    @Test func sansLimiteSendsNoCode() {
        #expect(RehostRetention.unlimited.code == nil)
        #expect(RehostRetention.week1.code == "P1W")
        #expect(RehostRetention.unlimited.label == "Sans limite")
    }

    @Test func storedCodesReadBackAndUnknownOnesDoNot() {
        #expect(RehostRetention(code: "P3D") == .days3)
        #expect(RehostRetention(code: nil) == nil)
        #expect(RehostRetention(code: "") == nil)
        #expect(RehostRetention(code: "P2Y") == nil, "W6: the host clamps it, the app never offers it")
    }

    struct LabelCase: Sendable {
        let retention: RehostRetention, label: String, short: String
    }

    static let labelCases: [LabelCase] = [
        LabelCase(retention: .minutes5, label: "5 minutes", short: "5 min"),
        LabelCase(retention: .hour1, label: "1 heure", short: "1 h"),
        LabelCase(retention: .hours12, label: "12 heures", short: "12 h"),
        LabelCase(retention: .day1, label: "1 jour", short: "1 j"),
        LabelCase(retention: .days6, label: "6 jours", short: "6 j"),
        LabelCase(retention: .week1, label: "1 semaine", short: "7 j"),
        LabelCase(retention: .weeks3, label: "3 semaines", short: "21 j"),
        LabelCase(retention: .month1, label: "1 mois", short: "1 mois"),
        LabelCase(retention: .months6, label: "6 mois", short: "6 mois"),
        LabelCase(retention: .year1, label: "1 an", short: "1 an")
    ]

    @Test(arguments: labelCases)
    func labels(_ item: LabelCase) {
        #expect(item.retention.label == item.label)
        #expect(item.retention.shortLabel == item.short)
    }

    @Test func theFallbackExpiryFollowsTheCalendarInUTC() throws {
        let start = try #require(ISO8601DateFormatter().date(from: "2026-01-31T10:00:00Z"))
        #expect(RehostRetention.unlimited.expiry(after: start) == nil)
        #expect(RehostRetention.minutes5.expiry(after: start) == start.addingTimeInterval(300))
        #expect(RehostRetention.week1.expiry(after: start) == start.addingTimeInterval(7 * 86_400))
        #expect(RehostRetention.month1.expiry(after: start) == ISO8601DateFormatter().date(from: "2026-02-28T10:00:00Z"))
        #expect(RehostRetention.year1.expiry(after: start) == ISO8601DateFormatter().date(from: "2027-01-31T10:00:00Z"))
    }
}

/// The remaining-lifetime computation of the upload history (#1754).
struct RehostLifetimeTests {
    private let upload = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let day = 86_400.0

    @Test func noExpiryIsSansLimite() {
        let life = RehostLifetime(uploadedAt: upload, expiresAt: nil, retention: nil, now: upload.addingTimeInterval(9 * day))
        #expect(life == .unlimited)
        #expect(life.text == "Sans limite")
    }

    @Test func aPassedExpiryIsExpiree() {
        let expiry = upload.addingTimeInterval(7 * day)
        #expect(RehostLifetime(uploadedAt: upload, expiresAt: expiry, retention: .week1, now: expiry) == .expired)
        #expect(RehostLifetime(uploadedAt: upload, expiresAt: expiry, retention: .week1, now: expiry + 1).text == "Expirée")
    }

    /// The issue's example: « 3 j / 7 j » with 3½ days left of a week, and the bar at half.
    @Test func timeLeftShowsRemainingOverTotalAndTheFraction() throws {
        let expiry = upload.addingTimeInterval(7 * day)
        let life = RehostLifetime(uploadedAt: upload, expiresAt: expiry, retention: .week1, now: upload.addingTimeInterval(3.5 * day))
        #expect(life.text == "3 j / 7 j")
        guard case let .remaining(fraction, remaining, total, _, _) = life else {
            Issue.record("expected time left")
            return
        }
        #expect(abs(fraction - 0.5) < 1e-9)
        #expect(remaining == 3.5 * day && total == 7 * day)
    }

    @Test func aFreshUploadIsFullAndAClockBehindDoesNotOverflow() throws {
        let expiry = upload.addingTimeInterval(300)
        let fresh = RehostLifetime(uploadedAt: upload, expiresAt: expiry, retention: .minutes5, now: upload)
        #expect(fresh.text == "5 min / 5 min")
        let behind = RehostLifetime(uploadedAt: upload, expiresAt: expiry, retention: .minutes5, now: upload - 600)
        guard case let .remaining(fraction, _, _, _, _) = behind else {
            Issue.record("expected time left")
            return
        }
        #expect(fraction == 1)
    }

    @Test func anUnknownRetentionShowsTheMeasuredSpan() {
        let expiry = upload.addingTimeInterval(40 * day)
        let life = RehostLifetime(uploadedAt: upload, expiresAt: expiry, retention: nil, now: upload.addingTimeInterval(day))
        #expect(life.text == "1 mois / 1 mois")
    }

    private static let durationCases: [(Double, String)] = [
        (30, "1 min"), (59, "1 min"), (60, "1 min"), (3_599, "59 min"), (3_600, "1 h"), (86_399, "23 h"),
        (86_400, "1 j"), (29 * 86_400, "29 j"), (30 * 86_400, "1 mois"), (364 * 86_400, "12 mois"), (365 * 86_400, "1 an")
    ]

    @Test(arguments: durationCases)
    func shortDurationsRoundDown(seconds: Double, text: String) {
        #expect(RehostLifetime.shortDuration(seconds) == text)
    }

    @Test func theImageRowReadsItsOwnFields() {
        let image = RehostedImage(
            fullURL: URL(fileURLWithPath: "/a"), uploadedAt: upload, expiresAt: upload.addingTimeInterval(2 * day), expiration: "P2D"
        )
        #expect(image.retention == .days2)
        #expect(image.lifetime(at: upload.addingTimeInterval(day)).text == "1 j / 2 j")
    }
}
